import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/memory.dart';

class NotifPrefs {
  const NotifPrefs({
    required this.enabled,
    required this.weekday,
    required this.hour,
    required this.minute,
  });

  final bool enabled;
  final int weekday; // 0 = todos los días, 1 = lunes … 7 = domingo
  final int hour;
  final int minute;
}

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();

  static const _channelId = 'saurio_recordatorios';
  static const _channelName = 'Recordatorios de Saurio';
  static const _notifId = 42;

  static const _kEnabled = 'notif_enabled';
  static const _kWeekday = 'notif_weekday';
  static const _kHour = 'notif_hour';
  static const _kMinute = 'notif_minute';

  static const _messages = [
    'Saurio guardó un ratito para ti. 🎄',
    'Saurio pregunta: ¿qué pasó esta semana?',
    'Hay espacio en el árbol para un recuerdo nuevo.',
    'Las esferas se ven mejor cuando se les visita.',
    'Un momento pequeño también merece una esfera.',
    'Saurio está aquí, esperándote con calma.',
  ];

  static const _tzChannel = MethodChannel('saurio/timezone');

  Future<void> init() async {
    tz.initializeTimeZones();
    try {
      final zoneName =
          await _tzChannel.invokeMethod<String>('getLocalTimezone') ?? 'UTC';
      tz.setLocalLocation(tz.getLocation(zoneName));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('UTC'));
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_saurio'),
    );
    await _plugin.initialize(settings);
  }

  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  Future<NotifPrefs> loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    return NotifPrefs(
      enabled: prefs.getBool(_kEnabled) ?? false,
      weekday: prefs.getInt(_kWeekday) ?? 0,
      hour: prefs.getInt(_kHour) ?? 20,
      minute: prefs.getInt(_kMinute) ?? 0,
    );
  }

  Future<void> saveAndSchedule(NotifPrefs notifPrefs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, notifPrefs.enabled);
    await prefs.setInt(_kWeekday, notifPrefs.weekday);
    await prefs.setInt(_kHour, notifPrefs.hour);
    await prefs.setInt(_kMinute, notifPrefs.minute);

    await _plugin.cancel(_notifId);
    if (!notifPrefs.enabled) return;
    // En diciembre mandan los avisos del diciembre mágico; vuelven en enero.
    if (DateTime.now().month == 12) return;

    final time = TimeOfDay(hour: notifPrefs.hour, minute: notifPrefs.minute);
    if (notifPrefs.weekday == 0) {
      await _scheduleDaily(time);
    } else {
      await _scheduleWeekly(notifPrefs.weekday, time);
    }
  }

  Future<void> _scheduleDaily(TimeOfDay time) async {
    await _plugin.zonedSchedule(
      _notifId,
      'Saurio te espera 🌿',
      _randomMessage(),
      _nextDaily(time),
      _details(),
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> _scheduleWeekly(int weekday, TimeOfDay time) async {
    await _plugin.zonedSchedule(
      _notifId,
      'Saurio te espera 🌿',
      _randomMessage(),
      _nextWeekly(weekday, time),
      _details(),
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  static NotificationDetails _details() => const NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription:
          'Recordatorios amables para visitar el árbol de recuerdos',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  static tz.TZDateTime _nextDaily(TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static tz.TZDateTime _nextWeekly(int weekday, TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    while (scheduled.weekday != weekday || scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static String _randomMessage() =>
      _messages[Random().nextInt(_messages.length)];

  // ── Diciembre mágico ──────────────────────────────────────────────────────

  static const _decChannelId = 'saurio_diciembre';
  static const _decChannelName = 'Diciembre mágico';
  static const _kDecPermissionAsked = 'dec_notif_permission_asked';

  // Ids fijos por día: 1201–1231 buenos días, 2201–2231 buenas noches.
  static int _morningId(int day) => 1200 + day;
  static int _nightId(int day) => 2200 + day;

  /// Se llama cada vez que se abre la app. Reprograma los avisos desde mañana
  /// hasta el 31 con la cantidad de recuerdos que sale cada día. Los de hoy no
  /// se programan: si la app se está abriendo, ya entró hoy (así el de las
  /// 21:00 llega solo los días que no entra, sin nada en segundo plano).
  Future<void> syncDecember(List<Memory> memories) async {
    try {
      await _syncDecember(memories);
    } catch (_) {
      // Los avisos nunca deben romper la app.
    }
  }

  Future<void> _syncDecember(List<Memory> memories) async {
    for (var day = 1; day <= 31; day++) {
      await _plugin.cancel(_morningId(day));
      await _plugin.cancel(_nightId(day));
    }

    final now = tz.TZDateTime.now(tz.local);
    if (now.month != 11 && now.month != 12) {
      // Fuera de diciembre vuelven los recordatorios de Ajustes.
      final prefs = await loadPrefs();
      if (prefs.enabled) {
        await saveAndSchedule(prefs);
      }
      return;
    }
    if (now.month == 12) {
      await _plugin.cancel(_notifId);
    }

    final firstDay = now.month == 11 ? 1 : now.day + 1;
    for (var day = firstDay; day <= 31; day++) {
      // Los guardados en diciembre no salen en su día: salen todos el 31.
      bool savedInDecember(Memory m) =>
          m.date.year == now.year && m.date.month == 12;
      final count = memories
          .where(
            (memory) =>
                !memory.isCapsule &&
                (day == 31
                    ? memory.date.day == 31 || savedInDecember(memory)
                    : memory.date.day == day && !savedInDecember(memory)),
          )
          .length;
      final capsules = memories.where((memory) {
        final unlock = memory.unlockAt;
        return unlock != null && unlock.month == 12 && unlock.day == day;
      }).length;

      final morning = _morningText(day, count, capsules);
      await _scheduleAt(
        _morningId(day),
        tz.TZDateTime(tz.local, now.year, 12, day, 8),
        morning.$1,
        morning.$2,
      );
      final night = _nightText(day, count + capsules);
      await _scheduleAt(
        _nightId(day),
        tz.TZDateTime(tz.local, now.year, 12, day, 21),
        night.$1,
        night.$2,
      );
    }
  }

  /// Pide el permiso de notificaciones una sola vez en diciembre (Android 13+
  /// no las muestra sin él). Si ya lo tiene, Android no muestra nada.
  Future<void> askDecemberPermissionOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kDecPermissionAsked) ?? false) {
      return;
    }
    await prefs.setBool(_kDecPermissionAsked, true);
    await requestPermission();
  }

  Future<void> _scheduleAt(
    int id,
    tz.TZDateTime when,
    String title,
    String body,
  ) async {
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _decChannelId,
        _decChannelName,
        channelDescription: 'Buenos días y buenas noches de Saurio',
        importance: Importance.high,
        priority: Priority.high,
        color: const Color(0xFFE0C073),
        styleInformation: BigTextStyleInformation(body),
      ),
    );
    // Primero a la hora exacta (permiso USE_EXACT_ALARM). Si el teléfono no
    // lo concede, en modo inexacto: Android puede atrasarlo hasta ~1 hora.
    for (final mode in const [
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          when,
          details,
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        return;
      } catch (_) {
        // Se prueba el modo siguiente; un aviso nunca debe romper la app.
      }
    }
  }

  static (String, String) _morningText(int day, int count, int capsules) {
    final plural = count == 1 ? 'recuerdo' : 'recuerdos';
    if (day == 1) {
      return (
        '¡Llegó diciembre! 🎄',
        count > 0
            ? 'Hoy el cofre deja salir $count $plural. Saurio ya está esperando.'
            : 'Cada día el cofre deja salir recuerdos. ¡Ven a ver el árbol!',
      );
    }
    if (day == 24) {
      return (
        'Nochebuena 🌟',
        count > 0
            ? 'Hoy salen $count $plural del cofre. Y esta medianoche, las cápsulas…'
            : 'Esta medianoche se abren las cápsulas. Saurio no puede dormir.',
      );
    }
    if (day == 25) {
      return (
        '¡Feliz Navidad! 🎁',
        capsules > 0
            ? 'Las cápsulas ya se abrieron. Saurio te guardó lo mejor.'
            : 'Saurio te desea feliz Navidad. El árbol brilla para ti.',
      );
    }
    if (day == 31) {
      return (
        'Último día del año ✨',
        'Hoy es la gran final del árbol. Saurio preparó algo especial.',
      );
    }
    if (count > 0) {
      return (
        'Buenos días ☀️',
        'Hoy el cofre deja salir $count $plural. ¿Vamos a verlos?',
      );
    }
    return (
      'Buenos días ☀️',
      'Hoy el cofre descansa, pero el árbol sigue encendido para ti.',
    );
  }

  static (String, String) _nightText(int day, int count) {
    if (count > 0) {
      final plural = count == 1
          ? 'Un recuerdo salió del cofre'
          : '$count recuerdos salieron del cofre';
      return (
        'Buenas noches 🌙',
        '$plural hoy y te están esperando en el árbol.',
      );
    }
    return (
      'Buenas noches 🌙',
      'Saurio deja las luces del árbol encendidas por si pasas.',
    );
  }
}
