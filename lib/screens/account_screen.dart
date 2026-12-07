import 'package:flutter/material.dart';

import '../data/backup.dart';
import '../data/reminders.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import 'account_pages.dart';
import 'family_screen.dart';
import 'food_catalog_screen.dart';
import 'info_page.dart';

/// Scheda del profilo: cucina, dati, guida e note legali.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profile = state.profile;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          InkWell(
            onTap: () => open(const AboutYouScreen()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
              child: Row(
                children: [
                  Avatar(photoPath: profile.photoPath, name: profile.name),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name.isEmpty ? tr('Your profile', 'Il tuo profilo') : profile.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 23, height: 1.2, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          profile.email.isNotEmpty
                              ? profile.email
                              : profile.name.isEmpty
                                  ? tr('Add name and email', 'Aggiungi nome ed email')
                                  : tr('Add email', 'Aggiungi email'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, color: SealedColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          MenuGroup(title: tr('Kitchen', 'Cucina'), children: [
            MenuRow(
              icon: Icons.inventory_2_outlined,
              label: tr('My containers', 'I miei contenitori'),
              onTap: () => open(const RegisteredContainersScreen()),
            ),
            MenuRow(
              icon: Icons.menu_book_outlined,
              label: tr('Food catalogue', 'Catalogo alimenti'),
              onTap: () => open(const FoodCatalogScreen()),
            ),
            MenuRow(
              icon: Icons.group_outlined,
              label: tr('Family', 'Famiglia'),
              onTap: () => open(const FamilyScreen()),
            ),
          ]),
          MenuGroup(title: tr('Your data', 'I tuoi dati'), children: [
            MenuRow(
              icon: Icons.upload_file_outlined,
              label: tr('Export data', 'Esporta dati'),
              onTap: () => exportBackup(context, state),
            ),
            MenuRow(
              icon: Icons.file_open_outlined,
              label: tr('Import data', 'Importa dati'),
              onTap: () => importBackup(context, state),
            ),
          ]),
          MenuGroup(title: 'App', children: [
            if (ReminderScheduler.supported)
              MenuRow(
                icon: Icons.notifications_none,
                label: tr('Notifications', 'Notifiche'),
                onTap: () => open(const NotificationsScreen()),
              ),
            MenuRow(
              icon: Icons.tune,
              label: tr('Settings', 'Impostazioni'),
              onTap: () => open(const SettingsScreen()),
            ),
            MenuRow(
              icon: Icons.help_outline,
              label: tr('How it works', 'Come funziona'),
              onTap: () => open(const InfoPage(InfoTopic.guide)),
            ),
            MenuRow(
              icon: Icons.lock_outline,
              label: 'Privacy',
              onTap: () => open(const InfoPage(InfoTopic.privacy)),
            ),
            MenuRow(
              icon: Icons.gavel_outlined,
              label: tr('Terms of use', 'Condizioni d\'uso'),
              onTap: () => open(const InfoPage(InfoTopic.terms)),
            ),
            MenuRow(
              icon: Icons.code,
              label: tr('Licences', 'Licenze'),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Sealed',
                applicationVersion: appVersion,
                applicationLegalese: '© 2026 Michele Valiati · MIT License',
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
