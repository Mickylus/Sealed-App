import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic/dates.dart';
import '../logic/expiry.dart';
import '../theme.dart';

/// Foglio per impostare la scadenza a mano: un giorno alla volta, con durate
/// già pronte o dal calendario. Restituisce la data scelta.
Future<DateTime?> showExpirySheet(BuildContext context, {required int initialDays, int maxDays = 365}) =>
    showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ExpirySheet(initialDays: initialDays.clamp(0, maxDays), maxDays: maxDays),
    );

class _ExpirySheet extends StatefulWidget {
  const _ExpirySheet({required this.initialDays, required this.maxDays});

  final int initialDays;
  final int maxDays;

  @override
  State<_ExpirySheet> createState() => _ExpirySheetState();
}

class _ExpirySheetState extends State<_ExpirySheet> {
  late int _days = widget.initialDays;

  DateTime get _date => addDays(today(), _days);

  void _set(int days) => setState(() => _days = math.max(0, math.min(days, widget.maxDays)));

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today(),
      lastDate: addDays(today(), widget.maxDays),
    );
    if (picked != null && mounted) _set(daysBetween(today(), picked));
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      (3, dayCount(3)),
      (7, tr('1 week', '1 settimana')),
      (14, tr('2 weeks', '2 settimane')),
      (30, tr('1 month', '1 mese')),
      (90, tr('3 months', '3 mesi')),
      (180, tr('6 months', '6 mesi')),
    ];
    Widget step(IconData icon, String tooltip, int change) => IconButton.filled(
          tooltip: tooltip,
          icon: Icon(icon),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(56),
            backgroundColor: SealedColors.background,
            foregroundColor: SealedColors.ink,
          ),
          onPressed: () => _set(_days + change),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionLabel(tr('How long will it keep?', 'Quanto si conserva?'), bottom: 20),
            Row(
              children: [
                step(Icons.remove, tr('One day less', 'Un giorno in meno'), -1),
                Expanded(
                  child: Text(
                    remainingLabel(_days),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: SealedColors.accent, fontSize: 34, fontWeight: FontWeight.w600),
                  ),
                ),
                step(Icons.add, tr('One day more', 'Un giorno in più'), 1),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (days, label) in presets)
                  ChoiceChip(
                    label: Text(label),
                    selected: _days == days,
                    showCheckmark: false,
                    shape: const StadiumBorder(),
                    selectedColor: SealedColors.ink,
                    labelStyle: TextStyle(color: _days == days ? SealedColors.cream : SealedColors.ink),
                    onSelected: (_) => _set(days),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(formatMedium(_date)),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, _date),
              child: Text(tr('Set date', 'Imposta la data')),
            ),
          ],
        ),
      ),
    );
  }
}
