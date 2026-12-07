import 'dart:ui';

/// Lingue dell'app. La predefinita è l'inglese.
enum AppLanguage {
  en('English', Locale('en', 'GB')),
  it('Italiano', Locale('it'));

  const AppLanguage(this.label, this.locale);
  final String label;

  /// Per l'inglese si usa la variante britannica: settimana da lunedì e giorno prima del mese.
  final Locale locale;

  static AppLanguage fromId(Object? id) => values.firstWhere((l) => l.name == id, orElse: () => en);
}

/// Lingua attiva. La imposta `AppState` leggendola dal profilo.
AppLanguage appLanguage = AppLanguage.en;

/// Testo nella lingua attiva: le due versioni stanno vicine, così non se ne dimentica una.
String tr(String en, String it) => appLanguage == AppLanguage.it ? it : en;
