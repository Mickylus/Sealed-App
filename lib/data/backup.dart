import 'dart:convert';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../logic/dates.dart';
import '../platform/platform.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

Future<void> exportBackup(BuildContext context, AppState state) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final name = 'sealed-backup-${toIsoDate(today())}.json';
    final bytes = utf8.encode(await state.exportBackup());
    var outcome = await saveBackupFile(name, bytes);
    if (outcome == SaveOutcome.needsTap) {
      // Con molte foto la preparazione dura più del tempo concesso dal browser.
      if (!context.mounted) return;
      final save = await confirm(
        context,
        title: tr('Your file is ready', 'Il file è pronto'),
        message: tr('Choose where to save it or who to send it to.', 'Scegli dove salvarlo o a chi inviarlo.'),
        action: tr('Continue', 'Continua'),
      );
      if (!save) return;
      outcome = await saveBackupFile(name, bytes);
    }
    if (outcome == SaveOutcome.saved) {
      messenger.showSnackBar(SnackBar(content: Text(tr('Data exported.', 'Dati esportati.'))));
    }
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Could not export the data: $error', 'Impossibile esportare i dati: $error'))),
    );
  }
}

Future<void> importBackup(BuildContext context, AppState state) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final content = await pickBackupText();
    if (content == null) return;
    final count = await state.importBackup(content);
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Containers imported: $count.', 'Contenitori importati: $count.'))),
    );
  } on FormatException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Could not import the data: $error', 'Impossibile importare i dati: $error'))),
    );
  }
}
