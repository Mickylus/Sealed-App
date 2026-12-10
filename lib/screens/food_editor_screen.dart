import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/food_icons.dart';
import '../widgets/photo_menu.dart';
import '../widgets/visuals.dart';

/// Personalizza un alimento del catalogo, o ne crea uno se [foodId] manca.
/// Dopo il salvataggio restituisce l'identificativo dell'alimento.
class FoodEditorScreen extends StatefulWidget {
  const FoodEditorScreen({super.key, this.foodId, this.initialName = ''});

  final String? foodId;
  final String initialName;

  @override
  State<FoodEditorScreen> createState() => _FoodEditorScreenState();
}

/// Luoghi con durate modificabili, nell'ordine in cui compaiono.
const _places = [StorageMode.fridge, StorageMode.freezer, StorageMode.zero, StorageMode.pantry];

class _FoodEditorScreenState extends State<FoodEditorScreen> {
  late final Map<(StorageMode, bool), TextEditingController> _fields;
  late final String _id = widget.foodId ?? '$customFoodPrefix${DateTime.now().microsecondsSinceEpoch}';
  final _name = TextEditingController();
  String? _group;

  /// Diventa vero quando l'utente sceglie la categoria: da lì non la si
  /// ricava più dal nome.
  bool _groupChosen = false;
  String? _icon;
  String? _photoPath;
  Uint8List? _newPhoto;
  bool _initialized = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final state = AppScope.read(context);
    final food = state.catalog.byId(widget.foodId);
    _name.text = food?.name ?? widget.initialName;
    _group = food?.group ?? state.catalog.groupFor(_name.text);
    _groupChosen = food != null;
    final override = state.overrideOf(widget.foodId);
    _fields = {
      for (final storage in _places)
        for (final vacuum in [false, true])
          (storage, vacuum): TextEditingController(text: override?.days(storage, vacuum: vacuum)?.toString() ?? ''),
    };
    _icon = foodIconId(override?.icon);
    _photoPath = override?.photoPath;
  }

  @override
  void dispose() {
    _name.dispose();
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
    if (_saving) return;
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final custom = _id.startsWith(customFoodPrefix);
    if (custom && _name.text.trim().isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Name the food before saving.', 'Dai un nome all\'alimento prima di salvare.'))),
      );
      return;
    }
    final override = FoodOverride(
      fridgeDays: _value(StorageMode.fridge, false),
      fridgeVacuumDays: _value(StorageMode.fridge, true),
      freezerDays: _value(StorageMode.freezer, false),
      freezerVacuumDays: _value(StorageMode.freezer, true),
      zeroDays: _value(StorageMode.zero, false),
      zeroVacuumDays: _value(StorageMode.zero, true),
      pantryDays: _value(StorageMode.pantry, false),
      pantryVacuumDays: _value(StorageMode.pantry, true),
      icon: _icon,
      photoPath: _newPhoto == null && _icon == null ? _photoPath : null,
    );
    _saving = true;
    try {
      if (custom) {
        await state.saveCustomFood(_draft(state), override, photoBytes: _newPhoto);
      } else {
        await state.saveOverride(_id, override, photoBytes: _newPhoto);
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Could not save: $error', 'Salvataggio non riuscito: $error'))));
      return;
    } finally {
      _saving = false;
    }
    if (mounted) Navigator.pop(context, _id);
  }

  /// Alimento dell'utente con il nome e la categoria scritti fin qui.
  Food _draft(AppState state) => Food.custom(
        id: _id,
        name: _name.text.trim(),
        like: state.catalog.foods.where((f) => f.group == _group).firstOrNull,
      );

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: tr('Delete this food?', 'Eliminare questo alimento?'),
      message: tr('Items that use it keep their name and expiry date.',
          'Gli articoli che lo usano conservano nome e scadenza.'),
      action: tr('Delete', 'Elimina'),
    );
    if (!confirmed || !mounted) return;
    final navigator = Navigator.of(context);
    await AppScope.read(context).deleteCustomFood(_id);
    if (mounted) navigator.pop();
  }

  Future<void> _reset() async {
    await AppScope.read(context).saveOverride(_id, const FoodOverride());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final isNew = widget.foodId == null;
    final saved = state.catalog.byId(widget.foodId);
    final food = isNew || (saved?.isCustom ?? false) ? _draft(state) : saved;
    final similar = isNew ? state.catalog.similarTo(_name.text).take(3).toList() : const <Food>[];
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
      // Senza durate proprie la zona a zero gradi usa quelle del frigorifero.
      final fridgeTimes = storage == StorageMode.zero && base == null && food.shelfLife(storage) == null;
      return TextField(
        controller: _fields[(storage, vacuum)],
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: vacuum ? tr('Vacuum sealed', 'Sottovuoto') : tr('Normal', 'Normale'),
          hintText: base?.toString() ?? (food.isCustom || fridgeTimes ? null : tr('not suitable', 'non adatto')),
          suffixText: tr('days', 'giorni'),
          helperText: food.isCustom
              ? null
              : fridgeTimes
              ? tr('Default: as in the fridge', 'Predefinito: come in frigo')
              : base == null
              ? tr('Default: not suitable', 'Predefinito: non adatto')
              : tr('Default: $base', 'Predefinito: $base'),
        ),
      );
    }

    List<Widget> place(StorageMode storage) => [
          const SizedBox(height: 20),
          SectionLabel(storage.label),
          Row(children: [
            Expanded(child: field(storage, false)),
            const SizedBox(width: 12),
            Expanded(child: field(storage, true)),
          ]),
        ];

    return Scaffold(
      appBar: sealedAppBar(title: isNew ? tr('New food', 'Nuovo alimento') : tr('Edit food', 'Modifica alimento')),
      bottomNavigationBar: BottomAction(label: isNew ? tr('Add food', 'Aggiungi alimento') : tr('Save changes', 'Salva modifiche'), onPressed: _save),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: preview),
          const SizedBox(height: 8),
          if (food.isCustom) ...[
            const SizedBox(height: 12),
            SectionLabel(tr('Name', 'Nome')),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: tr('e.g. Hummus', 'es. Hummus')),
              onChanged: (value) => setState(() {
                if (!_groupChosen) _group = state.catalog.groupFor(value);
              }),
            ),
            if (isNew && similar.isNotEmpty) ...[
              const SizedBox(height: 20),
              SectionLabel(tr('Already in the catalogue', 'Già nel catalogo')),
              Text(
                tr('Pick one to use its storage times straight away.',
                    'Scegline uno per usare subito le sue durate.'),
                style: const TextStyle(color: SealedColors.muted),
              ),
              const SizedBox(height: 8),
              for (final match in similar)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: FoodVisual(food: match, custom: state.overrideOf(match.id), size: 40),
                  title: Text(match.name),
                  subtitle: Text(match.group, style: const TextStyle(color: SealedColors.muted)),
                  trailing: const Icon(Icons.chevron_right, color: SealedColors.taupe),
                  onTap: () => Navigator.pop(context, match.id),
                ),
            ],
            const SizedBox(height: 20),
            SectionLabel(tr('Category', 'Categoria')),
            DropdownButtonFormField<String>(
              // La chiave ricrea il campo quando la categoria proposta cambia.
              key: ValueKey(food.group),
              initialValue: food.group,
              isExpanded: true,
              items: [
                for (final group in {...state.catalog.groups, tr('Other', 'Altro')})
                  DropdownMenuItem(value: group, child: Text(group, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (value) => setState(() {
                _group = value;
                _groupChosen = true;
              }),
              decoration: InputDecoration(
                helperText: _groupChosen || _group == null
                    ? null
                    : tr('Suggested from the name. It only sorts the food in the catalogue.',
                        'Proposta in base al nome. Serve solo a ordinare il catalogo.'),
                helperMaxLines: 2,
              ),
            ),
          ] else ...[
            Text(food.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, height: 1.2, fontWeight: FontWeight.w600)),
            Center(child: Text(food.group, style: const TextStyle(color: SealedColors.muted))),
          ],
          if (food.notes != null || food.vacuumNote != null) ...[
            const SizedBox(height: 12),
            Text([food.notes, food.vacuumNote].whereType<String>().join('\n'),
                style: const TextStyle(color: SealedColors.muted, fontStyle: FontStyle.italic)),
          ],
          for (final storage in _places) ...place(storage),
          const SizedBox(height: 24),
          SectionLabel(tr('Icon', 'Icona')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final icon in foodIconOrder)
                ChoiceChip(
                  label: Semantics(label: foodIcons[icon]!.label, child: FoodIcon(icon, size: 34)),
                  tooltip: foodIcons[icon]!.label,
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
          if (!food.isCustom)
            TextButton(onPressed: _reset, child: Text(tr('Restore defaults', 'Ripristina valori predefiniti')))
          else if (!isNew)
            TextButton(onPressed: _delete, child: Text(tr('Delete food', 'Elimina alimento'))),
        ],
      ),
    );
  }
}
