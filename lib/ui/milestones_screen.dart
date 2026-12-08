import 'package:flutter/material.dart';

import '../logic/motivation.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';

class MilestonesScreen extends StatefulWidget {
  const MilestonesScreen({super.key});

  @override
  State<MilestonesScreen> createState() => _MilestonesScreenState();
}

class _MilestonesScreenState extends State<MilestonesScreen>
    with RevisionWatcher<MilestonesScreen> {
  Future<MilestoneResult>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _future = _load(st);
  }

  Future<MilestoneResult> _load(AppState st) async {
    final finished = await st.db.finishedSessions();
    final now = DateTime.now();
    final result = computeMilestones(
      finishedDesc: finished,
      sets: await st.db.doneSets(),
      measures: await st.db.measures(),
      streak: streakWithJokers(finished, st.weeklyGoal, now),
      now: now,
    );
    final unseen = result.achieved
        .map((m) => m.id)
        .where((id) => !st.seenMilestones.contains(id))
        .toList();
    if (unseen.isNotEmpty) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => st.markMilestonesSeen(unseen));
    }
    return result;
  }

  static IconData _icon(MilestoneKind k) => switch (k) {
        MilestoneKind.constancia => Icons.local_fire_department,
        MilestoneKind.fuerza => Icons.fitness_center,
        MilestoneKind.volumen => Icons.stacked_bar_chart,
        MilestoneKind.cuerpo => Icons.straighten,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: FutureBuilder<MilestoneResult>(
        future: _future,
        builder: (context, snap) {
          final r = snap.data;
          return CustomScrollView(
            slivers: [
              const SliverAppBar.large(title: Text('Hitos')),
              if (r == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else
                SliverList.list(children: [
                  const SectionTitle('Lo próximo'),
                  for (final g in r.next.take(5))
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 6),
                      child: Row(
                        children: [
                          Icon(_icon(g.kind), color: scheme.onSurfaceVariant),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.title,
                                    style: theme.textTheme.titleSmall),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: g.progress,
                                    minHeight: 8,
                                    backgroundColor:
                                        scheme.surfaceContainerHighest,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 96,
                            child: Text(
                              '${fmtKg(g.current)} / ${fmtKg(g.target)} ${g.unit}',
                              textAlign: TextAlign.right,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  SectionTitle('Conseguidos (${r.achieved.length})'),
                  if (r.achieved.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Text('Termina tu primer entreno para desbloquear '
                          'el primer hito.'),
                    ),
                  for (final m in r.achieved)
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 20),
                      leading: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(_icon(m.kind),
                            color: scheme.onPrimaryContainer, size: 20),
                      ),
                      title: Text(m.title),
                      subtitle: Text(m.detail),
                      trailing: Text(fmtShortDate(m.date),
                          style: theme.textTheme.bodySmall),
                    ),
                  const SizedBox(height: 32),
                ]),
            ],
          );
        },
      ),
    );
  }
}
