import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n.dart';
import '../logic/dates.dart';
import '../logic/expiry.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/expiry_calculator.dart';
import '../widgets/expiry_sheet.dart';
import '../widgets/illustrations.dart';
import '../widgets/photo_menu.dart';
import 'scanner_screen.dart';

/// Scheda prodotto. Le modifiche restano in una bozza finché non si salva.
class ContainerDetailScreen extends StatefulWidget {
  const ContainerDetailScreen({super.key, required this.entry, this.isNew = false});

  final ContainerEntry entry;

  /// Articolo appena creato: il pulsante dice dove verrà aggiunto.
  final bool isNew;

  @override
  State<ContainerDetailScreen> createState() => _ContainerDetailScreenState();
}

class _ContainerDetailScreenState extends State<ContainerDetailScreen> {
  late ContainerEntry _draft = widget.entry.copyWith(storedAt: widget.entry.storedAt ?? today());
  late final _name = TextEditingController(text: AppScope.read(context).nameOf(widget.entry));
  late final _description = TextEditingController(text: widget.entry.description);
  Uint8List? _newPhoto;
  bool _removePhoto = false;
  bool _dirty = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _change(ContainerEntry next) => setState(() {
        _draft = next;
        _dirty = true;
      });

  void _textChanged(String _) {
    if (!_dirty) setState(() => _dirty = true);
  }

  bool get _hasPhoto => _newPhoto != null || (_draft.photoPath != null && !_removePhoto);

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (name.isEmpty) {
      messenger.showSnackBar(SnackBar(
        content: Text(tr('Name the item before saving.', 'Dai un nome all\'articolo prima di salvare.')),
      ));
      return;
    }
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      await AppScope.read(context).saveArticle(
        _draft.copyWith(name: name, description: _description.text.trim()),
        newPhoto: _newPhoto,
        removePhoto: _removePhoto,
      );
    } catch (error) {
      if (mounted) setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(tr('Could not save: $error', 'Salvataggio non riuscito: $error'))));
      return;
    }
    if (!mounted) return;
    messenger.hideCurrentSnackBar();
    if (widget.isNew) {
      navigator.popUntil((route) => route.isFirst);
    } else {
      navigator.pop();
    }
  }

  Future<bool> _confirmDiscard() async =>
      !_dirty ||
      await confirm(
        context,
        title: tr('Leave without saving?', 'Uscire senza salvare?'),
        message: tr('Changes to this item will be lost.', 'Le modifiche a questo articolo andranno perse.'),
        action: tr('Leave', 'Esci'),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final food = state.foodOf(_draft);
    final override = state.overrideOf(_draft.foodId);
    final expiration = expirationOf(_draft, food, override: override);
    final remaining = remainingDays(_draft, food, override: override);
    final unsuitable =
        food != null && shelfDays(food, _draft.storage, vacuum: _draft.vacuum, override: override) == null;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        bottomNavigationBar: BottomAction(
          label: widget.isNew
              ? tr('Add to ${_draft.storage.label.toLowerCase()}', 'Aggiungi in ${_draft.storage.label.toLowerCase()}')
              : tr('Save', 'Salva'),
          onPressed: _saving ? null : _save,
        ),
        body: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 230,
              pinned: true,
              automaticallyImplyLeading: false,
              backgroundColor: SealedColors.dust,
              leadingWidth: backCircleWidth,
              leading: const BackCircle(onDark: true),
              actions: [
                RoundAction(
                  icon: Icons.photo_camera_outlined,
                  tooltip: tr('Item photo', 'Foto dell\'articolo'),
                  onTap: _photoMenu,
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: GestureDetector(
                  onTap: _photoMenu,
                  child: _newPhoto != null
                      ? Image.memory(_newPhoto!, fit: BoxFit.cover)
                      : _hasPhoto
                          ? ContainerThumbnail(photoPath: _draft.photoPath, quantity: _draft.quantity)
                          : const Padding(padding: EdgeInsets.only(top: 24), child: PhotoPlaceholder()),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Panel(child: _header()),
                    _Panel(child: _expiry(food, remaining, expiration, unsuitable: unsuitable)),
                    _Panel(child: _quantity()),
                    _Panel(child: _container()),
                    if (!widget.isNew) _actions(expiration),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            maxLines: null,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600, height: 1.15),
            decoration: _plainField(tr('Item name', 'Nome dell\'articolo')),
            onChanged: _textChanged,
          ),
          TextField(
            controller: _description,
            maxLines: null,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17),
            decoration: _plainField(tr('Notes', 'Note')),
            onChanged: _textChanged,
          ),
          const SizedBox(height: 8),
          ActionChip(
            avatar: const Icon(Icons.event_outlined, size: 18, color: SealedColors.muted),
            label: Text(
              tr('Stored on ${formatMedium(_draft.storedAt!)}', 'Riposto il ${formatMedium(_draft.storedAt!)}'),
            ),
            shape: const StadiumBorder(),
            side: BorderSide.none,
            backgroundColor: SealedColors.background,
            onPressed: _pickStoredAt,
          ),
        ],
      );

  Widget _expiry(Food? food, int? remaining, DateTime? expiration, {required bool unsuitable}) {
    final level = expiryLevel(remaining);
    final urgent = level == ExpiryLevel.expired || level == ExpiryLevel.expiring;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: urgent ? SealedColors.accent : SealedColors.charcoal,
          borderRadius: BorderRadius.circular(controlRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pickExpiry(remaining),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          remainingLabel(remaining),
                          style: const TextStyle(
                            color: SealedColors.cream,
                            fontSize: 30,
                            height: 1.15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          expiration == null
                              ? tr('Tap to set the expiry date', 'Tocca per impostare la scadenza')
                              : tr(
                                  'Best before ${formatMedium(expiration)}',
                                  'Da consumare entro il ${formatMedium(expiration)}',
                                ),
                          style: const TextStyle(color: SealedColors.cream, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_calendar_outlined, color: SealedColors.cream),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _Row(
          label: tr('Kept in', 'Conservato in'),
          onTap: _pickStorage,
          trailing: Text(_draft.storage.label, textAlign: TextAlign.right, style: _valueStyle),
        ),
        _Row(
          label: tr('Type of food', 'Tipo di alimento'),
          onTap: _calculate,
          trailing: Text(
            food?.group ?? tr('Not set', 'Non indicato'),
            textAlign: TextAlign.right,
            style: _valueStyle,
          ),
        ),
        _Row(
          label: tr('Vacuum sealed', 'Sottovuoto'),
          trailing: Switch(value: _draft.vacuum, onChanged: (value) => _change(_draft.copyWith(vacuum: value))),
        ),
        if (unsuitable && _draft.expirationDate == null)
          _Notice(
            tr(
              'The catalogue has no storage time for this food in the ${_draft.storage.label.toLowerCase()}. '
                  'Set the date yourself.',
              'Il catalogo non ha una durata per questo alimento in ${_draft.storage.label.toLowerCase()}. '
                  'Imposta la data a mano.',
            ),
          ),
        if (food?.vacuumNote != null && _draft.vacuum) _Notice(food!.vacuumNote!),
        if (food?.notes != null) _Notice(food!.notes!),
        if (food != null && _draft.storage == StorageMode.freezer)
          _Notice(
            tr(
              'In the freezer the days are about quality, not safety.',
              'In congelatore i giorni indicano la qualità, non la sicurezza.',
            ),
          ),
        if (food != null && _draft.storage == StorageMode.zero && usesFridgeTimes(food, override: AppScope.read(context).overrideOf(food.id)))
          _Notice(
            tr(
              'To be on the safe side, the zero-degree zone uses the fridge times.',
              'Per la zona a zero gradi si usano, per prudenza, i giorni del frigorifero.',
            ),
          ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _calculate,
          icon: const Icon(Icons.calculate_outlined, size: 22),
          label: Text(tr('Estimate from the catalogue', 'Stima dal catalogo')),
        ),
      ],
    );
  }

  Widget _quantity() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(tr('How much is left?', 'Quanto ne resta?')),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var level = 0; level <= 3; level++) ...[
                  if (level > 0) const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedTile(
                      selected: _draft.quantity == level,
                      onTap: () => _change(_draft.copyWith(quantity: level)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                        child: Column(
                          children: [
                            QuantityBar(quantity: level, width: 40),
                            const SizedBox(height: 8),
                            Text(
                              quantityLabel(level),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.15,
                                color: _draft.quantity == level ? SealedColors.accent : SealedColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );

  Widget _container() => Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(controlRadius),
            child: SizedBox.square(
              dimension: 52,
              child: ContainerThumbnail(photoPath: _draft.containerPhotoPath, quantity: _draft.quantity),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Container', 'Contenitore'), style: const TextStyle(color: SealedColors.muted, fontSize: 14)),
                Text(_draft.containerLabel, style: _labelStyle),
              ],
            ),
          ),
        ],
      );

  Widget _actions(DateTime? expiration) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: SealedColors.charcoal),
            onPressed: _release,
            icon: const Icon(Icons.restaurant),
            label: Text(tr('I finished it', 'L\'ho finito')),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => _share(expiration),
                  icon: const Icon(Icons.share_outlined, size: 20),
                  label: Text(tr('Share', 'Condividi')),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: _rescan,
                  icon: const Icon(Icons.qr_code_scanner, size: 20),
                  label: Text(tr('Scan another', 'Scansiona altro')),
                ),
              ),
            ],
          ),
        ],
      );

  Future<void> _rescan() async {
    if (!await _confirmDiscard() || !mounted) return;
    await scanAndRoute(context, replace: true);
  }

  Future<void> _pickStoredAt() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.storedAt!,
      firstDate: DateTime(2020),
      lastDate: today(),
    );
    if (picked != null && mounted) _change(_draft.copyWith(storedAt: picked));
  }

  Future<void> _pickExpiry(int? remaining) async {
    final picked = await showExpirySheet(context, initialDays: remaining ?? 3, maxDays: 730);
    if (picked != null && mounted) _change(_draft.copyWith(expirationDate: picked));
  }

  Future<void> _calculate() async {
    FocusScope.of(context).unfocus();
    final choice = await showExpiryCalculator(context, storage: _draft.storage, foodId: _draft.foodId);
    if (choice == null || !mounted) return;
    _change(_draft.copyWith(storage: choice.storage, foodId: choice.foodId, clearExpirationDate: true));
    final state = AppScope.read(context);
    final expiration = expirationOf(_draft, state.foodOf(_draft), override: state.overrideOf(_draft.foodId));
    if (expiration == null) return;
    final date = formatLong(expiration);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(
          expiration.isBefore(today())
              ? tr('It expired on $date. Save to confirm.', 'Scaduto il $date. Salva per confermare.')
              : tr('It expires on $date. Save to confirm.', 'Scade il $date. Salva per confermare.'),
        ),
      ));
  }

  Future<void> _pickStorage() async {
    final picked = await showModalBottomSheet<StorageMode>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionLabel(tr('Where do you keep it?', 'Dove lo conservi?')),
              StorageTiles(selected: _draft.storage, onSelected: (value) => Navigator.pop(context, value)),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) _change(_draft.copyWith(storage: picked));
  }

  Future<void> _release() async {
    final status = await showDialog<ContainerStatus>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Finished with this item?', 'Hai finito questo articolo?')),
        content: Text(
          tr(
            'It will leave the inventory and the container will be free again.',
            'Verrà tolto dall\'inventario e il contenitore tornerà libero.',
          ),
        ),
        actions: [
          for (final (label, value) in [
            (tr('Cancel', 'Annulla'), null),
            (tr('Thrown away', 'Buttato'), ContainerStatus.discarded),
            (tr('Eaten', 'Mangiato'), ContainerStatus.consumed),
          ])
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: value == ContainerStatus.consumed ? SealedColors.accent : SealedColors.ink,
              ),
              onPressed: () => Navigator.pop(context, value),
              child: Text(label),
            ),
        ],
      ),
    );
    if (status == null || !mounted) return;
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.entry.id;
    Navigator.pop(context);
    await state.release(id, status);
    messenger.showSnackBar(SnackBar(
      content: Text(
        status == ContainerStatus.consumed
            ? tr('Enjoy your meal!', 'Buon appetito!')
            : tr('Item marked as thrown away.', 'Articolo segnato come buttato.'),
      ),
      action: SnackBarAction(
        label: tr('Undo', 'Annulla'),
        onPressed: () => state.update(id, (c) => c.copyWith(status: ContainerStatus.active)),
      ),
    ));
  }

  Future<void> _share(DateTime? expiration) {
    final name = _name.text.trim();
    final description = _description.text.trim();
    final lines = [
      name,
      if (description.isNotEmpty) description,
      '${tr('Storage', 'Conservazione')}: ${_draft.storage.label}'
          '${_draft.vacuum ? tr(' (vacuum sealed)', ' (sottovuoto)') : ''}',
      '${tr('Quantity', 'Quantità')}: ${quantityLabel(_draft.quantity)}',
      '${tr('Stored on', 'Riposto il')} ${formatLong(_draft.storedAt!)}',
      if (expiration != null) '${tr('Best before', 'Scadenza')}: ${formatLong(expiration)}',
      '${tr('Container', 'Contenitore')}: ${_draft.containerLabel}',
    ];
    return SharePlus.instance.share(ShareParams(text: lines.join('\n'), subject: name));
  }

  Future<void> _photoMenu() async {
    final choice = await showPhotoMenu(context, canRemove: _hasPhoto);
    if (choice == null || !mounted) return;
    final bytes = choice == PhotoChoice.remove ? null : await pickPhoto(context, choice);
    if (!mounted || (choice != PhotoChoice.remove && bytes == null)) return;
    setState(() {
      _newPhoto = bytes;
      _removePhoto = bytes == null;
      _dirty = true;
    });
  }
}

const _labelStyle = TextStyle(fontSize: 17, fontWeight: FontWeight.w500);
const _valueStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: SealedColors.accent);

InputDecoration _plainField(String hint) => InputDecoration(
      hintText: hint,
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: SealedColors.cream,
          borderRadius: BorderRadius.circular(cardRadius),
          child: Padding(padding: const EdgeInsets.all(18), child: child),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.trailing, this.onTap});

  final String label;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            children: [
              Expanded(flex: 5, child: Text(label, style: _labelStyle)),
              const SizedBox(width: 8),
              Expanded(flex: 4, child: Align(alignment: Alignment.centerRight, child: trailing)),
            ],
          ),
        ),
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, size: 18, color: SealedColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: SealedColors.muted, fontSize: 15))),
          ],
        ),
      );
}
