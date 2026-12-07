import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import 'common.dart';
import 'illustrations.dart';
import 'visuals.dart';

typedef ExpiryChoice = ({StorageMode storage, String foodId});

/// Foglio che stima la scadenza: stoccaggio e alimento del catalogo.
Future<ExpiryChoice?> showExpiryCalculator(BuildContext context, {required StorageMode storage, String? foodId}) =>
    showModalBottomSheet<ExpiryChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: SealedColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      clipBehavior: Clip.antiAlias,
      builder: (_) => _Calculator(storage: storage, foodId: foodId),
    );

class _Calculator extends StatefulWidget {
  const _Calculator({required this.storage, this.foodId});

  final StorageMode storage;
  final String? foodId;

  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  // Per la dispensa il catalogo non ha durate: si parte dal frigorifero.
  late StorageMode _storage = widget.storage.catalogMode == null ? StorageMode.fridge : widget.storage;
  late String? _foodId = widget.foodId;

  bool _suitable(Food food) {
    final override = AppScope.read(context).overrideOf(food.id);
    return food.shelfLife(_storage) != null ||
        override?.days(_storage, vacuum: true) != null ||
        override?.days(_storage, vacuum: false) != null;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final selected = state.catalog.byId(_foodId);
    final ready = selected != null && _suitable(selected);
    final groups = <String, List<Food>>{};
    for (final food in state.catalog.foods) {
      groups.putIfAbsent(food.group, () => []).add(food);
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.94,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 48,
            height: 5,
            decoration: BoxDecoration(color: SealedColors.taupe, borderRadius: BorderRadius.circular(3)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Estimate the expiry date', 'Stima la scadenza'),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: tr('Close', 'Chiudi'),
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(tr('Where do you keep it?', 'Dove lo conservi?')),
                StorageTiles(
                  selected: _storage,
                  disabled: const {StorageMode.pantry},
                  onSelected: (value) => setState(() => _storage = value),
                ),
              ],
            ),
          ),
          Expanded(
            child: Material(
              color: SealedColors.cream,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                children: [
                  for (final MapEntry(key: group, value: foods) in groups.entries) ...[
                    const SizedBox(height: 28),
                    SectionLabel(group),
                    for (var i = 0; i < foods.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _tile(foods[i], state.overrideOf(foods[i].id))),
                              const SizedBox(width: 8),
                              Expanded(
                                child: i + 1 < foods.length
                                    ? _tile(foods[i + 1], state.overrideOf(foods[i + 1].id))
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          BottomAction(
            label: tr('Use this estimate', 'Usa questa stima'),
            onPressed: ready ? () => Navigator.pop(context, (storage: _storage, foodId: _foodId!)) : null,
          ),
        ],
      ),
    );
  }

  Widget _tile(Food food, FoodOverride? override) {
    final enabled = _suitable(food);
    final selected = enabled && food.id == _foodId;
    // "Whole cured meats (e.g. ham, salami)" → nome breve nel riquadro.
    final label = food.name.replaceAll(RegExp(r'\s*\(.*\)$'), '');
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: OutlinedTile(
        selected: selected,
        onTap: enabled ? () => setState(() => _foodId = food.id) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              FoodVisual(food: food, custom: override, size: 34),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: selected ? SealedColors.accent : SealedColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OutlinedTile extends StatelessWidget {
  const OutlinedTile({super.key, required this.selected, required this.onTap, required this.child, this.color});

  final bool selected;
  final VoidCallback? onTap;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: color ?? Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
            side: BorderSide(color: selected ? SealedColors.accent : SealedColors.line, width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 58), child: child),
          ),
        ),
      );
}

/// I quattro modi di conservazione, due per riga.
class StorageTiles extends StatelessWidget {
  const StorageTiles({super.key, required this.selected, required this.onSelected, this.disabled = const {}});

  final StorageMode selected;
  final ValueChanged<StorageMode> onSelected;
  final Set<StorageMode> disabled;

  @override
  Widget build(BuildContext context) {
    final metric = AppScope.of(context).profile.metric;
    String? temperature(StorageMode mode) => switch (mode) {
          StorageMode.pantry => null,
          StorageMode.freezer => metric ? '-18 °C' : '0 °F',
          StorageMode.fridge => metric ? '4 °C' : '39 °F',
          StorageMode.zero => metric ? '0 °C' : '32 °F',
        };
    Widget tile(StorageMode mode) {
      final off = disabled.contains(mode);
      final active = selected == mode;
      return Expanded(
        child: Opacity(
          opacity: off ? 0.45 : 1,
          child: OutlinedTile(
            selected: active,
            color: off ? SealedColors.dust : SealedColors.cream,
            onTap: off ? null : () => onSelected(mode),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(storageIcon(mode), size: 24, color: active ? SealedColors.accent : SealedColors.shade),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          mode.label,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.2,
                            fontWeight: FontWeight.w500,
                            color: active ? SealedColors.accent : SealedColors.ink,
                          ),
                        ),
                        if (temperature(mode) case final value?)
                          Text(value, style: const TextStyle(fontSize: 13, color: SealedColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget row(StorageMode first, StorageMode second) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [tile(first), const SizedBox(width: 8), tile(second)],
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(StorageMode.fridge, StorageMode.freezer),
        const SizedBox(height: 8),
        row(StorageMode.zero, StorageMode.pantry),
      ],
    );
  }
}
