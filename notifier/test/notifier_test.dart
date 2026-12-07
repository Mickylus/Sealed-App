import 'dart:convert';
import 'dart:io';

import 'package:intl/date_symbol_data_local.dart';
import 'package:test/test.dart';

import '../../lib/data/food_catalog.dart';
import '../../lib/family/family_crypto.dart';
import '../../lib/family/family_data.dart';
import '../../lib/family/family_remote.dart';
import '../../lib/l10n.dart';
import '../../lib/models/container_entry.dart';
import '../../lib/models/food.dart';
import '../bin/src/config.dart';
import '../bin/src/inventory.dart';

/// Database finto: gli articoli sono cifrati come li cifra l'app.
class FakeRemote implements FamilyRemote {
  FakeRemote(this.items_, {this.open = true});

  final Map<String, String> items_;
  final bool open;
  int writes = 0;

  @override
  Future<FamilyMeta?> meta(String group) async => (open: open, rev: 'r1');

  @override
  Future<Map<String, String>> items(String group) async => items_;

  @override
  Future<String?> photo(String group, String id) async => null;

  @override
  Future<void> patch(String group, Map<String, Object?> values) async => writes++;
}

/// Stesso formato di `FamilySync._upload`.
Future<Map<String, String>> encryptRecords(FamilyKeys keys, Map<String, Object?> records) async {
  final result = <String, String>{};
  for (final MapEntry(:key, :value) in records.entries) {
    final name = await keys.remoteName(key);
    final body = jsonEncode({'k': key, 'm': 1, 'b': 'phone', 'c': value == null ? null : jsonEncode(value)});
    result[name] = await keys.encrypt(utf8.encode(body), name);
  }
  return result;
}

Map<String, dynamic> container(
  String code, {
  String? name,
  String? foodId,
  StorageMode storage = StorageMode.fridge,
  DateTime? storedAt,
  DateTime? expirationDate,
  ContainerStatus status = ContainerStatus.active,
}) =>
    ContainerEntry(
      id: 7,
      code: code,
      scannedAt: DateTime(2026, 12, 1),
      name: name,
      foodId: foodId,
      storage: storage,
      storedAt: storedAt,
      expirationDate: expirationDate,
      status: status,
    ).toJson()
      ..remove('id');

void main() {
  final seed = FoodCatalog.parse(File('../assets/food.seed.json').readAsStringSync());
  const beef = 'manzo-vitello-bistecca-spezzatino'; // frigo 6/15, freezer 180/270
  final now = DateTime(2026, 12, 10, 8);

  setUpAll(() => initializeDateFormatting());
  setUp(() => useLanguage('it'));

  group('FamilyInventory', () {
    late FamilyKeys keys;
    late FamilyInvite invite;

    setUp(() async {
      invite = FamilyInvite('Casa', randomToken(32));
      keys = await FamilyKeys.derive(invite.secret);
    });

    test('decrypts the shared containers and lists what expires soon', () async {
      final remote = FakeRemote(await encryptRecords(keys, {
        'i:name': {'name': 'Casa Rossi'},
        'm:abc': {'name': 'Anna'},
        // Scade il 12/12 per data impostata a mano: tra 2 giorni.
        'c:31ZD': container('31ZD', name: 'Lasagne', expirationDate: DateTime(2026, 12, 12)),
        // Manzo sottovuoto in frigo dal 25/11: 15 giorni, scade oggi.
        'c:0KDV': container('0KDV', foodId: beef, storedAt: DateTime(2026, 11, 25)),
        // Scaduto ieri.
        'c:23KQ': container('23KQ', name: 'Ragù', expirationDate: DateTime(2026, 12, 9)),
        // Ancora lontano.
        'c:40KW': container('40KW', name: 'Brodo', expirationDate: DateTime(2026, 12, 20)),
        // Già mangiato.
        'c:17F9': container('17F9', name: 'Pesto', expirationDate: DateTime(2026, 12, 1), status: ContainerStatus.consumed),
        // Eliminato da un telefono.
        'c:1DHZ': null,
      }));

      final inventory = await FamilyInventory.download(remote, keys, seed);
      expect(inventory.familyName, 'Casa Rossi');
      expect(inventory.containers, hasLength(5));

      final items = inventory.expiring(daysBefore: 2, now: now);
      expect([for (final i in items) (i.name, i.remaining)], [
        ('Ragù', -1),
        ('Bistecche e spezzatino di manzo/vitello', 0),
        ('Lasagne', 2),
      ]);
      expect(remote.writes, 0, reason: 'the notifier only reads');
    });

    test('applies the family overrides and custom foods', () async {
      final remote = FakeRemote(await encryptRecords(keys, {
        'o:$beef': const FoodOverride(fridgeVacuumDays: 20).toJson(),
        'f:custom:abc': Food.custom(id: 'custom:abc', name: 'Sugo della nonna').toJson(),
        'o:custom:abc': const FoodOverride(fridgeVacuumDays: 3).toJson(),
        'c:0KDV': container('0KDV', foodId: beef, storedAt: DateTime(2026, 11, 25)),
        'c:31ZD': container('31ZD', foodId: 'custom:abc', storedAt: DateTime(2026, 12, 8)),
      }));

      final items = (await FamilyInventory.download(remote, keys, seed)).expiring(daysBefore: 2, now: now);
      expect([for (final i in items) (i.name, i.remaining)], [('Sugo della nonna', 1)]);
    });

    test('ignores data encrypted with another key', () async {
      final other = await FamilyKeys.derive(randomToken(32));
      final remote = FakeRemote(await encryptRecords(other, {
        'c:31ZD': container('31ZD', name: 'Lasagne', expirationDate: DateTime(2026, 12, 10)),
      }));
      expect((await FamilyInventory.download(remote, keys, seed)).containers, isEmpty);
    });

    test('fails when the group was closed', () async {
      expect(
        FamilyInventory.download(FakeRemote({}, open: false), keys, seed),
        throwsA(isA<GroupClosedException>()),
      );
    });
  });

  group('Digest', () {
    ExpiringItem item(String name, int remaining) => ExpiringItem(
          name: name,
          expiration: DateTime(2026, 12, 10 + remaining),
          remaining: remaining,
          storage: StorageMode.fridge,
          container: 'S-31ZD Scatola',
        );

    test('Italian text', () {
      final digest = Digest.of(
        [item('Ragù', -3), item('Manzo', 0), item('Lasagne', 1), item('Brodo', 2)],
        familyName: 'Casa',
        daysBefore: 2,
      );
      expect(digest.subject, 'Sealed: 1 scaduto, 3 in scadenza');
      expect(digest.body, contains('Sealed · Casa'));
      expect(digest.body, contains('• Manzo: scade oggi (10 dic 2026)\n  Frigorifero · S-31ZD Scatola'));
      expect(digest.body, contains('• Lasagne: scade domani'));
      expect(digest.body, contains('• Brodo: scade tra 2 giorni'));
      expect(digest.body, contains('• Ragù: scaduto da 3 giorni (7 dic 2026)'));
      expect(digest.body.indexOf('Lasagne'), lessThan(digest.body.indexOf('Ragù')), reason: 'expiring first');
    });

    test('English text and empty list', () {
      useLanguage('en');
      expect(Digest.of([item('Stew', -1)], familyName: '', daysBefore: 2).body, contains('• Stew: expired yesterday'));
      final empty = Digest.of([], familyName: '', daysBefore: 2);
      expect(empty.subject, 'Sealed: nothing expiring');
      expect(empty.body, contains('Nothing expires in the next 2 days.'));
      expect(appLanguage, AppLanguage.en);
    });
  });

  group('Config', () {
    test('reads the file and lets the environment override it', () {
      final dir = Directory.systemTemp.createTempSync('sealed');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/sealed.env')
        ..writeAsStringSync('''
# commento
SEALED_INVITE=sealed-family2:abc
GMAIL_USER=me@example.com
GMAIL_APP_PASSWORD="abcd efgh ijkl mnop"
MAIL_TO=
DAYS_BEFORE=3
''');
      final config = Config.load(path: file.path, environment: {'LANGUAGE': 'en', 'PATH': '/bin'});
      expect(config.invite, 'sealed-family2:abc');
      expect(config.gmailPassword, 'abcdefghijklmnop');
      expect(config.recipients, ['me@example.com']);
      expect(config.daysBefore, 3);
      expect(config.language, 'en');
    });

    test('several recipients and errors', () {
      final config = Config({'GMAIL_USER': 'me@example.com', 'MAIL_TO': 'a@example.com, b@example.com', 'DAYS_BEFORE': 'x'});
      expect(config.recipients, ['a@example.com', 'b@example.com']);
      expect(() => config.daysBefore, throwsA(isA<ConfigException>()));
      expect(() => config.invite, throwsA(isA<ConfigException>()));
      expect(() => Config.load(path: '/nonexistent/sealed.env'), throwsA(isA<ConfigException>()));
    });
  });
}
