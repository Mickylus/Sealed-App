import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sottovuoto/data/app_storage.dart';
import 'package:sottovuoto/data/container_catalog.dart';
import 'package:sottovuoto/data/file_storage.dart';
import 'package:sottovuoto/data/food_catalog.dart';
import 'package:sottovuoto/l10n.dart';
import 'package:sottovuoto/data/reminders.dart';
import 'package:sottovuoto/logic/dates.dart';
import 'package:sottovuoto/logic/expiry.dart';
import 'package:sottovuoto/models/container_entry.dart';
import 'package:sottovuoto/models/food.dart';
import 'package:sottovuoto/models/profile.dart';
import 'package:sottovuoto/screens/account_pages.dart';
import 'package:sottovuoto/state/app_state.dart';

FoodCatalog loadCatalog() => FoodCatalog.fromJson(
      jsonDecode(File('assets/food.seed.json').readAsStringSync()) as Map<String, dynamic>,
    );

AppData italian() => AppData(profile: const Profile(language: AppLanguage.it));

void main() {
  setUpAll(initializeDateFormatting);
  setUp(() => appLanguage = AppLanguage.it);
  final catalog = loadCatalog();
  const beef = 'manzo-vitello-bistecca-spezzatino'; // frigo 3/6, freezer 180/270

  group('codici contenitore', () {
    test('riconosce il codice nudo e dentro un URL', () {
      expect(findContainerType('31ZD')?.description, 'Scatola S grigia');
      expect(findContainerType('https://example.com/q?cc=1m3j&x=1')?.code, '1M3J');
      expect(findContainerType('ZZZZ'), isNull);
    });

    test('lo stesso contenitore produce la stessa chiave da QR o a mano', () {
      expect(containerKey('https://example.com/q?cc=31ZD'), containerKey(' 31zd '));
    });

    test('codice sconosciuto: chiave normalizzata', () {
      expect(containerKey('ab cd9'), 'ABCD9');
      expect(displayCode('ab cd9'), 'ABCD9');
    });

    test('percent-encoding non valido non fa crashare', () {
      expect(containerKey('%E0%A4%A'), isNotEmpty);
    });
  });

  group('date', () {
    test('daysBetween ignora orario e ora legale', () {
      expect(daysBetween(DateTime(2026, 3, 28, 23), DateTime(2026, 3, 30, 1)), 2);
      expect(daysBetween(DateTime(2026, 10, 24), DateTime(2026, 10, 26)), 2);
    });

    test('ISO round trip', () {
      expect(parseIsoDate(toIsoDate(DateTime(2026, 1, 5))), DateTime(2026, 1, 5));
      expect(parseIsoDate('bad'), isNull);
    });
  });

  group('scadenze', () {
    final now = DateTime(2026, 11, 28, 10);
    ContainerEntry entry({bool vacuum = true, StorageMode storage = StorageMode.fridge, DateTime? manual}) =>
        ContainerEntry(
          id: 1,
          code: '31ZD',
          scannedAt: now,
          foodId: beef,
          storage: storage,
          vacuum: vacuum,
          storedAt: DateTime(2026, 11, 25),
          expirationDate: manual,
        );

    test('sottovuoto usa vacuumDays, altrimenti normalDays', () {
      final food = catalog.byId(beef);
      expect(remainingDays(entry(), food, now: now), 25 + 6 - 28);
      expect(remainingDays(entry(vacuum: false), food, now: now), 25 + 3 - 28);
      expect(remainingDays(entry(storage: StorageMode.freezer), food, now: now), 267);
    });

    test('la personalizzazione ha la precedenza', () {
      final food = catalog.byId(beef);
      const override = FoodOverride(fridgeVacuumDays: 2);
      expect(remainingDays(entry(), food, override: override, now: now), -1);
    });

    test('la data manuale ha la precedenza sul calcolo', () {
      expect(remainingDays(entry(manual: DateTime(2026, 12, 1)), catalog.byId(beef), now: now), 3);
    });

    test('alimento non adatto al freezer: nessuna scadenza calcolata', () {
      final fresh = catalog.foods.firstWhere((f) => f.freezer == null);
      final e = ContainerEntry(id: 1, code: 'X', scannedAt: now, foodId: fresh.id, storage: StorageMode.freezer, storedAt: today(now));
      expect(remainingDays(e, fresh, now: now), isNull);
    });

    group('dispensa e zona a zero gradi', () {
      const text = FoodText(name: 'Prova', category: 'Altro');
      Food food({ShelfLife? zero, ShelfLife? pantry}) => Food(
            id: 'prova',
            state: 'raw',
            it: text,
            en: text,
            fridge: const ShelfLife(normalDays: 3, vacuumDays: 6),
            zero: zero,
            pantry: pantry,
          );

      test('la zona a zero gradi usa le sue durate o, se mancano, quelle del frigo', () {
        expect(shelfDays(food(), StorageMode.zero, vacuum: true), 6);
        expect(usesFridgeTimes(food()), isTrue);
        final withZero = food(zero: const ShelfLife(normalDays: 5, vacuumDays: 9));
        expect(shelfDays(withZero, StorageMode.zero, vacuum: false), 5);
        expect(shelfDays(withZero, StorageMode.zero, vacuum: true), 9);
        expect(usesFridgeTimes(withZero), isFalse);
      });

      test('la personalizzazione del frigo vale anche per la zona a zero gradi senza durate proprie', () {
        expect(shelfDays(food(), StorageMode.zero, vacuum: false, override: const FoodOverride(fridgeDays: 2)), 2);
        expect(shelfDays(food(), StorageMode.zero, vacuum: false, override: const FoodOverride(zeroDays: 4)), 4);
        expect(usesFridgeTimes(food(), override: const FoodOverride(zeroDays: 4)), isFalse);
      });

      test('la dispensa ha durate proprie, senza ripiegare sul frigo', () {
        expect(shelfDays(food(), StorageMode.pantry, vacuum: false), isNull);
        final bread = food(pantry: const ShelfLife(normalDays: 2, vacuumDays: 2));
        expect(shelfDays(bread, StorageMode.pantry, vacuum: true), 2);
      });

      test('le nuove personalizzazioni si salvano e si rileggono', () {
        const override = FoodOverride(pantryDays: 7, zeroVacuumDays: 12, icon: 'bread');
        final json = override.toJson();
        expect(json, {'pantryDays': 7, 'zeroVacuumDays': 12, 'icon': 'bread'});
        final read = FoodOverride.fromJson(json);
        expect(read.days(StorageMode.pantry, vacuum: false), 7);
        expect(read.days(StorageMode.zero, vacuum: true), 12);
        expect(read.withPhoto('p.jpg').toJson(), {...json, 'photoPath': 'p.jpg'});
        expect(const FoodOverride().isEmpty, isTrue);
      });

      test('il catalogo legge dispensa e zona a zero gradi', () {
        final parsed = Food.fromJson({
          'id': 'pane',
          'name': 'Pane',
          'shelfLife': {
            'pantry': {'normalDays': 2, 'vacuumDays': 3},
            'zero': {'normalDays': 4},
          },
        });
        expect(parsed.pantry?.days(vacuum: true), 3);
        expect(parsed.zero?.days(vacuum: true), 4);
        expect(parsed.fridge, isNull);
      });
    });

    test('livelli', () {
      expect(expiryLevel(-1), ExpiryLevel.expired);
      expect(expiryLevel(0), ExpiryLevel.expiring);
      expect(expiryLevel(2), ExpiryLevel.expiring);
      expect(expiryLevel(3), ExpiryLevel.ok);
      expect(expiryLevel(null), ExpiryLevel.unknown);
      expect(remainingLabel(-3), 'Scaduto');
      expect(remainingLabel(1), '1 giorno');
    });
  });

  group('AppState', () {
    late MemoryAppStorage storage;
    late AppState state;

    setUp(() async {
      storage = MemoryAppStorage(italian());
      state = AppState(catalog: catalog, storage: storage);
      await state.load();
    });

    test('flusso di scansione: nuovo → alimento → dettaglio → liberato → riuso', () async {
      final first = await state.handleScan('https://x.test/?cc=31ZD');
      expect(first!.added, isTrue);
      expect(first.next, ScanNext.chooseFood);

      await state.assignFood(first.containerId, beef);
      final again = await state.handleScan('31zd');
      expect(again!.next, ScanNext.detail);
      expect(again.containerId, first.containerId);
      expect(state.containers, hasLength(1));

      await state.release(first.containerId, ContainerStatus.consumed);
      expect(state.activeContainers, isEmpty);

      final reuse = await state.handleScan('31ZD');
      expect(reuse!.next, ScanNext.chooseFood);
      expect(state.byId(first.containerId)!.foodId, isNull);
      expect(state.byId(first.containerId)!.isActive, isTrue);
    });

    test('codice sconosciuto chiede la taglia solo la prima volta', () async {
      final first = await state.handleScan('ABCDE');
      expect(first!.next, ScanNext.configureNew);
      await state.update(first.containerId, (c) => c.copyWith(size: 'M'));
      final second = await state.handleScan('ABCDE');
      expect(second!.next, ScanNext.chooseFood);
    });

    test('alimento non adatto allo stoccaggio scelto passa all\'altro', () async {
      final fresh = catalog.foods.firstWhere((f) => f.freezer == null);
      final scan = await state.handleScan('0D36');
      await state.update(scan!.containerId, (c) => c.copyWith(storage: StorageMode.freezer));
      await state.assignFood(scan.containerId, fresh.id);
      expect(state.byId(scan.containerId)!.storage, StorageMode.fridge);
    });

    test('statistiche contano solo i contenitori attivi', () async {
      final now = DateTime(2026, 11, 28);
      for (final code in ['31ZD', '0D36', '1M3J']) {
        final s = await state.handleScan(code);
        await state.assignFood(s!.containerId, beef);
      }
      final ids = state.containers.map((c) => c.id).toList();
      await state.update(ids[0], (c) => c.copyWith(expirationDate: DateTime(2026, 11, 20)));
      await state.update(ids[1], (c) => c.copyWith(expirationDate: DateTime(2026, 11, 29)));
      await state.update(ids[2], (c) => c.copyWith(expirationDate: DateTime(2026, 12, 20)));
      var stats = state.stats(now: now);
      expect([stats.expired, stats.expiring, stats.ok], [1, 1, 1]);
      expect(state.inventory(InventoryFilter.all, now: now).map((c) => c.id), ids);

      await state.release(ids[2], ContainerStatus.discarded);
      stats = state.stats(now: now);
      expect(stats.ok, 0);
    });

    test('i dati sopravvivono al riavvio', () async {
      final s = await state.handleScan('31ZD');
      await state.assignFood(s!.containerId, beef);
      await state.saveOverride(beef, const FoodOverride(fridgeDays: 3));
      final reloaded = AppState(catalog: catalog, storage: storage);
      await reloaded.load();
      expect(reloaded.containers.single.foodId, beef);
      expect(reloaded.overrideOf(beef)!.fridgeDays, 3);
      final next = await reloaded.handleScan('0D36');
      expect(next!.containerId, isNot(s.containerId));
    });

    test('importa un backup della vecchia web app', () async {
      final webBackup = jsonEncode({
        'version': 1,
        'exportedAt': '2026-10-11T10:00:00.000Z',
        'scans': [
          {
            'id': 7,
            'code': 'https://x.test/?cc=1M3J',
            'scannedAt': '2026-10-10T08:00:00.000Z',
            'foodId': beef,
            'storage': 'freezer',
            'storedAt': '2026-10-10',
            'quantity': 2,
            'status': 'active',
            'photo': 'data:image/jpeg;base64,${base64Encode([1, 2, 3])}',
          },
          {'code': '31ZD', 'scannedAt': '2026-10-09T08:00:00.000Z'},
        ],
      });
      expect(await state.importBackup(webBackup), 2);
      final bag = state.byKey('1M3J')!;
      expect(bag.storage, StorageMode.freezer);
      expect(bag.quantity, 2);
      expect(bag.storedAt, DateTime(2026, 10, 10));
      expect(bag.photoPath, isNotNull);
      expect(storage.photos[bag.photoPath], [1, 2, 3]);

      // Reimportare non crea doppioni.
      await state.importBackup(webBackup);
      expect(state.containers, hasLength(2));
    });

    test('backup non valido', () async {
      expect(() => state.importBackup('nope'), throwsFormatException);
      expect(() => state.importBackup('{"scans": [{"x": 1}]}'), throwsFormatException);
    });

    test('export → import round trip', () async {
      final s = await state.handleScan('31ZD');
      await state.assignFood(s!.containerId, beef);
      await state.update(s.containerId, (c) => c.copyWith(description: 'Ragù', vacuum: false));
      final json = await state.exportBackup();

      final other = AppState(catalog: catalog, storage: MemoryAppStorage());
      await other.load();
      await other.importBackup(json);
      final copy = other.containers.single;
      expect(copy.description, 'Ragù');
      expect(copy.vacuum, isFalse);
      expect(copy.foodId, beef);
    });

    test('articolo senza codice: registrato solo al salvataggio, con recenti', () async {
      final draft = state.manualDraft();
      expect(state.containers, isEmpty);
      await state.saveArticle(draft.copyWith(name: 'Cappelletti', storage: StorageMode.zero));
      final saved = state.containers.single;
      expect(saved.id, isNot(0));
      expect(saved.isInUse, isTrue);
      expect(saved.containerLabel, 'Senza codice');
      expect(state.nameOf(saved), 'Cappelletti');
      expect(state.remainingFor(saved), isNull);
      expect(state.inventory(InventoryFilter.zero), hasLength(1));
      expect(state.inventory(InventoryFilter.fridge), isEmpty);

      await state.saveArticle(saved.copyWith(quantity: 1));
      expect(state.containers, hasLength(1));
      expect(state.recents.single.name, 'Cappelletti');

      final reloaded = AppState(catalog: catalog, storage: storage);
      await reloaded.load();
      expect(reloaded.containers.single.name, 'Cappelletti');
      expect(reloaded.containers.single.storage, StorageMode.zero);
      expect(reloaded.recents, hasLength(1));
    });

    test('un contenitore scansionato ma non riempito non compare nell\'inventario', () async {
      await state.handleScan('31ZD');
      expect(state.containers, hasLength(1));
      expect(state.inventory(InventoryFilter.all), isEmpty);
    });

    test('la zona a zero gradi usa le durate del frigo, la dispensa nessuna', () {
      final food = catalog.byId('pesce-cotto')!;
      expect(shelfDays(food, StorageMode.zero, vacuum: true), shelfDays(food, StorageMode.fridge, vacuum: true));
      expect(shelfDays(food, StorageMode.pantry, vacuum: true), isNull);
    });

    test('salvare una nuova foto elimina la precedente', () async {
      await state.saveArticle(state.manualDraft().copyWith(name: 'A'), newPhoto: [1]);
      await state.saveArticle(state.containers.single, newPhoto: [2]);
      expect(storage.photos.values.single, [2]);
      await state.saveArticle(state.containers.single, removePhoto: true);
      expect(storage.photos, isEmpty);
      expect(state.containers.single.photoPath, isNull);
    });

    test('il backup ripristina il profilo solo su un\'app nuova', () async {
      await state.updateProfile((p) => p.copyWith(name: 'Anna', familyName: 'Rossi'));
      final json = await state.exportBackup();
      final fresh = AppState(catalog: catalog, storage: MemoryAppStorage());
      await fresh.importBackup(json);
      expect(fresh.profile.name, 'Anna');
      final other = AppState(catalog: catalog, storage: MemoryAppStorage());
      await other.updateProfile((p) => p.copyWith(name: 'Luca'));
      await other.importBackup(json);
      expect(other.profile.name, 'Luca');
    });

    test('promemoria: in anticipo e il giorno stesso, solo se attivi e futuri', () async {
      final now = DateTime(2026, 12, 7, 10);
      await state.saveArticle(state.manualDraft().copyWith(name: 'Grana', expirationDate: DateTime(2026, 12, 12)));
      await state.saveArticle(state.manualDraft().copyWith(name: 'Riso', expirationDate: DateTime(2026, 12, 8)));
      expect(planReminders(state, now: now), isEmpty);
      await state.updateProfile((p) => p.copyWith(notifications: true));
      final plan = planReminders(state, now: now);
      expect(plan.map((r) => r.title), ['Riso scade oggi', 'Grana scade tra 2 giorni', 'Grana scade oggi']);
      expect(plan[1].when, DateTime(2026, 12, 10, 9));
      expect(plan.map((r) => r.id).toSet(), hasLength(3));
    });

    test('articoli urgenti: scaduti e in scadenza, dal più urgente', () async {
      final now = DateTime(2026, 12, 7);
      for (final (name, day) in [('Domani', 8), ('Scaduto', 5), ('Tra un po\'', 20)]) {
        await state.saveArticle(
          state.manualDraft().copyWith(name: name, expirationDate: DateTime(2026, 12, day)),
        );
      }
      await state.saveArticle(state.manualDraft().copyWith(name: 'Senza data'));
      expect(state.urgent(now: now).map((c) => c.name), ['Scaduto', 'Domani']);
    });

    test('il backup contiene le foto e non la lingua del dispositivo', () async {
      await state.saveArticle(state.manualDraft().copyWith(name: 'A'), newPhoto: [1, 2]);
      await state.updateProfile((p) => p.copyWith(name: 'Anna'));
      final json = await state.exportBackup();
      final parsed = jsonDecode(json) as Map<String, dynamic>;
      expect(parsed.keys, ['app', 'version', 'exportedAt', 'scans', 'foodOverrides', 'recents', 'profile']);
      expect(parsed['version'], 2);
      expect((parsed['profile'] as Map).containsKey('language'), isFalse);

      final otherStorage = MemoryAppStorage();
      final other = AppState(catalog: catalog, storage: otherStorage);
      await other.importBackup(json);
      expect(other.profile.name, 'Anna');
      expect(other.profile.language, AppLanguage.en);
      expect(otherStorage.photos[other.containers.single.photoPath], [1, 2]);
    });

    test('elimina tutto cancella anche le foto ma non la lingua', () async {
      await state.saveArticle(state.manualDraft().copyWith(name: 'A'), newPhoto: [1]);
      await state.updateProfile((p) => p.copyWith(name: 'Anna'), newPhoto: [2]);
      await state.deleteEverything();
      expect(state.containers, isEmpty);
      expect(state.profile.name, isEmpty);
      expect(state.profile.language, AppLanguage.it);
      expect(storage.photos, isEmpty);
    });
  });

  group('lingua', () {
    test('la predefinita è l\'inglese', () async {
      final state = AppState(catalog: catalog, storage: MemoryAppStorage());
      await state.load();
      expect(appLanguage, AppLanguage.en);
      expect(StorageMode.fridge.label, 'Fridge');
      expect(remainingLabel(3), '3 days');
      expect(remainingLabel(-1), 'Expired');
      expect(findContainerType('31ZD')?.description, 'Gray S box');
      expect(formatMedium(DateTime(2026, 12, 7)), '7 Dec 2026');
      expect(catalog.byId(beef)!.name, 'Beef or veal steaks and stew meat');
    });

    test('si cambia dal profilo e resta dopo il riavvio', () async {
      final storage = MemoryAppStorage();
      final state = AppState(catalog: catalog, storage: storage);
      await state.load();
      await state.updateProfile((p) => p.copyWith(language: AppLanguage.it));
      expect(StorageMode.fridge.label, 'Frigorifero');
      expect(formatMedium(DateTime(2026, 12, 7)), '7 dic 2026');
      appLanguage = AppLanguage.en;
      await AppState(catalog: catalog, storage: storage).load();
      expect(appLanguage, AppLanguage.it);
    });

    test('ogni alimento è tradotto e si cerca in entrambe le lingue', () {
      for (final food in catalog.foods) {
        expect(food.en.name, isNot(food.it.name), reason: food.id);
        expect(food.en.category, isNot(food.it.category), reason: food.id);
        expect(food.en.notes == null, food.it.notes == null, reason: food.id);
        expect(food.en.vacuumNote == null, food.it.vacuumNote == null, reason: food.id);
      }
      expect(catalog.foods.where((f) => f.matches('chicken')), isNotEmpty);
      expect(catalog.foods.where((f) => f.matches('pollo')), isNotEmpty);
      expect(catalog.disclaimerEn, isNotEmpty);
    });
  });

  test('un file dati illeggibile viene messo da parte', () async {
    final dir = await Directory.systemTemp.createTemp('sealed_test');
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/sealed-data.json').writeAsString('{rotto');
    final state = AppState(catalog: catalog, storage: FileAppStorage(root: dir));
    await state.load();
    expect(state.loadError, isNotNull);
    await state.saveArticle(state.manualDraft().copyWith(name: 'A'));
    final copy = dir.listSync().whereType<File>().singleWhere((f) => f.path.contains('illeggibile'));
    expect(copy.readAsStringSync(), '{rotto');
  });

  test('la versione mostrata coincide con pubspec.yaml', () {
    final version = RegExp(r'^version: (.+)\+(\d+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!;
    expect(appVersion, '${version[1]} (${version[2]})');
  });

  test('il catalogo del seed si carica completo', () {
    expect(catalog.foods.length, greaterThanOrEqualTo(150));
    expect(catalog.foods.every((f) => StorageMode.values.any((s) => f.shelfLife(s) != null)), isTrue);
    for (final food in catalog.foods) {
      for (final storage in StorageMode.values) {
        final life = food.shelfLife(storage);
        if (life != null) expect(life.vacuumDays, greaterThanOrEqualTo(life.normalDays), reason: food.id);
      }
    }
    expect(catalog.foods.where((f) => f.matches('macinato')), isNotEmpty);
  });
}
