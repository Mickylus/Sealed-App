import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// Scelta della misura di un contenitore.
class SizePicker extends StatelessWidget {
  const SizePicker({super.key, required this.selected, required this.onSelected});

  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (index, size) in const ['S', 'M', 'L', 'XL'].indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(child: _SizeOption(size: size, selected: selected == size, onTap: () => onSelected(size))),
          ],
        ],
      );
}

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
