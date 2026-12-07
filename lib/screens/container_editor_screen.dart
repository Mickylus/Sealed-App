import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models/container_entry.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import '../widgets/photo_menu.dart';
import '../widgets/size_picker.dart';
import 'container_detail_screen.dart';
import 'create_article_screen.dart';

/// Nome, misura e foto di un contenitore, anche senza alimento.
/// Un contenitore nuovo viene registrato solo al salvataggio.
class ContainerEditorScreen extends StatefulWidget {
  const ContainerEditorScreen({super.key, required this.entry});

  final ContainerEntry entry;

  @override
  State<ContainerEditorScreen> createState() => _ContainerEditorScreenState();
}

class _ContainerEditorScreenState extends State<ContainerEditorScreen> {
  late final _name = TextEditingController(text: widget.entry.containerName);
  late String _size = widget.entry.knownSize ?? 'M';
  Uint8List? _newPhoto;
  bool _removePhoto = false;
  bool _dirty = false;
  bool _saving = false;

  bool get _isNew => widget.entry.id == 0;
  bool get _hasPhoto => _newPhoto != null || (widget.entry.containerPhotoPath != null && !_removePhoto);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    if (_saving) return false;
    final messenger = ScaffoldMessenger.of(context);
    // Senza codice il nome è l'unico modo per riconoscerlo.
    if (widget.entry.hasOwnCode && _name.text.trim().isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Name the container before saving.', 'Dai un nome al contenitore prima di salvare.'))),
      );
      return false;
    }
    setState(() => _saving = true);
    try {
      await AppScope.read(context).saveContainer(
        widget.entry,
        name: _name.text,
        size: widget.entry.type == null ? _size : null,
        newPhoto: _newPhoto,
        removePhoto: _removePhoto,
      );
      return true;
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Could not save: $error', 'Salvataggio non riuscito: $error'))));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAndClose() async {
    final navigator = Navigator.of(context);
    if (await _save() && mounted) navigator.pop();
  }

  /// Apre il contenuto, o la scelta dell'alimento se il contenitore è libero.
  Future<void> _openContent() async {
    final navigator = Navigator.of(context);
    final state = AppScope.read(context);
    if (_dirty && !await _save()) return;
    final outcome = await state.handleScan(widget.entry.code);
    final entry = state.byId(outcome?.containerId);
    if (entry == null || !mounted) return;
    navigator.pushReplacement(MaterialPageRoute<void>(
      builder: (_) => entry.isInUse ? ContainerDetailScreen(entry: entry) : CreateArticleScreen(container: entry),
    ));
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final entry = widget.entry;
    final current = state.byId(entry.id);
    final type = entry.type;
    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final leave = await confirm(
          context,
          title: tr('Leave without saving?', 'Uscire senza salvare?'),
          message: tr('Changes to this container will be lost.', 'Le modifiche a questo contenitore andranno perse.'),
          action: tr('Leave', 'Esci'),
        );
        if (leave) navigator.pop();
      },
      child: Scaffold(
        appBar: sealedAppBar(title: _isNew ? tr('New container', 'Nuovo contenitore') : tr('Container', 'Contenitore')),
        bottomNavigationBar: BottomAction(
          label: _isNew ? tr('Add container', 'Aggiungi contenitore') : tr('Save', 'Salva'),
          onPressed: _saving ? null : _saveAndClose,
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Semantics(
              button: true,
              label: tr('Container photo', 'Foto del contenitore'),
              child: GestureDetector(
                onTap: _photoMenu,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(cardRadius),
                  child: SizedBox(
                    height: 190,
                    child: _newPhoto != null
                        ? Image.memory(_newPhoto!, fit: BoxFit.cover)
                        : _hasPhoto
                            ? ContainerThumbnail(photoPath: entry.containerPhotoPath)
                            : const PhotoPlaceholder(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SectionLabel(tr('Name', 'Nome')),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: tr('e.g. Tall glass box', 'es. Scatola di vetro alta')),
              onChanged: (_) {
                if (!_dirty) setState(() => _dirty = true);
              },
            ),
            const SizedBox(height: 24),
            SectionLabel(tr('Size', 'Misura')),
            if (type == null)
              SizePicker(
                selected: _size,
                onSelected: (size) => setState(() {
                  _size = size;
                  _dirty = true;
                }),
              )
            else
              Text(type.description, style: const TextStyle(fontSize: 17)),
            if (!entry.hasOwnCode) ...[
              const SizedBox(height: 24),
              SectionLabel(tr('Code', 'Codice')),
              Text(entry.shortCode, style: const TextStyle(fontSize: 17)),
            ],
            if (current != null) ...[
              const SizedBox(height: 24),
              SectionLabel(tr('Content', 'Contenuto')),
              Text(
                current.isInUse ? state.nameOf(current) : tr('Free', 'Libero'),
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _saving ? null : _openContent,
                child: Text(current.isInUse ? tr('Open item', 'Apri articolo') : tr('Add food', 'Metti un alimento')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
