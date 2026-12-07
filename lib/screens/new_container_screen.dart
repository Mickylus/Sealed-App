import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state/app_scope.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/size_picker.dart';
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
          SizePicker(selected: _size, onSelected: (size) => setState(() => _size = size)),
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
