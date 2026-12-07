import '../l10n.dart';

/// Durata di conservazione per un tipo di stoccaggio (frigo o freezer).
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

  /// Durate del catalogo da usare: la zona a zero gradi segue, per prudenza,
  /// quelle del frigorifero; per la dispensa il catalogo non ha dati.
  StorageMode? get catalogMode => switch (this) {
        pantry => null,
        freezer => freezer,
        fridge || zero => fridge,
      };
}

/// Testi di un alimento in una lingua.
class FoodText {
  const FoodText({required this.name, required this.category, this.aliases = const [], this.notes, this.vacuumNote});

  final String name;
  final String category;
  final List<String> aliases;
  final String? notes;
  final String? vacuumNote;

  bool matches(String query) =>
      name.toLowerCase().contains(query) ||
      category.toLowerCase().contains(query) ||
      aliases.any((alias) => alias.toLowerCase().contains(query));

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
  const Food({required this.id, required this.state, required this.it, required this.en, this.fridge, this.freezer});

  final String id;
  final String state;
  final FoodText it;
  final FoodText en;

  /// `null` = alimento non adatto a quella conservazione.
  final ShelfLife? fridge;
  final ShelfLife? freezer;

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

  ShelfLife? shelfLife(StorageMode storage) => switch (storage.catalogMode) {
        StorageMode.fridge => fridge,
        StorageMode.freezer => freezer,
        _ => null,
      };

  /// Cerca in entrambe le lingue, qualunque sia quella attiva.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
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
    this.icon,
    this.photoPath,
  });

  final int? fridgeDays;
  final int? fridgeVacuumDays;
  final int? freezerDays;
  final int? freezerVacuumDays;
  final String? icon;
  final String? photoPath;

  bool get isEmpty =>
      fridgeDays == null &&
      fridgeVacuumDays == null &&
      freezerDays == null &&
      freezerVacuumDays == null &&
      icon == null &&
      photoPath == null;

  int? days(StorageMode storage, {required bool vacuum}) => switch ((storage.catalogMode, vacuum)) {
        (StorageMode.fridge, false) => fridgeDays,
        (StorageMode.fridge, true) => fridgeVacuumDays,
        (StorageMode.freezer, false) => freezerDays,
        (StorageMode.freezer, true) => freezerVacuumDays,
        _ => null,
      };

  Map<String, dynamic> toJson() => {
        if (fridgeDays != null) 'fridgeDays': fridgeDays,
        if (fridgeVacuumDays != null) 'fridgeVacuumDays': fridgeVacuumDays,
        if (freezerDays != null) 'freezerDays': freezerDays,
        if (freezerVacuumDays != null) 'freezerVacuumDays': freezerVacuumDays,
        if (icon != null) 'icon': icon,
        if (photoPath != null) 'photoPath': photoPath,
      };

  factory FoodOverride.fromJson(Map<String, dynamic> json) => FoodOverride(
        fridgeDays: (json['fridgeDays'] as num?)?.toInt(),
        fridgeVacuumDays: (json['fridgeVacuumDays'] as num?)?.toInt(),
        freezerDays: (json['freezerDays'] as num?)?.toInt(),
        freezerVacuumDays: (json['freezerVacuumDays'] as num?)?.toInt(),
        icon: json['icon'] as String?,
        photoPath: json['photoPath'] as String?,
      );
}
