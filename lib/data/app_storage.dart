import 'dart:convert';
import 'dart:typed_data';

import '../family/family_data.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import '../models/profile.dart';

/// Stato persistito dell'app.
class AppData {
  AppData({
    List<ContainerEntry>? containers,
    Map<String, FoodOverride>? overrides,
    Map<String, Food>? customFoods,
    List<RecentArticle>? recents,
    this.profile = const Profile(),
    this.family,
    this.nextId = 1,
  })  : containers = containers ?? [],
        overrides = overrides ?? {},
        customFoods = customFoods ?? {},
        recents = recents ?? [];

  final List<ContainerEntry> containers;
  final Map<String, FoodOverride> overrides;

  /// Alimenti aggiunti dall'utente, per identificativo.
  final Map<String, Food> customFoods;
  final List<RecentArticle> recents;
  Profile profile;
  FamilyData? family;
  int nextId;

  Map<String, dynamic> toJson() => {
        'version': 2,
        'nextId': nextId,
        'containers': containers.map((c) => c.toJson()).toList(),
        'foodOverrides': overrides.map((id, o) => MapEntry(id, o.toJson())),
        'customFoods': customFoods.map((id, f) => MapEntry(id, f.toJson())),
        'recents': recents.map((r) => r.toJson()).toList(),
        'profile': profile.toJson(),
        if (family != null) 'family': family!.toJson(),
      };

  factory AppData.fromJson(Map<String, dynamic> json) {
    final containers = <ContainerEntry>[];
    var index = 1;
    for (final raw in json['containers'] as List<dynamic>? ?? const []) {
      containers.add(ContainerEntry.fromJson(raw as Map<String, dynamic>, fallbackId: index++));
    }
    final overrides = <String, FoodOverride>{};
    (json['foodOverrides'] as Map<String, dynamic>? ?? const {}).forEach((id, value) {
      overrides[id] = FoodOverride.fromJson(value as Map<String, dynamic>);
    });
    final maxId = containers.fold<int>(0, (max, c) => c.id > max ? c.id : max);
    final nextId = (json['nextId'] as num?)?.toInt() ?? maxId + 1;
    return AppData(
      containers: containers,
      overrides: overrides,
      customFoods: (json['customFoods'] as Map<String, dynamic>? ?? const {})
          .map((id, f) => MapEntry(id, Food.fromJson(f as Map<String, dynamic>))),
      recents: (json['recents'] as List<dynamic>? ?? const []).map(RecentArticle.tryParse).nonNulls.toList(),
      profile: Profile.fromJson(json['profile'] as Map<String, dynamic>? ?? const {}),
      family: FamilyData.tryParse(json['family']),
      nextId: nextId > maxId ? nextId : maxId + 1,
    );
  }
}

/// Persistenza astratta, sostituibile nei test.
abstract class AppStorage {
  Future<AppData> load();
  Future<void> save(AppData data);

  /// Copia un'immagine nello spazio dell'app e ne restituisce il riferimento
  /// (un percorso di file su telefono, una chiave di IndexedDB sul web).
  Future<String> storePhoto(List<int> bytes, {String extension = 'jpg'});

  /// Contenuto di una foto salvata; `null` se non esiste più.
  Future<Uint8List?> readPhoto(String path);
  Future<void> deletePhoto(String path);
}

/// Persistenza in memoria per test.
class MemoryAppStorage implements AppStorage {
  MemoryAppStorage([AppData? initial]) : _json = initial == null ? null : jsonEncode(initial.toJson());

  String? _json;
  final photos = <String, List<int>>{};
  int _nextPhoto = 0;

  @override
  Future<AppData> load() async =>
      _json == null ? AppData() : AppData.fromJson(jsonDecode(_json!) as Map<String, dynamic>);

  @override
  Future<void> save(AppData data) async => _json = jsonEncode(data.toJson());

  @override
  Future<String> storePhoto(List<int> bytes, {String extension = 'jpg'}) async {
    final path = 'memory://photo-${_nextPhoto++}.$extension';
    photos[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> readPhoto(String path) async {
    final bytes = photos[path];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> deletePhoto(String path) async => photos.remove(path);
}
