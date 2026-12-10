import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sottovuoto/data/app_storage.dart';
import 'package:sottovuoto/data/food_catalog.dart';
import 'package:sottovuoto/l10n.dart';
import 'package:sottovuoto/main.dart';
import 'package:sottovuoto/models/profile.dart';
import 'package:sottovuoto/screens/account_pages.dart';
import 'package:sottovuoto/screens/container_editor_screen.dart';
import 'package:sottovuoto/screens/create_article_screen.dart';
import 'package:sottovuoto/screens/food_catalog_screen.dart';
import 'package:sottovuoto/state/app_state.dart';

Future<AppState> buildState(AppLanguage language) async {
  final catalog = FoodCatalog.fromJson(
    jsonDecode(File('assets/food.seed.json').readAsStringSync()) as Map<String, dynamic>,
  );
  final state = AppState(catalog: catalog, storage: MemoryAppStorage(AppData(profile: Profile(language: language))));
  await state.load();
  return state;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    // Font reale: quello di prova ha caratteri molto più larghi.
    final loader = FontLoader('Jost');
    for (final weight in ['400-Book', '500-Medium', '600-Semi', '700-Bold']) {
      loader.addFont(File('assets/fonts/Jost-$weight.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  });

  Future<AppState> start(
    WidgetTester tester, {
    Size size = const Size(1080, 2400),
    AppLanguage language = AppLanguage.it,
    bool remindOnOpen = false,
    Future<void> Function(AppState state)? prepare,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final state = (await tester.runAsync(() => buildState(language)))!;
    if (prepare != null) await tester.runAsync(() => prepare(state));
    await tester.pumpWidget(SealedApp(state: state, remindOnOpen: remindOnOpen));
    await tester.pumpAndSettle();
    return state;
  }

  testWidgets('modifica di un articolo: vale solo dopo il salvataggio', (tester) async {
    final state = await start(tester);
    expect(find.text('Sealed'), findsOneWidget);
    expect(find.text('Ancora niente sottovuoto'), findsOneWidget);

    await tester.runAsync(() async {
      final scan = await state.handleScan('31ZD');
      await state.assignFood(scan!.containerId, 'manzo-vitello-bistecca-spezzatino');
    });
    await tester.pumpAndSettle();
    expect(find.text('6'), findsOneWidget);

    await tester.tap(find.text('Frigorifero · S-31ZD Scatola'));
    await tester.pumpAndSettle();
    expect(find.text('Sottovuoto'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('3 giorni'), findsOneWidget);
    expect(state.containers.single.vacuum, isTrue);

    // Uscendo senza salvare chiede conferma.
    await tester.tap(find.byTooltip('Indietro'));
    await tester.pumpAndSettle();
    expect(find.text('Uscire senza salvare?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(state.containers.single.vacuum, isFalse);
    expect(find.text('Sealed'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('crea articolo con nome libero e calcola la scadenza', (tester) async {
    final state = await start(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => CreateArticleScreen(container: state.manualDraft())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Grana');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continua'));
    await tester.pumpAndSettle();
    expect(find.text('Aggiungi in frigorifero'), findsOneWidget);
    expect(find.text('Senza data'), findsOneWidget);

    await tester.ensureVisible(find.text('Stima dal catalogo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stima dal catalogo'));
    await tester.pumpAndSettle();
    final cheese = find.text('Formaggi a pasta dura');
    await tester.scrollUntilVisible(cheese, 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(cheese);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usa questa stima'));
    await tester.pumpAndSettle();
    expect(find.text('Senza data'), findsNothing);

    await tester.tap(find.text('Aggiungi in frigorifero'));
    await tester.pumpAndSettle();
    expect(state.containers.single.name, 'Grana');
    expect(state.containers.single.foodId, 'formaggi-pasta-dura');
    expect(find.text('Grana'), findsOneWidget);
  });

  testWidgets('mentre scrivi propone l\'alimento del catalogo', (tester) async {
    final state = await start(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => CreateArticleScreen(container: state.manualDraft())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Speck affumicato');
    await tester.pumpAndSettle();
    final speck = find.text('Salumi in pezzo intero (es. prosciutto, speck, salame)');
    expect(speck, findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Piadina');
    await tester.pumpAndSettle();
    expect(find.text('Pane in cassetta e pane confezionato'), findsOneWidget);
  });

  testWidgets('account: tutte le pagine si aprono, anche su uno schermo piccolo', (tester) async {
    await start(tester, size: const Size(880, 1540));
    await tester.tap(find.text('Profilo'));
    await tester.pumpAndSettle();
    for (final label in [
      'Il tuo profilo',
      'I miei contenitori',
      'Catalogo alimenti',
      'Famiglia',
      'Notifiche',
      'Impostazioni',
      'Come funziona',
      'Privacy',
      'Condizioni d\'uso',
    ]) {
      await tester.scrollUntilVisible(find.text(label), 150, scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Indietro'), findsOneWidget, reason: label);
      expect(tester.takeException(), isNull, reason: label);
      await tester.tap(find.byTooltip('Indietro'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('la lingua si cambia dalle impostazioni senza uscire dalla pagina', (tester) async {
    final state = await start(tester, language: AppLanguage.en);
    expect(find.text('Nothing sealed yet'), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Settings'), 150, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Italiano'));
    await tester.pumpAndSettle();
    expect(state.profile.language, AppLanguage.it);
    expect(find.text('Impostazioni'), findsOneWidget);
    expect(find.byTooltip('Indietro'), findsOneWidget);
    await tester.tap(find.byTooltip('Indietro'));
    await tester.pumpAndSettle();
    expect(find.text('Inventario'), findsOneWidget);
    expect(find.text('Profilo'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('scadenza a mano: pulsanti e durate pronte', (tester) async {
    final state = await start(
      tester,
      language: AppLanguage.en,
      prepare: (state) => state.saveArticle(state.manualDraft().copyWith(name: 'Soup')),
    );
    await tester.tap(find.text('Soup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 week'));
    await tester.pump();
    await tester.tap(find.byTooltip('One day more'));
    await tester.pump();
    expect(find.text('8 days'), findsOneWidget);
    await tester.tap(find.text('Set date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(state.remainingFor(state.containers.single), 8);
  });

  testWidgets('all\'apertura mostra gli articoli urgenti solo dove non ci sono notifiche', (tester) async {
    Future<void> prepare(AppState state) => state.saveArticle(
          state.manualDraft().copyWith(name: 'Fish', expirationDate: DateTime(2020)),
        );
    await start(tester, language: AppLanguage.en, remindOnOpen: true, prepare: prepare);
    expect(find.text('Use these first'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Use these first'), findsNothing);
    expect(find.text('Fish'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await start(tester, language: AppLanguage.en, prepare: prepare);
    expect(find.text('Use these first'), findsNothing);
  });

  testWidgets('registra un contenitore senza alimento e poi lo riempie', (tester) async {
    final state = await start(tester, size: const Size(880, 1540));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const RegisteredContainersScreen()));
    await tester.pumpAndSettle();
    navigator.push(MaterialPageRoute<void>(builder: (_) => ContainerEditorScreen(entry: state.containerDraft())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiungi contenitore'));
    await tester.pumpAndSettle();
    expect(state.containers, isEmpty);
    expect(find.text('Dai un nome al contenitore prima di salvare.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Vetro alta');
    await tester.ensureVisible(find.text('XL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('XL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aggiungi contenitore'));
    await tester.pumpAndSettle();
    expect(find.text('XL · Libero'), findsOneWidget);

    await tester.tap(find.text('Vetro alta'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Metti un alimento'), 150, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metti un alimento'));
    await tester.pumpAndSettle();
    expect(find.text('Nuovo articolo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aggiunge un alimento al catalogo', (tester) async {
    final state = await start(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const FoodCatalogScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hummus');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuovo alimento'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '4');
    await tester.enterText(find.byType(TextField).at(2), '8');
    await tester.tap(find.text('Aggiungi alimento'));
    await tester.pumpAndSettle();
    expect(state.catalog.foods.last.name, 'Hummus');
    expect(find.textContaining('Frigo 4 g · sottovuoto 8 g'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
