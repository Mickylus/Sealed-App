import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/photo_menu.dart';
import '../widgets/visuals.dart';

const _icons = ['🥩', '🍗', '🥓', '🐟', '🦐', '🥦', '🥕', '🍎', '🍓', '🍞', '🥚', '🧀', '🥛', '🍲', '🍝', '🍚', '🍕', '🥗'];

class FoodEditorScreen extends StatefulWidget {
  const FoodEditorScreen({super.key, required this.foodId});

  final String foodId;

  @override
  State<FoodEditorScreen> createState() => _FoodEditorScreenState();
}

class _FoodEditorScreenState extends State<FoodEditorScreen> {
  late final Map<(StorageMode, bool), TextEditingController> _fields;
  String? _icon;
  String? _photoPath;
  Uint8List? _newPhoto;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final override = AppScope.read(context).overrideOf(widget.foodId);
    _fields = {
      for (final storage in const [StorageMode.fridge, StorageMode.freezer])
        for (final vacuum in [false, true])
          (storage, vacuum): TextEditingController(text: override?.days(storage, vacuum: vacuum)?.toString() ?? ''),
    };
    _icon = override?.icon;
    _photoPath = override?.photoPath;
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _value(StorageMode storage, bool vacuum) => int.tryParse(_fields[(storage, vacuum)]!.text.trim());

  Future<void> _pickPhoto() async {
    final bytes = await pickPhoto(context, PhotoChoice.gallery, maxWidth: 512);
    if (bytes == null || !mounted) return;
    setState(() {
      _newPhoto = bytes;
      _icon = null;
    });
  }

  Future<void> _save() async {
    final state = AppScope.read(context);
    await state.saveOverride(
      widget.foodId,
      FoodOverride(
        fridgeDays: _value(StorageMode.fridge, false),
        fridgeVacuumDays: _value(StorageMode.fridge, true),
        freezerDays: _value(StorageMode.freezer, false),
        freezerVacuumDays: _value(StorageMode.freezer, true),
        icon: _icon,
        photoPath: _newPhoto == null && _icon == null ? _photoPath : null,
      ),
      photoBytes: _newPhoto,
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _reset() async {
    await AppScope.read(context).saveOverride(widget.foodId, const FoodOverride());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final food = state.catalog.byId(widget.foodId);
    if (food == null) return Scaffold(body: Center(child: Text(tr('Food not found.', 'Alimento non trovato.'))));

    Widget preview;
    if (_newPhoto != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Image.memory(_newPhoto!, width: 88, height: 88, fit: BoxFit.cover),
      );
    } else {
      preview = FoodVisual(
        food: food,
        custom: FoodOverride(icon: _icon, photoPath: _icon == null ? _photoPath : null),
        size: 88,
      );
    }

    Widget field(StorageMode storage, bool vacuum) {
      final base = food.shelfLife(storage)?.days(vacuum: vacuum);
      return TextField(
        controller: _fields[(storage, vacuum)],
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: vacuum ? tr('Vacuum sealed', 'Sottovuoto') : tr('Normal', 'Normale'),
          hintText: base?.toString() ?? tr('not suitable', 'non adatto'),
          suffixText: tr('days', 'giorni'),
          helperText: base == null
              ? tr('Default: not suitable', 'Predefinito: non adatto')
              : tr('Default: $base', 'Predefinito: $base'),
        ),
      );
    }

    return Scaffold(
      appBar: sealedAppBar(title: tr('Edit food', 'Modifica alimento')),
      bottomNavigationBar: BottomAction(label: tr('Save changes', 'Salva modifiche'), onPressed: _save),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: preview),
          const SizedBox(height: 8),
          Text(food.name,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w600)),
          Center(child: Text(food.group, style: const TextStyle(color: SealedColors.muted))),
          if (food.notes != null || food.vacuumNote != null) ...[
            const SizedBox(height: 12),
            Text([food.notes, food.vacuumNote].whereType<String>().join('\n'),
                style: const TextStyle(color: SealedColors.muted, fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 20),
          SectionLabel(StorageMode.fridge.label),
          Row(children: [
            Expanded(child: field(StorageMode.fridge, false)),
            const SizedBox(width: 12),
            Expanded(child: field(StorageMode.fridge, true)),
          ]),
          const SizedBox(height: 20),
          SectionLabel(StorageMode.freezer.label),
          Row(children: [
            Expanded(child: field(StorageMode.freezer, false)),
            const SizedBox(width: 12),
            Expanded(child: field(StorageMode.freezer, true)),
          ]),
          const SizedBox(height: 24),
          SectionLabel(tr('Icon', 'Icona')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final icon in _icons)
                ChoiceChip(
                  label: Text(icon, style: const TextStyle(fontSize: 22)),
                  selected: _icon == icon && _newPhoto == null,
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _icon = icon;
                    _newPhoto = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickPhoto,
                icon: const Icon(Icons.photo_outlined),
                label: Text(tr('Photo', 'Foto')),
              ),
            ),
            if (_newPhoto != null || (_photoPath != null && _icon == null)) ...[
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _newPhoto = null;
                    _photoPath = null;
                  }),
                  child: Text(tr('Remove photo', 'Rimuovi foto')),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 28),
          TextButton(onPressed: _reset, child: Text(tr('Restore defaults', 'Ripristina valori predefiniti'))),
        ],
      ),
    );
  }
}
