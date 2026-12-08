// Recordatorios con límite: como mucho uno al día, una hora antes de tu hora
// habitual de entreno, y solo cuando hay algo concreto que decir.
// Se usa siempre el mismo identificador, así que cada reprogramación
// sustituye a la anterior y nunca se acumulan.

import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/motivation.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';

class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  static const int _id = 1;

  Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings: settings);
    _ready = true;
  }

  Future<bool> requestPermission() async {
    try {
      await _init();
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? false;
      }
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(alert: true, sound: true) ??
            false;
      }
    } catch (_) {}
    return false;
  }

  Future<void> cancel() async {
    try {
      await _init();
      await _plugin.cancel(id: _id);
    } catch (_) {}
  }

  Future<void> _schedule(DateTime when, String title, String body) async {
    await _init();
    await _plugin.cancel(id: _id);
    if (!when.isAfter(DateTime.now())) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'recordatorios',
        'Recordatorios de entreno',
        channelDescription: 'Como mucho uno al día, con tu próximo entreno',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );
    // Se programa por instante exacto (UTC): no hace falta conocer la zona
    // horaria del móvil para un aviso de un solo uso.
    await _plugin.zonedSchedule(
      id: _id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  /// Decide si mañana (o más tarde hoy) merece la pena avisar y con qué.
  Future<void> reschedule(AppState st) async {
    if (!st.notificationsEnabled) {
      await cancel();
      return;
    }
    try {
      final finished = await st.db.finishedSessions();
      final now = DateTime.now();

      // Hora habitual: mediana de la hora de inicio de los últimos 10.
      final mins = finished
          .take(10)
          .map((s) => s.startedAt.hour * 60 + s.startedAt.minute)
          .toList()
        ..sort();
      final usual = mins.isEmpty ? 18 * 60 : mins[mins.length ~/ 2];
      DateTime remindOn(DateTime day) => DateTime(
              day.year, day.month, day.day, usual ~/ 60, usual % 60)
          .subtract(const Duration(hours: 1));

      bool sameDay(DateTime a, DateTime b) =>
          a.year == b.year && a.month == b.month && a.day == b.day;
      final trainedToday =
          finished.isNotEmpty && sameDay(finished.first.startedAt, now);
      var when = remindOn(now);
      if (trainedToday || !when.isAfter(now)) {
        when = remindOn(DateTime(now.year, now.month, now.day + 1));
      }

      // Regreso tras varios días sin entrenar.
      final days = daysSinceLast(finished, when);
      if (days != null && days >= comebackDays - 1) {
        await _schedule(
          when,
          'Vuelve con una sesión corta',
          'Llevas $days días sin entrenar. Hoy basta con $comebackExercises '
              'ejercicios y $comebackSets series: unos 25 minutos.',
        );
        return;
      }

      // Semana ya cumplida: descanso sin avisos.
      final goal = st.weeklyGoal;
      final doneThatWeek = sessionsThisWeek(finished, when);
      if (doneThatWeek >= goal) {
        await cancel();
        return;
      }

      // Si entrenó la víspera y aún hay margen en la semana, no insistimos.
      final needed = goal - doneThatWeek;
      final daysLeft = 8 - when.weekday; // incluye el propio día
      final dayBefore = DateTime(when.year, when.month, when.day - 1);
      final trainedDayBefore =
          finished.any((s) => sameDay(s.startedAt, dayBefore));
      if (trainedDayBefore && needed < daysLeft) {
        await cancel();
        return;
      }

      // Mensaje concreto: el próximo día del plan y su primer ejercicio.
      final day = st.nextDay;
      final item = day.items.first;
      final last = await st.db.lastDoneSetsFor(item.exerciseId);
      final s = suggestFor(item, last);
      final sets = item.sets + st.extraFor(item.exerciseId);
      final weight = s.weight == null ? '' : ' con ${fmtKg(s.weight!)} kg';
      await _schedule(
        when,
        'Hoy toca ${day.name}',
        '${item.exercise.name} $sets × ${item.repMin}–${item.repMax}$weight. '
            '${needed == 1 ? 'Es el último entreno de la semana.' : 'Te quedan $needed entrenos esta semana.'}',
      );
    } catch (_) {
      // Un fallo del sistema de avisos nunca debe romper la app.
    }
  }
}
