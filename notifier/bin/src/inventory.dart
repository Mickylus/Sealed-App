import 'dart:convert';

// Lo stesso codice dell'app: cifratura, formato dei dati e calcolo delle
// scadenze restano allineati con quello che vedono i telefoni.
import '../../../lib/data/food_catalog.dart';
import '../../../lib/family/family_crypto.dart';
import '../../../lib/family/family_remote.dart';
import '../../../lib/l10n.dart';
import '../../../lib/logic/dates.dart';
import '../../../lib/logic/expiry.dart';
import '../../../lib/models/container_entry.dart';
import '../../../lib/models/food.dart';

/// L'invito non porta più a un gruppo aperto: il codice è stato rinnovato.
class GroupClosedException implements Exception {
  const GroupClosedException();

  @override
  String toString() => 'The family group is closed: the invitation was renewed. '
      'Share the new invitation from the app and update SEALED_INVITE.';
}

/// Contenitori condivisi dalla famiglia, decifrati.
class FamilyInventory {
  FamilyInventory({
    required this.familyName,
    required this.catalog,
    required this.containers,
    required this.overrides,
  });

  final String familyName;
  final FoodCatalog catalog;
  final List<ContainerEntry> containers;
  final Map<String, FoodOverride> overrides;

  /// Scarica e decifra i dati del gruppo. Legge soltanto: non scrive nulla
  /// e non compare fra i membri della famiglia.
  static Future<FamilyInventory> download(FamilyRemote remote, FamilyKeys keys, FoodCatalog seed) async {
    final meta = await remote.meta(keys.groupId);
    if (meta == null || !meta.open) throw const GroupClosedException();

    final contents = <String, Map<String, dynamic>>{};
    for (final MapEntry(key: name, :value) in (await remote.items(keys.groupId)).entries) {
      final bytes = await keys.decrypt(value, name);
      if (bytes == null) continue;
      try {
        final record = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        final content = record['c'] as String?;
        // `null` è un dato eliminato.
        if (content != null) contents[record['k'] as String] = jsonDecode(content) as Map<String, dynamic>;
      } on Object {
        continue; // Dato scritto da una versione dell'app che non si capisce: si salta.
      }
    }

    var familyName = '';
    final containers = <ContainerEntry>[];
    final overrides = <String, FoodOverride>{};
    final customFoods = <Food>[];
    for (final MapEntry(:key, value: json) in contents.entries) {
      final id = key.length > 2 ? key.substring(2) : '';
      try {
        switch (key.substring(0, key.length - id.length)) {
          case 'i:' when id == 'name':
            familyName = json['name'] as String? ?? '';
          case 'c:':
            containers.add(ContainerEntry.fromJson(json));
          case 'o:':
            overrides[id] = FoodOverride.fromJson(json);
          case 'f:':
            customFoods.add(Food.fromJson(json));
        }
      } on Object {
        continue;
      }
    }
    return FamilyInventory(
      familyName: familyName,
      catalog: customFoods.isEmpty ? seed : seed.withFoods(customFoods),
      containers: containers,
      overrides: overrides,
    );
  }

  /// Articoli in uso scaduti o che scadono entro [daysBefore] giorni, dal più urgente.
  List<ExpiringItem> expiring({required int daysBefore, DateTime? now}) {
    final items = <ExpiringItem>[];
    for (final entry in containers.where((c) => c.isInUse)) {
      final food = catalog.byId(entry.foodId);
      final expiration = expirationOf(entry, food, override: entry.foodId == null ? null : overrides[entry.foodId]);
      if (expiration == null) continue;
      final remaining = daysBetween(today(now), expiration);
      if (remaining > daysBefore) continue;
      items.add(ExpiringItem(
        name: entry.name ?? food?.name ?? tr('Unnamed item', 'Articolo senza nome'),
        expiration: expiration,
        remaining: remaining,
        storage: entry.storage,
        container: entry.containerLabel,
      ));
    }
    items.sort((a, b) => a.remaining != b.remaining ? a.remaining.compareTo(b.remaining) : a.name.compareTo(b.name));
    return items;
  }
}

class ExpiringItem {
  const ExpiringItem({
    required this.name,
    required this.expiration,
    required this.remaining,
    required this.storage,
    required this.container,
  });

  final String name;
  final DateTime expiration;

  /// Giorni alla scadenza: negativo se è già scaduto.
  final int remaining;
  final StorageMode storage;
  final String container;
}

/// Testo dell'e-mail.
class Digest {
  const Digest(this.subject, this.body);

  final String subject;
  final String body;

  factory Digest.of(List<ExpiringItem> items, {required String familyName, required int daysBefore}) {
    final expired = items.where((i) => i.remaining < 0).toList();
    final soon = items.where((i) => i.remaining >= 0).toList();

    final parts = [
      if (expired.isNotEmpty) tr('${expired.length} expired', '${expired.length} scadut${expired.length == 1 ? 'o' : 'i'}'),
      if (soon.isNotEmpty) tr('${soon.length} expiring soon', '${soon.length} in scadenza'),
    ];
    final subject = parts.isEmpty
        ? tr('Sealed: nothing expiring', 'Sealed: niente in scadenza')
        : 'Sealed: ${parts.join(', ')}';

    String line(ExpiringItem item) =>
        '• ${item.name}: ${_when(item)} (${formatMedium(item.expiration)})\n'
        '  ${item.storage.label} · ${item.container}';

    final body = StringBuffer()
      ..writeln(familyName.isEmpty ? 'Sealed' : 'Sealed · $familyName')
      ..writeln();
    if (items.isEmpty) {
      body.writeln(tr(
        'Nothing expires in the next ${dayCount(daysBefore)}.',
        'Non scade niente nei prossimi ${dayCount(daysBefore)}.',
      ));
    }
    if (soon.isNotEmpty) {
      body.writeln(tr('Use these first', 'Da usare per primi'));
      soon.map(line).forEach(body.writeln);
      body.writeln();
    }
    if (expired.isNotEmpty) {
      body.writeln(tr('Expired', 'Scaduti'));
      expired.map(line).forEach(body.writeln);
      body
        ..writeln()
        ..writeln(tr(
          'Check them before eating, and mark them as eaten or thrown away in the app.',
          'Controllali prima di mangiarli e segnali come mangiati o buttati nell\'app.',
        ));
    }
    body
      ..writeln()
      ..writeln(tr(
        'Storage times are indicative: always check food before eating it.',
        'Le durate sono indicative: controlla sempre il cibo prima di mangiarlo.',
      ));
    return Digest(subject, body.toString());
  }

  static String _when(ExpiringItem item) => switch (item.remaining) {
        < -1 => tr('expired ${dayCount(-item.remaining)} ago', 'scaduto da ${dayCount(-item.remaining)}'),
        -1 => tr('expired yesterday', 'scaduto ieri'),
        0 => tr('expires today', 'scade oggi'),
        1 => tr('expires tomorrow', 'scade domani'),
        final days => tr('expires in ${dayCount(days)}', 'scade tra ${dayCount(days)}'),
      };
}

/// Imposta lingua e formati delle date per [language] ("it" o "en").
AppLanguage useLanguage(String language) => appLanguage = AppLanguage.fromId(language.trim().toLowerCase());
