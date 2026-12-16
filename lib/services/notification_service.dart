import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

import 'web_notification_stub.dart'
    if (dart.library.js_interop) 'web_notification_web.dart';

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static Timer? _webStudyTimer;
  static final Set<String> _webNotifiedOccurrences = <String>{};

  static String get webPermission => WebNotificationBridge.permission;

  static Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));

    // flutter_local_notifications não é usado no navegador.
    // No Web, os avisos são exibidos pela API nativa do browser.
    if (kIsWeb) {
      _initialized = true;
      return;
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    const settings = InitializationSettings(android: android, iOS: ios);

    await _plugin.initialize(settings);

    // Solicita permissão no Android 13+
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  /// Solicita a permissão do navegador.
  /// Deve ser chamado diretamente por uma ação do usuário.
  static Future<String> requestWebPermission() async {
    if (!kIsWeb) return 'unsupported';
    return WebNotificationBridge.requestPermission();
  }

  /// Cancela e reagenda os lembretes de estudo.
  /// No Web, inicia o monitoramento enquanto o Alfred estiver aberto.
  static Future<void> rescheduleStudyNotifications() async {
    await init();

    if (kIsWeb) {
      _startWebStudyMonitoring();
      return;
    }

    // Cancela todas as notificações de estudo (IDs no range 10000–19999)
    for (int i = 10000; i < 20000; i++) {
      await _plugin.cancel(i);
    }

    final schedulesBox = Hive.box('alfred_study_schedules');
    final studyTypesBox = Hive.box('alfred_study_types');

    int notifId = 10000;

    for (var key in schedulesBox.keys) {
      final raw = schedulesBox.get(key);
      if (raw == null) continue;
      final sched = Map<String, dynamic>.from(raw as Map);

      final isActive = sched['isActive'] as bool? ?? true;
      if (!isActive) continue;

      final weekdays = (sched['weekdays'] as List?)?.cast<int>() ?? [];
      final hour = sched['timeHour'] as int? ?? 0;
      final minute = sched['timeMinute'] as int? ?? 0;
      final minutesBefore = sched['notifyMinutesBefore'] as int? ?? 15;

      final typeKey = sched['studyTypeKey'];
      final typeRaw = studyTypesBox.get(typeKey);
      final typeName = typeRaw != null
          ? ((typeRaw as Map).cast<String, dynamic>()['name'] as String? ?? 'Estudo')
          : 'Estudo';

      // Notifica X minutos antes
      final notifyHour = (hour * 60 + minute - minutesBefore) ~/ 60;
      final notifyMinute = (hour * 60 + minute - minutesBefore) % 60;
      if (notifyHour < 0) continue; // horário inválido

      for (final weekday in weekdays) {
        // weekday: 1=seg ... 7=dom (padrão Dart)
        final nextDate = _nextWeekday(weekday, notifyHour, notifyMinute);
        if (nextDate == null) continue;

        await _plugin.zonedSchedule(
          notifId++,
          '📚 Sessão de estudo em breve',
          '$typeName começa em $minutesBefore minutos',
          tz.TZDateTime.from(nextDate, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'study_reminders',
              'Lembretes de Estudo',
              channelDescription: 'Notificações de sessões de estudo agendadas',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  static void _startWebStudyMonitoring() {
    if (_webStudyTimer != null) return;

    _checkWebStudySchedules();
    _webStudyTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _checkWebStudySchedules(),
    );
  }

  static void _checkWebStudySchedules() {
    if (!kIsWeb || WebNotificationBridge.permission != 'granted') return;

    final schedulesBox = Hive.box('alfred_study_schedules');
    final studyTypesBox = Hive.box('alfred_study_types');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final key in schedulesBox.keys) {
      final raw = schedulesBox.get(key);
      if (raw is! Map) continue;

      final schedule = Map<String, dynamic>.from(raw);
      if (schedule['isActive'] == false) continue;

      final weekdays = (schedule['weekdays'] as List?)
              ?.map((value) => value is num
                  ? value.toInt()
                  : int.tryParse(value.toString()) ?? 0)
              .toSet() ??
          <int>{};
      if (weekdays.isEmpty) continue;

      final hour = schedule['timeHour'] is num
          ? (schedule['timeHour'] as num).toInt()
          : int.tryParse(schedule['timeHour']?.toString() ?? '') ?? 0;
      final minute = schedule['timeMinute'] is num
          ? (schedule['timeMinute'] as num).toInt()
          : int.tryParse(schedule['timeMinute']?.toString() ?? '') ?? 0;
      final minutesBefore = schedule['notifyMinutesBefore'] is num
          ? (schedule['notifyMinutesBefore'] as num).toInt()
          : int.tryParse(schedule['notifyMinutesBefore']?.toString() ?? '') ?? 15;

      // Considera hoje e amanhã para contemplar lembretes que começam
      // antes da meia-noite para uma sessão marcada no dia seguinte.
      for (var dayOffset = 0; dayOffset <= 1; dayOffset++) {
        final sessionDate = today.add(Duration(days: dayOffset));
        if (!weekdays.contains(sessionDate.weekday)) continue;

        final sessionAt = DateTime(
          sessionDate.year,
          sessionDate.month,
          sessionDate.day,
          hour,
          minute,
        );
        final notifyAt = sessionAt.subtract(Duration(minutes: minutesBefore));
        final elapsed = now.difference(notifyAt);

        if (elapsed.isNegative || elapsed > const Duration(minutes: 2)) {
          continue;
        }

        final dateKey = '${sessionDate.year.toString().padLeft(4, '0')}'
            '${sessionDate.month.toString().padLeft(2, '0')}'
            '${sessionDate.day.toString().padLeft(2, '0')}';
        final occurrenceKey = '${key}_$dateKey';
        if (!_webNotifiedOccurrences.add(occurrenceKey)) continue;

        final typeKey = schedule['studyTypeKey'];
        final typeRaw = studyTypesBox.get(typeKey);
        final typeName = typeRaw is Map
            ? (typeRaw['name']?.toString() ?? 'Estudo')
            : 'Estudo';

        WebNotificationBridge.show(
          '📚 Sessão de estudo em breve',
          '$typeName começa em $minutesBefore minutos',
        );
      }
    }
  }

  static DateTime? _nextWeekday(int weekday, int hour, int minute) {
    final now = DateTime.now();
    int daysUntil = (weekday - now.weekday) % 7;
    if (daysUntil == 0) {
      final todayTime = DateTime(now.year, now.month, now.day, hour, minute);
      if (todayTime.isBefore(now)) daysUntil = 7;
    }
    final target = now.add(Duration(days: daysUntil));
    return DateTime(target.year, target.month, target.day, hour, minute);
  }
}
