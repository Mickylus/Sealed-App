import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Freccia tonda per tornare indietro.
class BackCircle extends StatelessWidget {
  const BackCircle({super.key, this.onDark = false});

  /// Versione traslucida per stare sopra a una foto o alla fotocamera.
  final bool onDark;

  @override
  Widget build(BuildContext context) => Center(
        widthFactor: 1,
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: IconButton(
            tooltip: tr('Back', 'Indietro'),
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(44),
              foregroundColor: onDark ? SealedColors.cream : SealedColors.ink,
              backgroundColor: onDark ? SealedColors.ink.withValues(alpha: 0.5) : SealedColors.cream,
            ),
          ),
        ),
      );
}

/// Pulsante tondo in alto a destra (fotocamera, torcia).
class RoundAction extends StatelessWidget {
  const RoundAction({super.key, required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final background = SealedColors.ink.withValues(alpha: 0.5);
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(44),
          foregroundColor: SealedColors.cream,
          disabledForegroundColor: SealedColors.taupe,
          backgroundColor: background,
          disabledBackgroundColor: background,
        ),
      ),
    );
  }
}

const backCircleWidth = 68.0;

AppBar sealedAppBar({String? title, List<Widget>? actions}) => AppBar(
      automaticallyImplyLeading: false,
      leadingWidth: backCircleWidth,
      leading: const BackCircle(),
      title: title == null ? null : Text(title),
      actions: actions,
    );

/// Barra fissa in basso con l'azione principale.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: SealedColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(cardRadius)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            child: FilledButton(onPressed: onPressed, child: Text(label)),
          ),
        ),
      );
}

/// Riga di menu con icona e freccia.
class MenuRow extends StatelessWidget {
  const MenuRow({super.key, this.icon, required this.label, this.value, this.onTap, this.trailing});

  final IconData? icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  /// Sostituisce la freccia.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
        color: SealedColors.cream,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 24, color: SealedColors.accent), const SizedBox(width: 16)],
                Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
                if (value != null) Text(value!, style: const TextStyle(fontSize: 17, color: SealedColors.muted)),
                if (trailing != null)
                  trailing!
                else if (onTap != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.chevron_right, color: SealedColors.taupe),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// Titolo di gruppo seguito dalle sue righe, raccolte in una scheda.
class MenuGroup extends StatelessWidget {
  const MenuGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.only(left: 4), child: SectionLabel(title, bottom: 10)),
            ClipRRect(
              borderRadius: BorderRadius.circular(cardRadius),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, child) in children.indexed) ...[if (index > 0) const Divider(), child],
                ],
              ),
            ),
          ],
        ),
      );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: SealedColors.ink),
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancel', 'Annulla')),
          ),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Chiede una riga di testo; `null` se si annulla.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String? helper,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(title: title, initial: initial, hint: hint, helper: helper),
    );

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.initial, this.hint, this.helper});

  final String title;
  final String initial;
  final String? hint;
  final String? helper;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: widget.hint, helperText: widget.helper),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: SealedColors.ink),
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancel', 'Annulla')),
          ),
          TextButton(onPressed: () => Navigator.pop(context, _controller.text.trim()), child: Text(tr('Confirm', 'Conferma'))),
        ],
      );
}
