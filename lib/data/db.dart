// Almacenamiento local con SQLite. Todo funciona sin conexión.

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class Session {
  Session({
    required this.id,
    required this.startedAt,
    this.finishedAt,
    required this.dayName,
    this.planId,
    this.dayIndex,
    this.rpe,
    this.avgHr,
    this.maxHr,
    this.kcalWatch,
    this.trimp,
    this.zoneMinutes,
  });

  final int id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String dayName;
  final String? planId;
  final int? dayIndex;

  /// Esfuerzo percibido de la sesión, escala CR-10 (0–10).
  final int? rpe;
  final double? avgHr;
  final double? maxHr;

  /// Calorías activas que dio el reloj (sin corregir).
  final double? kcalWatch;

  /// Carga por zonas de frecuencia cardiaca (TRIMP de Edwards).
  final double? trimp;

  /// Minutos en las zonas 1 a 5 de Edwards.
  final List<double>? zoneMinutes;

  Duration get duration =>
      (finishedAt ?? DateTime.now()).difference(startedAt);

  /// Carga por esfuerzo percibido (sRPE de Foster): RPE × minutos.
  double? get srpe => rpe == null ? null : rpe! * duration.inMinutes.toDouble();

  bool get hasHeartData => avgHr != null;

  static Session fromRow(Map<String, Object?> r) {
    final zones = r['zone_minutes'] as String?;
    return Session(
      id: r['id'] as int,
      startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
      finishedAt: r['finished_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(r['finished_at'] as int),
      dayName: r['day_name'] as String,
      planId: r['plan_id'] as String?,
      dayIndex: r['day_index'] as int?,
      rpe: r['rpe'] as int?,
      avgHr: (r['avg_hr'] as num?)?.toDouble(),
      maxHr: (r['max_hr'] as num?)?.toDouble(),
      kcalWatch: (r['kcal_watch'] as num?)?.toDouble(),
      trimp: (r['trimp'] as num?)?.toDouble(),
      zoneMinutes: zones == null || zones.isEmpty
          ? null
          : zones.split(',').map((z) => double.tryParse(z) ?? 0).toList(),
    );
  }
}

class SetEntry {
  SetEntry({
    this.id = 0,
    required this.sessionId,
    required this.exerciseId,
    required this.position,
    required this.setIndex,
    this.weight,
    this.reps,
    this.rir,
    this.done = false,
    required this.targetMin,
    required this.targetMax,
    required this.restSec,
  });

  int id;
  final int sessionId;
  final String exerciseId;
  final int position;
  int setIndex;
  double? weight;
  int? reps;
  int? rir;
  bool done;
  final int targetMin;
  final int targetMax;
  final int restSec;

  Map<String, Object?> toRow() => {
        'session_id': sessionId,
        'exercise_id': exerciseId,
        'position': position,
        'set_index': setIndex,
        'weight': weight,
        'reps': reps,
        'rir': rir,
        'done': done ? 1 : 0,
        'target_min': targetMin,
        'target_max': targetMax,
        'rest_sec': restSec,
      };

  static SetEntry fromRow(Map<String, Object?> r) => SetEntry(
        id: r['id'] as int,
        sessionId: r['session_id'] as int,
        exerciseId: r['exercise_id'] as String,
        position: r['position'] as int,
        setIndex: r['set_index'] as int,
        weight: (r['weight'] as num?)?.toDouble(),
        reps: r['reps'] as int?,
        rir: r['rir'] as int?,
        done: (r['done'] as int) == 1,
        targetMin: (r['target_min'] as int?) ?? 8,
        targetMax: (r['target_max'] as int?) ?? 12,
        restSec: (r['rest_sec'] as int?) ?? 90,
      );
}

/// Serie hecha junto con la fecha de su sesión (para estadísticas).
class DatedSet {
  DatedSet(this.set, this.date);
  final SetEntry set;
  final DateTime date;
}

class BodyWeight {
  BodyWeight(this.date, this.kg);
  final DateTime date;
  final double kg;
}

/// Perímetros corporales.
enum BodyPart {
  brazo('Brazo'),
  pecho('Pecho'),
  cintura('Cintura'),
  muslo('Muslo');

  const BodyPart(this.label);
  final String label;
}

class Measure {
  Measure(this.date, this.part, this.cm);
  final DateTime date;
  final BodyPart part;
  final double cm;
}

class ProgressPhoto {
  ProgressPhoto(this.id, this.date, this.path);
  final int id;
  final DateTime date;
  final String path;
}

/// Datos diarios de recuperación leídos del reloj.
class DailyRecovery {
  DailyRecovery(this.date, this.restingHr, this.hrv);
  final DateTime date;
  final double? restingHr;
  final double? hrv;
}

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String s) {
  final parts = s.split('-');
  return DateTime(
      int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

class Db {
  Db._(this._db);
  final Database _db;

  static Future<Db> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'forja.db'),
      version: 2,
      onCreate: (db, version) async {
        await _createV1(db);
        await _migrateV2(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateV2(db);
      },
    );
    return Db._(db);
  }

  static Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        started_at INTEGER NOT NULL,
        finished_at INTEGER,
        day_name TEXT NOT NULL,
        plan_id TEXT,
        day_index INTEGER
      )''');
    await db.execute('''
      CREATE TABLE sets(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        exercise_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        set_index INTEGER NOT NULL,
        weight REAL,
        reps INTEGER,
        rir INTEGER,
        done INTEGER NOT NULL DEFAULT 0,
        target_min INTEGER,
        target_max INTEGER,
        rest_sec INTEGER
      )''');
    await db.execute('CREATE INDEX idx_sets_session ON sets(session_id)');
    await db.execute('CREATE INDEX idx_sets_exercise ON sets(exercise_id)');
    await db.execute('''
      CREATE TABLE body(
        date TEXT PRIMARY KEY,
        weight REAL NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''');
  }

  /// Fase 2: datos del reloj en las sesiones, medidas, fotos y recuperación.
  static Future<void> _migrateV2(Database db) async {
    for (final col in [
      'rpe INTEGER',
      'avg_hr REAL',
      'max_hr REAL',
      'kcal_watch REAL',
      'trimp REAL',
      'zone_minutes TEXT',
    ]) {
      await db.execute('ALTER TABLE sessions ADD COLUMN $col');
    }
    await db.execute('''
      CREATE TABLE measures(
        date TEXT NOT NULL,
        part TEXT NOT NULL,
        cm REAL NOT NULL,
        PRIMARY KEY(date, part)
      )''');
    await db.execute('''
      CREATE TABLE photos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        path TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE daily(
        date TEXT PRIMARY KEY,
        resting_hr REAL,
        hrv REAL
      )''');
  }

  // ---------- Ajustes ----------

  Future<Map<String, String>> loadSettings() async {
    final rows = await _db.query('settings');
    return {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
  }

  Future<void> setSetting(String key, String value) async {
    await _db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- Sesiones ----------

  Future<int> createSession({
    required String dayName,
    required String planId,
    required int dayIndex,
    required List<SetEntry> sets,
  }) async {
    return _db.transaction((txn) async {
      final id = await txn.insert('sessions', {
        'started_at': DateTime.now().millisecondsSinceEpoch,
        'day_name': dayName,
        'plan_id': planId,
        'day_index': dayIndex,
      });
      for (final s in sets) {
        final row = s.toRow()..['session_id'] = id;
        await txn.insert('sets', row);
      }
      return id;
    });
  }

  Future<Session?> unfinishedSession() async {
    final rows = await _db.query('sessions',
        where: 'finished_at IS NULL', orderBy: 'started_at DESC', limit: 1);
    return rows.isEmpty ? null : Session.fromRow(rows.first);
  }

  Future<Session?> session(int id) async {
    final rows =
        await _db.query('sessions', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Session.fromRow(rows.first);
  }

  Future<List<Session>> finishedSessions() async {
    final rows = await _db.query('sessions',
        where: 'finished_at IS NOT NULL', orderBy: 'started_at DESC');
    return rows.map(Session.fromRow).toList();
  }

  Future<void> finishSession(int id) async {
    await _db.update(
        'sessions', {'finished_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setSessionRpe(int id, int rpe) async {
    await _db.update('sessions', {'rpe': rpe},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setSessionHeart(
    int id, {
    required double avgHr,
    required double maxHr,
    required double trimp,
    required List<double> zoneMinutes,
    double? kcalWatch,
  }) async {
    await _db.update(
        'sessions',
        {
          'avg_hr': avgHr,
          'max_hr': maxHr,
          'trimp': trimp,
          'zone_minutes': zoneMinutes.map((z) => z.toStringAsFixed(1)).join(','),
          'kcal_watch': kcalWatch,
        },
        where: 'id = ?',
        whereArgs: [id]);
  }

  Future<void> deleteSession(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('sets', where: 'session_id = ?', whereArgs: [id]);
      await txn.delete('sessions', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------- Series ----------

  Future<List<SetEntry>> sessionSets(int sessionId) async {
    final rows = await _db.query('sets',
        where: 'session_id = ?',
        whereArgs: [sessionId],
        orderBy: 'position ASC, set_index ASC');
    return rows.map(SetEntry.fromRow).toList();
  }

  Future<int> insertSet(SetEntry s) => _db.insert('sets', s.toRow());

  Future<void> updateSet(SetEntry s) async {
    await _db.update('sets', s.toRow(), where: 'id = ?', whereArgs: [s.id]);
  }

  Future<void> deleteSet(int id) async {
    await _db.delete('sets', where: 'id = ?', whereArgs: [id]);
  }

  /// Todas las series completadas de sesiones terminadas, con su fecha.
  /// [includeSession] permite añadir una sesión en curso.
  Future<List<DatedSet>> doneSets({int? includeSession}) async {
    final rows = await _db.rawQuery('''
      SELECT sets.*, sessions.started_at AS s_started
      FROM sets JOIN sessions ON sets.session_id = sessions.id
      WHERE sets.done = 1
        AND (sessions.finished_at IS NOT NULL OR sessions.id = ?)
      ORDER BY sessions.started_at ASC, sets.position ASC, sets.set_index ASC
    ''', [includeSession ?? -1]);
    return rows
        .map((r) => DatedSet(
              SetEntry.fromRow(r),
              DateTime.fromMillisecondsSinceEpoch(r['s_started'] as int),
            ))
        .toList();
  }

  /// Series hechas del ejercicio en la última sesión terminada que lo incluyó.
  Future<List<SetEntry>> lastDoneSetsFor(String exerciseId) async {
    final rows = await _db.rawQuery('''
      SELECT sets.session_id FROM sets
      JOIN sessions ON sets.session_id = sessions.id
      WHERE sets.exercise_id = ? AND sets.done = 1
        AND sessions.finished_at IS NOT NULL
      ORDER BY sessions.started_at DESC
      LIMIT 1
    ''', [exerciseId]);
    if (rows.isEmpty) return [];
    final sid = rows.first['session_id'] as int;
    final sets = await _db.query('sets',
        where: 'session_id = ? AND exercise_id = ? AND done = 1',
        whereArgs: [sid, exerciseId],
        orderBy: 'set_index ASC');
    return sets.map(SetEntry.fromRow).toList();
  }

  // ---------- Peso corporal ----------

  Future<void> upsertWeight(DateTime date, double kg) async {
    await _db.insert('body', {'date': dateKey(date), 'weight': kg},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Peso de la báscula: no pisa lo que hayas anotado tú ese día.
  Future<void> insertWeightIfAbsent(DateTime date, double kg) async {
    await _db.insert('body', {'date': dateKey(date), 'weight': kg},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> deleteWeight(DateTime date) async {
    await _db.delete('body', where: 'date = ?', whereArgs: [dateKey(date)]);
  }

  Future<List<BodyWeight>> weights() async {
    final rows = await _db.query('body', orderBy: 'date ASC');
    return rows
        .map((r) => BodyWeight(parseDateKey(r['date'] as String),
            (r['weight'] as num).toDouble()))
        .toList();
  }

  // ---------- Medidas ----------

  Future<void> upsertMeasure(DateTime date, BodyPart part, double cm) async {
    await _db.insert(
        'measures', {'date': dateKey(date), 'part': part.name, 'cm': cm},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Measure>> measures() async {
    final rows = await _db.query('measures', orderBy: 'date ASC');
    final out = <Measure>[];
    for (final r in rows) {
      final part = BodyPart.values
          .where((b) => b.name == r['part'] as String)
          .firstOrNull;
      if (part == null) continue;
      out.add(Measure(parseDateKey(r['date'] as String), part,
          (r['cm'] as num).toDouble()));
    }
    return out;
  }

  // ---------- Fotos ----------

  Future<int> insertPhoto(DateTime date, String path) =>
      _db.insert('photos', {'date': dateKey(date), 'path': path});

  Future<List<ProgressPhoto>> photos() async {
    final rows = await _db.query('photos', orderBy: 'date DESC, id DESC');
    return rows
        .map((r) => ProgressPhoto(r['id'] as int,
            parseDateKey(r['date'] as String), r['path'] as String))
        .toList();
  }

  Future<void> deletePhoto(int id) async {
    await _db.delete('photos', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Recuperación ----------

  Future<void> upsertDaily(DateTime date,
      {double? restingHr, double? hrv}) async {
    final key = dateKey(date);
    final existing =
        await _db.query('daily', where: 'date = ?', whereArgs: [key]);
    final row = <String, Object?>{
      'date': key,
      'resting_hr':
          restingHr ?? (existing.isEmpty ? null : existing.first['resting_hr']),
      'hrv': hrv ?? (existing.isEmpty ? null : existing.first['hrv']),
    };
    await _db.insert('daily', row,
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<DailyRecovery>> daily({int days = 30}) async {
    final from = DateTime.now().subtract(Duration(days: days));
    final rows = await _db.query('daily',
        where: 'date >= ?', whereArgs: [dateKey(from)], orderBy: 'date ASC');
    return rows
        .map((r) => DailyRecovery(
              parseDateKey(r['date'] as String),
              (r['resting_hr'] as num?)?.toDouble(),
              (r['hrv'] as num?)?.toDouble(),
            ))
        .toList();
  }
}
