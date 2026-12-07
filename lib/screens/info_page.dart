import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/reminders.dart';
import '../l10n.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum InfoTopic { guide, privacy, terms }

/// Pagina di solo testo: guida, privacy e condizioni.
class InfoPage extends StatelessWidget {
  const InfoPage(this.topic, {super.key});

  final InfoTopic topic;

  @override
  Widget build(BuildContext context) {
    final (title, sections) = switch (topic) {
      InfoTopic.guide => (tr('How it works', 'Come funziona'), _guide()),
      InfoTopic.privacy => ('Privacy', _privacy()),
      InfoTopic.terms => (
          tr('Terms of use', 'Condizioni d\'uso'),
          _terms(AppScope.of(context).catalog.disclaimer),
        ),
    };
    return Scaffold(
      backgroundColor: SealedColors.cream,
      appBar: sealedAppBar(title: title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        children: [
          for (final (heading, body) in sections) ...[
            Text(heading, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(body, style: const TextStyle(fontSize: 17, height: 1.4)),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}

List<(String, String)> _guide() => [
      (
        tr('Add an item', 'Aggiungi un articolo'),
        tr(
          'Tap the orange button and point the camera at the QR code on the container. '
              'You can also type the code or add an item without one.',
          'Premi il pulsante arancione e inquadra il QR del contenitore. '
              'Puoi anche scrivere il codice o aggiungere un articolo senza codice.',
        ),
      ),
      (
        tr('Name it', 'Dagli un nome'),
        tr(
          'Write a name, or pick a recent item or a food from the catalogue.',
          'Scrivi il nome, oppure scegli un articolo recente o un alimento del catalogo.',
        ),
      ),
      (
        tr('Set the expiry date', 'Imposta la scadenza'),
        tr(
          '"Estimate from the catalogue" works it out from the food and where you keep it. '
              'To choose it yourself, tap the box with the days.',
          '"Stima dal catalogo" la calcola in base all\'alimento e a dove lo conservi. '
              'Per sceglierla tu, tocca il riquadro con i giorni.',
        ),
      ),
      (
        tr('Vacuum sealed', 'Sottovuoto'),
        tr(
          'When it is on, the app uses the longer storage times. Turn it off if the container is not sealed.',
          'Se è attivo l\'app usa le durate più lunghe. Spegnilo se il contenitore non è sigillato.',
        ),
      ),
      (
        tr('When you finish it', 'Quando l\'hai finito'),
        tr(
          'Open the item and tap "I finished it": the container is free to use again.',
          'Apri l\'articolo e premi "L\'ho finito": il contenitore torna libero.',
        ),
      ),
      (
        tr('Reminders', 'Promemoria'),
        ReminderScheduler.supported
            ? tr('Turn them on from Profile → Notifications.', 'Attivali da Profilo → Notifiche.')
            : tr(
                'Each time you open the app it shows what has expired or is about to.',
                'Ogni volta che apri l\'app ti mostra cosa è scaduto o sta per scadere.',
              ),
      ),
      (
        tr('Keep a copy', 'Conserva una copia'),
        tr(
          'Your data is only on this device: export it every now and then.',
          'I dati sono solo su questo dispositivo: esportali ogni tanto.',
        ),
      ),
      if (kIsWeb)
        (
          tr('On iPhone', 'Su iPhone'),
          tr(
            'Add Sealed to the Home Screen from the Safari share menu and always open it from there: '
                'Safari and the Home Screen app keep separate data.',
            'Aggiungi Sealed alla schermata Home dal menu Condividi di Safari e aprila sempre da lì: '
                'Safari e l\'app sulla schermata Home tengono dati separati.',
          ),
        ),
    ];

List<(String, String)> _privacy() => [
      (
        tr('Where your data is', 'Dove sono i dati'),
        tr(
          'Profile, containers and photos are stored on this device. There is no server and no account.',
          'Profilo, contenitori e foto sono salvati su questo dispositivo. Non ci sono server né registrazioni.',
        ),
      ),
      (
        tr('What leaves the device', 'Cosa esce dal dispositivo'),
        tr(
          'Only what you share: an item, a family invitation or the exported file, which also contains photos, '
              'name and email. Your device may include the app data in its own backup.',
          'Solo ciò che condividi tu: un articolo, un invito alla famiglia o il file esportato, che contiene anche '
              'foto, nome ed email. Il dispositivo può includere i dati dell\'app nel proprio backup.',
        ),
      ),
      (
        tr('Permissions', 'Permessi'),
        kIsWeb
            ? tr(
                'The camera is used to read QR codes and take photos.',
                'La fotocamera serve per leggere i QR e scattare foto.',
              )
            : tr(
                'The camera is used to read QR codes and take photos, NFC to read tags, '
                    'notifications for expiry reminders.',
                'La fotocamera serve per leggere i QR e scattare foto, NFC per leggere i tag, '
                    'le notifiche per gli avvisi di scadenza.',
              ),
      ),
      if (kIsWeb)
        (
          tr('Website', 'Sito'),
          tr(
            'The app files come from GitHub Pages, which logs technical data such as the IP address. '
                'QR codes and photos are processed in your browser.',
            'I file dell\'app arrivano da GitHub Pages, che registra dati tecnici come l\'indirizzo IP. '
                'QR e foto sono elaborati nel tuo browser.',
          ),
        )
      else
        (
          tr('Reading QR codes', 'Lettura dei QR'),
          tr(
            'On Android codes are read on the phone with Google ML Kit, which may send Google '
                'technical diagnostics and usage data.',
            'Su Android i codici sono letti sul telefono con Google ML Kit, che può inviare a Google '
                'dati tecnici di diagnostica e utilizzo.',
          ),
        ),
    ];

List<(String, String)> _terms(String disclaimer) => [
      (tr('Indicative times', 'Durate indicative'), disclaimer),
      (
        tr('Independent app', 'App indipendente'),
        tr(
          'Sealed is a personal, open source project. It is not made, approved or sponsored by any container maker.',
          'Sealed è un progetto personale e open source. Non è realizzato, approvato o sponsorizzato '
              'da alcun produttore di contenitori.',
        ),
      ),
      (
        tr('Copies of your data', 'Copie dei dati'),
        tr(
          'If you delete the app or lose the device the data may be lost: export it regularly.',
          'Se elimini l\'app o perdi il dispositivo i dati possono andare persi: esportali regolarmente.',
        ),
      ),
    ];
