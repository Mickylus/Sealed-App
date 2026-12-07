import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

import '../family/family_data.dart';
import '../family/family_sync.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import 'scanner_screen.dart';

String get _needsNetwork => tr(
      'Could not reach the family service. Check your connection and try again.',
      'Impossibile raggiungere il servizio della famiglia. Controlla la connessione e riprova.',
    );

/// Mostra un'attesa durante [action] e un messaggio se non riesce.
Future<bool> _withProgress(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
  );
  String? failure;
  try {
    await action();
  } on FamilyClosedException {
    failure = tr('This invitation is no longer valid. Ask for a new one.',
        'Questo invito non è più valido. Chiedine uno nuovo.');
  } catch (error) {
    debugPrint('Family: $error');
    failure = _needsNetwork;
  }
  navigator.pop();
  if (failure != null) messenger.showSnackBar(SnackBar(content: Text(failure)));
  return failure == null;
}

/// Chiede conferma ed entra nella famiglia dell'invito.
Future<void> joinFamily(BuildContext context, FamilyInvite invite) async {
  final state = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

  if (!state.familySync.available) {
    return say(tr('Family sharing is not available in this version.',
        'La condivisione in famiglia non è disponibile in questa versione.'));
  }
  final current = state.family;
  if (current != null && !current.closed) {
    return say(current.secret == invite.secret
        ? tr('You are already in this family.', 'Fai già parte di questa famiglia.')
        : tr('Leave your current family first, from Profile → Family.',
            'Prima esci dalla famiglia attuale, da Profilo → Famiglia.'));
  }
  final own = state.containers.length;
  final joined = await confirm(
    context,
    title: tr('Join "${invite.name}"?', 'Entrare in "${invite.name}"?'),
    message: own == 0
        ? tr('You will see and edit the family\'s containers. The others will see your profile name.',
            'Vedrai e modificherai i contenitori della famiglia. Gli altri vedranno il nome del tuo profilo.')
        : tr(
            'Your containers ($own) will be added to the family\'s. If the same container is in both, the family\'s '
                'version is kept. The others will see your profile name.',
            'I tuoi contenitori ($own) si aggiungeranno a quelli della famiglia. Se lo stesso contenitore è in '
                'entrambi, resta la versione della famiglia. Gli altri vedranno il nome del tuo profilo.',
          ),
    action: tr('Join', 'Entra'),
  );
  if (!joined || !context.mounted) return;
  if (await _withProgress(context, () => state.familySync.join(invite))) {
    say(tr('You are now in "${invite.name}".', 'Ora fai parte di "${invite.name}".'));
  }
}

/// Famiglia che condivide lo stesso inventario.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final family = state.family;
    return Scaffold(
      appBar: sealedAppBar(title: tr('Family', 'Famiglia')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        children: family == null ? _welcome(context, state) : _group(context, state, family),
      ),
    );
  }

  List<Widget> _welcome(BuildContext context, AppState state) => [
        const SizedBox(height: 32),
        const Icon(Icons.group_outlined, size: 72, color: SealedColors.accent),
        const SizedBox(height: 16),
        Text(
          tr('One inventory for everyone', 'Un inventario per tutti'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Text(
          state.familySync.available
              ? tr(
                  'Everyone in the family sees and updates the same containers. No account is needed, and what you '
                      'share is encrypted: only those with the invitation can read it.',
                  'In famiglia tutti vedono e aggiornano gli stessi contenitori. Non serve un account e i dati '
                      'condivisi sono cifrati: li legge solo chi ha l\'invito.',
                )
              : tr('Family sharing is not available in this version.',
                  'La condivisione in famiglia non è disponibile in questa versione.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: SealedColors.muted, fontSize: 17),
        ),
        if (state.familySync.available) ...[
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () async {
              final name = await askText(
                context,
                title: tr('Group name', 'Nome del gruppo'),
                initial: state.profile.familyTitle,
              );
              if (name == null || name.isEmpty || !context.mounted) return;
              await _withProgress(context, () => state.familySync.create(name));
            },
            child: Text(tr('Create a family', 'Crea la famiglia')),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => scanAndRoute(context),
            child: Text(tr('I have an invitation', 'Ho un invito')),
          ),
        ],
      ];

  List<Widget> _group(BuildContext context, AppState state, FamilyData family) {
    final others = family.members.entries.where((m) => m.key != family.memberId);
    final profile = state.profile;
    return [
      Text(
        family.name,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 32, height: 1.2, fontWeight: FontWeight.w600),
      ),
      if (family.closed) ...[
        const SizedBox(height: 16),
        Text(
          tr(
            'This family now uses a new code. Scan the new invitation to see its updates again. '
                'Your containers are still here.',
            'Questa famiglia ora usa un nuovo codice. Scansiona il nuovo invito per ricevere di nuovo gli '
                'aggiornamenti. I tuoi contenitori sono ancora qui.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => scanAndRoute(context),
          child: Text(tr('Scan the new code', 'Scansiona il nuovo codice')),
        ),
      ] else ...[
        Center(
          child: TextButton(
            onPressed: () async {
              final name = await askText(context, title: tr('Group name', 'Nome del gruppo'), initial: family.name);
              if (name != null && name.isNotEmpty) await state.renameFamily(name);
            },
            child: Text(tr('Rename', 'Cambia nome')),
          ),
        ),
        _Status(sync: state.familySync, pending: family.pending),
        const SizedBox(height: 16),
        ..._invitation(family),
      ],
      const SizedBox(height: 32),
      SectionLabel(tr('Members', 'Membri')),
      const Divider(),
      _Member(
        name: profile.name.isEmpty ? tr('You', 'Tu') : tr('You (${profile.name})', 'Tu (${profile.name})'),
        avatarName: profile.name,
        photoPath: profile.photoPath,
      ),
      for (final MapEntry(value: name) in others)
        _Member(name: name.isEmpty ? tr('No name', 'Senza nome') : name, avatarName: name),
      if (profile.name.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            tr('Add your name in your profile so the others recognise you.',
                'Scrivi il nome nel profilo, così gli altri ti riconoscono.'),
            style: const TextStyle(color: SealedColors.muted, fontSize: 15),
          ),
        ),
      const SizedBox(height: 32),
      if (!family.closed) ...[
        OutlinedButton(
          onPressed: () => _renew(context, state),
          child: Text(tr('New code', 'Nuovo codice')),
        ),
        const SizedBox(height: 8),
        Text(
          tr('To remove someone: the current invitation stops working and the others scan the new one.',
              'Per escludere qualcuno: l\'invito attuale smette di funzionare e gli altri scansionano quello nuovo.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: SealedColors.muted, fontSize: 15),
        ),
        const SizedBox(height: 16),
      ],
      TextButton(
        onPressed: () => _leave(context, state, last: others.isEmpty),
        child: Text(tr('Leave the family', 'Esci dalla famiglia')),
      ),
    ];
  }

  List<Widget> _invitation(FamilyData family) {
    final invite = FamilyInvite(family.name, family.secret).encode();
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 28),
        decoration: BoxDecoration(color: SealedColors.cream, borderRadius: BorderRadius.circular(cardRadius)),
        child: Column(
          children: [
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 270), child: _QrView(data: invite)),
            const SizedBox(height: 24),
            Text(
              tr('Anyone who scans this code with Sealed can see and edit the containers.',
                  'Chi scansiona questo codice con Sealed può vedere e modificare i contenitori.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Center(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => SharePlus.instance.share(
            ShareParams(subject: tr('Invitation to ${family.name}', 'Invito a ${family.name}'), text: invite),
          ),
          child: Text(tr('Share invitation', 'Condividi invito')),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        tr('An invitation received as text goes in the scanner, under "Type the code".',
            'Chi riceve l\'invito come testo lo incolla nello scanner, in "Scrivi il codice".'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: SealedColors.muted, fontSize: 15),
      ),
    ];
  }

  Future<void> _renew(BuildContext context, AppState state) async {
    final confirmed = await confirm(
      context,
      title: tr('Create a new code?', 'Creare un nuovo codice?'),
      message: tr(
        'The current code stops working for everyone. Let those who stay scan the new one. '
            'Whoever is left out keeps the containers already downloaded, but no longer gets updates.',
        'Il codice attuale smette di funzionare per tutti. Fai scansionare quello nuovo a chi resta. '
            'Chi è escluso conserva i contenitori già scaricati, ma non riceve più aggiornamenti.',
      ),
      action: tr('Create', 'Crea'),
    );
    if (confirmed && context.mounted) await _withProgress(context, state.familySync.renewCode);
  }

  Future<void> _leave(BuildContext context, AppState state, {required bool last}) async {
    final confirmed = await confirm(
      context,
      title: tr('Leave the family?', 'Uscire dalla famiglia?'),
      message: last
          ? tr('You keep the containers on this device. No one else is in the family, so the online copy is deleted.',
              'I contenitori restano su questo dispositivo. Non c\'è nessun altro nella famiglia, quindi la copia '
                  'online viene cancellata.')
          : tr('You keep a copy of the containers on this device. Nothing changes for the others.',
              'Su questo dispositivo resta una copia dei contenitori. Per gli altri non cambia nulla.'),
      action: tr('Leave', 'Esci'),
    );
    if (confirmed && context.mounted) await _withProgress(context, state.familySync.leave);
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.sync, required this.pending});

  final FamilySync sync;
  final int pending;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sync.connection,
        builder: (context, connection, _) {
          final waiting = pending == 0 ? '' : tr(' · $pending to send', ' · $pending da inviare');
          final (icon, text) = switch (connection) {
            FamilyConnection.updated when pending == 0 => (Icons.cloud_done_outlined, tr('Up to date', 'Aggiornata')),
            FamilyConnection.offline => (Icons.cloud_off_outlined, tr('Offline$waiting', 'Senza rete$waiting')),
            FamilyConnection.rejected => (
                Icons.error_outline,
                tr('The service is not accepting updates$waiting', 'Il servizio non accetta aggiornamenti$waiting'),
              ),
            _ => (Icons.sync, tr('Updating…', 'Aggiornamento…')),
          };
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: SealedColors.muted),
              const SizedBox(width: 8),
              Flexible(child: Text(text, style: const TextStyle(color: SealedColors.muted, fontSize: 15))),
            ],
          );
        },
      );
}

class _Member extends StatelessWidget {
  const _Member({required this.name, required this.avatarName, this.photoPath});

  final String name;
  final String avatarName;
  final String? photoPath;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          SizedBox(
            height: 68,
            child: Row(
              children: [
                Avatar(photoPath: photoPath, name: avatarName, size: 40),
                const SizedBox(width: 16),
                Expanded(child: Text(name, style: const TextStyle(fontSize: 17))),
              ],
            ),
          ),
          const Divider(),
        ],
      );
}

class _QrView extends StatelessWidget {
  const _QrView({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Invitation QR code', 'Codice QR di invito'),
        child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _QrPainter(data))),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data)
      : _image = QrImage(QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ));

  final String data;
  final QrImage _image;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _image.moduleCount;
    final paint = Paint()
      ..color = SealedColors.ink
      ..isAntiAlias = false;
    for (var row = 0; row < _image.moduleCount; row++) {
      for (var column = 0; column < _image.moduleCount; column++) {
        if (_image.isDark(row, column)) {
          canvas.drawRect(Rect.fromLTWH(column * cell, row * cell, cell, cell), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
