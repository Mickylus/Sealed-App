/// Lingue dell'app. La predefinita è l'inglese.
///
/// Il file non usa Flutter: lo riusa anche `notifier`, che gira con il solo Dart.
enum AppLanguage {
  en('English', 'en', 'GB'),
  it('Italiano', 'it');

  const AppLanguage(this.label, this.languageCode, [this.countryCode]);
  final String label;

  /// Per l'inglese si usa la variante britannica: settimana da lunedì e giorno prima del mese.
  final String languageCode;
  final String? countryCode;

  /// Nome della lingua per `intl`, es. "en_GB".
  String get localeName => [languageCode, ?countryCode].join('_');

  static AppLanguage fromId(Object? id) => values.firstWhere((l) => l.name == id, orElse: () => en);
}

/// Lingua attiva. La imposta `AppState` leggendola dal profilo.
AppLanguage appLanguage = AppLanguage.en;

/// Testo nella lingua attiva: le due versioni stanno vicine, così non se ne dimentica una.
String tr(String en, String it) => appLanguage == AppLanguage.it ? it : en;
