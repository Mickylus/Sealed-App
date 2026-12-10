import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/illustrations.dart';
import '../widgets/visuals.dart';
import 'container_detail_screen.dart';
import 'food_editor_screen.dart';

/// Nuovo articolo: nome libero, articoli recenti e suggerimenti dal catalogo.
class CreateArticleScreen extends StatefulWidget {
  const CreateArticleScreen({super.key, required this.container});

  /// Contenitore libero (o bozza senza codice) a cui assegnare l'articolo.
  final ContainerEntry container;

  @override
  State<CreateArticleScreen> createState() => _CreateArticleScreenState();
}

class _CreateArticleScreenState extends State<CreateArticleScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open(String name, {String? foodId, StorageMode? storage}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ContainerDetailScreen(
        isNew: true,
        entry: widget.container.copyWith(name: trimmed, foodId: foodId, storage: storage),
      ),
    ));
  }

  Future<void> _createFood(String name) async {
    final id = await Navigator.of(context)
        .push(MaterialPageRoute<String>(builder: (_) => FoodEditorScreen(initialName: name)));
    if (id == null || !mounted) return;
    final state = AppScope.read(context);
    final food = state.catalog.byId(id);
    if (food != null) _open(food.name, foodId: id, storage: state.defaultStorage(food));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final query = _controller.text.trim();
    final recents = state.recents.where((r) => r.name.toLowerCase().contains(query.toLowerCase())).toList();
    // Senza ricerca bastano i recenti; il catalogo completo serve solo la prima volta.
    final foods = query.length < 2 && state.recents.isNotEmpty
        ? const <Food>[]
        : query.isEmpty
        ? state.catalog.foods
        : state.catalog.similarTo(query);

    return Scaffold(
      backgroundColor: SealedColors.cream,
      appBar: sealedAppBar(
        title: tr('New item', 'Nuovo articolo'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
              child: Text(tr('Cancel', 'Annulla')),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: SealedColors.background,
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: tr('What are you storing?', 'Cosa conservi?'),
                hintStyle: const TextStyle(fontSize: 20, color: SealedColors.taupe),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: _open,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (recents.isNotEmpty) ...[
                  _Heading(tr('Recent', 'Recenti')),
                  for (final recent in recents)
                    _Suggestion(
                      name: recent.name,
                      leading: const ContainerThumbnail(),
                      onTap: () => _open(
                        recent.name,
                        foodId: recent.foodId,
                        storage: recent.storageId == null ? null : StorageMode.fromId(recent.storageId),
                      ),
                    ),
                ],
                if (foods.isNotEmpty) ...[
                  _Heading(tr('From the catalogue', 'Dal catalogo')),
                  for (final food in foods)
                    _Suggestion(
                      name: food.name,
                      leading: ColoredBox(
                        color: SealedColors.background,
                        child: Center(child: FoodVisual(food: food, custom: state.overrideOf(food.id), size: 38)),
                      ),
                      onTap: () => _open(
                        food.name,
                        foodId: food.id,
                        storage: state.defaultStorage(food),
                      ),
                    ),
                ],
                if (query.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                    child: OutlinedButton.icon(
                      onPressed: () => _createFood(query),
                      icon: const Icon(Icons.add),
                      label: Text(tr('Add to the catalogue', 'Aggiungi al catalogo')),
                    ),
                  ),
              ],
            ),
          ),
          if (query.isNotEmpty) BottomAction(label: tr('Continue', 'Continua'), onPressed: () => _open(query)),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(24, 32, 24, 0), child: SectionLabel(text));
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({required this.name, required this.leading, required this.onTap});

  final String name;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(controlRadius),
                      child: SizedBox.square(dimension: 56, child: leading),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Text(name, style: const TextStyle(fontSize: 17))),
                    const Icon(Icons.chevron_right, color: SealedColors.taupe),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
