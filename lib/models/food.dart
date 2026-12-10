import '../l10n.dart';

/// Durata di conservazione in un luogo (frigo, freezer, dispensa o zona a zero gradi).
class ShelfLife {
  const ShelfLife({required this.normalDays, required this.vacuumDays});

  final int normalDays;
  final int vacuumDays;

  factory ShelfLife.fromJson(Map<String, dynamic> json) => ShelfLife(
        normalDays: (json['normalDays'] as num).toInt(),
        vacuumDays: (json['vacuumDays'] as num? ?? json['normalDays'] as num).toInt(),
      );

  int days({required bool vacuum}) => vacuum ? vacuumDays : normalDays;
}

enum StorageMode {
  pantry,
  freezer,
  fridge,
  zero;

  /// Identificativo usato nei dati salvati e nei backup.
  String get id => name;

  String get label => switch (this) {
        pantry => tr('Pantry', 'Dispensa'),
        freezer => tr('Freezer', 'Congelatore'),
        fridge => tr('Fridge', 'Frigorifero'),
        zero => tr('Zero-degree zone', 'Zona a zero gradi'),
      };

  static StorageMode fromId(String? id) => values.firstWhere((s) => s.id == id, orElse: () => fridge);

  /// Durate da usare quando l'alimento non ne ha di proprie per questo luogo:
  /// per prudenza la zona a zero gradi segue quelle del frigorifero.
  StorageMode? get fallback => this == zero ? fridge : null;
}

/// Testo in minuscolo, senza accenti né spazi superflui, per confrontare le ricerche.
String searchKey(String text) {
  const accents = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', //
    'î': 'i', 'ï': 'i', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  };
  final lower = text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return lower.split('').map((c) => accents[c] ?? c).join();
}

/// Vero se [text] contiene [query] (già passata per [searchKey]), o una parola
/// di [text] inizia con la sua radice: "piadina" trova "piadine", "zucchina"
/// trova "zucchine". La radice si usa solo da cinque lettere in su, per non
/// trovare "melanzane" cercando "mela".
bool textMatches(String text, String query) {
  if (query.isEmpty) return true;
  final key = searchKey(text);
  if (key.contains(query)) return true;
  if (query.length < 5 || !'aeiou'.contains(query[query.length - 1])) return false;
  final stem = query.substring(0, query.length - 1);
  return key.startsWith(stem) || key.contains(' $stem') || key.contains('($stem');
}

/// Testi di un alimento in una lingua.
class FoodText {
  const FoodText({required this.name, required this.category, this.aliases = const [], this.notes, this.vacuumNote});

  final String name;
  final String category;
  final List<String> aliases;
  final String? notes;
  final String? vacuumNote;

  /// [query] va già passato per [searchKey].
  bool matches(String query) =>
      textMatches(name, query) || textMatches(category, query) || aliases.any((alias) => textMatches(alias, query));

  factory FoodText.fromJson(Map<String, dynamic> json) => FoodText(
        name: json['name'] as String,
        category: json['category'] as String? ?? '',
        aliases: (json['aliases'] as List<dynamic>? ?? const []).cast<String>(),
        notes: json['notes'] as String?,
        vacuumNote: json['vacuumNote'] as String?,
      );
}

/// Prefisso degli alimenti aggiunti dall'utente.
const customFoodPrefix = 'custom:';

class Food {
  const Food({
    required this.id,
    required this.state,
    required this.it,
    required this.en,
    this.fridge,
    this.freezer,
    this.pantry,
    this.zero,
  });

  final String id;
  final String state;
  final FoodText it;
  final FoodText en;

  /// `null` = alimento non adatto a quella conservazione, o dati mancanti
  /// (per la zona a zero gradi valgono allora quelli del frigorifero).
  final ShelfLife? fridge;
  final ShelfLife? freezer;
  final ShelfLife? pantry;
  final ShelfLife? zero;

  /// Alimento aggiunto dall'utente: durate, icona e foto stanno nella sua
  /// [FoodOverride], come le personalizzazioni del catalogo.
  factory Food.custom({required String id, required String name, Food? like}) => Food(
        id: id,
        state: 'other',
        it: FoodText(name: name, category: like?.it.category ?? 'Altro'),
        en: FoodText(name: name, category: like?.en.category ?? 'Other'),
      );

  bool get isCustom => id.startsWith(customFoodPrefix);

  /// Solo ciò che serve a un alimento aggiunto dall'utente.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': it.name,
        'category': it.category,
        'en': {'name': en.name, 'category': en.category},
      };

  FoodText get _text => appLanguage == AppLanguage.it ? it : en;

  String get name => _text.name;
  String? get notes => _text.notes;
  String? get vacuumNote => _text.vacuumNote;

  /// Categoria senza il suffisso "(In Frigorifero)" del seed.
  String get group => _text.category.replaceAll(RegExp(r'\s*\(.*\)\s*$'), '');

  /// Durate proprie di questo luogo, senza ripiegare su altri: vedi [shelfDays].
  ShelfLife? shelfLife(StorageMode storage) => switch (storage) {
        StorageMode.fridge => fridge,
        StorageMode.freezer => freezer,
        StorageMode.pantry => pantry,
        StorageMode.zero => zero,
      };

  /// Cerca in entrambe le lingue, qualunque sia quella attiva.
  bool matches(String query) {
    final q = searchKey(query);
    return q.isEmpty || it.matches(q) || en.matches(q);
  }

  factory Food.fromJson(Map<String, dynamic> json) {
    final shelf = json['shelfLife'] as Map<String, dynamic>? ?? const {};
    ShelfLife? parse(Object? value) =>
        value is Map<String, dynamic> ? ShelfLife.fromJson(value) : null;
    final it = FoodText.fromJson(json);
    final en = json['en'];
    return Food(
      id: json['id'] as String,
      state: json['state'] as String? ?? 'other',
      it: it,
      en: en is Map<String, dynamic> ? FoodText.fromJson(en) : it,
      fridge: parse(shelf['fridge']),
      freezer: parse(shelf['freezer']),
      pantry: parse(shelf['pantry']),
      zero: parse(shelf['zero']),
    );
  }
}

/// Personalizzazioni dell'utente su un alimento del catalogo.
class FoodOverride {
  const FoodOverride({
    this.fridgeDays,
    this.fridgeVacuumDays,
    this.freezerDays,
    this.freezerVacuumDays,
    this.pantryDays,
    this.pantryVacuumDays,
    this.zeroDays,
    this.zeroVacuumDays,
    this.icon,
    this.photoPath,
  });

  final int? fridgeDays;
  final int? fridgeVacuumDays;
  final int? freezerDays;
  final int? freezerVacuumDays;
  final int? pantryDays;
  final int? pantryVacuumDays;
  final int? zeroDays;
  final int? zeroVacuumDays;
  final String? icon;
  final String? photoPath;

  /// Nomi dei campi nei dati salvati, per luogo e sottovuoto.
  static const _fields = {
    (StorageMode.fridge, false): 'fridgeDays',
    (StorageMode.fridge, true): 'fridgeVacuumDays',
    (StorageMode.freezer, false): 'freezerDays',
    (StorageMode.freezer, true): 'freezerVacuumDays',
    (StorageMode.pantry, false): 'pantryDays',
    (StorageMode.pantry, true): 'pantryVacuumDays',
    (StorageMode.zero, false): 'zeroDays',
    (StorageMode.zero, true): 'zeroVacuumDays',
  };

  bool get isEmpty => toJson().isEmpty;

  int? days(StorageMode storage, {required bool vacuum}) => switch ((storage, vacuum)) {
        (StorageMode.fridge, false) => fridgeDays,
        (StorageMode.fridge, true) => fridgeVacuumDays,
        (StorageMode.freezer, false) => freezerDays,
        (StorageMode.freezer, true) => freezerVacuumDays,
        (StorageMode.pantry, false) => pantryDays,
        (StorageMode.pantry, true) => pantryVacuumDays,
        (StorageMode.zero, false) => zeroDays,
        (StorageMode.zero, true) => zeroVacuumDays,
      };

  /// Le stesse durate e icona con un'altra foto.
  FoodOverride withPhoto(String? path) => FoodOverride.fromJson({...toJson(), 'photoPath': path});

  Map<String, dynamic> toJson() => {
        for (final MapEntry(key: (storage, vacuum), value: name) in _fields.entries)
          name: ?days(storage, vacuum: vacuum),
        if (icon != null) 'icon': icon,
        if (photoPath != null) 'photoPath': photoPath,
      };

  factory FoodOverride.fromJson(Map<String, dynamic> json) {
    int? read(String name) => (json[name] as num?)?.toInt();
    return FoodOverride(
      fridgeDays: read('fridgeDays'),
      fridgeVacuumDays: read('fridgeVacuumDays'),
      freezerDays: read('freezerDays'),
      freezerVacuumDays: read('freezerVacuumDays'),
      pantryDays: read('pantryDays'),
      pantryVacuumDays: read('pantryVacuumDays'),
      zeroDays: read('zeroDays'),
      zeroVacuumDays: read('zeroVacuumDays'),
      icon: json['icon'] as String?,
      photoPath: json['photoPath'] as String?,
    );
  }
}
