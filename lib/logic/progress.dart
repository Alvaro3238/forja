// Cálculos de progreso: 1RM estimado, sugerencias de carga, volumen semanal,
// tendencia de peso y rachas.

import '../data/db.dart';
import '../data/exercises.dart';
import '../data/plans.dart';

/// 1RM estimado con la fórmula de Epley. Solo es razonable hasta ~12 reps.
double? e1rm(double? weight, int? reps) {
  if (weight == null || reps == null || weight <= 0 || reps <= 0) {
    return null;
  }
  if (reps > 12) return null;
  if (reps == 1) return weight;
  return weight * (1 + reps / 30);
}

// ---------- Formato ----------

String fmtKg(double v) {
  final rounded = (v * 100).round() / 100;
  final s = rounded
      .toStringAsFixed(2)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
  return s.replaceAll('.', ',');
}

double? parseNum(String s) {
  final t = s.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')} min';
  return '${d.inMinutes} min';
}

String fmtClock(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

const _months = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];
const _weekdays = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String fmtDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String fmtShortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

// ---------- Sugerencia de carga (doble progresión) ----------

class Suggestion {
  const Suggestion(this.weight, this.reps, this.text);
  final double? weight;
  final int reps;
  final String text;
}

Suggestion suggestFor(PlanItem item, List<SetEntry> lastSets) {
  final ex = item.exercise;
  final unit = ex.timed ? 's' : 'repeticiones';
  if (lastSets.isEmpty) {
    return Suggestion(
      null,
      item.repMin,
      ex.bodyweight
          ? 'Primera vez: haz las repeticiones que puedas con buena técnica.'
          : 'Primera vez: elige un peso con el que te sobren 2–3 repeticiones.',
    );
  }

  final weights = lastSets.map((s) => s.weight ?? 0).toList();
  final top = weights.reduce((a, b) => a > b ? a : b);
  final atTop = lastSets.where((s) => (s.weight ?? 0) == top).toList();
  final minReps = atTop
      .map((s) => s.reps ?? 0)
      .fold<int>(1 << 30, (a, b) => a < b ? a : b);
  final allTop =
      atTop.length >= item.sets && atTop.every((s) => (s.reps ?? 0) >= item.repMax);

  if (ex.bodyweight && top <= 0) {
    if (allTop) {
      return Suggestion(null, item.repMin,
          'Hiciste ${item.repMax} $unit en todas: añade lastre o pasa a una variante más difícil.');
    }
    final target = (minReps + 1).clamp(item.repMin, item.repMax).toInt();
    return Suggestion(null, target, 'Busca $target $unit en cada serie.');
  }

  if (allTop) {
    final next = top + ex.increment;
    return Suggestion(next, item.repMin,
        'Subes a ${fmtKg(next)} kg: hiciste ${item.repMax} en todas las series.');
  }
  final target = (minReps + 1).clamp(item.repMin, item.repMax).toInt();
  return Suggestion(top, target,
      'Mantén ${fmtKg(top)} kg y busca $target $unit por serie.');
}

// ---------- Récords ----------

/// Mejor 1RM estimado por ejercicio, excluyendo una sesión.
Map<String, double> bestE1rmByExercise(List<DatedSet> sets,
    {int? excludeSession}) {
  final best = <String, double>{};
  for (final d in sets) {
    if (d.set.sessionId == excludeSession) continue;
    final v = e1rm(d.set.weight, d.set.reps);
    if (v == null) continue;
    final id = d.set.exerciseId;
    if (v > (best[id] ?? 0)) best[id] = v;
  }
  return best;
}

class Point {
  const Point(this.x, this.y);
  final DateTime x;
  final double y;
}

/// Serie temporal del mejor 1RM estimado por sesión para un ejercicio.
List<Point> e1rmSeries(List<DatedSet> sets, String exerciseId) {
  final bySession = <int, Point>{};
  for (final d in sets) {
    if (d.set.exerciseId != exerciseId) continue;
    final v = e1rm(d.set.weight, d.set.reps);
    if (v == null) continue;
    final prev = bySession[d.set.sessionId];
    if (prev == null || v > prev.y) {
      bySession[d.set.sessionId] = Point(d.date, v);
    }
  }
  final list = bySession.values.toList()..sort((a, b) => a.x.compareTo(b.x));
  return list;
}

// ---------- Volumen semanal ----------

DateTime weekStart(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Series semanales por grupo: el músculo principal cuenta 1 y los
/// secundarios 0,5.
Map<Muscle, double> weeklySetsByMuscle(List<DatedSet> sets, DateTime now) {
  final start = weekStart(now);
  final out = {for (final m in Muscle.values) m: 0.0};
  for (final d in sets) {
    if (d.date.isBefore(start)) continue;
    final ex = exerciseFor(d.set.exerciseId);
    out[ex.primary] = out[ex.primary]! + 1;
    for (final m in ex.secondary) {
      out[m] = out[m]! + 0.5;
    }
  }
  return out;
}

// ---------- Constancia ----------

int sessionsThisWeek(List<Session> finished, DateTime now) {
  final start = weekStart(now);
  return finished.where((s) => !s.startedAt.isBefore(start)).length;
}

/// Semanas seguidas cumpliendo el objetivo. La semana en curso suma si ya se
/// ha cumplido, pero no rompe la racha si aún no.
int weekStreak(List<Session> finished, int goal, DateTime now) {
  final counts = <DateTime, int>{};
  for (final s in finished) {
    final w = weekStart(s.startedAt);
    counts[w] = (counts[w] ?? 0) + 1;
  }
  var w = weekStart(now);
  var streak = 0;
  if ((counts[w] ?? 0) >= goal) streak++;
  w = DateTime(w.year, w.month, w.day - 7);
  while ((counts[w] ?? 0) >= goal) {
    streak++;
    w = DateTime(w.year, w.month, w.day - 7);
  }
  return streak;
}

// ---------- Peso corporal ----------

/// Media móvil de 7 días para cada registro.
List<Point> movingAverage(List<BodyWeight> ws) {
  final out = <Point>[];
  for (final w in ws) {
    final from = DateTime(w.date.year, w.date.month, w.date.day - 6);
    final window = ws
        .where((x) => !x.date.isBefore(from) && !x.date.isAfter(w.date))
        .map((x) => x.kg)
        .toList();
    final avg = window.reduce((a, b) => a + b) / window.length;
    out.add(Point(w.date, avg));
  }
  return out;
}

/// Cambio porcentual entre la media de los últimos 7 días y la de los 7
/// anteriores. Null si faltan datos en alguna de las dos semanas.
double? weeklyRatePct(List<BodyWeight> ws) {
  if (ws.isEmpty) return null;
  final last = ws.last.date;
  final aFrom = DateTime(last.year, last.month, last.day - 6);
  final bFrom = DateTime(last.year, last.month, last.day - 13);
  final a = ws.where((w) => !w.date.isBefore(aFrom)).map((w) => w.kg).toList();
  final b = ws
      .where((w) => !w.date.isBefore(bFrom) && w.date.isBefore(aFrom))
      .map((w) => w.kg)
      .toList();
  if (a.isEmpty || b.isEmpty) return null;
  final avgA = a.reduce((x, y) => x + y) / a.length;
  final avgB = b.reduce((x, y) => x + y) / b.length;
  return (avgA - avgB) / avgB * 100;
}

/// Lectura del ritmo de subida frente a la banda 0,25–0,5 % semanal
/// (Iraki et al., 2019, para principiantes e intermedios).
String rateVerdict(double pct) {
  if (pct < 0.1) return 'Casi no subes: prueba a comer algo más.';
  if (pct < 0.25) return 'Subes despacio: puedes comer un poco más.';
  if (pct <= 0.5) return 'Buen ritmo para ganar músculo.';
  return 'Subes rápido: modera un poco para no acumular grasa.';
}

/// Proteína diaria objetivo: 1,6 g/kg (Morton et al., 2018).
int proteinTarget(double kg) => (kg * 1.6).round();

// ---------- Fase 2: pulso, carga y recuperación ----------

/// FC máxima estimada (Tanaka et al., 2001): 208 − 0,7 × edad.
double hrMaxFor(int age) => 208 - 0.7 * age;

/// Rango realista de calorías a partir de lo que marca el reloj. En un
/// estudio de 2026 con cuatro relojes, todos sobrestimaron, típicamente entre
/// un 15 y un 25 %: dividimos por 1,25 y 1,15.
(int, int) kcalRange(double watchKcal) =>
    ((watchKcal / 1.25).round(), (watchKcal / 1.15).round());

/// Aviso orientativo de recuperación comparando el último día con la media
/// de los 7 anteriores. Umbrales prudentes, no diagnósticos.
String? recoveryHint(List<DailyRecovery> days) {
  if (days.length < 5) return null;
  final last = days.last;
  final today = DateTime.now();
  if (today.difference(last.date).inDays > 1) return null;
  final base = days.sublist(
      days.length - 1 - 7 < 0 ? 0 : days.length - 1 - 7, days.length - 1);

  double? mean(Iterable<double?> xs) {
    final v = xs.whereType<double>().toList();
    if (v.length < 4) return null;
    return v.reduce((a, b) => a + b) / v.length;
  }

  final rhrBase = mean(base.map((d) => d.restingHr));
  final hrvBase = mean(base.map((d) => d.hrv));
  final reasons = <String>[];
  if (rhrBase != null && last.restingHr != null &&
      last.restingHr! >= rhrBase + 5) {
    reasons.add('tu pulso en reposo está '
        '${(last.restingHr! - rhrBase).round()} ppm por encima de tu media');
  }
  if (hrvBase != null && last.hrv != null && last.hrv! <= hrvBase * 0.85) {
    reasons.add('tu variabilidad cardiaca está un '
        '${((1 - last.hrv! / hrvBase) * 100).round()} % por debajo de tu media');
  }
  if (reasons.isEmpty) return null;
  return 'Hoy ${reasons.join(' y ')}. Si además te notas cansado, puedes '
      'quitar una serie por ejercicio o dejar 3 repeticiones en reserva.';
}

/// Carga semanal (suma de sRPE) de las últimas [weeks] semanas, de la más
/// antigua a la actual.
List<(DateTime, double)> weeklyLoad(List<Session> finished, DateTime now,
    {int weeks = 8}) {
  final current = weekStart(now);
  final out = <(DateTime, double)>[];
  for (var i = weeks - 1; i >= 0; i--) {
    final start = DateTime(current.year, current.month, current.day - 7 * i);
    final end = DateTime(start.year, start.month, start.day + 7);
    final total = finished
        .where((s) => !s.startedAt.isBefore(start) && s.startedAt.isBefore(end))
        .fold<double>(0, (a, s) => a + (s.srpe ?? 0));
    out.add((start, total));
  }
  return out;
}

const rpeLabels = {
  0: 'Reposo',
  1: 'Muy, muy suave',
  2: 'Suave',
  3: 'Moderado',
  4: 'Algo duro',
  5: 'Duro',
  6: 'Duro',
  7: 'Muy duro',
  8: 'Muy duro',
  9: 'Casi máximo',
  10: 'Máximo',
};
