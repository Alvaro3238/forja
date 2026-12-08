// Fase 3: motivación. Racha con comodín, hitos, informe semanal con ajustes
// del plan y plan de regreso. Todo se calcula a partir de tus datos reales.

import '../data/db.dart';
import '../data/exercises.dart';
import '../data/plans.dart';
import 'progress.dart';

// ---------- Racha con comodín ----------

class StreakInfo {
  StreakInfo({
    required this.weeks,
    required this.jokerWeeks,
    required this.jokerAvailable,
  });

  /// Semanas seguidas cumpliendo el plan (las cubiertas por comodín cuentan).
  final int weeks;

  /// Semanas salvadas con comodín.
  final List<DateTime> jokerWeeks;

  /// Si queda comodín en el mes actual.
  final bool jokerAvailable;
}

String _monthKey(DateTime d) => '${d.year}-${d.month}';

/// Un comodín por mes natural: una semana incumplida no rompe la racha si la
/// semana anterior sí se cumplió. La semana en curso nunca la rompe.
StreakInfo streakWithJokers(List<Session> finished, int goal, DateTime now) {
  final counts = <DateTime, int>{};
  DateTime? earliest;
  for (final s in finished) {
    final w = weekStart(s.startedAt);
    counts[w] = (counts[w] ?? 0) + 1;
    if (earliest == null || w.isBefore(earliest)) earliest = w;
  }
  bool met(DateTime w) => (counts[w] ?? 0) >= goal;
  DateTime back(DateTime w) => DateTime(w.year, w.month, w.day - 7);

  final usedMonths = <String>{};
  final jokers = <DateTime>[];
  var streak = 0;
  var w = weekStart(now);
  if (met(w)) streak++;
  w = back(w);
  while (earliest != null && !w.isBefore(earliest)) {
    if (met(w)) {
      streak++;
    } else if (!usedMonths.contains(_monthKey(w)) && met(back(w))) {
      usedMonths.add(_monthKey(w));
      jokers.add(w);
      streak++;
    } else {
      break;
    }
    w = back(w);
  }
  return StreakInfo(
    weeks: streak,
    jokerWeeks: jokers,
    jokerAvailable: !usedMonths.contains(_monthKey(weekStart(now))),
  );
}

// ---------- Récords a lo largo del tiempo ----------

class PrEvent {
  PrEvent(this.date, this.exerciseId, this.value, this.previous);
  final DateTime date;
  final String exerciseId;
  final double value;
  final double previous;
}

/// Récords de 1RM estimado sesión a sesión (la primera vez no cuenta).
List<PrEvent> prEvents(List<DatedSet> sets) {
  final best = <String, double>{};
  final events = <PrEvent>[];
  var i = 0;
  while (i < sets.length) {
    final sid = sets[i].set.sessionId;
    final date = sets[i].date;
    final sessionBest = <String, double>{};
    while (i < sets.length && sets[i].set.sessionId == sid) {
      final s = sets[i].set;
      final v = e1rm(s.weight, s.reps);
      if (v != null && v > (sessionBest[s.exerciseId] ?? 0)) {
        sessionBest[s.exerciseId] = v;
      }
      i++;
    }
    sessionBest.forEach((id, v) {
      final prev = best[id];
      if (prev != null && v > prev) events.add(PrEvent(date, id, v, prev));
      if (prev == null || v > prev) best[id] = v;
    });
  }
  return events;
}

double setVolume(SetEntry s) =>
    exerciseFor(s.exerciseId).timed ? 0 : (s.weight ?? 0) * (s.reps ?? 0);

// ---------- Hitos ----------

enum MilestoneKind { constancia, fuerza, volumen, cuerpo }

class Milestone {
  Milestone(this.id, this.kind, this.title, this.detail, this.date);
  final String id;
  final MilestoneKind kind;
  final String title;
  final String detail;
  final DateTime date;
}

class NextGoal {
  NextGoal(this.kind, this.title, this.current, this.target, this.unit);
  final MilestoneKind kind;
  final String title;
  final double current;
  final double target;
  final String unit;
  double get progress => target == 0 ? 0 : (current / target).clamp(0, 1).toDouble();
}

const _mainLifts = ['press_banca', 'sentadilla', 'pm_convencional', 'press_militar'];

class MilestoneResult {
  MilestoneResult(this.achieved, this.next);
  final List<Milestone> achieved;
  final List<NextGoal> next;
}

MilestoneResult computeMilestones({
  required List<Session> finishedDesc,
  required List<DatedSet> sets,
  required List<Measure> measures,
  required StreakInfo streak,
  required DateTime now,
}) {
  final out = <Milestone>[];
  final next = <NextGoal>[];
  final sessions = [...finishedDesc]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  // Entrenos completados.
  const sessionSteps = [1, 5, 10, 25, 50, 100, 200, 365];
  for (final n in sessionSteps) {
    if (sessions.length >= n) {
      out.add(Milestone('ses_$n', MilestoneKind.constancia,
          n == 1 ? 'Primer entreno' : '$n entrenos',
          n == 1 ? 'El paso más difícil ya está dado.' : 'Has completado $n entrenos.',
          sessions[n - 1].startedAt));
    } else {
      next.add(NextGoal(MilestoneKind.constancia, '$n entrenos',
          sessions.length.toDouble(), n.toDouble(), 'entrenos'));
      break;
    }
  }

  // Racha de semanas.
  const streakSteps = [2, 4, 8, 12, 26, 52];
  for (final n in streakSteps) {
    if (streak.weeks >= n) {
      out.add(Milestone('racha_$n', MilestoneKind.constancia,
          '$n semanas seguidas', 'Cumpliste tu plan $n semanas sin romper la racha.', now));
    } else {
      next.add(NextGoal(MilestoneKind.constancia, '$n semanas seguidas',
          streak.weeks.toDouble(), n.toDouble(), 'semanas'));
      break;
    }
  }

  // Récords.
  final prs = prEvents(sets);
  const prSteps = [1, 10, 25, 50, 100];
  for (final n in prSteps) {
    if (prs.length >= n) {
      out.add(Milestone('pr_$n', MilestoneKind.fuerza,
          n == 1 ? 'Primer récord' : '$n récords',
          n == 1
              ? 'Superaste tu mejor marca en ${exerciseFor(prs[0].exerciseId).name}.'
              : 'Has batido $n veces tu mejor marca.',
          prs[n - 1].date));
    } else {
      next.add(NextGoal(MilestoneKind.fuerza, '$n récords', prs.length.toDouble(),
          n.toDouble(), 'récords'));
      break;
    }
  }

  // Ganancia de fuerza en los básicos (1RM estimado frente a la primera sesión).
  for (final id in _mainLifts) {
    final series = e1rmSeries(sets, id);
    if (series.isEmpty) continue;
    final first = series.first.y;
    final name = exerciseFor(id).name;
    for (final pct in const [10, 20, 30, 50]) {
      final target = first * (1 + pct / 100);
      final hit = series.where((p) => p.y >= target).firstOrNull;
      if (hit != null) {
        out.add(Milestone('gain_${id}_$pct', MilestoneKind.fuerza,
            '$name +$pct %',
            'Tu 1RM estimado pasó de ${fmtKg(first)} a ${fmtKg(hit.y)} kg.',
            hit.x));
      } else {
        next.add(NextGoal(MilestoneKind.fuerza, '$name +$pct %',
            series.last.y, target, 'kg'));
        break;
      }
    }
  }

  // Volumen total levantado.
  var volume = 0.0;
  var count = 0;
  const volSteps = [10000.0, 100000.0, 250000.0, 500000.0, 1000000.0];
  var vi = 0;
  for (final d in sets) {
    volume += setVolume(d.set);
    count++;
    while (vi < volSteps.length && volume >= volSteps[vi]) {
      final v = volSteps[vi];
      out.add(Milestone('vol_${v.round()}', MilestoneKind.volumen,
          '${fmtKg(v / 1000)} toneladas',
          'Has movido ${fmtKg(v / 1000)} toneladas en total.', d.date));
      vi++;
    }
  }
  if (vi < volSteps.length) {
    next.add(NextGoal(MilestoneKind.volumen,
        '${fmtKg(volSteps[vi] / 1000)} toneladas', volume / 1000,
        volSteps[vi] / 1000, 't'));
  }

  // Series completadas.
  const setSteps = [100, 500, 1000, 2500, 5000];
  for (final n in setSteps) {
    if (count >= n) {
      out.add(Milestone('sets_$n', MilestoneKind.volumen, '$n series',
          'Has completado $n series.', sets[n - 1].date));
    } else {
      next.add(NextGoal(MilestoneKind.volumen, '$n series', count.toDouble(),
          n.toDouble(), 'series'));
      break;
    }
  }

  // Brazo.
  final arms = measures.where((m) => m.part == BodyPart.brazo).toList();
  if (arms.isNotEmpty) {
    final first = arms.first.cm;
    for (final cm in const [1.0, 2.0, 3.0]) {
      final hit = arms.where((m) => m.cm >= first + cm).firstOrNull;
      if (hit != null) {
        out.add(Milestone('brazo_${cm.round()}', MilestoneKind.cuerpo,
            'Brazo +${fmtKg(cm)} cm',
            'De ${fmtKg(first)} a ${fmtKg(hit.cm)} cm.', hit.date));
      } else {
        next.add(NextGoal(MilestoneKind.cuerpo, 'Brazo +${fmtKg(cm)} cm',
            arms.last.cm - first, cm, 'cm'));
        break;
      }
    }
  }

  out.sort((a, b) => b.date.compareTo(a.date));
  next.sort((a, b) => b.progress.compareTo(a.progress));
  return MilestoneResult(out, next);
}

// ---------- Informe semanal ----------

class Adjustment {
  Adjustment(this.text, {this.exerciseId});
  final String text;

  /// Si no es null, el ajuste se puede aplicar: +1 serie a este ejercicio.
  final String? exerciseId;
}

class WeeklyReport {
  WeeklyReport({
    required this.start,
    required this.sessions,
    required this.goal,
    required this.sets,
    required this.volume,
    required this.prs,
    required this.load,
    required this.prevLoad,
    required this.weightRate,
    required this.perMuscle,
    required this.wins,
    required this.adjustments,
  });

  final DateTime start;
  final int sessions;
  final int goal;
  final int sets;
  final double volume;
  final List<PrEvent> prs;
  final double load;

  /// Media de carga de las 3 semanas anteriores (null si no hay datos).
  final double? prevLoad;
  final double? weightRate;
  final Map<Muscle, double> perMuscle;
  final List<String> wins;
  final List<Adjustment> adjustments;

  DateTime get end => DateTime(start.year, start.month, start.day + 7);
}

const _trackedMuscles = [
  Muscle.pecho,
  Muscle.espalda,
  Muscle.hombros,
  Muscle.biceps,
  Muscle.triceps,
  Muscle.cuadriceps,
  Muscle.isquios,
  Muscle.gluteos,
];

/// Informe de la semana que empieza en [start] (lunes).
WeeklyReport buildReport({
  required DateTime start,
  required List<Session> finished,
  required List<DatedSet> sets,
  required List<BodyWeight> weights,
  required Plan plan,
  required Map<String, int> extraSets,
}) {
  final end = DateTime(start.year, start.month, start.day + 7);
  bool inWeek(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  final weekSessions = finished.where((s) => inWeek(s.startedAt)).toList();
  final weekSets = sets.where((d) => inWeek(d.date)).toList();
  final volume = weekSets.fold<double>(0, (a, d) => a + setVolume(d.set));
  final prs = prEvents(sets).where((e) => inWeek(e.date)).toList();

  // Series por músculo (principal 1, secundario 0,5).
  final perMuscle = {for (final m in Muscle.values) m: 0.0};
  for (final d in weekSets) {
    final ex = exerciseFor(d.set.exerciseId);
    perMuscle[ex.primary] = perMuscle[ex.primary]! + 1;
    for (final m in ex.secondary) {
      perMuscle[m] = perMuscle[m]! + 0.5;
    }
  }

  // Carga frente a las 3 semanas anteriores.
  double loadOf(DateTime s0) {
    final e0 = DateTime(s0.year, s0.month, s0.day + 7);
    return finished
        .where((s) => !s.startedAt.isBefore(s0) && s.startedAt.isBefore(e0))
        .fold<double>(0, (a, s) => a + (s.srpe ?? 0));
  }

  final load = loadOf(start);
  final prev = [
    for (var k = 1; k <= 3; k++)
      loadOf(DateTime(start.year, start.month, start.day - 7 * k)),
  ].where((v) => v > 0).toList();
  final prevLoad =
      prev.isEmpty ? null : prev.reduce((a, b) => a + b) / prev.length;

  // Ritmo de peso hasta el final de la semana.
  final upTo = weights.where((w) => w.date.isBefore(end)).toList();
  final weightRate = weeklyRatePct(upTo);

  final goal = plan.days.length;
  final wins = <String>[];
  if (weekSessions.length >= goal) {
    wins.add('Cumpliste los $goal entrenos del plan.');
  }
  if (prs.isNotEmpty) {
    final names = prs.map((e) => exerciseFor(e.exerciseId).name).toSet();
    wins.add('${prs.length} ${prs.length == 1 ? 'récord' : 'récords'}: '
        '${names.join(', ')}.');
  }
  if (weightRate != null && weightRate >= 0.25 && weightRate <= 0.5) {
    wins.add('Tu peso sube a buen ritmo para ganar músculo.');
  }

  // ---- Ajustes para la semana siguiente ----
  final adjustments = <Adjustment>[];
  final heavyWeek =
      prevLoad != null && load > 0 && load > prevLoad * 1.3;

  if (weekSessions.length < goal) {
    adjustments.add(Adjustment(
        'Hiciste ${weekSessions.length} de $goal entrenos. Esta semana el '
        'objetivo es cumplirlos todos antes de añadir volumen.'));
  } else if (heavyWeek) {
    adjustments.add(Adjustment(
        'Esta semana fue bastante más dura que las anteriores '
        '(carga ${load.round()} frente a ${prevLoad!.round()} de media). '
        'No subimos volumen: consolida lo que has hecho.'));
  } else {
    // Músculos con pocas series: proponemos +1 serie en un ejercicio del plan.
    final low = _trackedMuscles
        .where((m) => perMuscle[m]! < weeklySetGoal - 2)
        .toList()
      ..sort((a, b) => perMuscle[a]!.compareTo(perMuscle[b]!));
    for (final m in low.take(2)) {
      final candidates = [
        for (final day in plan.days)
          for (final item in day.items)
            if (item.exercise.primary == m) item,
      ];
      if (candidates.isEmpty) continue;
      candidates.sort((a, b) {
        // Preferimos ejercicios de aislamiento: menos fatiga por serie extra.
        final ca = a.exercise.compound ? 1 : 0;
        final cb = b.exercise.compound ? 1 : 0;
        return ca.compareTo(cb);
      });
      final pick = candidates
          .where((c) => (extraSets[c.exerciseId] ?? 0) < 2)
          .firstOrNull;
      if (pick == null) continue;
      adjustments.add(Adjustment(
        '${m.label}: ${fmtKg(perMuscle[m]!)} de $weeklySetGoal series. '
        'Añade 1 serie a ${pick.exercise.name}.',
        exerciseId: pick.exerciseId,
      ));
    }
  }

  // Básicos estancados: 3 sesiones sin superar la mejor marca anterior.
  for (final id in _mainLifts) {
    final series = e1rmSeries(sets.where((d) => d.date.isBefore(end)).toList(), id);
    if (series.length < 4) continue;
    final last3 = series.sublist(series.length - 3).map((p) => p.y);
    final before = series
        .sublist(0, series.length - 3)
        .map((p) => p.y)
        .reduce((a, b) => a > b ? a : b);
    if (last3.every((v) => v <= before)) {
      adjustments.add(Adjustment(
          '${exerciseFor(id).name} lleva 3 sesiones sin mejorar. Revisa sueño '
          'y técnica; si sigue igual, baja un 10 % la carga y vuelve a subir.'));
    }
  }

  if (adjustments.isEmpty) {
    adjustments.add(Adjustment(
        'Todo en orden: mismo plan y la app seguirá subiendo cargas cuando '
        'completes las repeticiones.'));
  }

  return WeeklyReport(
    start: start,
    sessions: weekSessions.length,
    goal: goal,
    sets: weekSets.length,
    volume: volume,
    prs: prs,
    load: load,
    prevLoad: prevLoad,
    weightRate: weightRate,
    perMuscle: perMuscle,
    wins: wins,
    adjustments: adjustments,
  );
}

// ---------- Plan de regreso ----------

/// Días desde el último entreno terminado (null si no hay ninguno).
int? daysSinceLast(List<Session> finishedDesc, DateTime now) {
  if (finishedDesc.isEmpty) return null;
  final last = finishedDesc.first.startedAt;
  final a = DateTime(last.year, last.month, last.day);
  final b = DateTime(now.year, now.month, now.day);
  return b.difference(a).inDays;
}

/// Tras una semana parado: 4 ejercicios, 2 series, 90 % de la carga.
const comebackDays = 7;
const comebackExercises = 4;
const comebackSets = 2;
const comebackLoad = 0.9;

double roundTo(double v, double step) => (v / step).round() * step;
