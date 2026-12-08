import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/plans.dart';
import '../logic/motivation.dart';
import '../logic/progress.dart';
import '../notify/reminders.dart';
import '../state/app_state.dart';
import 'coach_screen.dart';
import 'common.dart';
import 'milestones_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
import 'workout_screen.dart';

class _TodayData {
  _TodayData({
    required this.unfinished,
    required this.thisWeek,
    required this.streak,
    required this.day,
    required this.dayIndex,
    required this.suggestions,
    required this.newMilestones,
    this.recovery,
    this.reportStart,
    this.daysOff,
  });
  final Session? unfinished;
  final int thisWeek;
  final StreakInfo streak;
  final PlanDay day;
  final int dayIndex;
  final List<Suggestion> suggestions;
  final List<Milestone> newMilestones;
  final String? recovery;

  /// Lunes de la semana pasada si su informe está pendiente de ver.
  final DateTime? reportStart;

  /// Días sin entrenar (para el plan de regreso).
  final int? daysOff;

  bool get comeback => daysOff != null && daysOff! >= comebackDays;
}

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen>
    with RevisionWatcher<TodayScreen> {
  Future<_TodayData>? _future;
  bool _starting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppScope.of(context);
    if (revisionChanged(state.revision)) _future = _load(state);
  }

  Future<_TodayData> _load(AppState st) async {
    final now = DateTime.now();
    // Sin esperar: al terminar, el estado avisa y esta pantalla se recarga.
    if (st.healthEnabled) st.syncHealth();
    final unfinished = await st.db.unfinishedSession();
    final finished = await st.db.finishedSessions();
    final day = st.nextDay;
    final suggestions = <Suggestion>[];
    for (final item in day.items) {
      final last = await st.db.lastDoneSetsFor(item.exerciseId);
      suggestions.add(suggestFor(item, last));
    }
    final streak = streakWithJokers(finished, st.weeklyGoal, now);
    final milestones = computeMilestones(
      finishedDesc: finished,
      sets: await st.db.doneSets(),
      measures: await st.db.measures(),
      streak: streak,
      now: now,
    );

    // Informe de la semana pasada, si hubo entrenos y aún no lo has visto.
    final lastWeek = DateTime(weekStart(now).year, weekStart(now).month,
        weekStart(now).day - 7);
    final hadHistory =
        finished.any((s) => s.startedAt.isBefore(weekStart(now)));
    final reportPending = hadHistory && st.reportSeen != dateKey(lastWeek);

    // El recordatorio se recalcula cada vez que cambian los datos.
    Reminders.instance.reschedule(st);

    return _TodayData(
      unfinished: unfinished,
      thisWeek: sessionsThisWeek(finished, now),
      streak: streak,
      day: day,
      dayIndex: st.nextDayIndex,
      suggestions: suggestions,
      newMilestones: milestones.achieved
          .where((m) => !st.seenMilestones.contains(m.id))
          .toList(),
      recovery: st.healthEnabled
          ? recoveryHint(await st.db.daily(days: 14))
          : null,
      reportStart: reportPending ? lastWeek : null,
      daysOff: daysSinceLast(finished, now),
    );
  }

  Future<void> _start(_TodayData d, {bool comeback = false}) async {
    if (_starting) return;
    setState(() => _starting = true);
    final st = AppScope.read(context);
    final sets = <SetEntry>[];
    final count =
        comeback ? d.day.items.length.clamp(0, comebackExercises).toInt() : d.day.items.length;
    for (var i = 0; i < count; i++) {
      final item = d.day.items[i];
      final s = d.suggestions[i];
      final ex = item.exercise;
      final nSets = comeback ? comebackSets : item.sets + st.extraFor(item.exerciseId);
      final weight = comeback && s.weight != null
          ? roundTo(s.weight! * comebackLoad, ex.increment >= 2.5 ? 2.5 : ex.increment)
          : s.weight;
      for (var k = 0; k < nSets; k++) {
        sets.add(SetEntry(
          sessionId: 0,
          exerciseId: item.exerciseId,
          position: i,
          setIndex: k,
          weight: weight,
          targetMin: item.repMin,
          targetMax: item.repMax,
          restSec: item.rest,
        ));
      }
    }
    final id = await st.db.createSession(
      dayName: comeback ? '${d.day.name} · regreso' : d.day.name,
      planId: st.planId,
      dayIndex: d.dayIndex,
      sets: sets,
    );
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    setState(() => _starting = false);
    await _open(id);
  }

  Future<void> _open(int sessionId) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WorkoutScreen(sessionId: sessionId),
    ));
    if (mounted) AppScope.read(context).changed();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    return Scaffold(
      body: FutureBuilder<_TodayData>(
        future: _future,
        builder: (context, snap) {
          final d = snap.data;
          return CustomScrollView(
            slivers: [
              SliverAppBar.large(
                title: const Text('Hoy'),
                actions: [
                  IconButton(
                    tooltip: 'Coach',
                    icon: const Icon(Icons.forum_outlined),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CoachScreen(),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ajustes',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              if (d == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else
                SliverList.list(children: [
                  _WeekCard(
                      done: d.thisWeek, goal: st.weeklyGoal, streak: d.streak),
                  if (d.newMilestones.isNotEmpty)
                    _MilestoneCard(
                      milestones: d.newMilestones,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const MilestonesScreen(),
                        ),
                      ),
                      onDismiss: () => st.markMilestonesSeen(
                          d.newMilestones.map((m) => m.id)),
                    ),
                  if (d.reportStart != null)
                    _ReportCard(
                      start: d.reportStart!,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReportScreen(start: d.reportStart!),
                        ),
                      ),
                    ),
                  if (d.recovery != null) _RecoveryCard(text: d.recovery!),
                  if (d.unfinished != null)
                    _ResumeCard(
                      session: d.unfinished!,
                      onResume: () => _open(d.unfinished!.id),
                      onDiscard: () async {
                        final ok = await confirm(context,
                            title: '¿Descartar el entreno?',
                            message:
                                'Se borrarán las series de esta sesión sin terminar.',
                            confirmLabel: 'Descartar',
                            destructive: true);
                        if (!ok || !context.mounted) return;
                        await st.db.deleteSession(d.unfinished!.id);
                        st.changed();
                      },
                    )
                  else if (d.comeback)
                    _ComebackCard(
                      days: d.daysOff!,
                      dayName: d.day.name,
                      onStart: _starting ? null : () => _start(d, comeback: true),
                    ),
                  SectionTitle('Próximo entreno: ${d.day.name}'),
                  _DayPicker(
                    plan: st.plan,
                    selected: d.dayIndex,
                    onSelect: (i) {
                      HapticFeedback.selectionClick();
                      st.setNextDay(i);
                    },
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < d.day.items.length; i++)
                    _PlanItemTile(
                      item: d.day.items[i],
                      s: d.suggestions[i],
                      extra: st.extraFor(d.day.items[i].exerciseId),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                    child: FilledButton.icon(
                      onPressed: (_starting || d.unfinished != null)
                          ? null
                          : () => _start(d),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(d.unfinished != null
                          ? 'Termina o descarta el entreno a medias'
                          : d.comeback
                              ? 'Entreno completo'
                              : 'Empezar entreno'),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54)),
                    ),
                  ),
                ]),
            ],
          );
        },
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard(
      {required this.done, required this.goal, required this.streak});
  final int done;
  final int goal;
  final StreakInfo streak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final complete = done >= goal;
    final weeks = streak.weeks;
    final quiet = theme.textTheme.bodyMedium
        ?.copyWith(color: scheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: scheme.surfaceContainerLow,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    complete
                        ? 'Semana cumplida: $done de $goal entrenos'
                        : 'Esta semana: $done de $goal entrenos',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (weeks > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department,
                            size: 16, color: scheme.onPrimaryContainer),
                        const SizedBox(width: 4),
                        Text('$weeks',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimaryContainer)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < goal; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      margin: EdgeInsets.only(right: i == goal - 1 ? 0 : 6),
                      decoration: BoxDecoration(
                        color: i < done
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              weeks == 0
                  ? 'Cumple la semana para empezar una racha. Los días de descanso no la rompen.'
                  : 'Racha: $weeks ${weeks == 1 ? 'semana' : 'semanas'} cumpliendo tu plan.',
              style: quiet,
            ),
            const SizedBox(height: 4),
            Text(
              streak.jokerAvailable
                  ? 'Tienes 1 comodín este mes: una semana floja no rompe la racha.'
                  : 'Ya has usado el comodín de este mes.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard(
      {required this.milestones,
      required this.onOpen,
      required this.onDismiss});
  final List<Milestone> milestones;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = milestones.first;
    final more = milestones.length - 1;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: scheme.primaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.emoji_events, color: scheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    more == 0
                        ? 'Nuevo hito: ${first.title}'
                        : 'Nuevos hitos: ${first.title} y $more más',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onPrimaryContainer),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(first.detail,
                style: TextStyle(color: scheme.onPrimaryContainer)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onDismiss, child: const Text('Cerrar')),
                FilledButton(
                  onPressed: () {
                    onDismiss();
                    onOpen();
                  },
                  child: const Text('Ver hitos'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.start, required this.onOpen});
  final DateTime start;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: scheme.secondaryContainer,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Icon(Icons.insights, color: scheme.onSecondaryContainer),
        title: Text('Tu informe de la semana',
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSecondaryContainer)),
        subtitle: Text(
            'Semana del ${fmtShortDate(start)}: qué ha ido bien y qué ajustamos',
            style: TextStyle(color: scheme.onSecondaryContainer)),
        trailing:
            Icon(Icons.chevron_right, color: scheme.onSecondaryContainer),
        onTap: onOpen,
      ),
    );
  }
}

class _ComebackCard extends StatelessWidget {
  const _ComebackCard(
      {required this.days, required this.dayName, required this.onStart});
  final int days;
  final String dayName;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: scheme.tertiaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Plan de regreso',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onTertiaryContainer)),
            const SizedBox(height: 4),
            Text(
              'Llevas $days días sin entrenar, y no pasa nada. Vuelve con una '
              'sesión corta de $dayName: $comebackExercises ejercicios, '
              '$comebackSets series y un 10 % menos de carga. Unos 25 minutos.',
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Empezar sesión corta'),
              style:
                  FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard(
      {required this.session,
      required this.onResume,
      required this.onDiscard});
  final Session session;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: scheme.primaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${session.dayName} a medias',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            Text('Empezado el ${fmtDate(session.startedAt)}'),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: onDiscard, child: const Text('Descartar')),
                const SizedBox(width: 4),
                FilledButton(
                    onPressed: onResume, child: const Text('Continuar')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayPicker extends StatelessWidget {
  const _DayPicker(
      {required this.plan, required this.selected, required this.onSelect});
  final Plan plan;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: plan.days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) => ChoiceChip(
          label: Text(plan.days[i].name),
          selected: i == selected,
          onSelected: (_) => onSelect(i),
        ),
      ),
    );
  }
}

class _PlanItemTile extends StatelessWidget {
  const _PlanItemTile({required this.item, required this.s, this.extra = 0});
  final PlanItem item;
  final Suggestion s;
  final int extra;

  @override
  Widget build(BuildContext context) {
    final ex = item.exercise;
    final theme = Theme.of(context);
    final reps = ex.timed ? 's' : '';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(ex.name),
      subtitle: Text(s.text),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${item.sets + extra} × ${item.repMin}–${item.repMax}$reps',
              style: theme.textTheme.titleSmall),
          if (extra > 0)
            Text('+$extra del informe',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.tertiary)),
          if (s.weight != null)
            Text('${fmtKg(s.weight!)} kg',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.primary)),
        ],
      ),
    );
  }
}

class _RecoveryCard extends StatelessWidget {
  const _RecoveryCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: scheme.tertiaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.bedtime_outlined, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Quizá hoy toca un día suave',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(text,
                      style: TextStyle(color: scheme.onTertiaryContainer)),
                  const SizedBox(height: 6),
                  Text('Orientativo, según los datos de tu reloj.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onTertiaryContainer)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
