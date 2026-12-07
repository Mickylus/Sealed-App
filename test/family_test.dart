import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sottovuoto/data/app_storage.dart';
import 'package:sottovuoto/data/food_catalog.dart';
import 'package:sottovuoto/family/family_crypto.dart';
import 'package:sottovuoto/family/family_data.dart';
import 'package:sottovuoto/family/family_remote.dart';
import 'package:sottovuoto/family/family_sync.dart';
import 'package:sottovuoto/models/container_entry.dart';
import 'package:sottovuoto/models/food.dart';
import 'package:sottovuoto/state/app_state.dart';

/// Database in memoria con le stesse regole di quello vero.
class FakeRemote implements FamilyRemote {
  final groups = <String, Map<String, Object?>>{};
  bool offline = false;
  int itemDownloads = 0;

  /// Eseguito una volta subito dopo il prossimo scaricamento dei dati.
  Future<void> Function()? afterItems;

  void _check() {
    if (offline) throw Exception('offline');
  }

  @override
  Future<FamilyMeta?> meta(String group) async {
    _check();
    final data = groups[group];
    return data == null ? null : (open: data['meta/s'] == 'open', rev: data['meta/r'] as String?);
  }

  @override
  Future<Map<String, String>> items(String group) async {
    _check();
    itemDownloads++;
    final result = {
      for (final MapEntry(:key, :value) in groups[group]!.entries)
        if (key.startsWith('items/')) key.substring(6): value! as String,
    };
    final hook = afterItems;
    afterItems = null;
    await hook?.call();
    return result;
  }

  @override
  Future<String?> photo(String group, String id) async {
    _check();
    return groups[group]?['photos/$id'] as String?;
  }

  @override
  Future<void> patch(String group, Map<String, Object?> values) async {
    _check();
    if (groups[group]?['meta/s'] == 'closed') throw const FamilyServerException(401);
    final data = groups.putIfAbsent(group, () => {});
    values.forEach((path, value) {
      if (value is Map) {
        value.forEach((key, child) => data['$path/$key'] = child);
      } else if (value == null) {
        data.removeWhere((key, _) => key == path || key.startsWith('$path/'));
      } else {
        data[path] = value;
      }
    });
  }

  Iterable<String> photosOf(String group) => groups[group]!.keys.where((k) => k.startsWith('photos/'));
}

void main() {
  setUpAll(initializeDateFormatting);
  const catalog = FoodCatalog(foods: [], disclaimerIt: '', disclaimerEn: '', seedVersion: 'test');
  late FakeRemote remote;
  late AppState anna, marco;
  late MemoryAppStorage annaStorage, marcoStorage;

  Future<AppState> device(String name, MemoryAppStorage storage) async {
    final state = AppState(catalog: catalog, storage: storage, remote: remote);
    await state.load();
    if (state.profile.name != name) await state.updateProfile((p) => p.copyWith(name: name));
    return state;
  }

  setUp(() async {
    remote = FakeRemote();
    anna = await device('Anna', annaStorage = MemoryAppStorage());
    marco = await device('Marco', marcoStorage = MemoryAppStorage());
  });

  Future<void> add(AppState state, String code, String name, {List<int>? photo}) async {
    await state.handleScan(code);
    await state.saveArticle(state.byKey(code)!.copyWith(name: name), newPhoto: photo);
  }

  FamilyInvite inviteOf(AppState state) =>
      FamilyInvite.tryParse(FamilyInvite(state.family!.name, state.family!.secret).encode())!;

  /// Ogni telefono controlla il gruppo finché non c'è più niente da scambiare.
  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      for (final state in [anna, marco]) {
        if (state.family != null) await state.familySync.sync();
      }
    }
  }

  Future<void> together() async {
    await anna.familySync.create('Rossi');
    await marco.familySync.join(inviteOf(anna));
    await settle();
  }

  String? nameAt(AppState state, String code) => state.byKey(code)?.name;

  test('invito: codifica, testo estraneo, inviti vecchi', () {
    final invite = FamilyInvite.tryParse(FamilyInvite('La banda è qui', randomToken(32)).encode())!;
    expect(invite.name, 'La banda è qui');
    expect(FamilyInvite.tryParse('31ZD'), isNull);
    expect(FamilyInvite.tryParse('sealed-family2:%%%'), isNull);
    expect(FamilyInvite.tryParse(const FamilyInvite('x', 'YWJj').encode()), isNull);
    expect(FamilyInvite.isOutdated('sealed-family:abc'), isTrue);
    expect(FamilyInvite.isOutdated(FamilyInvite('x', randomToken(32)).encode()), isFalse);
  });

  test('cifratura: si apre solo con la stessa chiave e nello stesso posto', () async {
    final keys = await FamilyKeys.derive(randomToken(32));
    final other = await FamilyKeys.derive(randomToken(32));
    expect(keys.groupId, hasLength(43));
    final secret = await keys.encrypt(utf8.encode('ragù'), 'a');
    expect(utf8.decode((await keys.decrypt(secret, 'a'))!), 'ragù');
    expect(await keys.decrypt(secret, 'b'), isNull);
    expect(await other.decrypt(secret, 'a'), isNull);
    expect(await keys.decrypt('non valido', 'a'), isNull);
  });

  test('chi entra vede contenitori, stato, foto e membri; niente è leggibile online', () async {
    await add(anna, '31ZD', 'Ragù', photo: [1, 2, 3]);
    await anna.saveOverride('pollo', const FoodOverride(fridgeDays: 9));
    await add(marco, '1M3J', 'Brodo');
    await together();

    for (final state in [anna, marco]) {
      expect(nameAt(state, '31ZD'), 'Ragù');
      expect(nameAt(state, '1M3J'), 'Brodo');
      expect(state.overrides['pollo']?.fridgeDays, 9);
      expect(state.family!.members.values, unorderedEquals(['Anna', 'Marco']));
      expect(state.family!.pending, 0);
    }
    expect(await marco.readPhoto(marco.byKey('31ZD')!.photoPath!), [1, 2, 3]);
    final online = jsonEncode(remote.groups);
    for (final text in ['Ragù', 'Brodo', 'Anna', '31ZD', 'Rossi', anna.family!.secret]) {
      expect(online.contains(text), isFalse, reason: text);
    }
  });

  test('modifiche, fine ed eliminazione arrivano all\'altro', () async {
    await add(anna, '31ZD', 'Ragù');
    await together();
    await marco.release(marco.byKey('31ZD')!.id, ContainerStatus.consumed);
    await anna.renameFamily('Rossi e Bianchi');
    await settle();
    expect(anna.byKey('31ZD')!.status, ContainerStatus.consumed);
    expect(marco.family!.name, 'Rossi e Bianchi');
    await anna.deleteContainer(anna.byKey('31ZD')!.id);
    await settle();
    expect(marco.containers, isEmpty);
    await add(marco, '31ZD', 'Pesto');
    await settle();
    expect(nameAt(anna, '31ZD'), 'Pesto');
  });

  test('stesso contenitore in entrambi: entrando vale la famiglia', () async {
    await add(anna, '31ZD', 'Ragù');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await add(marco, '31ZD', 'Pesto', photo: [7]);
    await together();
    expect(nameAt(anna, '31ZD'), 'Ragù');
    expect(nameAt(marco, '31ZD'), 'Ragù');
    expect(marcoStorage.photos, isEmpty);
  });

  test('entrando non si perde un contenitore che la famiglia aveva eliminato', () async {
    await add(anna, '31ZD', 'Ragù');
    await anna.familySync.create('Rossi');
    await anna.deleteContainer(anna.byKey('31ZD')!.id);
    await anna.familySync.sync();
    await add(marco, '31ZD', 'Pesto');
    await marco.familySync.join(inviteOf(anna));
    await settle();
    expect(nameAt(marco, '31ZD'), 'Pesto');
    expect(nameAt(anna, '31ZD'), 'Pesto');
  });

  test('senza rete si continua e vale la modifica più recente', () async {
    await add(anna, '31ZD', 'Ragù');
    await together();
    remote.offline = true;
    await anna.update(anna.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Prima'));
    await add(anna, '1M3J', 'Brodo');
    expect(await anna.familySync.sync(), isFalse);
    expect(anna.familySync.connection.value, FamilyConnection.offline);
    expect(anna.family!.pending, 2);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await marco.update(marco.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Dopo'));

    // Anche chiudendo e riaprendo l'app le modifiche restano in attesa.
    anna = await device('Anna', annaStorage);
    expect(anna.family!.pending, 2);
    remote.offline = false;
    await settle();
    for (final state in [anna, marco]) {
      expect(nameAt(state, '31ZD'), 'Dopo');
      expect(nameAt(state, '1M3J'), 'Brodo');
    }
  });

  test('scritture incrociate: nessuna modifica va persa', () async {
    await add(anna, '31ZD', 'Ragù');
    await together();
    await anna.update(anna.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Vecchia'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await marco.update(marco.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Nuova'));
    await add(marco, '1M3J', 'Brodo');
    // Marco scrive tra lo scaricamento e la scrittura di Anna.
    remote.afterItems = () async => expect(await marco.familySync.sync(), isTrue);
    await anna.familySync.sync();
    await settle();
    for (final state in [anna, marco]) {
      expect(nameAt(state, '31ZD'), 'Nuova');
      expect(nameAt(state, '1M3J'), 'Brodo');
    }
  });

  test('una modifica fatta durante lo scambio viene inviata dopo', () async {
    await add(anna, '31ZD', 'Ragù');
    await together();
    await marco.update(marco.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Di Marco'));
    await marco.familySync.sync();
    remote.afterItems = () => anna.update(anna.byKey('31ZD')!.id, (c) => c.copyWith(name: 'Di Anna'));
    await anna.familySync.sync();
    await settle();
    expect(nameAt(anna, '31ZD'), 'Di Anna');
    expect(nameAt(marco, '31ZD'), 'Di Anna');
  });

  test('a riposo non riscarica e non riscrive nulla', () async {
    await add(anna, '31ZD', 'Ragù', photo: [1]);
    await together();
    final before = jsonEncode(remote.groups);
    final downloads = remote.itemDownloads;
    await settle();
    expect(remote.itemDownloads, downloads);
    expect(jsonEncode(remote.groups), before);
  });

  test('cambiare foto toglie la vecchia online e sui telefoni', () async {
    await add(anna, '31ZD', 'Ragù', photo: [1]);
    await together();
    await marco.saveArticle(marco.byKey('31ZD')!, newPhoto: [2]);
    await settle();
    expect(await anna.readPhoto(anna.byKey('31ZD')!.photoPath!), [2]);
    expect(remote.photosOf(remote.groups.keys.single), hasLength(1));
    expect(annaStorage.photos.values, [
      [2],
    ]);
    await anna.saveArticle(anna.byKey('31ZD')!, removePhoto: true);
    await settle();
    expect(marco.byKey('31ZD')!.photoPath, isNull);
    expect(remote.photosOf(remote.groups.keys.single), isEmpty);
    expect(marcoStorage.photos, isEmpty);
  });

  test('uscire lascia la copia a tutti; l\'ultimo cancella i dati online', () async {
    await add(anna, '31ZD', 'Ragù', photo: [1]);
    await together();
    await marco.familySync.leave();
    expect(marco.family, isNull);
    expect(nameAt(marco, '31ZD'), 'Ragù');
    await marco.deleteContainer(marco.byKey('31ZD')!.id);
    await settle();
    expect(nameAt(anna, '31ZD'), 'Ragù');
    expect(anna.family!.members.values, ['Anna']);

    final invite = inviteOf(anna);
    await anna.familySync.leave();
    expect(nameAt(anna, '31ZD'), 'Ragù');
    final online = remote.groups.values.single;
    expect(online.keys.where((k) => !k.startsWith('meta/')), isEmpty);
    await expectLater(marco.familySync.join(invite), throwsA(isA<FamilyClosedException>()));
    expect(marco.family, isNull);
  });

  test('"Elimina tutto" non tocca gli altri; "Svuota" vale per tutti', () async {
    await add(anna, '31ZD', 'Ragù');
    await add(anna, '1M3J', 'Brodo');
    await together();
    await marco.deleteEverything();
    await settle();
    expect(marco.containers, isEmpty);
    expect(anna.containers, hasLength(2));

    await marco.familySync.join(inviteOf(anna));
    await settle();
    expect(marco.containers, hasLength(2));
    await marco.clearAll();
    await settle();
    expect(anna.containers, isEmpty);
  });

  test('nuovo codice: il vecchio non vale più e chi rientra non perde le modifiche', () async {
    await add(anna, '31ZD', 'Ragù', photo: [1]);
    await add(anna, '1M3J', 'Brodo');
    await together();
    final oldInvite = inviteOf(anna);
    expect(await anna.familySync.renewCode(), isTrue);
    expect(anna.family!.toClose, isEmpty);
    expect(anna.family!.secret, isNot(oldInvite.secret));

    await marco.update(marco.byKey('1M3J')!.id, (c) => c.copyWith(name: 'Brodo di Marco'));
    await settle();
    expect(marco.family!.closed, isTrue);
    expect(nameAt(anna, '1M3J'), 'Brodo');
    await expectLater(marco.familySync.join(oldInvite), throwsA(isA<FamilyClosedException>()));

    await marco.familySync.join(inviteOf(anna));
    await settle();
    expect(marco.family!.closed, isFalse);
    expect(nameAt(anna, '1M3J'), 'Brodo di Marco');
    expect(await marco.readPhoto(marco.byKey('31ZD')!.photoPath!), [1]);
    expect(anna.family!.members.values, unorderedEquals(['Anna', 'Marco']));
  });

  test('dati online danneggiati o estranei vengono ignorati e riparati', () async {
    await add(anna, '31ZD', 'Ragù');
    await together();
    final group = remote.groups.values.single;
    for (final key in [...group.keys.where((k) => k.startsWith('items/'))]) {
      group[key] = 'spazzatura';
    }
    group['items/estraneo'] = 'AAAA';
    group['meta/r'] = 'altro';
    await settle();
    expect(nameAt(anna, '31ZD'), 'Ragù');
    expect(nameAt(marco, '31ZD'), 'Ragù');
    expect(anna.family!.members, hasLength(2));
  });

  test('il backup non contiene il segreto; importarlo aggiorna tutti', () async {
    await together();
    final json = await anna.exportBackup();
    expect(json.contains(anna.family!.secret), isFalse);
    expect((jsonDecode(json) as Map).keys,
        ['app', 'version', 'exportedAt', 'scans', 'foodOverrides', 'recents', 'profile']);
    final phone = AppState(catalog: catalog, storage: MemoryAppStorage());
    await phone.saveArticle(phone.manualDraft().copyWith(name: 'Torta'), newPhoto: [5]);
    await anna.importBackup(await phone.exportBackup());
    await settle();
    expect(marco.containers.single.name, 'Torta');
    expect(await marco.readPhoto(marco.containers.single.photoPath!), [5]);
  });

  test('creare senza rete non lascia una famiglia a metà', () async {
    remote.offline = true;
    await expectLater(anna.familySync.create('Rossi'), throwsException);
    expect(anna.family, isNull);
  });

  test('nome e foto dei contenitori e alimenti aggiunti arrivano alla famiglia', () async {
    await anna.familySync.create('Casa');
    await marco.familySync.join(inviteOf(anna));
    final id = await anna.saveContainer(anna.containerDraft('31ZD'), name: 'Blu', newPhoto: [1]);
    await anna.saveArticle(anna.byId(id)!.copyWith(name: 'Zuppa'), newPhoto: [2]);
    final food = Food.custom(id: '${customFoodPrefix}1', name: 'Hummus');
    await anna.saveCustomFood(food, const FoodOverride(fridgeDays: 4));
    await settle();
    final entry = marco.byKey('31ZD')!;
    expect(entry.containerName, 'Blu');
    expect(await marco.readPhoto(entry.containerPhotoPath!), [1]);
    expect(await marco.readPhoto(entry.photoPath!), [2]);
    expect(marco.catalog.byId(food.id)!.name, 'Hummus');

    await marco.deleteCustomFood(food.id);
    await marco.saveContainer(entry, name: 'Rosso', removePhoto: true);
    await settle();
    expect(anna.catalog.byId(food.id), isNull);
    expect(anna.byKey('31ZD')!.containerName, 'Rosso');
    expect(anna.byKey('31ZD')!.containerPhotoPath, isNull);
    expect(await anna.readPhoto(anna.byKey('31ZD')!.photoPath!), [2]);
  });

  test('aggiornando una versione precedente gli alimenti della famiglia non si perdono', () async {
    await anna.familySync.create('Casa');
    await marco.familySync.join(inviteOf(anna));
    final food = Food.custom(id: '${customFoodPrefix}1', name: 'Hummus');
    await anna.saveCustomFood(food, const FoodOverride());
    await settle();
    // La versione precedente salvava il dato condiviso ma non l'alimento.
    final data = await marcoStorage.load();
    data.customFoods.clear();
    await marcoStorage.save(data);
    marco = await device('Marco', marcoStorage);
    await marco.updateProfile((p) => p.copyWith(name: 'Marco R.'));
    await settle();
    expect(marco.catalog.byId(food.id)?.name, 'Hummus');
    expect(anna.catalog.byId(food.id)?.name, 'Hummus');
  });
}
