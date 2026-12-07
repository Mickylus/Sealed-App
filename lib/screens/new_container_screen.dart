import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'create_article_screen.dart';

/// Contenitore con codice non presente nel catalogo: chiede la taglia.
class NewContainerScreen extends StatefulWidget {
  const NewContainerScreen({super.key, required this.containerId});

  final int containerId;

  @override
  State<NewContainerScreen> createState() => _NewContainerScreenState();
}

class _NewContainerScreenState extends State<NewContainerScreen> {
  String _size = 'L';

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final state = AppScope.read(context);
    await state.update(widget.containerId, (c) => c.copyWith(size: _size));
    final entry = state.byId(widget.containerId);
    if (entry == null) return;
    navigator.pushReplacement(MaterialPageRoute(
      builder: (_) => CreateArticleScreen(container: entry),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final entry = AppScope.of(context).byId(widget.containerId);
    if (entry == null) return Scaffold(body: Center(child: Text(tr('Container not found.', 'Contenitore non trovato.'))));
    return Scaffold(
      appBar: sealedAppBar(title: tr('New container', 'Nuovo contenitore')),
      bottomNavigationBar: BottomAction(label: tr('Continue', 'Continua'), onPressed: _save),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(tr('What size is it?', 'Che misura ha?'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(
            tr('This code is new to the app. Choose a size to add the container.',
                'L\'app non conosce questo codice. Scegli la misura per aggiungere il contenitore.'),
            style: const TextStyle(color: SealedColors.muted),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              for (final (index, size) in ['S', 'M', 'L', 'XL'].indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(child: _SizeOption(size: size, selected: _size == size, onTap: () => setState(() => _size = size))),
              ],
            ],
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 0,
            color: SealedColors.cream,
            child: Column(
              children: [
                ListTile(title: Text(tr('Container code', 'Codice contenitore')), trailing: Text(entry.shortCode, style: _bold)),
                ListTile(title: Text(tr('Size', 'Misura')), trailing: Text(_size, style: _bold)),
                ListTile(
                  title: Text(tr('QR text', 'Testo del QR')),
                  subtitle: Text(entry.code, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

const _bold = TextStyle(fontWeight: FontWeight.w600, fontSize: 16);

class _SizeOption extends StatelessWidget {
  const _SizeOption({required this.size, required this.selected, required this.onTap});

  final String size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final box = switch (size) { 'S' => 22.0, 'M' => 30.0, 'L' => 38.0, _ => 46.0 };
    return Semantics(
      selected: selected,
      button: true,
      label: tr('Size $size', 'Misura $size'),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 100,
          decoration: BoxDecoration(
            color: SealedColors.cream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? SealedColors.accent : SealedColors.line, width: 2),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: box,
                height: box * 0.75,
                decoration: BoxDecoration(
                  border: Border.all(color: selected ? SealedColors.accent : SealedColors.muted, width: 2),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              const SizedBox(height: 8),
              Text(size, style: TextStyle(fontWeight: FontWeight.w600, color: selected ? SealedColors.accent : SealedColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}
