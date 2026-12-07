@TestOn('browser')
library;

import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:sottovuoto/data/app_storage.dart';
import 'package:sottovuoto/data/food_catalog.dart';
import 'package:sottovuoto/data/indexed_db_storage.dart';
import 'package:sottovuoto/l10n.dart';
import 'package:sottovuoto/models/profile.dart';
import 'package:sottovuoto/state/app_state.dart';
import 'package:web/web.dart' as web;

const catalog = FoodCatalog(foods: [], disclaimerIt: '', disclaimerEn: '', seedVersion: 'test');

void main() {
  var counter = 0;
  late String name;
  late IndexedDbStorage storage;

  setUp(() {
    name = 'sealed-test-${DateTime.now().millisecondsSinceEpoch}-${counter++}';
    storage = IndexedDbStorage(databaseName: name);
  });
  tearDown(() async {
    await storage.close();
    web.window.indexedDB.deleteDatabase(name);
  });

  /// Come ricaricare la pagina: nuova connessione sullo stesso database.
  Future<AppState> reopen() async {
    await storage.close();
    storage = IndexedDbStorage(databaseName: name);
    final state = AppState(catalog: catalog, storage: storage);
    await state.load();
    return state;
  }

  test('un database nuovo è vuoto', () async {
    final data = await storage.load();
    expect(data.containers, isEmpty);
    expect(data.profile.language, AppLanguage.en);
  });

  test('articoli, lingua e foto sopravvivono al ricaricamento', () async {
    final state = await reopen();
    await state.saveArticle(state.manualDraft().copyWith(name: 'Ragù'), newPhoto: [1, 2, 3]);
    await state.updateProfile((p) => p.copyWith(name: 'Anna', language: AppLanguage.it), newPhoto: [4]);

    final reloaded = await reopen();
    final entry = reloaded.containers.single;
    expect(entry.name, 'Ragù');
    expect(await reloaded.readPhoto(entry.photoPath!), [1, 2, 3]);
    expect(reloaded.profile.language, AppLanguage.it);
    expect(await reloaded.readPhoto(reloaded.profile.photoPath!), [4]);
  });

  test('sostituire o togliere la foto non lascia copie', () async {
    final state = await reopen();
    await state.saveArticle(state.manualDraft().copyWith(name: 'A'), newPhoto: [1]);
    await state.saveArticle(state.containers.single, newPhoto: [2]);
    expect(await storage.debugKeys(photos: true), hasLength(1));
    await state.saveArticle(state.containers.single, removePhoto: true);
    expect(await storage.debugKeys(photos: true), isEmpty);
    expect(await state.readPhoto('idb:missing.jpg'), isNull);
  });

  test('molte foto salvate insieme hanno chiavi diverse', () async {
    final keys = await Future.wait([for (var i = 0; i < 50; i++) storage.storePhoto([i])]);
    expect(keys.toSet(), hasLength(50));
    expect(await storage.readPhoto(keys[49]), [49]);
  });

  test('il backup passa dal browser al telefono e viceversa', () async {
    final web = await reopen();
    await web.saveArticle(web.manualDraft().copyWith(name: 'Grana'), newPhoto: [9, 8, 7]);
    final phoneStorage = MemoryAppStorage();
    final phone = AppState(catalog: catalog, storage: phoneStorage);
    await phone.importBackup(await web.exportBackup());
    expect(phoneStorage.photos[phone.containers.single.photoPath], [9, 8, 7]);

    await web.deleteEverything();
    expect(await storage.debugKeys(photos: true), isEmpty);
    await web.importBackup(await phone.exportBackup());
    final restored = await reopen();
    expect(restored.containers.single.name, 'Grana');
    expect(await restored.readPhoto(restored.containers.single.photoPath!), [9, 8, 7]);
  });

  test('i dati illeggibili vengono messi da parte', () async {
    await storage.save(AppData(profile: const Profile(name: 'Anna')));
    await storage.close();
    await _corrupt(name);
    final state = await reopen();
    expect(state.loadError, isNotNull);
    await state.saveArticle(state.manualDraft().copyWith(name: 'B'));
    final keys = await storage.debugKeys(photos: false);
    expect(keys.where((k) => k.startsWith('unreadable-')), hasLength(1));
    expect((await reopen()).containers.single.name, 'B');
  });

  test('se il browser chiude la connessione il salvataggio la riapre', () async {
    await storage.save(AppData());
    await storage.debugDropConnection();
    await storage.save(AppData(profile: const Profile(name: 'Anna')));
    expect((await storage.load()).profile.name, 'Anna');
  });

  test('salvataggi contemporanei: vince l\'ultimo', () async {
    await Future.wait([
      for (var i = 0; i < 20; i++) storage.save(AppData(profile: Profile(name: '$i'))),
    ]);
    expect((await storage.load()).profile.name, '19');
    expect(jsonEncode((await storage.load()).toJson()), contains('"version":2'));
  });
}

Future<void> _corrupt(String name) async {
  final request = web.window.indexedDB.open(name);
  await web.EventStreamProviders.successEvent.forTarget(request).first;
  final db = request.result! as web.IDBDatabase;
  final tx = db.transaction('data'.toJS, 'readwrite');
  final write = tx.objectStore('data').put('{broken'.toJS, 'state'.toJS);
  await web.EventStreamProviders.successEvent.forTarget(write).first;
  db.close();
}
