import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import '../../lib/data/food_catalog.dart';
import '../../lib/family/family_crypto.dart';
import '../../lib/family/family_data.dart';
import '../../lib/family/family_remote.dart';
import 'src/config.dart';
import 'src/inventory.dart';

const _usage = '''
Usage: sealed-notifier [options]

Sends an e-mail with the Sealed family containers that are expired or expire soon.
Without options it sends nothing when nothing is expiring.

  --test         send the e-mail even when nothing is expiring
  --dry-run      print the e-mail instead of sending it
  --config PATH  configuration file (default ${Config.defaultPath})
  --help         show this text
''';

Future<void> main(List<String> args) async {
  var test = false;
  var dryRun = false;
  String? configPath;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--test':
        test = true;
      case '--dry-run':
        dryRun = true;
      case '--config' when i + 1 < args.length:
        configPath = args[++i];
      case '--help' || '-h':
        stdout.write(_usage);
        return;
      default:
        stderr.write('Unknown option: ${args[i]}\n\n$_usage');
        exitCode = 64;
        return;
    }
  }

  try {
    await _run(Config.load(path: configPath), test: test, dryRun: dryRun);
  } on ConfigException catch (error) {
    stderr.writeln('Configuration error: $error');
    exitCode = 78;
  } on GroupClosedException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  } on MailerException catch (error) {
    stderr.writeln('Could not send the e-mail: ${error.message}');
    for (final problem in error.problems) {
      stderr.writeln('  ${problem.code}: ${problem.msg}');
    }
    stderr.writeln('Check GMAIL_USER and GMAIL_APP_PASSWORD (an app password, not the normal one).');
    exitCode = 1;
  } on Object catch (error) {
    stderr.writeln('Failed: $error');
    exitCode = 1;
  }
  // Le connessioni rimaste aperte terrebbero vivo il processo.
  exit(exitCode);
}

Future<void> _run(Config config, {required bool test, required bool dryRun}) async {
  final invite = FamilyInvite.tryParse(config.invite);
  if (invite == null) {
    throw const ConfigException(
      'SEALED_INVITE is not a valid invitation. In the app open Profile → Family → Share invitation '
      'and copy the whole text, starting with "sealed-family2:".',
    );
  }
  final daysBefore = config.daysBefore;
  final language = useLanguage(config.language);
  await initializeDateFormatting(language.localeName);

  final catalogFile = File(config.catalogPath);
  if (!catalogFile.existsSync()) throw ConfigException('Food catalogue not found: ${catalogFile.path}');
  final catalog = FoodCatalog.parse(await catalogFile.readAsString());

  final url = config.databaseUrl ?? familyDatabaseUrl;
  if (url.isEmpty) throw const ConfigException('FAMILY_DB is empty: family sharing is off.');
  final client = http.Client();
  final FamilyInventory inventory;
  try {
    final keys = await FamilyKeys.derive(invite.secret);
    inventory = await FamilyInventory.download(FirebaseRemote(url, client: client), keys, catalog);
  } finally {
    client.close();
  }
  final items = inventory.expiring(daysBefore: daysBefore);
  final familyName = inventory.familyName.isEmpty ? invite.name : inventory.familyName;
  stdout.writeln('${inventory.containers.where((c) => c.isInUse).length} items in use, '
      '${items.length} expired or expiring within $daysBefore days.');

  if (items.isEmpty && !test) {
    stdout.writeln('Nothing to send.');
    return;
  }
  final digest = Digest.of(items, familyName: familyName, daysBefore: daysBefore);
  final subject = test ? '[Test] ${digest.subject}' : digest.subject;
  if (dryRun) {
    stdout
      ..writeln('To: ${config.recipients.join(', ')}')
      ..writeln('Subject: $subject')
      ..writeln()
      ..write(digest.body);
    return;
  }

  final message = Message()
    ..from = Address(config.gmailUser, 'Sealed')
    ..recipients.addAll(config.recipients)
    ..subject = subject
    ..text = digest.body;
  await send(message, gmail(config.gmailUser, config.gmailPassword));
  stdout.writeln('E-mail sent to ${config.recipients.join(', ')}.');
}
