import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

import '../data/backup.dart';
import '../l10n.dart';
import '../models/profile.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';

/// Gruppo Famiglia con invito via QR. Non c'è un server: l'invito trasferisce
/// nome e membri, l'inventario si passa con il file esportato.
class FamilyScreen extends StatelessWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.profile;
    final invite = FamilyInvite(
      profile.familyTitle,
      [if (profile.name.isNotEmpty) profile.name, ...profile.members],
    ).encode();

    return Scaffold(
      appBar: sealedAppBar(title: tr('Family', 'Famiglia')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
        children: [
          Text(
            profile.familyTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 32, height: 1.2, fontWeight: FontWeight.w600),
          ),
          Center(
            child: TextButton(
              onPressed: () async {
                final name = await askText(context, title: tr('Group name', 'Nome del gruppo'), initial: profile.familyName);
                if (name != null && name.isNotEmpty) await state.updateProfile((p) => p.copyWith(familyName: name));
              },
              child: Text(tr('Rename', 'Cambia nome')),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 28),
            decoration: BoxDecoration(
              color: SealedColors.cream,
              borderRadius: BorderRadius.circular(cardRadius),
            ),
            child: Column(
              children: [
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 270), child: _QrView(data: invite)),
                const SizedBox(height: 24),
                Text(
                  tr('Ask them to scan this code from Sealed to join your group.',
                      'Fai scansionare questo codice da Sealed a chi vuoi nel gruppo.'),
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
                ShareParams(subject: tr('Invitation to ${profile.familyTitle}', 'Invito a ${profile.familyTitle}'), text: invite),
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
          const SizedBox(height: 32),
          SectionLabel(tr('Members', 'Membri')),
          const Divider(),
          _Member(
            name: profile.name.isEmpty ? tr('You', 'Tu') : tr('You (${profile.name})', 'Tu (${profile.name})'),
            avatarName: profile.name,
            photoPath: profile.photoPath,
          ),
          for (final member in profile.members)
            _Member(
              name: member,
              avatarName: member,
              onRemove: () => state.updateProfile(
                (p) => p.copyWith(members: p.members.where((m) => m != member).toList()),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text(tr('Add member', 'Aggiungi membro')),
              onPressed: () async {
                final name = await askText(context, title: tr('New member', 'Nuovo membro'), hint: tr('Name', 'Nome'));
                if (name == null || name.isEmpty) return;
                await state.updateProfile((p) => p.copyWith(members: {...p.members, name}.toList()));
              },
            ),
          ),
          const SizedBox(height: 24),
          SectionLabel(tr('Shared inventory', 'Inventario condiviso'), bottom: 6),
          Text(
            tr(
              'Devices do not sync on their own. To pass on your inventory, send the data file: it opens from '
                  'Profile → Import data. The file also contains photos, name and email.',
              'I dispositivi non si sincronizzano da soli. Per passare l\'inventario a un familiare invia il file '
                  'dei dati: lo aprirà da Profilo → Importa dati. Il file contiene anche foto, nome ed email.',
            ),
            style: const TextStyle(color: SealedColors.muted, fontSize: 15),
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: () => exportBackup(context, state), child: Text(tr('Send inventory', 'Invia l\'inventario'))),
        ],
      ),
    );
  }
}

class _Member extends StatelessWidget {
  const _Member({required this.name, required this.avatarName, this.photoPath, this.onRemove});

  final String name;
  final String avatarName;
  final String? photoPath;
  final VoidCallback? onRemove;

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
                if (onRemove != null)
                  IconButton(
                    tooltip: tr('Remove $name', 'Rimuovi $name'),
                    icon: const Icon(Icons.close, color: SealedColors.taupe),
                    onPressed: onRemove,
                  ),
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
