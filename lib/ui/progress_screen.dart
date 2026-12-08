import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/exercises.dart';
import '../data/plans.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'line_chart.dart';
import 'milestones_screen.dart';
import 'photos_screen.dart';
import 'report_screen.dart';

class _ProgressData {
  _ProgressData(this.sets, this.weights, this.sessions, this.measures);
  final List<DatedSet> sets;
  final List<BodyWeight> weights;
  final List<Session> sessions;
  final List<Measure> measures;
}

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen>
    with RevisionWatcher<ProgressScreen> {
  Future<_ProgressData>? _future;
  String? _exerciseId;

  static const _preferred = [
    'press_banca',
    'sentadilla',
    'pm_convencional',
    'press_militar',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _future = _load(st);
  }

  Future<_ProgressData> _load(AppState st) async => _ProgressData(
        await st.db.doneSets(),
        await st.db.weights(),
        await st.db.finishedSessions(),
        await st.db.measures(),
      );

  BodyPart _part = BodyPart.brazo;

  Future<void> _addMeasures() async {
    final values = await showModalBottomSheet<Map<BodyPart, double>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _MeasuresSheet(),
    );
    if (values == null || values.isEmpty || !mounted) return;
    final st = AppScope.read(context);
    final now = DateTime.now();
    for (final e in values.entries) {
      await st.db.upsertMeasure(now, e.key, e.value);
    }
    HapticFeedback.selectionClick();
    st.changed();
  }

  Future<void> _addWeight() async {
    final kg = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _WeightSheet(),
    );
    if (kg == null || kg < 20 || kg > 400 || !mounted) return;
    final st = AppScope.read(context);
    await st.db.upsertWeight(DateTime.now(), kg);
    HapticFeedback.selectionClick();
    st.changed();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<_ProgressData>(
        future: _future,
        builder: (context, snap) {
          final d = snap.data;
          return CustomScrollView(
            slivers: [
              const SliverAppBar.large(title: Text('Progreso')),
              if (d == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else
                SliverList.list(children: [
                  ..._strength(d),
                  ..._volume(d),
                  ..._loadSection(d),
                  ..._measures(d),
                  ..._bodyWeight(d),
                  _photosTile(),
                  _linkTile(Icons.emoji_events_outlined, 'Hitos',
                      'Lo conseguido y lo próximo', const MilestonesScreen()),
                  _linkTile(
                      Icons.insights,
                      'Informe semanal',
                      'Qué ha ido bien y qué ajustar',
                      ReportScreen(
                          start: DateTime(
                              weekStart(DateTime.now()).year,
                              weekStart(DateTime.now()).month,
                              weekStart(DateTime.now()).day - 7))),
                  const SizedBox(height: 32),
                ]),
            ],
          );
        },
      ),
    );
  }

  // ---------- Fuerza ----------

  List<Widget> _strength(_ProgressData d) {
    final theme = Theme.of(context);
    final withData = <String>{
      for (final s in d.sets)
        if (e1rm(s.set.weight, s.set.reps) != null) s.set.exerciseId
    }.toList();
    withData.sort((a, b) {
      final ia = _preferred.indexOf(a);
      final ib = _preferred.indexOf(b);
      if (ia != -1 || ib != -1) {
        return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
      }
      return exerciseFor(a).name.compareTo(exerciseFor(b).name);
    });

    if (withData.isEmpty) {
      return [
        const SectionTitle('Fuerza'),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text(
              'Termina tu primer entreno y aquí verás cómo sube tu 1RM estimado.'),
        ),
      ];
    }

    final selected =
        withData.contains(_exerciseId) ? _exerciseId! : withData.first;
    final series = e1rmSeries(d.sets, selected);
    final best = series.map((p) => p.y).reduce((a, b) => a > b ? a : b);
    final gain = series.last.y - series.first.y;
    final gainPct = series.first.y == 0 ? 0 : gain / series.first.y * 100;

    return [
      const SectionTitle('Fuerza · 1RM estimado'),
      SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: withData.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) => ChoiceChip(
            label: Text(exerciseFor(withData[i]).name),
            selected: withData[i] == selected,
            onSelected: (_) {
              HapticFeedback.selectionClick();
              setState(() => _exerciseId = withData[i]);
            },
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: LineChart(line: series),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(
          series.length < 2
              ? 'Récord: ${fmtKg(best)} kg. Con más sesiones verás la tendencia.'
              : 'Récord: ${fmtKg(best)} kg · '
                  '${gain >= 0 ? '+' : ''}${fmtKg(gain)} kg '
                  '(${gain >= 0 ? '+' : ''}${fmtKg(gainPct.toDouble())} %) '
                  'desde tu primera sesión',
          style: theme.textTheme.bodyMedium,
        ),
      ),
    ];
  }

  // ---------- Volumen semanal ----------

  List<Widget> _volume(_ProgressData d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final perMuscle = weeklySetsByMuscle(d.sets, DateTime.now());
    final shown = Muscle.values.where((m) => m != Muscle.core).toList();
    return [
      const SectionTitle('Series esta semana'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          'Objetivo para ganar músculo: unas $weeklySetGoal series semanales '
          'por grupo. Los músculos secundarios cuentan media serie.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
      const SizedBox(height: 8),
      for (final m in shown)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
          child: Row(
            children: [
              SizedBox(width: 110, child: Text(m.label)),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (perMuscle[m]! / weeklySetGoal).clamp(0.0, 1.0).toDouble(),
                    minHeight: 8,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '${fmtKg(perMuscle[m]!)} / $weeklySetGoal',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  // ---------- Carga semanal ----------

  List<Widget> _loadSection(_ProgressData d) {
    final theme = Theme.of(context);
    final weeks = weeklyLoad(d.sessions, DateTime.now());
    final anyRpe = d.sessions.any((s) => s.rpe != null);
    return [
      const SectionTitle('Carga semanal'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(
          anyRpe
              ? 'Esfuerzo de cada entreno (1–10) × minutos, sumado por semana. '
                  'Subidas bruscas de una semana a otra suelen pasar factura.'
              : 'Al terminar cada entreno, puntúa del 1 al 10 lo duro que fue '
                  'y aquí verás tu carga semanal.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
      if (anyRpe)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: _LoadBars(weeks: weeks),
        ),
    ];
  }

  // ---------- Medidas ----------

  List<Widget> _measures(_ProgressData d) {
    final theme = Theme.of(context);
    final ofPart = d.measures.where((m) => m.part == _part).toList();
    final series = [for (final m in ofPart) Point(m.date, m.cm)];
    String? summary;
    if (ofPart.isNotEmpty) {
      final diff = ofPart.last.cm - ofPart.first.cm;
      summary = '${_part.label}: ${fmtKg(ofPart.last.cm)} cm'
          '${ofPart.length < 2 ? '' : ' (${diff >= 0 ? '+' : ''}${fmtKg(diff)} cm desde el primer registro)'}';
    }
    return [
      SectionTitle(
        'Medidas',
        trailing: FilledButton.tonalIcon(
          onPressed: _addMeasures,
          icon: const Icon(Icons.straighten, size: 18),
          label: const Text('Medir'),
        ),
      ),
      SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: BodyPart.values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final part = BodyPart.values[i];
            return ChoiceChip(
              label: Text(part.label),
              selected: part == _part,
              onSelected: (_) {
                HapticFeedback.selectionClick();
                setState(() => _part = part);
              },
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: LineChart(line: series, unit: 'cm'),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(
          summary ??
              'Mídete cada 2–4 semanas, en el mismo punto y por la mañana. '
                  'Si el brazo crece y la cintura se mantiene, lo ganado es '
                  'sobre todo músculo.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
    ];
  }

  Widget _linkTile(IconData icon, String title, String subtitle, Widget page) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => page)),
          ),
        ),
      );

  Widget _photosTile() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
        child: Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Fotos de progreso'),
            subtitle: const Text('Misma pose, misma luz: compara antes y después'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const PhotosScreen(),
            )),
          ),
        ),
      );

  // ---------- Peso corporal ----------

  List<Widget> _bodyWeight(_ProgressData d) {
    final theme = Theme.of(context);
    final ws = d.weights;
    final avg = movingAverage(ws);
    final rate = weeklyRatePct(ws);
    final latestAvg = avg.isEmpty ? null : avg.last.y;

    return [
      SectionTitle(
        'Peso corporal',
        trailing: FilledButton.tonalIcon(
          onPressed: _addWeight,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Peso de hoy'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LineChart(
          line: avg,
          dots: [for (final w in ws) Point(w.date, w.kg)],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (latestAvg != null)
              Text('Media de 7 días: ${fmtKg(latestAvg)} kg',
                  style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              rate == null
                  ? 'Con dos semanas de pesajes verás tu ritmo de subida. '
                      'Para ganar músculo, la referencia es un 0,25–0,5 % '
                      'de tu peso por semana.'
                  : 'Ritmo: ${rate >= 0 ? '+' : ''}${fmtKg(rate)} % por semana '
                      '(referencia 0,25–0,5 %). ${rateVerdict(rate)}',
              style: theme.textTheme.bodyMedium,
            ),
            if (latestAvg != null) ...[
              const SizedBox(height: 8),
              Text(
                'Proteína diaria orientativa: ${proteinTarget(latestAvg)} g '
                '(1,6 g por kg de peso).',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

/// Hoja para anotar el peso del día. Es dueña de su controlador para que se
/// libere cuando la hoja termina de cerrarse.
class _WeightSheet extends StatefulWidget {
  const _WeightSheet();

  @override
  State<_WeightSheet> createState() => _WeightSheetState();
}

class _WeightSheetState extends State<_WeightSheet> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(parseNum(_ctrl.text));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Peso de hoy',
              style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            'Pésate a la misma hora, mejor por la mañana. '
            'La app usa la media de 7 días.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(suffixText: 'kg'),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

class _LoadBars extends StatelessWidget {
  const _LoadBars({required this.weeks});
  final List<(DateTime, double)> weeks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxV = weeks.fold<double>(0, (a, w) => w.$2 > a ? w.$2 : a);
    return SizedBox(
      height: 150,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, w) in weeks.indexed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(w.$2 == 0 ? '' : '${w.$2.round()}',
                        style: theme.textTheme.labelSmall),
                    const SizedBox(height: 2),
                    Container(
                      height: maxV == 0 ? 2 : 2 + 100 * w.$2 / maxV,
                      decoration: BoxDecoration(
                        color: i == weeks.length - 1
                            ? scheme.primary
                            : scheme.primary.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(fmtShortDate(w.$1),
                        style: theme.textTheme.labelSmall,
                        maxLines: 1,
                        overflow: TextOverflow.clip),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hoja para anotar perímetros. Devuelve solo los que se han rellenado.
class _MeasuresSheet extends StatefulWidget {
  const _MeasuresSheet();

  @override
  State<_MeasuresSheet> createState() => _MeasuresSheetState();
}

class _MeasuresSheetState extends State<_MeasuresSheet> {
  final _ctrls = {for (final p in BodyPart.values) p: TextEditingController()};

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final out = <BodyPart, double>{};
    _ctrls.forEach((part, c) {
      final v = parseNum(c.text);
      if (v != null && v > 10 && v < 200) out[part] = v;
    });
    Navigator.of(context).pop(out);
  }

  static const _hints = {
    BodyPart.brazo: 'Brazo relajado, en la parte más ancha',
    BodyPart.pecho: 'A la altura de los pezones, tras soltar el aire',
    BodyPart.cintura: 'A la altura del ombligo, sin meter tripa',
    BodyPart.muslo: 'Parte más ancha, de pie y relajado',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Medidas de hoy',
              style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('Rellena solo las que quieras.',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          for (final part in BodyPart.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(part.label, style: theme.textTheme.titleSmall),
                        Text(_hints[part]!, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 100,
                    child: TextField(
                      controller: _ctrls[part],
                      textAlign: TextAlign.center,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(suffixText: 'cm'),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}
