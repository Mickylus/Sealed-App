import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/reminders.dart';
import '../l10n.dart';
import '../logic/dates.dart';
import '../models/container_entry.dart';
import '../platform/platform.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import '../widgets/photo_menu.dart';
import 'container_editor_screen.dart';
import 'scanner_screen.dart';

/// Da tenere allineata a `version` in pubspec.yaml (lo verifica un test).
const appVersion = '0.4.0 (4)';

/// Nome, email e foto, salvati solo sul dispositivo.
class AboutYouScreen extends StatefulWidget {
  const AboutYouScreen({super.key});

  @override
  State<AboutYouScreen> createState() => _AboutYouScreenState();
}

class _AboutYouScreenState extends State<AboutYouScreen> {
  late final _name = TextEditingController(text: AppScope.read(context).profile.name);
  late final _email = TextEditingController(text: AppScope.read(context).profile.email);
  Uint8List? _newPhoto;
  bool _removePhoto = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final current = AppScope.read(context).profile.photoPath;
    final choice = await showPhotoMenu(context, canRemove: _newPhoto != null || (current != null && !_removePhoto));
    if (choice == null || !mounted) return;
    final bytes = choice == PhotoChoice.remove ? null : await pickPhoto(context, choice);
    if (!mounted || (choice != PhotoChoice.remove && bytes == null)) return;
    setState(() {
      _newPhoto = bytes;
      _removePhoto = bytes == null;
    });
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    await AppScope.read(context).updateProfile(
      (p) => p.copyWith(name: _name.text.trim(), email: _email.text.trim(), clearPhoto: _removePhoto),
      newPhoto: _newPhoto,
    );
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _removePhoto ? null : AppScope.of(context).profile.photoPath;
    return Scaffold(
      appBar: sealedAppBar(title: tr('Your profile', 'Il tuo profilo')),
      bottomNavigationBar: BottomAction(label: tr('Save', 'Salva'), onPressed: _save),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: InkWell(
              onTap: _pickPhoto,
              customBorder: const CircleBorder(),
              child: _newPhoto != null
                  ? ClipOval(child: Image.memory(_newPhoto!, width: 112, height: 112, fit: BoxFit.cover))
                  : Avatar(photoPath: photo, name: _name.text, size: 112),
            ),
          ),
          Center(
            child: TextButton(onPressed: _pickPhoto, child: Text(tr('Change photo', 'Cambia foto'))),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Name', 'Nome')),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: tr('Email (optional)', 'Email (opzionale)')),
          ),
          const SizedBox(height: 16),
          Text(
            tr(
              'This stays on your device: there is nothing to sign up for.',
              'Questi dati restano sul dispositivo: non serve registrarsi.',
            ),
            style: const TextStyle(color: SealedColors.muted, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class RegisteredContainersScreen extends StatelessWidget {
  const RegisteredContainersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final containers = state.containers.where((c) => !c.isManual).toList();
    return Scaffold(
      appBar: sealedAppBar(title: tr('My containers', 'I miei contenitori')),
      bottomNavigationBar: BottomAction(
        label: tr('Add a container', 'Aggiungi un contenitore'),
        onPressed: () => scanAndRoute(context, register: true),
      ),
      body: containers.isEmpty
          ? Center(
              child: Text(
                tr('No containers yet.', 'Ancora nessun contenitore.'),
                style: const TextStyle(color: SealedColors.muted, fontSize: 16),
              ),
            )
          : ListView.separated(
              itemCount: containers.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final entry = containers[index];
                final named = entry.containerName?.isNotEmpty ?? false;
                return ListTile(
                  tileColor: SealedColors.cream,
                  contentPadding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(controlRadius),
                    child: SizedBox.square(
                      dimension: 52,
                      child: ContainerThumbnail(
                        photoPath: entry.containerPhotoPath,
                        quantity: entry.isInUse ? entry.quantity : 0,
                      ),
                    ),
                  ),
                  title: Text(entry.containerLabel, style: const TextStyle(fontSize: 17, height: 1.2)),
                  subtitle: Text(
                    [
                      if (named) ?entry.knownSize,
                      entry.isInUse ? state.nameOf(entry) : tr('Free', 'Libero'),
                    ].join(' · '),
                    style: const TextStyle(color: SealedColors.muted),
                  ),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => ContainerEditorScreen(entry: entry))),
                  trailing: IconButton(
                    tooltip: tr('Delete container', 'Elimina contenitore'),
                    icon: const Icon(Icons.delete_outline, color: SealedColors.taupe),
                    onPressed: () => _delete(context, entry),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _delete(BuildContext context, ContainerEntry entry) async {
    final state = AppScope.read(context);
    final confirmed = await confirm(
      context,
      title: tr('Delete the container?', 'Eliminare il contenitore?'),
      message: entry.isInUse
          ? tr(
              'Its content will be deleted too: ${state.nameOf(entry)}.',
              'Verrà eliminato anche il suo contenuto: ${state.nameOf(entry)}.',
            )
          : entry.hasOwnCode
          ? tr('Its name and photo will be deleted.', 'Nome e foto verranno eliminati.')
          : tr('You can add it again by scanning it.', 'Potrai aggiungerlo di nuovo scansionandolo.'),
      action: tr('Delete', 'Elimina'),
    );
    if (confirmed) await state.deleteContainer(entry.id);
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.profile;

    Future<void> toggle(bool value) async {
      final messenger = ScaffoldMessenger.of(context);
      if (value && !await ReminderScheduler.requestPermission()) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Notifications are blocked: allow them in the phone settings and try again.',
                'Notifiche non consentite: attivale nelle impostazioni del telefono e riprova.',
              ),
            ),
          ),
        );
        return;
      }
      await state.updateProfile((p) => p.copyWith(notifications: value));
    }

    return Scaffold(
      appBar: sealedAppBar(title: tr('Notifications', 'Notifiche')),
      body: ListView(
        children: [
          MenuGroup(
            title: tr('Expiry dates', 'Scadenze'),
            children: [
              MenuRow(
                label: tr('Remind me before food expires', 'Avvisami prima della scadenza'),
                onTap: () => toggle(!profile.notifications),
                trailing: Switch(value: profile.notifications, onChanged: toggle),
              ),
              if (profile.notifications) ...[
                MenuRow(
                  label: tr('How early', 'Anticipo'),
                  value: dayCount(profile.notifyDaysBefore),
                  onTap: () async {
                    final days = await _choose(context, tr('How early', 'Anticipo'), {
                      for (final d in const [1, 2, 3, 5, 7]) d: '${dayCount(d)} ${tr('before', 'prima')}',
                    });
                    if (days != null) await state.updateProfile((p) => p.copyWith(notifyDaysBefore: days));
                  },
                ),
                MenuRow(
                  label: tr('Time', 'Orario'),
                  value: '${profile.notifyHour}:00',
                  onTap: () async {
                    final hour = await _choose(context, tr('Time', 'Orario'), {
                      for (final h in const [7, 8, 9, 12, 17, 18, 19, 20]) h: '$h:00',
                    });
                    if (hour != null) await state.updateProfile((p) => p.copyWith(notifyHour: hour));
                  },
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr(
                'You get one reminder in advance and one on the expiry day. '
                    'To save battery the phone may show them a little late.',
                'Ricevi un avviso in anticipo e uno il giorno della scadenza. '
                    'Per risparmiare batteria il telefono può mostrarli con un po\' di ritardo.',
              ),
              style: const TextStyle(color: SealedColors.muted, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

Future<T?> _choose<T>(BuildContext context, String title, Map<T, String> options) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => SingleChildScrollView(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: SectionLabel(title)),
        for (final MapEntry(:key, :value) in options.entries)
          MenuRow(label: value, trailing: const SizedBox.shrink(), onTap: () => Navigator.pop(context, key)),
      ],
    ),
  ),
);

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.profile;
    final metric = tr('Metric (°C)', 'Metrico (°C)');
    final imperial = tr('Imperial (°F)', 'Imperiale (°F)');

    return Scaffold(
      appBar: sealedAppBar(title: tr('Settings', 'Impostazioni')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          MenuGroup(
            title: tr('Display', 'Schermo'),
            children: [
              MenuRow(
                icon: Icons.language,
                label: tr('Language', 'Lingua'),
                value: profile.language.label,
                onTap: () async {
                  final language = await _choose(context, tr('Language', 'Lingua'), {
                    for (final language in AppLanguage.values) language: language.label,
                  });
                  if (language != null) await state.updateProfile((p) => p.copyWith(language: language));
                },
              ),
              MenuRow(
                icon: Icons.thermostat,
                label: tr('Units', 'Unità'),
                value: profile.metric ? metric : imperial,
                onTap: () async {
                  final choice = await _choose(context, tr('Units', 'Unità'), {true: metric, false: imperial});
                  if (choice != null) await state.updateProfile((p) => p.copyWith(metric: choice));
                },
              ),
            ],
          ),
          if (kIsWeb) const _WebStatus(),
          MenuGroup(
            title: tr('Delete', 'Cancellazione'),
            children: [
              MenuRow(
                icon: Icons.remove_shopping_cart_outlined,
                label: tr('Empty the inventory', 'Svuota l\'inventario'),
                onTap: () async {
                  final confirmed = await confirm(
                    context,
                    title: tr('Empty the inventory?', 'Svuotare l\'inventario?'),
                    message: state.family != null && !state.family!.closed
                        ? tr(
                            'All containers and their photos will be deleted for the whole family, on every device.',
                            'Tutti i contenitori e le loro foto verranno eliminati per tutta la famiglia, su ogni '
                                'dispositivo.',
                          )
                        : tr(
                            'All containers and their photos will be deleted from this device. '
                                'Export your data first if you want to keep it.',
                            'Tutti i contenitori e le loro foto verranno eliminati da questo dispositivo. '
                                'Esporta prima i dati se vuoi conservarli.',
                          ),
                    action: tr('Empty', 'Svuota'),
                  );
                  if (confirmed) await state.clearAll();
                },
              ),
              MenuRow(
                icon: Icons.delete_forever_outlined,
                label: tr('Delete everything', 'Elimina tutto'),
                onTap: () async {
                  final navigator = Navigator.of(context);
                  final confirmed = await confirm(
                    context,
                    title: tr('Delete all data?', 'Eliminare tutti i dati?'),
                    message: tr(
                      'Profile, containers, photos and custom foods will be deleted from this device, and you will '
                          'leave the family. The others keep their containers. This cannot be undone.',
                      'Profilo, contenitori, foto e personalizzazioni verranno cancellati da questo dispositivo e '
                          'uscirai dalla famiglia. Gli altri conservano i loro contenitori. L\'operazione non si può '
                          'annullare.',
                    ),
                    action: tr('Delete', 'Elimina'),
                  );
                  if (!confirmed) return;
                  await state.deleteEverything();
                  navigator.popUntil((route) => route.isFirst);
                },
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Sealed $appVersion',
              textAlign: TextAlign.center,
              style: TextStyle(color: SealedColors.muted, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dice se la web app è pronta per l'uso senza rete e se i dati sono protetti.
class _WebStatus extends StatelessWidget {
  const _WebStatus();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: webAppStatus,
    builder: (context, status, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuGroup(
          title: tr('On this device', 'Su questo dispositivo'),
          children: [
            MenuRow(
              icon: Icons.cloud_off_outlined,
              label: tr('Works offline', 'Funziona senza rete'),
              value: status.offlineReady ? tr('Ready', 'Sì') : tr('Not yet', 'Non ancora'),
            ),
            MenuRow(
              icon: Icons.shield_outlined,
              label: tr('Data protected', 'Dati protetti'),
              value: status.persistent ? tr('Yes', 'Sì') : 'No',
            ),
          ],
        ),
        if (!status.persistent)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
            child: Text(
              tr(
                'The browser may delete the data if it runs out of space or the app stays unused. '
                    'Add Sealed to the Home Screen and export your data regularly.',
                'Il browser può cancellare i dati se manca spazio o se non usi l\'app per molto tempo. '
                    'Aggiungi Sealed alla schermata Home ed esporta i dati ogni tanto.',
              ),
              style: const TextStyle(color: SealedColors.muted, fontSize: 14),
            ),
          ),
      ],
    ),
  );
}
