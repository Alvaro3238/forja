// Reglas de técnica sobre los 33 puntos del cuerpo que detecta ML Kit.
//
// IMPORTANTE: los umbrales son un borrador razonable, no criterios validados.
// Antes de publicar la app, un profesional titulado debe revisarlos con
// vídeos reales (ver documento de diseño, "Contenido experto").

import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

typedef P = PoseLandmarkType;

/// Ángulo en grados en el vértice [b] formado por a-b-c.
double angle(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final v1x = a.x - b.x, v1y = a.y - b.y;
  final v2x = c.x - b.x, v2y = c.y - b.y;
  final dot = v1x * v2x + v1y * v2y;
  final n = math.sqrt(v1x * v1x + v1y * v1y) * math.sqrt(v2x * v2x + v2y * v2y);
  if (n == 0) return 180;
  return math.acos((dot / n).clamp(-1.0, 1.0)) * 180 / math.pi;
}

/// Inclinación del segmento a→b respecto a la vertical, en grados (0 = vertical).
double fromVertical(PoseLandmark a, PoseLandmark b) {
  final dx = (b.x - a.x).abs();
  final dy = (b.y - a.y).abs();
  return math.atan2(dx, dy) * 180 / math.pi;
}

double dist(PoseLandmark a, PoseLandmark b) =>
    math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

/// Puntos de un lado del cuerpo (vista lateral: el lado más visible).
class Side {
  Side(this.shoulder, this.elbow, this.wrist, this.hip, this.knee, this.ankle);
  final PoseLandmark shoulder, elbow, wrist, hip, knee, ankle;
}

const double _minLikelihood = 0.5;

Side? visibleSide(Pose pose) {
  Side? build(P s, P e, P w, P h, P k, P a) {
    final l = pose.landmarks;
    final pts = [l[s], l[e], l[w], l[h], l[k], l[a]];
    if (pts.any((p) => p == null)) return null;
    return Side(pts[0]!, pts[1]!, pts[2]!, pts[3]!, pts[4]!, pts[5]!);
  }

  final left = build(P.leftShoulder, P.leftElbow, P.leftWrist, P.leftHip,
      P.leftKnee, P.leftAnkle);
  final right = build(P.rightShoulder, P.rightElbow, P.rightWrist, P.rightHip,
      P.rightKnee, P.rightAnkle);
  double score(Side? s) => s == null
      ? 0
      : [s.shoulder, s.elbow, s.wrist, s.hip, s.knee, s.ankle]
          .fold<double>(0, (a, p) => a + p.likelihood);
  return score(left) >= score(right) ? left : right;
}

bool _visible(Iterable<PoseLandmark> pts) =>
    pts.every((p) => p.likelihood >= _minLikelihood);

/// Resultado de una repetición.
class RepResult {
  RepResult(this.issues);
  final List<String> issues;
  bool get good => issues.isEmpty;
}

/// Estado que se muestra en pantalla.
class TechniqueState {
  TechniqueState({
    required this.reps,
    required this.cue,
    required this.good,
    required this.visible,
    required this.history,
  });
  final int reps;
  final String cue;
  final bool good;
  final bool visible;
  final List<RepResult> history;
}

/// Analizador genérico: cuenta repeticiones con un ángulo principal (con
/// histéresis para no contar temblores) y acumula avisos durante cada una.
class FormAnalyzer {
  FormAnalyzer({
    required this.exerciseIds,
    required this.name,
    required this.setup,
    required this.primary,
    required this.restHigh,
    required this.restThreshold,
    required this.activeThreshold,
    this.frameChecks = const [],
    this.repChecks = const [],
  });

  /// Ejercicios del catálogo a los que se aplica.
  final List<String> exerciseIds;
  final String name;

  /// Cómo colocar el móvil.
  final String setup;

  /// Ángulo principal; null si los puntos no se ven bien.
  final double? Function(Pose) primary;

  /// true si la posición de reposo tiene el ángulo alto (p. ej. de pie en la
  /// sentadilla) y la fase activa lo tiene bajo.
  final bool restHigh;
  final double restThreshold;
  final double activeThreshold;

  /// Avisos que se comprueban en cada fotograma de la repetición.
  final List<String? Function(Pose)> frameChecks;

  /// Avisos al terminar la repetición, con el ángulo extremo alcanzado.
  final List<String? Function(double extreme)> repChecks;

  bool _active = false;
  double _extreme = 0;
  final Set<String> _issues = {};
  final List<RepResult> _history = [];
  String _cue = 'Colócate y empieza cuando quieras.';
  bool _lastGood = true;

  void reset() {
    _active = false;
    _issues.clear();
    _history.clear();
    _cue = 'Colócate y empieza cuando quieras.';
    _lastGood = true;
  }

  bool _isRest(double a) => restHigh ? a >= restThreshold : a <= restThreshold;
  bool _isActive(double a) =>
      restHigh ? a <= activeThreshold : a >= activeThreshold;

  TechniqueState update(Pose? pose) {
    final a = pose == null ? null : primary(pose);
    if (pose == null || a == null) {
      return _state(visible: false);
    }
    if (!_active) {
      if (_isActive(a)) {
        _active = true;
        _extreme = a;
        _issues.clear();
      }
    }
    if (_active) {
      _extreme = restHigh ? math.min(_extreme, a) : math.max(_extreme, a);
      for (final check in frameChecks) {
        final issue = check(pose);
        if (issue != null) _issues.add(issue);
      }
      if (_isRest(a)) {
        for (final check in repChecks) {
          final issue = check(_extreme);
          if (issue != null) _issues.add(issue);
        }
        final rep = RepResult(_issues.toList());
        _history.add(rep);
        _lastGood = rep.good;
        _cue = rep.good ? '¡Buena repetición!' : rep.issues.first;
        _active = false;
      }
    }
    return _state(visible: true);
  }

  TechniqueState _state({required bool visible}) => TechniqueState(
        reps: _history.length,
        cue: visible ? _cue : 'No te veo entero: aléjate o mejora la luz.',
        good: _lastGood,
        visible: visible,
        history: List.unmodifiable(_history),
      );
}

// ---------- Los 5 ejercicios ----------

FormAnalyzer squat() {
  return FormAnalyzer(
    exerciseIds: const ['sentadilla', 'goblet'],
    name: 'Sentadilla',
    setup: 'Móvil de lado, a la altura de la cadera, a 2–3 m. '
        'Que se vea el cuerpo entero.',
    primary: (pose) {
      final s = visibleSide(pose);
      if (s == null || !_visible([s.hip, s.knee, s.ankle])) return null;
      return angle(s.hip, s.knee, s.ankle);
    },
    restHigh: true,
    restThreshold: 160,
    activeThreshold: 120,
    frameChecks: [
      // Inclinación excesiva del tronco.
      (pose) {
        final s = visibleSide(pose);
        if (s == null || !_visible([s.shoulder, s.hip])) return null;
        return fromVertical(s.hip, s.shoulder) > 55
            ? 'Pecho arriba: el tronco se inclina demasiado.'
            : null;
      },
    ],
    repChecks: [
      // Profundidad: rodilla a ~90° o menos (cadera a la altura de la rodilla).
      (minKnee) => minKnee > 100
          ? 'Baja un poco más: la cadera al menos a la altura de la rodilla.'
          : null,
    ],
  );
}

FormAnalyzer pushUp() {
  return FormAnalyzer(
    exerciseIds: const ['flexiones'],
    name: 'Flexiones',
    setup: 'Móvil de lado, en el suelo o a poca altura, a 1,5–2 m.',
    primary: (pose) {
      final s = visibleSide(pose);
      if (s == null || !_visible([s.shoulder, s.elbow, s.wrist])) return null;
      return angle(s.shoulder, s.elbow, s.wrist);
    },
    restHigh: true,
    restThreshold: 155,
    activeThreshold: 115,
    frameChecks: [
      (pose) {
        final s = visibleSide(pose);
        if (s == null || !_visible([s.shoulder, s.hip, s.ankle])) return null;
        return angle(s.shoulder, s.hip, s.ankle) < 160
            ? 'Cuerpo en línea: la cadera se hunde o se levanta.'
            : null;
      },
    ],
    repChecks: [
      (minElbow) =>
          minElbow > 95 ? 'Baja más: el pecho casi hasta el suelo.' : null,
    ],
  );
}

FormAnalyzer romanianDeadlift() {
  return FormAnalyzer(
    exerciseIds: const ['pm_rumano'],
    name: 'Peso muerto rumano',
    setup: 'Móvil de lado, a la altura de la cadera, a 2–3 m.',
    primary: (pose) {
      final s = visibleSide(pose);
      if (s == null || !_visible([s.shoulder, s.hip, s.knee])) return null;
      return angle(s.shoulder, s.hip, s.knee);
    },
    restHigh: true,
    restThreshold: 160,
    activeThreshold: 135,
    frameChecks: [
      // Las rodillas apenas se doblan: si se doblan mucho, es una sentadilla.
      (pose) {
        final s = visibleSide(pose);
        if (s == null || !_visible([s.hip, s.knee, s.ankle])) return null;
        return angle(s.hip, s.knee, s.ankle) < 135
            ? 'Rodillas casi fijas: lleva la cadera atrás, no hacia abajo.'
            : null;
      },
    ],
    repChecks: [
      (minHip) => minHip > 125
          ? 'Recorrido corto: baja hasta notar estiramiento en los isquios.'
          : null,
    ],
  );
}

FormAnalyzer barbellCurl() {
  double? torsoAtStart;
  return FormAnalyzer(
    exerciseIds: const ['curl_barra', 'curl_martillo'],
    name: 'Curl de bíceps',
    setup: 'Móvil de lado, a la altura del pecho, a 2 m.',
    primary: (pose) {
      final s = visibleSide(pose);
      if (s == null || !_visible([s.shoulder, s.elbow, s.wrist])) return null;
      final a = angle(s.shoulder, s.elbow, s.wrist);
      if (a >= 150 && _visible([s.hip])) {
        torsoAtStart = fromVertical(s.hip, s.shoulder);
      }
      return a;
    },
    restHigh: true,
    restThreshold: 150,
    activeThreshold: 70,
    frameChecks: [
      (pose) {
        final s = visibleSide(pose);
        if (s == null || !_visible([s.shoulder, s.elbow])) return null;
        return fromVertical(s.shoulder, s.elbow) > 30
            ? 'Codos pegados al cuerpo: no los adelantes.'
            : null;
      },
      (pose) {
        final s = visibleSide(pose);
        final start = torsoAtStart;
        if (s == null || start == null || !_visible([s.shoulder, s.hip])) {
          return null;
        }
        return (fromVertical(s.hip, s.shoulder) - start).abs() > 12
            ? 'Sin balanceo: el tronco quieto.'
            : null;
      },
    ],
    repChecks: [
      (minElbow) =>
          minElbow > 60 ? 'Sube un poco más: hasta la contracción completa.' : null,
    ],
  );
}

FormAnalyzer shoulderPress() {
  double? elbows(Pose pose) {
    final l = pose.landmarks;
    final ls = l[P.leftShoulder], le = l[P.leftElbow], lw = l[P.leftWrist];
    final rs = l[P.rightShoulder], re = l[P.rightElbow], rw = l[P.rightWrist];
    if ([ls, le, lw, rs, re, rw].any((p) => p == null)) return null;
    if (!_visible([ls!, le!, lw!, rs!, re!, rw!])) return null;
    return (angle(ls, le, lw) + angle(rs, re, rw)) / 2;
  }

  return FormAnalyzer(
    exerciseIds: const ['press_hombro_db', 'press_militar'],
    name: 'Press de hombro',
    setup: 'Móvil de frente, a la altura del pecho, a 2 m. '
        'Que se vean los dos brazos enteros.',
    primary: elbows,
    // Aquí el reposo es abajo (codo doblado) y la fase activa, arriba.
    restHigh: false,
    restThreshold: 100,
    activeThreshold: 150,
    frameChecks: [
      (pose) {
        final l = pose.landmarks;
        final lw = l[P.leftWrist], rw = l[P.rightWrist];
        final ls = l[P.leftShoulder], lh = l[P.leftHip];
        if (lw == null || rw == null || ls == null || lh == null) return null;
        final torso = dist(ls, lh);
        return (lw.y - rw.y).abs() > torso * 0.25
            ? 'Sube los dos brazos a la vez.'
            : null;
      },
    ],
    repChecks: [
      (maxElbow) => maxElbow < 160 ? 'Extiende del todo los brazos arriba.' : null,
    ],
  );
}

/// Analizador para un ejercicio del catálogo, o null si no hay reglas.
FormAnalyzer? analyzerFor(String exerciseId) {
  for (final make in [squat, pushUp, romanianDeadlift, barbellCurl, shoulderPress]) {
    final a = make();
    if (a.exerciseIds.contains(exerciseId)) return a;
  }
  return null;
}

bool hasFormCheck(String exerciseId) => analyzerFor(exerciseId) != null;
