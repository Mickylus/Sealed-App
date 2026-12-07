import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/app_storage.dart';
import '../data/container_catalog.dart';
import '../data/food_catalog.dart';
import '../family/family_data.dart';
import '../family/family_remote.dart';
import '../family/family_sync.dart';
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
  AppState({required FoodCatalog catalog, required AppStorage storage, FamilyRemote? remote})
      : _seed = catalog,
        _storage = storage, // ignore: prefer_initializing_formals
        _remote = remote; // ignore: prefer_initializing_formals

  final FoodCatalog _seed;
  final AppStorage _storage;
  final FamilyRemote? _remote;
  late final familySync = FamilySync(this, _remote);
  AppData _data = AppData();
  bool _loaded = false;
  Object? _loadError;

  bool get loaded => _loaded;
  String? get loadError => _loadError == null
      ? null
      : tr('Could not read the saved data: $_loadError', 'Impossibile leggere i dati salvati: $_loadError');
  /// Catalogo dell'app con in fondo gli alimenti aggiunti dall'utente.
  FoodCatalog get catalog => _data.customFoods.isEmpty ? _seed : _seed.withFoods(_data.customFoods.values);
  Map<String, FoodOverride> get overrides => Map.unmodifiable(_data.overrides);
  List<ContainerEntry> get containers => List.unmodifiable(_data.containers);
  List<RecentArticle> get recents => List.unmodifiable(_data.recents);
  Profile get profile => _data.profile;
  FamilyData? get family => _data.family;

  Future<void> load() async {
    try {
      _data = await _storage.load();
      _recoverCustomFoods();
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

  Future<Uint8List?> readPhoto(String path) async =>
      path.startsWith(_remotePhoto) ? null : await _storage.readPhoto(path);

  Future<void> _deletePhoto(String path) async {
    if (!path.startsWith(_remotePhoto)) await _storage.deletePhoto(path);
  }

  Future<void> _persist() async {
    _noteShared();
    refresh();
    await _storage.save(_data);
    familySync.localChange();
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

  /// Bozza di un contenitore da registrare, con il codice letto o senza QR.
  ContainerEntry containerDraft([String? code]) => ContainerEntry(
        id: 0,
        code: code?.trim() ?? '$ownCodePrefix${DateTime.now().microsecondsSinceEpoch}',
        scannedAt: DateTime.now(),
      );

  /// Registra un contenitore, o ne cambia nome, misura e foto, senza toccare
  /// il contenuto. Restituisce il suo id.
  Future<int> saveContainer(
    ContainerEntry draft, {
    required String name,
    String? size,
    List<int>? newPhoto,
    bool removePhoto = false,
  }) async {
    final photo = newPhoto == null ? null : await _storage.storePhoto(newPhoto);
    // Si riparte dai dati attuali: la famiglia può averli cambiati nel frattempo.
    final current = byKey(draft.key);
    final entry = (current ?? draft.copyWith(id: _data.nextId++)).copyWith(
      containerName: name.trim(),
      size: size,
      containerPhotoPath: photo,
      clearContainerPhoto: removePhoto && photo == null,
    );
    current == null ? _data.containers.add(entry) : _replace(entry);
    await _persist();
    final previous = current?.containerPhotoPath;
    if (previous != null && previous != entry.containerPhotoPath) await _deletePhoto(previous);
    return entry.id;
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
    if (previousPhoto != null && previousPhoto != entry.photoPath) await _deletePhoto(previousPhoto);
  }

  Future<void> updateProfile(Profile Function(Profile current) change, {List<int>? newPhoto}) async {
    final previousPhoto = _data.profile.photoPath;
    var next = change(_data.profile);
    if (newPhoto != null) next = next.copyWith(photoPath: await _storage.storePhoto(newPhoto));
    _data.profile = next;
    await _persist();
    if (previousPhoto != null && previousPhoto != next.photoPath) await _deletePhoto(previousPhoto);
  }

  /// Cancella profilo, contenitori, foto e personalizzazioni dal dispositivo.
  /// Prima esce dalla famiglia, così gli altri non perdono nulla.
  Future<void> deleteEverything() async {
    await familySync.leave();
    final photos = [..._photoPaths, ?_data.profile.photoPath];
    _data = AppData(profile: Profile(language: _data.profile.language));
    await _persist();
    for (final path in photos) {
      await _deletePhoto(path);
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

  bool _keepsIn(Food food, StorageMode storage) => [true, false]
      .any((vacuum) => shelfDays(food, storage, vacuum: vacuum, override: overrideOf(food.id)) != null);

  /// Il frigorifero, a meno che l'alimento abbia durate solo per il congelatore.
  StorageMode defaultStorage(Food food) =>
      !_keepsIn(food, StorageMode.fridge) && _keepsIn(food, StorageMode.freezer)
          ? StorageMode.freezer
          : StorageMode.fridge;

  Future<void> assignFood(int id, String foodId) => update(id, (c) {
        final food = catalog.byId(foodId);
        // Se l'alimento non è adatto al freezer (o al frigo) passa all'altro stoccaggio.
        var storage = c.storage;
        if (food != null && !_keepsIn(food, storage)) storage = defaultStorage(food);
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
    if (previous != null) await _deletePhoto(previous);
  }

  Future<void> removePhoto(int id) async {
    final previous = byId(id)?.photoPath;
    await update(id, (c) => c.copyWith(clearPhoto: true));
    if (previous != null) await _deletePhoto(previous);
  }

  Future<void> deleteContainer(int id) async {
    final entry = byId(id);
    if (entry == null) return;
    _data.containers.removeWhere((c) => c.id == id);
    await _persist();
    for (final path in entry.photoPaths) {
      await _deletePhoto(path);
    }
  }

  Future<void> clearAll() async {
    final photos = _data.containers.expand((c) => c.photoPaths).toList();
    _data.containers.clear();
    await _persist();
    for (final p in photos) {
      await _deletePhoto(p);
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
    if (oldPhoto != null && oldPhoto != next.photoPath) await _deletePhoto(oldPhoto);
  }

  /// Aggiunge o modifica un alimento dell'utente insieme a durate, icona e foto.
  Future<void> saveCustomFood(Food food, FoodOverride override, {List<int>? photoBytes}) {
    _data.customFoods[food.id] = food;
    return saveOverride(food.id, override, photoBytes: photoBytes);
  }

  /// Elimina un alimento dell'utente. Gli articoli che lo usano conservano nome
  /// e scadenza.
  Future<void> deleteCustomFood(String id) async {
    for (final c in activeContainers.where((c) => c.foodId == id)) {
      _replace(c.copyWith(name: nameOf(c), expirationDate: expirationFor(c)));
    }
    _data.customFoods.remove(id);
    await saveOverride(id, const FoodOverride());
  }

  // ---- Famiglia ----------------------------------------------------------

  /// Foto della famiglia non ancora scaricata: il resto è il suo identificativo.
  static const _remotePhoto = 'family:';

  Iterable<String> get _photoPaths => [
        ..._data.containers.expand((c) => c.photoPaths),
        ..._data.overrides.values.map((o) => o.photoPath).nonNulls,
      ];

  void _changePhotos(String? Function(String path) change) {
    for (final c in [..._data.containers]) {
      if (c.photoPaths.every((path) => change(path) == path)) continue;
      final photo = c.photoPath == null ? null : change(c.photoPath!);
      final containerPhoto = c.containerPhotoPath == null ? null : change(c.containerPhotoPath!);
      _replace(c.copyWith(
        photoPath: photo,
        clearPhoto: photo == null,
        containerPhotoPath: containerPhoto,
        clearContainerPhoto: containerPhoto == null,
      ));
    }
    _data.overrides.updateAll((_, o) {
      final path = o.photoPath;
      return path == null || change(path) == path ? o : FoodOverride.fromJson({...o.toJson(), 'photoPath': change(path)});
    });
  }

  /// Dati visibili a tutta la famiglia, ciascuno con una chiave uguale per tutti.
  Map<String, String> _sharedContents(FamilyData family) {
    String encode(Map<String, dynamic> json) {
      for (final MapEntry(key: local, value: shared) in FamilySync.photoFields.entries) {
        final path = json.remove(local) as String?;
        if (path == null) continue;
        json[shared] = path.startsWith(_remotePhoto)
            ? path.substring(_remotePhoto.length)
            : family.photoIds[path] ??= randomId();
      }
      return jsonEncode(json);
    }

    return {
      'i:name': encode({'name': family.name}),
      if (family.previous != null) 'i:previous': encode({'id': family.previous}),
      for (final MapEntry(:key, :value) in family.members.entries) 'm:$key': encode({'name': value}),
      for (final c in _data.containers) 'c:${c.key}': encode(c.toJson()..remove('id')),
      for (final MapEntry(:key, :value) in _data.overrides.entries) 'o:$key': encode(value.toJson()),
      for (final MapEntry(:key, :value) in _data.customFoods.entries) 'f:$key': encode(value.toJson()),
    };
  }

  /// Annota cosa è cambiato rispetto all'ultima versione condivisa, e quando.
  void _noteShared() {
    final family = _data.family;
    if (family == null) return;
    if (!family.leaving) family.members[family.memberId] = _data.profile.name;
    final local = {for (final MapEntry(:key, :value) in family.photoIds.entries) value: key};
    _changePhotos((path) => path.startsWith(_remotePhoto) ? local[path.substring(_remotePhoto.length)] ?? path : path);

    final contents = _sharedContents(family);
    final now = DateTime.now().millisecondsSinceEpoch;
    void change(String key, String? content) {
      final last = family.records[key]?.modified ?? 0;
      family.records[key] =
          SharedRecord(content: content, modified: now > last ? now : last + 1, by: family.memberId);
    }

    contents.forEach((key, content) {
      if (family.records[key]?.content != content) change(key, content);
    });
    for (final key in [...family.records.keys]) {
      final known = const ['i:', 'm:', 'c:', 'o:', 'f:'].any(key.startsWith);
      if (known && !contents.containsKey(key) && family.records[key]!.content != null) change(key, null);
    }
  }

  Future<void> commitFamily() => _persist();

  /// Entra in [next], o esce se è `null`. Per le chiavi in [yieldTo] vale la
  /// versione già presente nel gruppo.
  Future<void> setFamily(FamilyData? next, {Set<String> yieldTo = const {}}) async {
    if (next == null) _changePhotos((path) => path.startsWith(_remotePhoto) ? null : path);
    _data.family = next;
    if (next != null) {
      _noteShared();
      for (final key in yieldTo) {
        final record = next.records[key];
        if (record != null) next.records[key] = SharedRecord(content: record.content, modified: 0, by: '');
      }
    }
    await _persist();
  }

  Future<void> renameFamily(String name) async {
    _data.family?.name = name;
    await _persist();
  }

  /// Unisce i dati ricevuti e restituisce le chiavi da inviare. Non attende
  /// nulla: nel mezzo l'utente non può modificare i dati.
  List<String> mergeFamily(
    FamilyData family,
    Map<String, ({String key, String? content, int modified, String by})> received,
  ) {
    if (!identical(family, _data.family)) return [];
    _noteShared();
    final photosBefore = _photoPaths.toSet();
    final applied = <String>[];
    final upload = <String>[];
    for (final remote in received.values) {
      family.uploaded.addAll(FamilySync.photosOf(remote.content));
      final record = family.records[remote.key];
      final order = record == null
          ? 1
          : SharedRecord.compare(remote.modified, remote.by, record.modified, record.by);
      if (order == 0) {
        record!.synced = true;
      } else if (order < 0) {
        record!.synced = false;
        upload.add(remote.key);
      } else if (_applyShared(family, remote.key, remote.content)) {
        family.records[remote.key] =
            SharedRecord(content: remote.content, modified: remote.modified, by: remote.by, synced: true);
        applied.add(remote.key);
      }
    }
    for (final MapEntry(:key, value: record) in family.records.entries) {
      if (received.containsKey(key)) continue;
      // Un'eliminazione di un dato mai pubblicato non interessa a nessuno.
      record.synced = record.content == null;
      if (record.content != null) upload.add(key);
    }
    // Una versione diversa dell'app può scrivere gli stessi dati in altro modo:
    // si confronta con la propria scrittura, per non rimandarli indietro.
    final contents = _sharedContents(family);
    for (final key in applied) {
      if (contents[key] case final content?) family.records[key]!.content = content;
    }
    _unusedPhotos.addAll(photosBefore.difference(_photoPaths.toSet()));
    unawaited(_deleteUnusedPhotos());
    return upload;
  }

  final _unusedPhotos = <String>{};

  Future<void> _deleteUnusedPhotos() async {
    final paths = [..._unusedPhotos];
    _unusedPhotos.clear();
    for (final path in paths) {
      _data.family?.photoIds.remove(path);
      await _deletePhoto(path);
    }
  }

  /// `false` se il contenuto non è comprensibile: resta com'è.
  bool _applyShared(FamilyData family, String key, String? content) {
    final id = key.length > 2 ? key.substring(2) : '';
    final kind = key.substring(0, key.length - id.length);
    try {
      final json = content == null ? null : jsonDecode(content) as Map<String, dynamic>;
      for (final MapEntry(key: local, value: shared) in FamilySync.photoFields.entries) {
        final photo = json?.remove(shared);
        if (photo is! String) continue;
        json![local] = family.photoIds.entries.where((e) => e.value == photo).firstOrNull?.key ?? '$_remotePhoto$photo';
      }
      switch (kind) {
        case 'i:':
          if (id == 'name' && json != null) family.name = json['name'] as String;
          if (id == 'previous' && json != null) family.previous = json['id'] as String;
        case 'm:':
          json == null ? family.members.remove(id) : family.members[id] = json['name'] as String;
        case 'c:':
          final existing = byKey(id);
          if (json == null) {
            _data.containers.removeWhere((c) => c.key == id);
          } else {
            final entry = ContainerEntry.fromJson({...json, 'id': existing?.id ?? _data.nextId});
            if (entry.key != id) return false;
            if (existing == null) {
              _data.nextId++;
              _data.containers.add(entry);
            } else {
              _replace(entry);
            }
          }
        case 'o:':
          json == null ? _data.overrides.remove(id) : _data.overrides[id] = FoodOverride.fromJson(json);
        case 'f:':
          json == null ? _data.customFoods.remove(id) : _data.customFoods[id] = Food.fromJson(json);
      }
      return true;
    } on Object {
      return false;
    }
  }

  /// Le versioni fino alla 0.4 conservano gli alimenti ricevuti dalla famiglia
  /// senza usarli: dopo l'aggiornamento risulterebbero eliminati.
  void _recoverCustomFoods() {
    final family = _data.family;
    if (family == null) return;
    for (final MapEntry(:key, value: record) in family.records.entries) {
      if (key.startsWith('f:') && record.content != null && !_data.customFoods.containsKey(key.substring(2))) {
        _applyShared(family, key, record.content);
      }
    }
  }

  /// Foto della famiglia ancora da scaricare.
  Set<String> missingPhotos() => {
        for (final path in _photoPaths)
          if (path.startsWith(_remotePhoto)) path.substring(_remotePhoto.length),
      };

  Future<void> storeFamilyPhoto(String id, List<int> bytes) async {
    final path = await _storage.storePhoto(bytes);
    _data.family?.photoIds[path] = id;
    await _persist();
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
      final json = c.toJson();
      for (final MapEntry(key: local, value: shared) in FamilySync.photoFields.entries) {
        final photo = await embed(json.remove(local) as String?);
        if (photo != null) json[shared] = photo;
      }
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
      if (_data.customFoods.isNotEmpty) 'customFoods': _data.customFoods.map((id, f) => MapEntry(id, f.toJson())),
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
      var entry = ContainerEntry.fromJson({...scan, 'id': id, 'photoPath': null, 'containerPhotoPath': null});
      entry = entry.copyWith(
        photoPath: await extractPhoto(scan['photo']),
        containerPhotoPath: await extractPhoto(scan['containerPhoto']),
      );
      if (existing != null) {
        _replace(entry);
      } else {
        _data.containers.add(entry);
      }
      imported++;
    }

    final customFoods = parsed['customFoods'];
    if (customFoods is Map<String, dynamic>) {
      for (final MapEntry(:key, :value) in customFoods.entries) {
        if (value is Map<String, dynamic>) _data.customFoods[key] = Food.fromJson(value);
      }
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
