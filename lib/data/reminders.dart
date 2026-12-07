import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n.dart';
import '../logic/dates.dart';
import '../state/app_state.dart';

class Reminder {
  const Reminder({required this.id, required this.when, required this.title, required this.body});

  final int id;
  final DateTime when;
  final String title;
  final String body;
}

/// Promemoria futuri per gli articoli in uso: uno in anticipo e uno il giorno
/// della scadenza, all'ora scelta nelle impostazioni.
List<Reminder> planReminders(AppState state, {DateTime? now}) {
  final profile = state.profile;
  if (!profile.notifications) return const [];
  final current = now ?? DateTime.now();
  final reminders = <Reminder>[];
  for (final entry in state.activeContainers) {
    final expiration = state.expirationFor(entry);
    if (expiration == null) continue;
    for (final (slot, before) in {profile.notifyDaysBefore, 0}.indexed) {
      final day = addDays(expiration, -before);
      final when = DateTime(day.year, day.month, day.day, profile.notifyHour);
      if (!when.isAfter(current)) continue;
      final due = switch (before) {
        0 => tr('expires today', 'scade oggi'),
        1 => tr('expires tomorrow', 'scade domani'),
        _ => tr('expires in $before days', 'scade tra $before giorni'),
      };
      reminders.add(Reminder(
        id: entry.id * 2 + slot,
        when: when,
        title: '${state.nameOf(entry)} $due',
        body: '${entry.storage.label} · ${entry.containerLabel}',
      ));
    }
  }
  reminders.sort((a, b) => a.when.compareTo(b.when));
  // Android accetta al massimo 500 allarmi, iOS 64 notifiche programmate.
  return reminders.take(60).toList();
}

/// Tiene le notifiche del telefono allineate all'inventario.
class ReminderScheduler {
  ReminderScheduler(this._state);

  final AppState _state;
  final _plugin = FlutterLocalNotificationsPlugin();
  Timer? _debounce;
  Future<void> _queue = Future.value();

  static bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static NotificationDetails get _details => NotificationDetails(
    android: AndroidNotificationDetails(
      'scadenze',
      tr('Expiry dates', 'Scadenze'),
      channelDescription: tr('Reminders for food about to expire', 'Promemoria degli alimenti in scadenza'),
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: const DarwinNotificationDetails(),
  );

  Future<void> start() async {
    if (!supported) return;
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_sealed'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));
    _state.addListener(_changed);
    _changed();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _queue = _queue.then((_) => _sync()).catchError((Object error) {
        debugPrint('Promemoria non programmati: $error');
      });
    });
  }

  Future<void> _sync() async {
    await _plugin.cancelAllPendingNotifications();
    for (final r in planReminders(_state)) {
      await _plugin.zonedSchedule(
        r.id,
        r.title,
        r.body,
        // L'istante è assoluto: il fuso serve solo a trasportarlo.
        tz.TZDateTime.from(r.when, tz.UTC),
        _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// Chiede il permesso di sistema; `false` se viene negato.
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    final plugin = FlutterLocalNotificationsPlugin();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await plugin
              .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, badge: true, sound: true) ??
        false;
  }
}
