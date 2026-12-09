import '../l10n.dart';
import '../models/container_entry.dart';
import '../models/food.dart';
import 'dates.dart';

enum ExpiryLevel { expired, expiring, ok, unknown }

/// Giorni di conservazione per alimento/stoccaggio/sottovuoto, applicando
/// le personalizzazioni dell'utente. `null` = non adatto o non configurato.
///
/// Senza durate per la zona a zero gradi si usano, per prudenza, quelle del frigorifero.
int? shelfDays(Food? food, StorageMode storage, {required bool vacuum, FoodOverride? override}) {
  if (food == null) return null;
  int? own(StorageMode place) => override?.days(place, vacuum: vacuum) ?? food.shelfLife(place)?.days(vacuum: vacuum);
  return own(storage) ?? switch (storage.fallback) {
    final fallback? => own(fallback),
    null => null,
  };
}

/// La zona a zero gradi usa le durate del frigorifero perché l'alimento non ne ha di proprie.
bool usesFridgeTimes(Food food, {FoodOverride? override}) =>
    [false, true].every((vacuum) =>
        override?.days(StorageMode.zero, vacuum: vacuum) == null && food.shelfLife(StorageMode.zero) == null);

/// Data di scadenza effettiva: quella manuale se presente, altrimenti calcolata.
DateTime? expirationOf(ContainerEntry entry, Food? food, {FoodOverride? override}) {
  if (entry.expirationDate != null) return entry.expirationDate;
  final storedAt = entry.storedAt;
  final days = shelfDays(food, entry.storage, vacuum: entry.vacuum, override: override);
  if (storedAt == null || days == null) return null;
  return addDays(storedAt, days);
}

int? remainingDays(ContainerEntry entry, Food? food, {FoodOverride? override, DateTime? now}) {
  final expiration = expirationOf(entry, food, override: override);
  if (expiration == null) return null;
  return daysBetween(today(now), expiration);
}

/// Soglia "in scadenza": oggi, domani o dopodomani.
const expiringThresholdDays = 2;

ExpiryLevel expiryLevel(int? remaining) {
  if (remaining == null) return ExpiryLevel.unknown;
  if (remaining < 0) return ExpiryLevel.expired;
  if (remaining <= expiringThresholdDays) return ExpiryLevel.expiring;
  return ExpiryLevel.ok;
}

/// Giorni rimanenti in breve: "3 days", "Today", "Expired", "No date".
String remainingLabel(int? remaining) {
  if (remaining == null) return tr('No date', 'Senza data');
  if (remaining < 0) return tr('Expired', 'Scaduto');
  if (remaining == 0) return tr('Today', 'Oggi');
  return dayCount(remaining);
}
