// Coach con IA: resumen de cifras para el servidor y cliente HTTP.
// Solo se envían números calculados por la app; nunca fotos, vídeo ni nombre.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../data/db.dart';
import '../data/exercises.dart';
import '../logic/motivation.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';

double _r1(double v) => (v * 10).round() / 10;

const _mainLifts = ['press_banca', 'sentadilla', 'pm_convencional', 'press_militar', 'dominadas'];

Future<Map<String, Object?>> buildCoachSummary(AppState st) async {
  final now = DateTime.now();
  final finished = await st.db.finishedSessions();
  final sets = await st.db.doneSets();
  final weights = await st.db.weights();
  final measures = await st.db.measures();
  final streak = streakWithJokers(finished, st.weeklyGoal, now);
  final ws = weekStart(now);
  final lastWeek = DateTime(ws.year, ws.month, ws.day - 7);
  final report = buildReport(
    start: lastWeek,
    finished: finished,
    sets: sets,
    weights: weights,
    plan: st.plan,
    extraSets: st.extraSets,
  );

  final weeks = <Map<String, Object?>>[];
  for (var k = 0; k < 4; k++) {
    final start = DateTime(ws.year, ws.month, ws.day - 7 * k);
    final end = DateTime(start.year, start.month, start.day + 7);
    bool inWeek(DateTime d) => !d.isBefore(start) && d.isBefore(end);
    final sess = finished.where((s) => inWeek(s.startedAt)).toList();
    final wsets = sets.where((d) => inWeek(d.date)).toList();
    weeks.add({
      'semana_desde': dateKey(start),
      'en_curso': k == 0,
      'entrenos': sess.length,
      'series': wsets.length,
      'volumen_kg': wsets.fold<double>(0, (a, d) => a + setVolume(d.set)).round(),
      'carga_srpe': sess.fold<double>(0, (a, s) => a + (s.srpe ?? 0)).round(),
    });
  }

  final lifts = <Map<String, Object?>>[];
  for (final id in _mainLifts) {
    final series = e1rmSeries(sets, id);
    if (series.isEmpty) continue;
    lifts.add({
      'ejercicio': exerciseFor(id).name,
      'sesiones': series.length,
      'primer_1rm_estimado_kg': _r1(series.first.y),
      'mejor_1rm_estimado_kg':
          _r1(series.map((p) => p.y).reduce((a, b) => a > b ? a : b)),
      'ultimo_1rm_estimado_kg': _r1(series.last.y),
      'fecha_ultima': dateKey(series.last.x),
    });
  }

  final since = now.subtract(const Duration(days: 28));
  final prs = prEvents(sets)
      .where((e) => e.date.isAfter(since))
      .map((e) => {
            'ejercicio': exerciseFor(e.exerciseId).name,
            'antes_kg': _r1(e.previous),
            'ahora_kg': _r1(e.value),
            'fecha': dateKey(e.date),
          })
      .toList();

  final avg = movingAverage(weights);
  final rate = weeklyRatePct(weights);
  final measureMap = <String, Object?>{};
  for (final part in BodyPart.values) {
    final m = measures.where((x) => x.part == part).toList();
    if (m.isEmpty) continue;
    measureMap[part.label.toLowerCase()] = {
      'primera_cm': m.first.cm,
      'ultima_cm': m.last.cm,
      'fecha_ultima': dateKey(m.last.date),
    };
  }

  final milestones = computeMilestones(
    finishedDesc: finished,
    sets: sets,
    measures: measures,
    streak: streak,
    now: now,
  );

  return {
    'objetivo': 'ganar fuerza y masa muscular',
    'hoy': dateKey(now),
    'plan': st.plan.name,
    'entrenos_por_semana': st.weeklyGoal,
    'proximo_entreno': st.nextDay.name,
    'series_extra_aceptadas': {
      for (final e in st.extraSets.entries)
        if (e.value > 0) exerciseFor(e.key).name: e.value,
    },
    'racha_semanas': streak.weeks,
    'comodin_disponible_este_mes': streak.jokerAvailable,
    'dias_desde_ultimo_entreno': daysSinceLast(finished, now),
    'entrenos_totales': finished.length,
    'ultimas_4_semanas': weeks,
    'basicos_1rm_estimado': lifts,
    'records_ultimas_4_semanas': prs,
    'series_semana_pasada_por_musculo': {
      for (final e in report.perMuscle.entries)
        if (e.key != Muscle.core) e.key.label: _r1(e.value),
    },
    'objetivo_series_por_musculo': 10,
    'ajustes_del_informe': report.adjustments.map((a) => a.text).toList(),
    'peso': avg.isEmpty
        ? null
        : {
            'media_7_dias_kg': _r1(avg.last.y),
            'ritmo_pct_semana': rate == null ? null : _r1(rate * 10) / 10,
            'proteina_objetivo_g': proteinTarget(avg.last.y),
          },
    'medidas': measureMap.isEmpty ? null : measureMap,
    'aviso_recuperacion': st.healthEnabled
        ? recoveryHint(await st.db.daily(days: 14))
        : null,
    'hitos_recientes':
        milestones.achieved.take(5).map((m) => m.title).toList(),
  };
}

class CoachException implements Exception {
  CoachException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CoachClient {
  CoachClient(String baseUrl, this.token)
      : base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  final String base;
  final String token;

  Future<Map<String, dynamic>> _request(String method, String path,
      {Object? body, Duration timeout = const Duration(seconds: 60)}) async {
    final uri = Uri.tryParse('$base$path');
    if (uri == null || !uri.hasScheme) {
      throw CoachException('La dirección del servidor no es válida.');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.openUrl(method, uri);
      req.headers.set('X-Forja-Token', token);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join();
      Map<String, dynamic> json;
      try {
        json = jsonDecode(text) as Map<String, dynamic>;
      } catch (_) {
        json = {};
      }
      if (res.statusCode == 401) {
        throw CoachException('El token no coincide con el del servidor.');
      }
      if (res.statusCode != 200) {
        throw CoachException(
            (json['detail'] ?? 'Error ${res.statusCode} del servidor.').toString());
      }
      return json;
    } on SocketException {
      throw CoachException('No llego al servidor. ¿Está encendido y en la '
          'misma red que el móvil?');
    } on TimeoutException {
      throw CoachException('El servidor tarda demasiado en responder.');
    } on HttpException catch (e) {
      throw CoachException('Error de conexión: ${e.message}');
    } finally {
      client.close();
    }
  }

  Future<String> health() async {
    final j = await _request('GET', '/health',
        timeout: const Duration(seconds: 10));
    return (j['model'] ?? '').toString();
  }

  Future<String> ask({
    required String mode,
    required Map<String, Object?> summary,
    List<Map<String, String>> messages = const [],
  }) async {
    final j = await _request('POST', '/coach', body: {
      'mode': mode,
      'summary': summary,
      'messages': messages,
    });
    final reply = j['reply'];
    if (reply is! String || reply.isEmpty) {
      throw CoachException('Respuesta vacía del coach.');
    }
    return reply;
  }
}
