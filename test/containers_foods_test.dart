import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sottovuoto/data/app_storage.dart';
import 'package:sottovuoto/data/food_catalog.dart';
import 'package:sottovuoto/l10n.dart';
import 'package:sottovuoto/models/container_entry.dart';
import 'package:sottovuoto/models/food.dart';
import 'package:sottovuoto/models/profile.dart';
import 'package:sottovuoto/state/app_state.dart';
import 'package:sottovuoto/widgets/food_icons.dart';
import 'package:sottovuoto/widgets/visuals.dart';

void main() {
  late FoodCatalog catalog;
  late MemoryAppStorage storage;
  late AppState state;

  Future<AppState> open(MemoryAppStorage storage) async {
    final state = AppState(catalog: catalog, storage: storage);
    await state.load();
    return state;
  }

  setUpAll(() async {
    await initializeDateFormatting();
    catalog = FoodCatalog.fromJson(
      jsonDecode(File('assets/food.seed.json').readAsStringSync()) as Map<String, dynamic>,
    );
  });

  setUp(() async {
    storage = MemoryAppStorage(AppData(profile: const Profile(language: AppLanguage.it)));
    state = await open(storage);
  });

  const hummusDays = FoodOverride(fridgeDays: 4, fridgeVacuumDays: 8, icon: 'noodles');
  Food hummus() => Food.custom(id: '${customFoodPrefix}1', name: 'Hummus', like: catalog.byId('uova'));

  group('contenitori', () {
    test('si registra senza alimento e resta fuori dall\'inventario', () async {
      await state.saveContainer(state.containerDraft(), name: ' Vetro alta ', size: 'XL', newPhoto: [1]);
      final entry = (await open(storage)).containers.single;
      expect(entry.containerLabel, 'Vetro alta');
      expect(entry.knownSize, 'XL');
      expect(storage.photos[entry.containerPhotoPath], [1]);
      expect(entry.isInUse, isFalse);
      expect(entry.isManual, isFalse);
      expect(state.activeContainers, isEmpty);
    });

    test('nome, misura e foto restano quando cambia il contenuto', () async {
      final id = await state.saveContainer(state.containerDraft('CODICE-NUOVO'), name: 'Blu', size: 'S', newPhoto: [1]);
      await state.saveArticle(state.byId(id)!.copyWith(name: 'Ragù'), newPhoto: [2]);
      await state.release(id, ContainerStatus.consumed);
      final outcome = await state.handleScan('CODICE-NUOVO');
      expect(outcome!.next, ScanNext.chooseFood);
      final entry = state.containers.single;
      expect((entry.containerName, entry.size, entry.isInUse), ('Blu', 'S', false));
      expect(storage.photos[entry.containerPhotoPath], [1]);
    });

    test('modificarlo non tocca il contenuto e cancella la foto sostituita', () async {
      final draft = state.containerDraft('31ZD');
      final id = await state.saveContainer(draft, name: 'Uno', newPhoto: [1]);
      await state.saveArticle(state.byId(id)!.copyWith(name: 'Ragù'));
      await state.saveContainer(draft, name: 'Due', newPhoto: [2]);
      expect(state.containers.single.name, 'Ragù');
      expect(state.containers.single.containerName, 'Due');
      expect(storage.photos.values, [
        [2],
      ]);
      await state.saveContainer(draft, name: '', removePhoto: true);
      expect(state.containers.single.containerLabel, 'S-31ZD Scatola');
      expect(storage.photos, isEmpty);
    });
  });

  group('alimenti aggiunti', () {
    test('compare nel catalogo e calcola la scadenza', () async {
      await state.saveCustomFood(hummus(), hummusDays, photoBytes: null);
      final reopened = await open(storage);
      final food = reopened.catalog.byId('${customFoodPrefix}1')!;
      expect((food.name, food.group), ('Hummus', catalog.byId('uova')!.group));
      expect(reopened.defaultStorage(food), StorageMode.fridge);
      final scan = await reopened.handleScan('31ZD');
      await reopened.assignFood(scan!.containerId, food.id);
      expect(reopened.remainingFor(reopened.containers.single), 8);
    });

    test('solo congelatore: propone il congelatore', () async {
      await state.saveCustomFood(hummus(), const FoodOverride(freezerDays: 30));
      expect(state.defaultStorage(hummus()), StorageMode.freezer);
    });

    test('eliminandolo gli articoli conservano nome e scadenza', () async {
      await state.saveCustomFood(hummus(), hummusDays);
      final scan = await state.handleScan('31ZD');
      await state.assignFood(scan!.containerId, hummus().id);
      await state.deleteCustomFood(hummus().id);
      expect(state.catalog.byId(hummus().id), isNull);
      expect(state.overrides, isEmpty);
      expect(state.nameOf(state.containers.single), 'Hummus');
      expect(state.remainingFor(state.containers.single), 8);
    });
  });

  test('il backup riporta contenitori registrati e alimenti', () async {
    await state.saveContainer(state.containerDraft(), name: 'Blu', size: 'L', newPhoto: [7]);
    await state.saveCustomFood(hummus(), hummusDays);
    final otherStorage = MemoryAppStorage();
    final other = await open(otherStorage);
    expect(await other.importBackup(await state.exportBackup()), 1);
    expect(other.containers.single.containerName, 'Blu');
    expect(otherStorage.photos[other.containers.single.containerPhotoPath], [7]);
    expect(other.catalog.byId(hummus().id)!.name, 'Hummus');
    expect(other.overrideOf(hummus().id)!.fridgeVacuumDays, 8);
  });

  group('ricerca nel catalogo', () {
    List<String> ids(String query) => [for (final f in catalog.foods.where((f) => f.matches(query))) f.id];

    test('trova singolari, plurali e parole senza accento', () {
      expect(ids('speck'), containsAll(['salumi-pezzo-intero', 'salumi-affettati']));
      expect(ids('piadina'), contains('piadine-tortillas'));
      expect(ids('PIADINE'), contains('piadine-tortillas'));
      expect(ids('zucchina'), contains('zucchine'));
      expect(ids('baccala'), contains('baccala-ammollo'));
      expect(ids('WURSTEL'), contains('wurstel'));
      // La radice vale solo per le parole lunghe.
      expect(ids('ali'), isNot(contains('alici')));
    });

    test('propone la categoria e gli alimenti simili dal nome', () {
      expect(catalog.groupFor('Speck'), 'Salumi');
      expect(catalog.groupFor('speck affumicato'), 'Salumi');
      expect(catalog.groupFor('Piadina romagnola'), 'Pane e prodotti da forno');
      expect(catalog.groupFor('xyz'), isNull);
      expect(catalog.similarTo('p'), isEmpty);
      expect(catalog.similarTo('speck').first.id, 'salumi-pezzo-intero');
      // Chi ha un sinonimo uguale a quello scritto viene prima di chi lo contiene.
      expect(catalog.similarTo('pancetta').first.id, 'pancetta-guanciale');
      expect(catalog.similarTo('piadina romagnola').first.id, 'piadine-tortillas');
    });
  });

  test('icone: tracciati validi dentro il riquadro, predefinite ed emoji precedenti', () {
    expect(foodIconOrder.toSet(), foodIcons.keys.toSet());
    for (final MapEntry(key: id, value: icon) in foodIcons.entries) {
      for (final (_, path) in icon.strokes) {
        final bounds = parseIconPath(path).getBounds();
        expect(bounds.left >= 0 && bounds.top >= 0 && bounds.right <= 64 && bounds.bottom <= 64, isTrue, reason: id);
      }
    }
    String of(String id) => defaultFoodIcon(catalog.byId(id));
    for (final food in catalog.foods) {
      expect(foodIcons, contains(defaultFoodIcon(food)), reason: food.id);
    }
    expect(of('formaggi-pasta-dura'), 'cheese');
    expect(of('petto-pollo-tacchino'), 'drumstick');
    expect(of('pesce-grasso'), 'fish');
    expect(of('macinato-manzo-maiale'), 'steak');
    expect(foodIconId('🥕'), 'carrot');
    expect(foodIconId('🚀'), isNull);
  });
}
