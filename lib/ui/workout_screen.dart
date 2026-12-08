import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/exercises.dart';
import '../data/plans.dart';
import '../form/form_rules.dart';
import '../health/health_service.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'exercises_screen.dart';
import 'form_check_screen.dart';
import 'settings_screen.dart';

/// Entreno en curso: registro de series, descanso y récords.
class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key, required this.sessionId});
  final int sessionId;

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _Ctrls {
  _Ctrls(SetEntry s)
      : kg = TextEditingController(
            text: s.weight == null ? '' : fmtKg(s.weight!)),
        reps = TextEditingController(text: s.reps?.toString() ?? '');
  final TextEditingController kg;
  final TextEditingController reps;
  void dispose() {
    kg.dispose();
    reps.dispose();
  }
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  Session? _session;
  List<SetEntry> _sets = [];
  final Map<int, _Ctrls> _ctrls = {};
  Map<String, double> _prevBest = {};
  final Map<String, double> _sessionBest = {};
  bool _loading = true;

  Timer? _ticker;
  int? _restLeft;
  int _restTotal = 0;

  AppState get _st => AppScope.read(context);

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final db = _st.db;
    final session = await db.session(widget.sessionId);
    final sets = await db.sessionSets(widget.sessionId);
    final history = await db.doneSets();
    if (!mounted) return;
    setState(() {
      _session = session;
      _sets = sets;
      _prevBest = bestE1rmByExercise(history, excludeSession: widget.sessionId);
      for (final s in sets.where((s) => s.done)) {
        final v = e1rm(s.weight, s.reps);
        if (v != null && v > (_sessionBest[s.exerciseId] ?? 0)) {
          _sessionBest[s.exerciseId] = v;
        }
      }
      _loading = false;
    });
  }

  void _tick() {
    if (!mounted) return;
    var finished = false;
    setState(() {
      if (_restLeft != null) {
        _restLeft = _restLeft! - 1;
        if (_restLeft! <= 0) {
          _restLeft = null;
          finished = true;
        }
      }
    });
    if (finished) _restFinished();
  }

  Future<void> _restFinished() async {
    await HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await HapticFeedback.heavyImpact();
  }

  void _startRest(int seconds) {
    setState(() {
      _restTotal = seconds;
      _restLeft = seconds;
    });
  }

  _Ctrls _ctrlFor(SetEntry s) => _ctrls.putIfAbsent(s.id, () => _Ctrls(s));

  Future<void> _save(SetEntry s) => _st.db.updateSet(s);

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
      ));
  }

  Future<void> _toggle(SetEntry s) async {
    final ex = exerciseFor(s.exerciseId);
    if (!s.done) {
      if (s.reps == null || s.reps! <= 0) {
        _snack(ex.timed
            ? 'Anota los segundos antes de marcar la serie.'
            : 'Anota las repeticiones antes de marcar la serie.');
        return;
      }
      HapticFeedback.selectionClick();
      setState(() => s.done = true);
      await _save(s);
      _checkRecord(s, ex);
      _startRest(s.restSec);
    } else {
      setState(() => s.done = false);
      await _save(s);
    }
  }

  void _checkRecord(SetEntry s, Exercise ex) {
    final v = e1rm(s.weight, s.reps);
    if (v == null) return;
    final prev = _prevBest[ex.id];
    final inSession = _sessionBest[ex.id] ?? 0;
    if (v > inSession) _sessionBest[ex.id] = v;
    if (prev != null && v > prev && v > inSession) {
      HapticFeedback.mediumImpact();
      _snack('Récord en ${ex.name}: 1RM estimado ${fmtKg(v)} kg '
          '(antes ${fmtKg(prev)} kg).');
    }
  }

  List<int> get _positions {
    final ps = _sets.map((s) => s.position).toSet().toList()..sort();
    return ps;
  }

  Future<void> _addSet(int position) async {
    final group = _sets.where((s) => s.position == position).toList();
    final last = group.last;
    final s = SetEntry(
      sessionId: widget.sessionId,
      exerciseId: last.exerciseId,
      position: position,
      setIndex: last.setIndex + 1,
      weight: last.weight,
      targetMin: last.targetMin,
      targetMax: last.targetMax,
      restSec: last.restSec,
    );
    s.id = await _st.db.insertSet(s);
    HapticFeedback.selectionClick();
    setState(() {
      final at = _sets.indexOf(last) + 1;
      _sets.insert(at, s);
    });
  }

  /// Quita la serie de la lista en el acto (lo exige Dismissible) y luego
  /// la borra de la base de datos.
  void _removeSet(SetEntry s) {
    setState(() => _sets.remove(s));
    final c = _ctrls.remove(s.id);
    // Los campos de texto se desmontan en el siguiente frame: se liberan
    // sus controladores después.
    WidgetsBinding.instance.addPostFrameCallback((_) => c?.dispose());
    _st.db.deleteSet(s.id);
  }

  Future<void> _removeExercise(int position) async {
    final ex = exerciseFor(
        _sets.firstWhere((s) => s.position == position).exerciseId);
    final ok = await confirm(context,
        title: '¿Quitar ${ex.name}?',
        message: 'Se borrarán sus series de este entreno.',
        confirmLabel: 'Quitar',
        destructive: true);
    if (!ok) return;
    if (!mounted) return;
    for (final s in _sets.where((s) => s.position == position).toList()) {
      _removeSet(s);
    }
  }

  Future<void> _addExercise() async {
    final ex = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _ExercisePickerSheet(),
    );
    if (ex == null || !mounted) return;
    final repMin = ex.compound ? 6 : 10;
    final repMax = ex.compound ? 10 : 15;
    final item = PlanItem(ex.id, 3, repMin, repMax);
    final last = await _st.db.lastDoneSetsFor(ex.id);
    final sug = suggestFor(item, last);
    final position = _sets.isEmpty ? 0 : _positions.last + 1;
    final added = <SetEntry>[];
    for (var k = 0; k < item.sets; k++) {
      final s = SetEntry(
        sessionId: widget.sessionId,
        exerciseId: ex.id,
        position: position,
        setIndex: k,
        weight: sug.weight,
        targetMin: repMin,
        targetMax: repMax,
        restSec: item.rest,
      );
      s.id = await _st.db.insertSet(s);
      added.add(s);
    }
    if (!mounted) return;
    setState(() => _sets.addAll(added));
  }

  Future<void> _discard() async {
    final ok = await confirm(context,
        title: '¿Descartar el entreno?',
        message: 'Se borrarán todas las series de esta sesión.',
        confirmLabel: 'Descartar',
        destructive: true);
    if (!ok || !mounted) return;
    await _st.db.deleteSession(widget.sessionId);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _finish() async {
    final st = _st;
    final done = _sets.where((s) => s.done).toList();
    final pending = _sets.where((s) => !s.done).toList();
    if (done.isEmpty) {
      final ok = await confirm(context,
          title: 'No has marcado ninguna serie',
          message: '¿Quieres descartar este entreno?',
          confirmLabel: 'Descartar',
          destructive: true);
      if (!ok || !mounted) return;
      await st.db.deleteSession(widget.sessionId);
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (pending.isNotEmpty) {
      final ok = await confirm(context,
          title: '¿Terminar el entreno?',
          message:
              'Quedan ${pending.length} series sin marcar. No se guardarán.',
          confirmLabel: 'Terminar');
      if (!ok || !mounted) return;
    }
    for (final s in pending) {
      await st.db.deleteSet(s.id);
    }
    await st.db.finishSession(widget.sessionId);
    final session = _session;
    if (session != null &&
        session.dayIndex != null &&
        session.planId == st.planId) {
      await st.advanceDay(session.dayIndex!);
    }
    HapticFeedback.heavyImpact();

    final volume = done
        .where((s) => !exerciseFor(s.exerciseId).timed)
        .fold<double>(0, (a, s) => a + (s.weight ?? 0) * (s.reps ?? 0));
    final records = <String>[];
    _sessionBest.forEach((id, v) {
      final prev = _prevBest[id];
      if (prev != null && v > prev) {
        records.add('${exerciseFor(id).name}: ${fmtKg(v)} kg');
      }
    });
    final duration = session == null
        ? Duration.zero
        : DateTime.now().difference(session.startedAt);

    // Datos del reloj: guardar el entreno y leer el pulso de la sesión.
    String? heart;
    if (st.healthEnabled && session != null) {
      final end = DateTime.now();
      HealthService.instance.writeWorkout(session.startedAt, end, session.dayName);
      final finished = await st.db.session(widget.sessionId);
      if (finished != null && await st.fillSessionHeart(finished, notify: false)) {
        final s2 = await st.db.session(widget.sessionId);
        if (s2 != null && s2.avgHr != null) {
          heart = heartLine(s2.avgHr!, s2.maxHr!, s2.kcalWatch);
        }
      }
    }

    if (!mounted) return;
    final rpe = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _SummarySheet(
        duration: duration,
        sets: done.length,
        volume: volume,
        records: records,
        heart: heart,
      ),
    );
    if (rpe != null) await st.db.setSessionRpe(widget.sessionId, rpe);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final elapsed =
        session == null ? '' : fmtDuration(DateTime.now().difference(session.startedAt));
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(session?.dayName ?? 'Entreno'),
            if (elapsed.isNotEmpty)
              Text(elapsed, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: FilledButton.tonal(
              onPressed: _loading ? null : _finish,
              child: const Text('Terminar'),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'discard') _discard();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'discard', child: Text('Descartar entreno')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator.adaptive())
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 120),
                children: [
                  for (final p in _positions) _exerciseCard(p),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: OutlinedButton.icon(
                      onPressed: _addExercise,
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir ejercicio'),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                    ),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _restLeft == null
          ? null
          : _RestBar(
              left: _restLeft!,
              total: _restTotal,
              onAdd: () => setState(() {
                _restLeft = _restLeft! + 15;
                _restTotal += 15;
              }),
              onSkip: () => setState(() => _restLeft = null),
            ),
    );
  }

  Widget _exerciseCard(int position) {
    final group = _sets.where((s) => s.position == position).toList();
    final first = group.first;
    final ex = exerciseFor(first.exerciseId);
    final theme = Theme.of(context);
    final unit = ex.timed ? 's' : '';
    final best = _prevBest[ex.id];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.only(left: 16, right: 4),
            title: Text(ex.name,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            subtitle: Text(
              '${first.targetMin}–${first.targetMax}$unit · descanso ${fmtClock(first.restSec)}'
              '${best == null ? '' : ' · récord 1RM ${fmtKg(best)} kg'}',
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ExerciseDetailScreen(exercise: ex),
            )),
            trailing: PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'remove') _removeExercise(position);
                if (v == 'form') {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    fullscreenDialog: true,
                    builder: (_) =>
                        FormCheckScreen(analyzer: analyzerFor(ex.id)!),
                  ));
                }
              },
              itemBuilder: (_) => [
                if (hasFormCheck(ex.id))
                  const PopupMenuItem(
                      value: 'form', child: Text('Revisar técnica con la cámara')),
                const PopupMenuItem(
                    value: 'remove', child: Text('Quitar ejercicio')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                SizedBox(
                    width: 28,
                    child: Text('#',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall)),
                const SizedBox(width: 8),
                Expanded(
                    flex: 3,
                    child: Text(ex.bodyweight ? 'Lastre' : 'Kg',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall)),
                const SizedBox(width: 20),
                Expanded(
                    flex: 2,
                    child: Text(ex.timed ? 'Seg' : 'Reps',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall)),
                const SizedBox(width: 8),
                SizedBox(
                    width: 60,
                    child: Text('RIR',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall)),
                const SizedBox(width: 52),
              ],
            ),
          ),
          for (var i = 0; i < group.length; i++) _setRow(group[i], i, ex),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _addSet(position),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Añadir serie'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _setRow(SetEntry s, int index, Exercise ex) {
    final c = _ctrlFor(s);
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('set-${s.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: scheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
      ),
      onDismissed: (_) => _removeSet(s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        color: s.done
            ? scheme.primaryContainer.withValues(alpha: 0.6)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text('${index + 1}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: TextField(
                controller: c.kg,
                textAlign: TextAlign.center,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(hintText: ex.bodyweight ? '0' : 'kg'),
                onChanged: (v) {
                  s.weight = parseNum(v);
                  _save(s);
                },
              ),
            ),
            const SizedBox(width: 20, child: Text('×', textAlign: TextAlign.center)),
            Expanded(
              flex: 2,
              child: TextField(
                controller: c.reps,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                decoration:
                    InputDecoration(hintText: '${s.targetMin}–${s.targetMax}'),
                onChanged: (v) {
                  s.reps = int.tryParse(v);
                  _save(s);
                },
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 60,
              child: _RirButton(
                value: s.rir,
                onChanged: (v) {
                  setState(() => s.rir = v);
                  _save(s);
                },
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 48,
              child: s.done
                  ? IconButton.filled(
                      onPressed: () => _toggle(s),
                      icon: const Icon(Icons.check),
                      tooltip: 'Desmarcar',
                    )
                  : IconButton.outlined(
                      onPressed: () => _toggle(s),
                      icon: const Icon(Icons.check),
                      tooltip: 'Marcar como hecha',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RirButton extends StatelessWidget {
  const _RirButton({required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int?> onChanged;

  static const _labels = {
    0: '0 · al fallo',
    1: '1 en reserva',
    2: '2 en reserva',
    3: '3 en reserva',
    4: '4 o más',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<int>(
      tooltip: 'Repeticiones en reserva',
      initialValue: value,
      onSelected: (v) => onChanged(v < 0 ? null : v),
      itemBuilder: (_) => [
        for (final e in _labels.entries)
          PopupMenuItem<int>(value: e.key, child: Text(e.value)),
        const PopupMenuItem<int>(value: -1, child: Text('Sin anotar')),
      ],
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(value == null ? '–' : '$value'),
      ),
    );
  }
}

class _RestBar extends StatelessWidget {
  const _RestBar(
      {required this.left,
      required this.total,
      required this.onAdd,
      required this.onSkip});
  final int left;
  final int total;
  final VoidCallback onAdd;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: total == 0 ? 0 : left / total,
              minHeight: 3,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
              child: Row(
                children: [
                  Text('Descanso',
                      style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer)),
                  const SizedBox(width: 12),
                  Text(
                    fmtClock(left),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const Spacer(),
                  TextButton(onPressed: onAdd, child: const Text('+15 s')),
                  FilledButton.tonal(
                      onPressed: onSkip, child: const Text('Saltar')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummarySheet extends StatefulWidget {
  const _SummarySheet({
    required this.duration,
    required this.sets,
    required this.volume,
    required this.records,
    this.heart,
  });
  final Duration duration;
  final int sets;
  final double volume;
  final List<String> records;
  final String? heart;

  @override
  State<_SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends State<_SummarySheet> {
  int? _rpe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(value,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.records.isEmpty
                ? 'Entreno completado'
                : '¡Entreno con récords!',
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Row(children: [
            stat(fmtDuration(widget.duration), 'duración'),
            stat('${widget.sets}', 'series'),
            stat('${fmtKg(widget.volume)} kg', 'volumen'),
          ]),
          if (widget.heart != null) ...[
            const SizedBox(height: 12),
            Text(widget.heart!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium),
          ],
          if (widget.records.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Nuevos récords (1RM estimado)',
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final r in widget.records)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(Icons.emoji_events_outlined,
                      size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r)),
                ]),
              ),
          ],
          const SizedBox(height: 24),
          Text('¿Qué tan duro ha sido el entreno?',
              style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            _rpe == null
                ? 'Del 1 (muy suave) al 10 (máximo). Sirve para medir tu carga semanal.'
                : '$_rpe · ${rpeLabels[_rpe]}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 1; i <= 10; i++)
                ChoiceChip(
                  label: Text('$i'),
                  selected: _rpe == i,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _rpe = i);
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_rpe),
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50)),
            child: const Text('Hecho'),
          ),
        ],
      ),
    );
  }
}

class _ExercisePickerSheet extends StatefulWidget {
  const _ExercisePickerSheet();

  @override
  State<_ExercisePickerSheet> createState() => _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends State<_ExercisePickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = exercises
        .where((e) =>
            q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.primary.label.toLowerCase().contains(q))
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar ejercicio o músculo',
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final e = list[i];
              return ListTile(
                title: Text(e.name),
                subtitle: Text('${e.primary.label} · ${e.equipment}'),
                onTap: () => Navigator.of(context).pop(e),
              );
            },
          ),
        ),
      ],
    );
  }
}
