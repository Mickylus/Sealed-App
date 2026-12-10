import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';
import 'food_editor_screen.dart';

/// Catalogo alimenti con ricerca: da qui si personalizzano durate e icone.
class FoodCatalogScreen extends StatefulWidget {
  const FoodCatalogScreen({super.key});

  @override
  State<FoodCatalogScreen> createState() => _FoodCatalogScreenState();
}

class _FoodCatalogScreenState extends State<FoodCatalogScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final groups = <String, List<Food>>{};
    for (final food in state.catalog.foods.where((f) => f.matches(_query))) {
      groups.putIfAbsent(food.group, () => []).add(food);
    }

    return Scaffold(
      appBar: sealedAppBar(title: tr('Food catalogue', 'Catalogo alimenti')),
      bottomNavigationBar: BottomAction(
        label: tr('New food', 'Nuovo alimento'),
        onPressed: () async {
          final navigator = Navigator.of(context);
          final catalog = AppScope.read(context).catalog;
          final id = await navigator
              .push(MaterialPageRoute<String>(builder: (_) => FoodEditorScreen(initialName: _query.trim())));
          // Scelto un alimento che c'era già: si apre quello.
          if (catalog.byId(id) != null && mounted) {
            await navigator.push(MaterialPageRoute(builder: (_) => FoodEditorScreen(foodId: id)));
          }
        },
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr('Search (e.g. chicken, sauce, cheese)', 'Cerca (es. pollo, sugo, formaggio)'),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Text(
                tr('No food found.', 'Nessun alimento trovato.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: SealedColors.muted),
              ),
            ),
          for (final MapEntry(key: group, value: foods) in groups.entries)
            MenuGroup(title: group, children: [
              for (final food in foods)
                Material(
                  color: SealedColors.cream,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: FoodVisual(food: food, custom: state.overrideOf(food.id)),
                    title: Text(food.name, style: const TextStyle(fontSize: 17, height: 1.2)),
                    subtitle: Text(
                      _durations(food, state.overrideOf(food.id)),
                      style: const TextStyle(color: SealedColors.muted),
                    ),
                    trailing: const Icon(Icons.chevron_right, color: SealedColors.taupe),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => FoodEditorScreen(foodId: food.id))),
                  ),
                ),
            ]),
        ],
      ),
    );
  }
}

String _durations(Food food, FoodOverride? override) {
  String? part(String label, StorageMode storage, {bool always = false}) {
    final normal = override?.days(storage, vacuum: false) ?? food.shelfLife(storage)?.normalDays;
    final vacuum = override?.days(storage, vacuum: true) ?? food.shelfLife(storage)?.vacuumDays;
    if (normal == null && vacuum == null) return always ? tr('$label: not suitable', '$label: non adatto') : null;
    return tr('$label ${normal ?? '—'} d · sealed ${vacuum ?? '—'} d',
        '$label ${normal ?? '—'} g · sottovuoto ${vacuum ?? '—'} g');
  }

  return [
    part(tr('Fridge', 'Frigo'), StorageMode.fridge, always: true),
    part(StorageMode.freezer.label, StorageMode.freezer, always: true),
    part(tr('0 °C zone', 'Zona 0 °C'), StorageMode.zero),
    part(StorageMode.pantry.label, StorageMode.pantry),
  ].nonNulls.join('\n');
}
