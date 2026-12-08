import 'package:flutter/widgets.dart';

import '../data/db.dart';
import '../data/plans.dart';
import '../health/health_service.dart';
import '../logic/progress.dart';
import '../notify/reminders.dart';

/// Estado global mínimo. Cada cambio en los datos incrementa [revision] para
/// que las pantallas que dependen de él vuelvan a cargar.
class AppState extends ChangeNotifier {
  late final Db db;

  bool setupDone = false;
  String planId = 'tp4';
  int nextDayIndex = 0;
  int revision = 0;

  int? birthYear;
  bool healthEnabled = false;
  DateTime? _lastSync;
  bool _syncing = false;

  // Fase 3: motivación.
  bool notificationsEnabled = false;

  /// Series extra que has aceptado en el informe semanal, por ejercicio.
  Map<String, int> extraSets = {};
  Set<String> seenMilestones = {};

  /// Lunes (aaaa-mm-dd) del último informe semanal que has abierto.
  String? reportSeen;

  int extraFor(String exerciseId) => extraSets[exerciseId] ?? 0;

  // Fase 4: coach con IA.
  String coachUrl = '';
  String coachToken = '';
  String? coachWeekKey;
  String? coachWeekText;

  bool get coachConfigured => coachUrl.isNotEmpty && coachToken.isNotEmpty;

  Plan get plan => planFor(planId);
  int get weeklyGoal => plan.days.length;
  PlanDay get nextDay => plan.days[nextDayIndex % plan.days.length];

  int? get age => birthYear == null ? null : DateTime.now().year - birthYear!;
  double? get hrMax => age == null ? null : hrMaxFor(age!);

  Future<void> init() async {
    db = await Db.open();
    final s = await db.loadSettings();
    setupDone = s['setup_done'] == '1';
    planId = s['plan_id'] ?? 'tp4';
    nextDayIndex = int.tryParse(s['next_day'] ?? '0') ?? 0;
    birthYear = int.tryParse(s['birth_year'] ?? '');
    healthEnabled = s['health'] == '1';
    notificationsEnabled = s['notif'] == '1';
    extraSets = {
      for (final kv in (s['extra_sets'] ?? '').split(','))
        if (kv.contains(':'))
          kv.split(':')[0]: int.tryParse(kv.split(':')[1]) ?? 0,
    };
    seenMilestones = (s['milestones_seen'] ?? '')
        .split(',')
        .where((x) => x.isNotEmpty)
        .toSet();
    reportSeen = s['report_seen'];
    coachUrl = s['coach_url'] ?? '';
    coachToken = s['coach_token'] ?? '';
    coachWeekKey = s['coach_week_key'];
    coachWeekText = s['coach_week_text'];
  }

  Future<void> setCoachConfig(String url, String token) async {
    coachUrl = url.trim();
    coachToken = token.trim();
    await db.setSetting('coach_url', coachUrl);
    await db.setSetting('coach_token', coachToken);
    changed();
  }

  Future<void> saveCoachWeekly(String weekKey, String text) async {
    coachWeekKey = weekKey;
    coachWeekText = text;
    await db.setSetting('coach_week_key', weekKey);
    await db.setSetting('coach_week_text', text);
    changed();
  }

  Future<void> _saveExtras() => db.setSetting(
      'extra_sets', extraSets.entries.map((e) => '${e.key}:${e.value}').join(','));

  /// Acepta un ajuste del informe: +1 serie (máximo +2) a un ejercicio.
  Future<void> addExtraSet(String exerciseId) async {
    extraSets[exerciseId] = (extraFor(exerciseId) + 1).clamp(0, 2).toInt();
    await _saveExtras();
    changed();
  }

  Future<void> resetExtraSets() async {
    extraSets = {};
    await _saveExtras();
    changed();
  }

  Future<void> markMilestonesSeen(Iterable<String> ids) async {
    seenMilestones.addAll(ids);
    await db.setSetting('milestones_seen', seenMilestones.join(','));
    changed();
  }

  Future<void> markReportSeen(String weekKey) async {
    reportSeen = weekKey;
    await db.setSetting('report_seen', weekKey);
    changed();
  }

  /// Devuelve false si el sistema no concede el permiso.
  Future<bool> setNotificationsEnabled(bool on) async {
    if (on) {
      final ok = await Reminders.instance.requestPermission();
      if (!ok) return false;
    }
    notificationsEnabled = on;
    await db.setSetting('notif', on ? '1' : '0');
    await Reminders.instance.reschedule(this);
    changed();
    return true;
  }

  Future<void> completeSetup(String newPlanId) async {
    if (newPlanId != planId) {
      planId = newPlanId;
      nextDayIndex = 0;
      await db.setSetting('plan_id', planId);
      await db.setSetting('next_day', '0');
    }
    setupDone = true;
    await db.setSetting('setup_done', '1');
    changed();
  }

  Future<void> advanceDay(int finishedDayIndex) async {
    nextDayIndex = (finishedDayIndex + 1) % plan.days.length;
    await db.setSetting('next_day', '$nextDayIndex');
  }

  Future<void> setNextDay(int index) async {
    nextDayIndex = index % plan.days.length;
    await db.setSetting('next_day', '$nextDayIndex');
    changed();
  }

  Future<void> setBirthYear(int? year) async {
    birthYear = year;
    await db.setSetting('birth_year', year?.toString() ?? '');
    changed();
  }

  Future<void> setHealthEnabled(bool on) async {
    healthEnabled = on;
    await db.setSetting('health', on ? '1' : '0');
    if (on) {
      await syncHealth(force: true);
    } else {
      changed();
    }
  }

  /// Lee peso, recuperación y pulso de entrenos recientes. Como mucho una
  /// vez por hora salvo que se fuerce.
  Future<void> syncHealth({bool force = false}) async {
    if (!healthEnabled || _syncing) return;
    final now = DateTime.now();
    if (!force &&
        _lastSync != null &&
        now.difference(_lastSync!) < const Duration(hours: 1)) {
      return;
    }
    _syncing = true;
    try {
      final hs = HealthService.instance;
      await hs.syncDaily(db);
      // Los relojes Android a veces sincronizan horas después: rellenamos el
      // pulso de los entrenos de los últimos 3 días que aún no lo tengan.
      final max = hrMax;
      if (max != null) {
        final recent = (await db.finishedSessions()).where((s) =>
            !s.hasHeartData &&
            now.difference(s.startedAt) < const Duration(days: 3));
        for (final s in recent) {
          await fillSessionHeart(s, notify: false);
        }
      }
      _lastSync = now;
    } finally {
      _syncing = false;
    }
    changed();
  }

  /// Lee del reloj el pulso de una sesión terminada. Devuelve true si había
  /// datos.
  Future<bool> fillSessionHeart(Session s, {bool notify = true}) async {
    final max = hrMax;
    final end = s.finishedAt;
    if (!healthEnabled || max == null || end == null) return false;
    final h = await HealthService.instance.sessionHeart(s.startedAt, end, max);
    if (h == null) return false;
    await db.setSessionHeart(
      s.id,
      avgHr: h.avgHr,
      maxHr: h.maxHr,
      trimp: h.trimp,
      zoneMinutes: h.zoneMinutes,
      kcalWatch: h.kcalWatch,
    );
    if (notify) changed();
    return true;
  }

  void changed() {
    revision++;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required super.notifier, required super.child});

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Acceso sin suscribirse a cambios (para callbacks).
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
