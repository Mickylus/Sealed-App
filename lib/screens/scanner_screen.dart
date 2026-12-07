import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/container_catalog.dart';
import '../data/nfc_reader.dart';
import '../family/family_data.dart';
import '../l10n.dart';
import '../platform/platform.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'container_detail_screen.dart';
import 'container_editor_screen.dart';
import 'create_article_screen.dart';
import 'family_screen.dart';
import 'new_container_screen.dart';

/// Valore restituito dallo scanner per "Aggiungi senza codice".
const _withoutCode = 'sealed:without-code';

/// Apre lo scanner e, letto un codice, porta alla schermata giusta.
/// Con [replace] la nuova schermata prende il posto di quella attuale; con
/// [register] si registra il contenitore senza scegliere un alimento.
Future<void> scanAndRoute(BuildContext context, {bool replace = false, bool register = false}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final state = AppScope.read(context);
  final code = await navigator.push<String>(
    MaterialPageRoute(builder: (_) => const ScannerScreen(), fullscreenDialog: true),
  );
  if (code == null || !context.mounted) return;

  void open(Widget page) {
    final route = MaterialPageRoute<void>(builder: (_) => page);
    replace ? navigator.pushReplacement(route) : navigator.push(route);
  }

  if (code == _withoutCode) {
    return open(register
        ? ContainerEditorScreen(entry: state.containerDraft())
        : CreateArticleScreen(container: state.manualDraft()));
  }

  if (FamilyInvite.isOutdated(code)) {
    messenger.showSnackBar(SnackBar(
      content: Text(tr(
        'This invitation comes from an older version. Ask for a new one.',
        'Questo invito viene da una versione precedente. Chiedine uno nuovo.',
      )),
    ));
    return;
  }
  final invite = FamilyInvite.tryParse(code);
  if (invite != null) return joinFamily(context, invite);

  if (register) {
    return open(ContainerEditorScreen(entry: state.byKey(containerKey(code)) ?? state.containerDraft(code)));
  }

  final outcome = await state.handleScan(code);
  final entry = state.byId(outcome?.containerId);
  if (outcome == null || entry == null || !context.mounted) return;
  open(switch (outcome.next) {
    ScanNext.detail => ContainerDetailScreen(entry: entry),
    ScanNext.chooseFood => CreateArticleScreen(container: entry),
    ScanNext.configureNew => NewContainerScreen(containerId: entry.id),
  });
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    // Nel browser "noDuplicates" analizzerebbe i fotogrammi senza pause.
    detectionSpeed: kIsWeb ? DetectionSpeed.normal : DetectionSpeed.noDuplicates,
  );
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String? value) {
    final code = value?.trim();
    if (_done || !mounted || code == null || code.isEmpty) return;
    _done = true;
    HapticFeedback.mediumImpact();
    // Chiude anche eventuali finestre aperte sopra allo scanner.
    final route = ModalRoute.of(context);
    Navigator.of(context)
      ..popUntil((r) => r == route)
      ..pop(code);
  }

  String? _firstValue(BarcodeCapture? capture) =>
      capture?.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _fromPhoto() async {
    try {
      final value = await readQrFromPhoto(_controller);
      if (value == null) return;
      if (value.isNotEmpty) return _finish(value);
      _message(tr(
        'No QR code found in the photo. Try a sharper picture.',
        'Nessun QR trovato nella foto. Prova con un\'immagine più nitida.',
      ));
    } on UnsupportedError {
      _message(tr(
        'Reading from a photo is not supported on this device.',
        'La lettura da foto non è supportata su questo dispositivo.',
      ));
    } catch (error) {
      _message(tr('Could not read the photo: $error', 'Impossibile leggere la foto: $error'));
    }
  }

  Future<void> _manualCode() async => _finish(
    await askText(
      context,
      title: tr('Container code', 'Codice del contenitore'),
      hint: tr('e.g. 31ZD', 'es. 31ZD'),
      helper: tr('The code printed next to the QR', 'Il codice stampato vicino al QR'),
    ),
  );

  Future<void> _nfc() async {
    final status = await NfcReader.status();
    if (!mounted) return;
    if (status != NfcStatus.ready) {
      return _message(
        status == NfcStatus.disabled
            ? tr('NFC is off: turn it on in the phone settings and try again.',
                'NFC è spento: attivalo nelle impostazioni del telefono e riprova.')
            : tr('This phone cannot read NFC tags.', 'Questo telefono non può leggere i tag NFC.'),
      );
    }
    final reading = NfcReader.read();
    var open = true;
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.nfc, size: 48, color: SealedColors.accent),
          title: Text(tr('NFC scan', 'Scansione NFC')),
          content: Text(
            tr('Hold the back of the phone near the tag on the container.',
                'Avvicina il retro del telefono al tag sul contenitore.'),
            textAlign: TextAlign.center),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel', 'Annulla')))],
        ),
      ).whenComplete(() {
        open = false;
        NfcReader.cancel();
      }),
    );
    final value = await reading;
    if (value != null) {
      _finish(value);
    } else if (open && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final insets = MediaQuery.paddingOf(context);
    final top = insets.top + 80;
    // Lascia sempre posto a testo e pulsanti, anche sugli schermi bassi.
    final side = math.max(160.0, math.min(size.width - 48, size.height - top - insets.bottom - 270));
    final window = Rect.fromLTWH((size.width - side) / 2, top, side, side);
    return Scaffold(
      backgroundColor: SealedColors.ink,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          children: [
            Positioned.fill(
              child: MobileScanner(
                controller: _controller,
                // Sul web si legge tutta l'inquadratura: Safari può ruotare il video.
                scanWindow: kIsWeb ? null : window,
                onDetect: (capture) => _finish(_firstValue(capture)),
                errorBuilder: (context, error) => _ScannerError(error: error, window: window),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _ScanOverlayPainter(window))),
            ),
            SafeArea(
              child: Column(
                children: [
                  SizedBox(
                    height: 68,
                    child: Row(
                      children: [
                        const BackCircle(onDark: true),
                        const Spacer(),
                        // La torcia non è disponibile nel browser né su tutti i telefoni.
                        ValueListenableBuilder(
                          valueListenable: _controller,
                          builder: (context, value, _) => kIsWeb || value.torchState == TorchState.unavailable
                              ? const SizedBox.shrink()
                              : RoundAction(
                                  tooltip: tr('Flashlight', 'Torcia'),
                                  icon: value.torchState == TorchState.on
                                      ? Icons.flashlight_off
                                      : Icons.flashlight_on,
                                  onTap: _controller.toggleTorch,
                                ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      tr('Point the camera at the QR code on the lid or bag.',
                          'Inquadra il QR sul coperchio o sul sacchetto.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: SealedColors.cream, fontSize: 18),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (NfcReader.supported) ...[
                    _LightButton(icon: Icons.nfc, label: tr('Read NFC tag', 'Leggi tag NFC'), onTap: _nfc),
                    const SizedBox(height: 8),
                  ],
                  _LightButton(
                    icon: Icons.add,
                    label: tr('Add without a code', 'Aggiungi senza codice'),
                    onTap: () => _finish(_withoutCode),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _PlainButton(label: tr('Type the code', 'Scrivi il codice'), onTap: _manualCode),
                      _PlainButton(label: tr('Read from photo', 'Leggi da foto'), onTap: _fromPhoto),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LightButton extends StatelessWidget {
  const _LightButton({required this.label, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: SealedColors.cream,
        foregroundColor: SealedColors.ink,
        minimumSize: const Size.fromHeight(54),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 24), const SizedBox(width: 8)],
          Text(label),
        ],
      ),
    ),
  );
}

class _PlainButton extends StatelessWidget {
  const _PlainButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(foregroundColor: SealedColors.cream),
    onPressed: onTap,
    child: Text(label),
  );
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error, required this.window});

  final MobileScannerException error;
  final Rect window;

  @override
  Widget build(BuildContext context) {
    final message = switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied =>
        kIsWeb
            ? tr('Camera access denied. Allow it in the site settings and reopen the scanner, or type the code.',
                'Accesso alla fotocamera negato. Consentilo nelle impostazioni del sito e riapri lo scanner, '
                    'oppure scrivi il codice a mano.')
            : tr('Camera access denied. Allow it in the phone settings, or type the code.',
                'Accesso alla fotocamera negato. Consentilo nelle impostazioni del telefono, '
                    'oppure scrivi il codice a mano.'),
      MobileScannerErrorCode.unsupported => tr(
          'No usable camera on this device.', 'Nessuna fotocamera utilizzabile su questo dispositivo.'),
      _ => tr('Could not start the camera (${error.errorCode.name}).',
          'Impossibile avviare la fotocamera (${error.errorCode.name}).'),
    };
    return ColoredBox(
      color: SealedColors.charcoal,
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: window.deflate(16),
            child: Center(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: SealedColors.cream, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Scurisce tutto tranne la finestra di scansione e ne evidenzia gli angoli.
class _ScanOverlayPainter extends CustomPainter {
  const _ScanOverlayPainter(this.window);

  final Rect window;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(window, const Radius.circular(36));
    // Non un Path con il buco: sul web la finestra resterebbe scura.
    canvas.drawDRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      frame,
      Paint()..color = SealedColors.ink.withValues(alpha: 0.7),
    );
    // Restano visibili solo gli angoli del contorno.
    final gap = window.width * 0.46;
    canvas
      ..save()
      ..clipRect(Rect.fromCenter(center: window.center, width: gap, height: size.height * 2),
          clipOp: ui.ClipOp.difference)
      ..clipRect(Rect.fromCenter(center: window.center, width: size.width * 2, height: gap),
          clipOp: ui.ClipOp.difference)
      ..drawRRect(
        frame,
        Paint()
          ..color = SealedColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ScanOverlayPainter old) => old.window != window;
}
