import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/exercises.dart';
import '../data/plans.dart';
import '../logic/motivation.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';

/// Informe de una semana (lunes a domingo) con lo que ha ido bien y los
/// ajustes propuestos para la siguiente.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.start});
  final DateTime start;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen>
    with RevisionWatcher<ReportScreen> {
  late DateTime _start = widget.start;
  Future<WeeklyReport>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _future = _load(st);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final st = AppScope.read(context);
      final key = dateKey(widget.start);
      if (st.reportSeen != key) st.markReportSeen(key);
    });
  }

  Future<WeeklyReport> _load(AppState st) async => buildReport(
        start: _start,
        finished: await st.db.finishedSessions(),
        sets: await st.db.doneSets(),
        weights: await st.db.weights(),
        plan: st.plan,
        extraSets: st.extraSets,
      );

  void _move(int weeks) {
    final next = DateTime(_start.year, _start.month, _start.day + 7 * weeks);
    if (next.isAfter(weekStart(DateTime.now()))) return;
    HapticFeedback.selectionClick();
    setState(() {
      _start = next;
      _future = _load(AppScope.read(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final theme = Theme.of(context);
    final isCurrent = !_start.isBefore(weekStart(DateTime.now()));
    return Scaffold(
      appBar: AppBar(
        title: Text('Semana del ${fmtShortDate(_start)}'),
        actions: [
          IconButton(
            tooltip: 'Semana anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _move(-1),
          ),
          IconButton(
            tooltip: 'Semana siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: isCurrent ? null : () => _move(1),
          ),
        ],
      ),
      body: FutureBuilder<WeeklyReport>(
        future: _future,
        builder: (context, snap) {
          final r = snap.data;
          if (r == null) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          Widget stat(String value, String label) => Expanded(
                child: Column(
                  children: [
                    Text(value,
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    Text(label,
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.center),
                  ],
                ),
              );
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              if (isCurrent)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text('Semana en curso: el informe se completa el domingo.',
                      style: theme.textTheme.bodySmall),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                child: Row(children: [
                  stat('${r.sessions}/${r.goal}', 'entrenos'),
                  stat('${r.sets}', 'series'),
                  stat('${fmtKg(r.volume / 1000)} t', 'volumen'),
                  stat(r.load == 0 ? '–' : '${r.load.round()}', 'carga'),
                ]),
              ),
              if (r.prevLoad != null && r.load > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    'Carga ${r.load >= r.prevLoad! ? '+' : ''}'
                    '${((r.load / r.prevLoad! - 1) * 100).round()} % frente a la '
                    'media de las 3 semanas anteriores.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              const SectionTitle('Lo que ha ido bien'),
              if (r.wins.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                      'Semana floja, y forma parte del proceso. Lo importante '
                      'es la siguiente: cumplir los entrenos del plan.'),
                )
              else
                for (final w in r.wins)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    leading: Icon(Icons.check_circle,
                        color: theme.colorScheme.primary),
                    title: Text(w, style: theme.textTheme.bodyLarge),
                  ),
              if (r.prs.isNotEmpty) ...[
                const SectionTitle('Récords'),
                for (final e in r.prs)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    leading: Icon(Icons.emoji_events_outlined,
                        color: theme.colorScheme.primary),
                    title: Text(exerciseFor(e.exerciseId).name),
                    trailing: Text(
                        '${fmtKg(e.previous)} → ${fmtKg(e.value)} kg'),
                  ),
              ],
              const SectionTitle('Series por músculo'),
              for (final m in Muscle.values.where((m) => m != Muscle.core))
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(width: 110, child: Text(m.label)),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (r.perMuscle[m]! / weeklySetGoal)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                            minHeight: 8,
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text('${fmtKg(r.perMuscle[m]!)}',
                            textAlign: TextAlign.right),
                      ),
                    ],
                  ),
                ),
              const SectionTitle('Para la semana siguiente'),
              for (final a in r.adjustments)
                _AdjustmentTile(
                  adjustment: a,
                  applied: a.exerciseId != null &&
                      st.extraFor(a.exerciseId!) > 0,
                  onApply: a.exerciseId == null || isCurrent
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          st.addExtraSet(a.exerciseId!);
                        },
                ),
              if (r.weightRate != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(
                    'Peso: ${r.weightRate! >= 0 ? '+' : ''}${fmtKg(r.weightRate!)} % '
                    'por semana. ${rateVerdict(r.weightRate!)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AdjustmentTile extends StatelessWidget {
  const _AdjustmentTile(
      {required this.adjustment, required this.applied, this.onApply});
  final Adjustment adjustment;
  final bool applied;
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Card(
        elevation: 0,
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(adjustment.text, style: theme.textTheme.bodyLarge),
              if (adjustment.exerciseId != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: applied
                      ? TextButton.icon(
                          onPressed: null,
                          icon: const Icon(Icons.check, size: 18),
                          label: const Text('Aplicado al plan'),
                        )
                      : FilledButton.tonal(
                          onPressed: onApply,
                          child: const Text('Aplicar'),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
