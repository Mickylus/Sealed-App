import 'package:intl/intl.dart';

import '../l10n.dart';

/// Data locale senza orario. Evita l'errore della versione web che usava
/// `toISOString()` (UTC) e sbagliava giorno vicino alla mezzanotte.
DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

DateTime today([DateTime? now]) => dateOnly(now ?? DateTime.now());

/// Formato di archiviazione `yyyy-MM-dd`, compatibile con i backup web.
String toIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime? parseIsoDate(String? value) {
  if (value == null || value.isEmpty) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (match == null) return null;
  return DateTime(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
}

/// Differenza in giorni di calendario, robusta all'ora legale.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

DateTime addDays(DateTime date, int days) => DateTime(date.year, date.month, date.day + days);

String _format(String pattern, DateTime date) =>
    DateFormat(pattern, appLanguage.locale.toString()).format(date);

/// Es. "7 dic 2026".
String formatMedium(DateTime date) => _format('d MMM yyyy', date);
String formatLong(DateTime date) => _format('d MMMM yyyy', date);

/// "day/days" o "giorno/giorni", senza il numero.
String dayWord(int days) => days.abs() == 1 ? tr('day', 'giorno') : tr('days', 'giorni');

/// Es. "3 days" o "3 giorni".
String dayCount(int days) => '$days ${dayWord(days)}';
