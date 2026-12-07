import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/app_storage.dart';
import '../data/container_catalog.dart';
import '../data/food_catalog.dart';
import '../l10n.dart';
import '../logic/dates.dart';
import '../logic/expiry.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import '../models/profile.dart';

/// Dove portare l'utente dopo una scansione.
enum ScanNext { detail, chooseFood, configureNew }

class ScanOutcome {
  const ScanOutcome(this.containerId, this.next, {required this.added});

  final int containerId;
  final ScanNext next;
  final bool added;
}

enum InventoryFilter {
  all(null),
  freezer(StorageMode.freezer),
  fridge(StorageMode.fridge),
  zero(StorageMode.zero),
  pantry(StorageMode.pantry);

  const InventoryFilter(this.storage);
  final StorageMode? storage;
}

class InventoryStats {
  const InventoryStats({required this.expired, required this.expiring, required this.ok});

  final int expired;
  final int expiring;
  final int ok;
}

class AppState extends ChangeNotifier {
  AppState({required this.catalog, required AppStorage storage}) : _storage = storage; // ignore: prefer_initializing_formals

  final FoodCatalog catalog;
  final AppStorage _storage;
  AppData _data = AppData();
  bool _loaded = false;
  Object? _loadError;

  bool get loaded => _loaded;
  String? get loadError => _loadError == null
      ? null
      : tr('Could not read the saved data: $_loadError', 'Impossibile leggere i dati salvati: $_loadError');
  Map<String, FoodOverride> get overrides => Map.unmodifiable(_data.overrides);
  List<ContainerEntry> get containers => List.unmodifiable(_data.containers);
  List<RecentArticle> get recents => List.unmodifiable(_data.recents);
  Profile get profile => _data.profile;

  Future<void> load() async {
    try {
      _data = await _storage.load();
    } catch (error) {
      _loadError = error;
    }
    _loaded = true;
    refresh();
  }

  /// Riallinea la lingua e aggiorna le schermate (per esempio quando cambia il giorno).
  void refresh() {
    appLanguage = _data.profile.language;
    notifyListeners();
  }

  Future<Uint8List?> readPhoto(String path) => _storage.readPhoto(path);

  Future<void> _persist() async {
    refresh();
    await _storage.save(_data);
  }

  // ---- Query -------------------------------------------------------------

  ContainerEntry? byId(int? id) {
    for (final c in _data.containers) {
      if (c.id == id) return c;
    }
    return null;
  }

  ContainerEntry? byKey(String key) {
    for (final c in _data.containers) {
      if (c.key == key) return c;
    }
    return null;
  }

  Food? foodOf(ContainerEntry entry) => catalog.byId(entry.foodId);

  String nameOf(ContainerEntry entry) => entry.name ?? foodOf(entry)?.name ?? tr('Unnamed item', 'Articolo senza nome');

  FoodOverride? overrideOf(String? foodId) => foodId == null ? null : _data.overrides[foodId];

  int? remainingFor(ContainerEntry entry, {DateTime? now}) =>
      remainingDays(entry, foodOf(entry), override: overrideOf(entry.foodId), now: now);

  DateTime? expirationFor(ContainerEntry entry) =>
      expirationOf(entry, foodOf(entry), override: overrideOf(entry.foodId));

  List<ContainerEntry> get activeContainers => _data.containers.where((c) => c.isInUse).toList();

  /// Contenitori attivi filtrati e ordinati per urgenza (scaduti prima).
  List<ContainerEntry> inventory(InventoryFilter filter, {String query = '', DateTime? now}) {
    final q = query.trim().toLowerCase();
    final list = activeContainers.where((c) {
      if (filter.storage != null && c.storage != filter.storage) return false;
      if (q.isEmpty) return true;
      final food = foodOf(c);
      return nameOf(c).toLowerCase().contains(q) ||
          c.title.toLowerCase().contains(q) ||
          (c.description?.toLowerCase().contains(q) ?? false) ||
          (food?.matches(q) ?? false);
    }).toList();
    list.sort((a, b) {
      final ra = remainingFor(a, now: now);
      final rb = remainingFor(b, now: now);
      if (ra == null && rb == null) return b.scannedAt.compareTo(a.scannedAt);
      if (ra == null) return 1;
      if (rb == null) return -1;
      return ra.compareTo(rb);
    });
    return list;
  }

  /// Articoli scaduti o in scadenza, dal più urgente.
  List<ContainerEntry> urgent({DateTime? now}) => inventory(InventoryFilter.all, now: now).where((c) {
        final level = expiryLevel(remainingFor(c, now: now));
        return level == ExpiryLevel.expired || level == ExpiryLevel.expiring;
      }).toList();

  /// Conta solo i contenitori attivi con una scadenza nota (la versione web
  /// includeva anche quelli già liberati nel totale "Ok").
  InventoryStats stats({DateTime? now}) {
    var expired = 0, expiring = 0, ok = 0;
    for (final c in activeContainers) {
      switch (expiryLevel(remainingFor(c, now: now))) {
        case ExpiryLevel.expired:
          expired++;
        case ExpiryLevel.expiring:
          expiring++;
        case ExpiryLevel.ok:
          ok++;
        case ExpiryLevel.unknown:
          break;
      }
    }
    return InventoryStats(expired: expired, expiring: expiring, ok: ok);
  }

  // ---- Azioni ------------------------------------------------------------

  Future<ScanOutcome?> handleScan(String raw) async {
    final code = raw.trim();
    if (code.isEmpty) return null;
    final key = containerKey(code);
    var entry = byKey(key);
    var added = false;

    if (entry == null) {
      entry = ContainerEntry(id: _data.nextId++, code: code, scannedAt: DateTime.now());
      _data.containers.add(entry);
      added = true;
    } else if (entry.isInUse) {
      return ScanOutcome(entry.id, ScanNext.detail, added: false);
    } else {
      // Contenitore libero (mai usato, mangiato o buttato): pronto per un nuovo alimento.
      entry = entry.reset();
      _replace(entry);
    }
    await _persist();

    final needsSize = entry.type == null && entry.size == null;
    return ScanOutcome(entry.id, needsSize ? ScanNext.configureNew : ScanNext.chooseFood, added: added);
  }

  /// Bozza per un articolo senza contenitore: viene registrata solo al salvataggio.
  ContainerEntry manualDraft() => ContainerEntry(
        id: 0,
        code: '$manualCodePrefix${DateTime.now().microsecondsSinceEpoch}',
        scannedAt: DateTime.now(),
      );

  /// Salva l'articolo modificato nella scheda prodotto.
  Future<void> saveArticle(ContainerEntry draft, {List<int>? newPhoto, bool removePhoto = false}) async {
    var entry = draft.copyWith(status: ContainerStatus.active, storedAt: draft.storedAt ?? today());
    final previousPhoto = entry.photoPath;
    if (newPhoto != null) {
      entry = entry.copyWith(photoPath: await _storage.storePhoto(newPhoto));
    } else if (removePhoto) {
      entry = entry.copyWith(clearPhoto: true);
    }
    if (byId(entry.id) == null) {
      entry = entry.copyWith(id: _data.nextId++);
      _data.containers.add(entry);
    } else {
      _replace(entry);
    }
    final name = nameOf(entry);
    _data.recents
      ..removeWhere((r) => r.name.toLowerCase() == name.toLowerCase())
      ..insert(0, RecentArticle(name: name, foodId: entry.foodId, storageId: entry.storage.id));
    if (_data.recents.length > 20) _data.recents.removeRange(20, _data.recents.length);
    await _persist();
    if (previousPhoto != null && previousPhoto != entry.photoPath) await _storage.deletePhoto(previousPhoto);
  }

  Future<void> updateProfile(Profile Function(Profile current) change, {List<int>? newPhoto}) async {
    final previousPhoto = _data.profile.photoPath;
    var next = change(_data.profile);
    if (newPhoto != null) next = next.copyWith(photoPath: await _storage.storePhoto(newPhoto));
    _data.profile = next;
    await _persist();
    if (previousPhoto != null && previousPhoto != next.photoPath) await _storage.deletePhoto(previousPhoto);
  }

  /// Entra nel gruppo dell'invito, unendo i membri senza doppioni.
  Future<void> joinFamily(FamilyInvite invite) => updateProfile((p) => p.copyWith(
        familyName: invite.familyName,
        members: {...p.members, ...invite.members}.where((m) => m.isNotEmpty && m != p.name).toList(),
      ));

  /// Cancella profilo, contenitori, foto e personalizzazioni dal dispositivo.
  Future<void> deleteEverything() async {
    final photos = [
      ..._data.containers.map((c) => c.photoPath),
      ..._data.overrides.values.map((o) => o.photoPath),
      _data.profile.photoPath,
    ].nonNulls.toList();
    _data = AppData(profile: Profile(language: _data.profile.language));
    await _persist();
    for (final path in photos) {
      await _storage.deletePhoto(path);
    }
  }

  void _replace(ContainerEntry entry) {
    final index = _data.containers.indexWhere((c) => c.id == entry.id);
    if (index >= 0) _data.containers[index] = entry;
  }

  Future<void> update(int id, ContainerEntry Function(ContainerEntry current) change) async {
    final current = byId(id);
    if (current == null) return;
    _replace(change(current));
    await _persist();
  }

  Future<void> assignFood(int id, String foodId) => update(id, (c) {
        final food = catalog.byId(foodId);
        // Se l'alimento non è adatto al freezer (o al frigo) passa all'altro stoccaggio.
        var storage = c.storage;
        if (food != null && food.shelfLife(storage) == null) {
          storage = food.fridge != null ? StorageMode.fridge : StorageMode.freezer;
        }
        return c.copyWith(
          foodId: foodId,
          storage: storage,
          storedAt: c.storedAt ?? today(),
          status: ContainerStatus.active,
          clearExpirationDate: true,
        );
      });

  Future<void> release(int id, ContainerStatus status) => update(id, (c) => c.copyWith(status: status));

  Future<void> setPhoto(int id, List<int> bytes, {String extension = 'jpg'}) async {
    final previous = byId(id)?.photoPath;
    final path = await _storage.storePhoto(bytes, extension: extension);
    await update(id, (c) => c.copyWith(photoPath: path));
    if (previous != null) await _storage.deletePhoto(previous);
  }

  Future<void> removePhoto(int id) async {
    final previous = byId(id)?.photoPath;
    await update(id, (c) => c.copyWith(clearPhoto: true));
    if (previous != null) await _storage.deletePhoto(previous);
  }

  Future<void> deleteContainer(int id) async {
    final entry = byId(id);
    if (entry == null) return;
    _data.containers.removeWhere((c) => c.id == id);
    await _persist();
    if (entry.photoPath != null) await _storage.deletePhoto(entry.photoPath!);
  }

  Future<void> clearAll() async {
    final photos = _data.containers.map((c) => c.photoPath).whereType<String>().toList();
    _data.containers.clear();
    await _persist();
    for (final p in photos) {
      await _storage.deletePhoto(p);
    }
  }

  Future<void> saveOverride(String foodId, FoodOverride override, {List<int>? photoBytes}) async {
    final previous = _data.overrides[foodId];
    var next = override;
    if (photoBytes != null) {
      final path = await _storage.storePhoto(photoBytes);
      next = FoodOverride(
        fridgeDays: override.fridgeDays,
        fridgeVacuumDays: override.fridgeVacuumDays,
        freezerDays: override.freezerDays,
        freezerVacuumDays: override.freezerVacuumDays,
        icon: override.icon,
        photoPath: path,
      );
    }
    if (next.isEmpty) {
      _data.overrides.remove(foodId);
    } else {
      _data.overrides[foodId] = next;
    }
    await _persist();
    final oldPhoto = previous?.photoPath;
    if (oldPhoto != null && oldPhoto != next.photoPath) await _storage.deletePhoto(oldPhoto);
  }

  // ---- Backup ------------------------------------------------------------

  /// Backup completo in JSON, con le foto incorporate come data URL così da
  /// poterlo ripristinare su un altro dispositivo.
  Future<String> exportBackup() async {
    Future<String?> embed(String? path) async {
      if (path == null) return null;
      final bytes = await _storage.readPhoto(path);
      return bytes == null ? null : 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }

    final scans = <Map<String, dynamic>>[];
    for (final c in _data.containers) {
      final json = c.toJson()..remove('photoPath');
      final photo = await embed(c.photoPath);
      if (photo != null) json['photo'] = photo;
      scans.add(json);
    }
    final overrides = <String, dynamic>{};
    for (final entry in _data.overrides.entries) {
      final json = entry.value.toJson()..remove('photoPath');
      final photo = await embed(entry.value.photoPath);
      if (photo != null) json['photo'] = photo;
      overrides[entry.key] = json;
    }
    // La lingua è una preferenza del dispositivo: il formato del backup non cambia.
    final profile = _data.profile.toJson()
      ..remove('photoPath')
      ..remove('language');
    final avatar = await embed(_data.profile.photoPath);
    if (avatar != null) profile['photo'] = avatar;
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'sealed',
      'version': 2,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'scans': scans,
      'foodOverrides': overrides,
      'recents': _data.recents.map((r) => r.toJson()).toList(),
      'profile': profile,
    });
  }

  /// Importa un backup Flutter o della vecchia web app (IndexedDB export).
  /// I contenitori sono uniti per codice: quelli importati sovrascrivono gli esistenti.
  Future<int> importBackup(String content) async {
    final Object? parsed;
    try {
      parsed = jsonDecode(content);
    } on FormatException {
      throw FormatException(tr('The selected file is not valid JSON.', 'Il file selezionato non è un JSON valido.'));
    }
    if (parsed is! Map<String, dynamic> || parsed['scans'] is! List) {
      throw FormatException(
          tr('The selected file is not a Sealed backup.', 'Il file selezionato non è un backup Sealed valido.'));
    }
    final scans = (parsed['scans'] as List).whereType<Map<String, dynamic>>().toList();
    if (scans.any((s) => s['code'] is! String)) {
      throw FormatException(
          tr('The backup has containers without a code.', 'Il backup contiene contenitori senza codice.'));
    }

    Future<String?> extractPhoto(Object? value) async {
      if (value is! String || !value.startsWith('data:image/')) return null;
      final comma = value.indexOf(',');
      if (comma < 0) return null;
      final ext = value.startsWith('data:image/png') ? 'png' : 'jpg';
      return _storage.storePhoto(base64Decode(value.substring(comma + 1)), extension: ext);
    }

    var imported = 0;
    for (final scan in scans) {
      final existing = byKey(containerKey(scan['code'] as String));
      final id = existing?.id ?? _data.nextId++;
      var entry = ContainerEntry.fromJson({...scan, 'id': id, 'photoPath': null});
      final photo = await extractPhoto(scan['photo']);
      if (photo != null) entry = entry.copyWith(photoPath: photo);
      if (existing != null) {
        _replace(entry);
      } else {
        _data.containers.add(entry);
      }
      imported++;
    }

    final overrides = parsed['foodOverrides'];
    if (overrides is Map<String, dynamic>) {
      for (final MapEntry(:key, :value) in overrides.entries) {
        if (value is! Map<String, dynamic>) continue;
        var override = FoodOverride.fromJson({...value, 'photoPath': null});
        final photo = await extractPhoto(value['photo']);
        if (photo != null) {
          override = FoodOverride(
            fridgeDays: override.fridgeDays,
            fridgeVacuumDays: override.fridgeVacuumDays,
            freezerDays: override.freezerDays,
            freezerVacuumDays: override.freezerVacuumDays,
            icon: override.icon,
            photoPath: photo,
          );
        }
        _data.overrides[key] = override;
      }
    }

    final recents = parsed['recents'];
    if (recents is List) {
      for (final recent in recents.map(RecentArticle.tryParse).nonNulls) {
        if (_data.recents.length >= 20) break;
        if (_data.recents.any((r) => r.name.toLowerCase() == recent.name.toLowerCase())) continue;
        _data.recents.add(recent);
      }
    }
    // Il profilo si ripristina solo su un'app nuova: importare l'inventario di
    // un familiare non deve sostituire i propri dati.
    final profile = parsed['profile'];
    if (profile is Map<String, dynamic> && _data.profile.name.isEmpty) {
      _data.profile = Profile.fromJson({...profile, 'photoPath': await extractPhoto(profile['photo'])})
          .copyWith(notifications: _data.profile.notifications, language: _data.profile.language);
    }
    await _persist();
    return imported;
  }
}
