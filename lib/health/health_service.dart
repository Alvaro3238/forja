// Conexión con Health Connect (Android) y HealthKit (iOS) mediante el plugin
// `health` 14. Desde la versión 14 las lecturas fallidas lanzan excepción,
// así que cada lectura va protegida y una falta de permisos no rompe la app.

import 'dart:io' show Platform;

import 'package:health/health.dart';

import '../data/db.dart';

class HeartSummary {
  HeartSummary({
    required this.avgHr,
    required this.maxHr,
    required this.zoneMinutes,
    required this.trimp,
    this.kcalWatch,
  });

  final double avgHr;
  final double maxHr;

  /// Minutos en las zonas de Edwards: 50–59, 60–69, 70–79, 80–89 y 90–100 %
  /// de la FC máxima.
  final List<double> zoneMinutes;

  /// TRIMP de Edwards: minutos de cada zona × su peso (1 a 5).
  final double trimp;
  final double? kcalWatch;
}

enum HealthAvailability { available, notInstalled, unsupported }

class HealthService {
  HealthService._();
  static final HealthService instance = HealthService._();

  final Health _health = Health();
  bool _configured = false;

  Future<void> _ensure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// iOS guarda la variabilidad como SDNN y Android como RMSSD: no son
  /// comparables entre sí, pero sí con tu propia media en el mismo móvil.
  HealthDataType get _hrvType => Platform.isIOS
      ? HealthDataType.HEART_RATE_VARIABILITY_SDNN
      : HealthDataType.HEART_RATE_VARIABILITY_RMSSD;

  List<HealthDataType> get _readTypes => [
        HealthDataType.HEART_RATE,
        HealthDataType.RESTING_HEART_RATE,
        _hrvType,
        HealthDataType.WEIGHT,
        HealthDataType.ACTIVE_ENERGY_BURNED,
      ];

  Future<HealthAvailability> availability() async {
    if (Platform.isIOS) return HealthAvailability.available;
    if (!Platform.isAndroid) return HealthAvailability.unsupported;
    try {
      await _ensure();
      final ok = await _health.isHealthConnectAvailable();
      return ok ? HealthAvailability.available : HealthAvailability.notInstalled;
    } catch (_) {
      return HealthAvailability.notInstalled;
    }
  }

  Future<void> installHealthConnect() async {
    await _ensure();
    await _health.installHealthConnect();
  }

  /// Pide permiso para leer pulso, recuperación, peso y calorías, y para
  /// escribir tus entrenos de fuerza.
  Future<bool> connect() async {
    try {
      await _ensure();
      final types = [..._readTypes, HealthDataType.WORKOUT];
      final permissions = [
        for (var i = 0; i < _readTypes.length; i++) HealthDataAccess.READ,
        HealthDataAccess.READ_WRITE,
      ];
      return await _health.requestAuthorization(types,
          permissions: permissions);
    } catch (_) {
      return false;
    }
  }

  double? _num(HealthDataPoint p) {
    final v = p.value;
    if (v is NumericHealthValue) return v.numericValue.toDouble();
    return null;
  }

  Future<List<HealthDataPoint>> _read(
      HealthDataType type, DateTime start, DateTime end) async {
    try {
      final points = await _health.getHealthDataFromTypes(
        types: [type],
        startTime: start,
        endTime: end,
      );
      return _health.removeDuplicates(points);
    } catch (_) {
      return [];
    }
  }

  /// Importa peso de la báscula, FC en reposo y variabilidad de los últimos
  /// [days] días.
  Future<void> syncDaily(Db db, {int days = 30}) async {
    await _ensure();
    final end = DateTime.now();
    final start = end.subtract(Duration(days: days));

    // Peso: el primer pesaje de cada día (suele ser el de la mañana).
    final weights = await _read(HealthDataType.WEIGHT, start, end);
    final firstOfDay = <String, HealthDataPoint>{};
    for (final p in weights) {
      final k = dateKey(p.dateFrom);
      final prev = firstOfDay[k];
      if (prev == null || p.dateFrom.isBefore(prev.dateFrom)) {
        firstOfDay[k] = p;
      }
    }
    for (final p in firstOfDay.values) {
      final kg = _num(p);
      if (kg != null && kg > 20 && kg < 400) {
        await db.insertWeightIfAbsent(p.dateFrom, kg);
      }
    }

    // FC en reposo y variabilidad: media de cada día.
    Future<Map<String, double>> dailyMean(HealthDataType t) async {
      final pts = await _read(t, start, end);
      final sums = <String, List<double>>{};
      for (final p in pts) {
        final v = _num(p);
        if (v == null || v <= 0) continue;
        sums.putIfAbsent(dateKey(p.dateFrom), () => []).add(v);
      }
      return {
        for (final e in sums.entries)
          e.key: e.value.reduce((a, b) => a + b) / e.value.length,
      };
    }

    final rhr = await dailyMean(HealthDataType.RESTING_HEART_RATE);
    final hrv = await dailyMean(_hrvType);
    for (final k in {...rhr.keys, ...hrv.keys}) {
      await db.upsertDaily(parseDateKey(k), restingHr: rhr[k], hrv: hrv[k]);
    }
  }

  /// Pulso y calorías del reloj durante una sesión.
  /// Devuelve null si no hay suficientes muestras (reloj no puesto o aún sin
  /// sincronizar).
  Future<HeartSummary?> sessionHeart(
      DateTime start, DateTime end, double hrMax) async {
    await _ensure();
    final points = await _read(HealthDataType.HEART_RATE, start, end);
    final samples = <(DateTime, double)>[
      for (final p in points)
        if (_num(p) != null && _num(p)! > 30) (p.dateFrom, _num(p)!),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (samples.length < 5) return null;

    final zones = List<double>.filled(5, 0);
    var weighted = 0.0;
    var seconds = 0.0;
    var maxHr = 0.0;
    for (var i = 0; i < samples.length; i++) {
      final (t, bpm) = samples[i];
      final next = i + 1 < samples.length
          ? samples[i + 1].$1
          : t.add(const Duration(seconds: 5));
      // Huecos largos (reloj quitado) no cuentan más de 60 s.
      final dt = (next.difference(t).inMilliseconds / 1000).clamp(0, 60).toDouble();
      weighted += bpm * dt;
      seconds += dt;
      if (bpm > maxHr) maxHr = bpm;
      final pct = bpm / hrMax;
      final zone = pct >= 0.9
          ? 4
          : pct >= 0.8
              ? 3
              : pct >= 0.7
                  ? 2
                  : pct >= 0.6
                      ? 1
                      : pct >= 0.5
                          ? 0
                          : -1;
      if (zone >= 0) zones[zone] += dt / 60;
    }
    if (seconds == 0) return null;
    var trimp = 0.0;
    for (var z = 0; z < 5; z++) {
      trimp += zones[z] * (z + 1);
    }

    final energy = await _read(HealthDataType.ACTIVE_ENERGY_BURNED, start, end);
    final kcal = energy.fold<double>(0, (a, p) => a + (_num(p) ?? 0));

    return HeartSummary(
      avgHr: weighted / seconds,
      maxHr: maxHr,
      zoneMinutes: zones,
      trimp: trimp,
      kcalWatch: kcal > 0 ? kcal : null,
    );
  }

  /// Guarda el entreno en Salud / Health Connect como fuerza.
  Future<bool> writeWorkout(DateTime start, DateTime end, String title) async {
    try {
      await _ensure();
      return await _health.writeWorkoutData(
        activityType: Platform.isIOS
            ? HealthWorkoutActivityType.TRADITIONAL_STRENGTH_TRAINING
            : HealthWorkoutActivityType.STRENGTH_TRAINING,
        start: start,
        end: end,
        title: title,
      );
    } catch (_) {
      return false;
    }
  }
}
