import 'package:flutter/material.dart';

import '../data/db.dart';
import '../data/exercises.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'settings_screen.dart';

class _HistoryItem {
  _HistoryItem(this.session, this.sets);
  final Session session;
  final List<SetEntry> sets;

  double get volume => sets
      .where((s) => !exerciseFor(s.exerciseId).timed)
      .fold<double>(0, (a, s) => a + (s.weight ?? 0) * (s.reps ?? 0));
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with RevisionWatcher<HistoryScreen> {
  Future<List<_HistoryItem>>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _future = _load(st);
  }

  Future<List<_HistoryItem>> _load(AppState st) async {
    final sessions = await st.db.finishedSessions();
    final out = <_HistoryItem>[];
    for (final s in sessions) {
      final sets = await st.db.sessionSets(s.id);
      out.add(_HistoryItem(s, sets.where((x) => x.done).toList()));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<List<_HistoryItem>>(
        future: _future,
        builder: (context, snap) {
          final items = snap.data;
          return CustomScrollView(
            slivers: [
              const SliverAppBar.large(title: Text('Historial')),
              if (items == null)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else if (items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Aquí aparecerán tus entrenos terminados.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              else
                SliverList.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, indent: 20),
                  itemBuilder: (context, i) {
                    final it = items[i];
                    final names = <String>{
                      for (final s in it.sets) exerciseFor(s.exerciseId).name
                    };
                    return ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      title: Text('${it.session.dayName} · ${fmtDate(it.session.startedAt)}'),
                      subtitle: Text(
                        '${fmtDuration(it.session.duration)} · ${it.sets.length} series · '
                        '${fmtKg(it.volume)} kg\n${names.join(', ')}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _SessionDetailScreen(item: it),
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SessionDetailScreen extends StatefulWidget {
  const _SessionDetailScreen({required this.item});
  final _HistoryItem item;

  @override
  State<_SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<_SessionDetailScreen>
    with RevisionWatcher<_SessionDetailScreen> {
  late Session _session = widget.item.session;
  bool _reading = false;

  _HistoryItem get item => widget.item;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _reload(st);
  }

  Future<void> _reload(AppState st) async {
    final s = await st.db.session(item.session.id);
    if (s != null && mounted) setState(() => _session = s);
  }

  Future<void> _readHeart() async {
    final st = AppScope.read(context);
    setState(() => _reading = true);
    final ok = await st.fillSessionHeart(_session);
    if (!mounted) return;
    setState(() => _reading = false);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('No hay pulso de ese entreno. ¿Llevabas el reloj y '
            'ya ha sincronizado?'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final st = AppScope.of(context);
    final session = _session;
    final positions = item.sets.map((s) => s.position).toSet().toList()..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(session.dayName),
        actions: [
          IconButton(
            tooltip: 'Borrar entreno',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context,
                  title: '¿Borrar este entreno?',
                  message: 'Desaparecerá del historial y de tus estadísticas.',
                  confirmLabel: 'Borrar',
                  destructive: true);
              if (!ok || !context.mounted) return;
              await st.db.deleteSession(session.id);
              st.changed();
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '${fmtDate(session.startedAt)} · ${fmtDuration(session.duration)} · '
              '${item.sets.length} series · ${fmtKg(item.volume)} kg',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (session.rpe != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                'Esfuerzo ${session.rpe}/10 (${rpeLabels[session.rpe]}) · '
                'carga ${session.srpe!.round()} (sRPE)',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (session.hasHeartData) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                heartLine(session.avgHr!, session.maxHr!, session.kcalWatch),
                style: theme.textTheme.bodyMedium,
              ),
            ),
            if (session.zoneMinutes != null)
              _ZoneBars(minutes: session.zoneMinutes!, trimp: session.trimp),
          ] else if (st.healthEnabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _reading ? null : _readHeart,
                  icon: const Icon(Icons.favorite_outline, size: 18),
                  label: Text(_reading ? 'Leyendo…' : 'Leer pulso del reloj'),
                ),
              ),
            ),
          for (final p in positions) ...[
            SectionTitle(exerciseFor(
                    item.sets.firstWhere((s) => s.position == p).exerciseId)
                .name),
            for (final (i, s) in item.sets
                .where((s) => s.position == p)
                .indexed)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: Text('${i + 1}', style: theme.textTheme.titleSmall),
                title: Text(_describe(s)),
                trailing: Text(
                  e1rm(s.weight, s.reps) == null
                      ? ''
                      : '1RM est. ${fmtKg(e1rm(s.weight, s.reps)!)} kg',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _describe(SetEntry s) {
    final ex = exerciseFor(s.exerciseId);
    final unit = ex.timed ? 's' : 'reps';
    final w = s.weight == null || s.weight == 0
        ? (ex.bodyweight ? 'Peso corporal' : '—')
        : '${fmtKg(s.weight!)} kg';
    final rir = s.rir == null ? '' : ' · RIR ${s.rir}';
    return '$w × ${s.reps ?? 0} $unit$rir';
  }
}

/// Minutos en cada zona de pulso de Edwards.
class _ZoneBars extends StatelessWidget {
  const _ZoneBars({required this.minutes, this.trimp});
  final List<double> minutes;
  final double? trimp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxM = minutes.fold<double>(0, (a, b) => b > a ? b : a);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trimp == null
                ? 'Tiempo en zonas de pulso'
                : 'Tiempo en zonas de pulso · carga ${trimp!.round()} (TRIMP)',
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (var z = 4; z >= 0; z--)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 64, child: Text('Zona ${z + 1}')),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: maxM == 0 ? 0 : minutes[z] / maxM,
                        minHeight: 10,
                        backgroundColor: scheme.surfaceContainerHighest,
                        color: Color.lerp(
                            scheme.primary, scheme.error, z / 4),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text('${minutes[z].round()} min',
                        textAlign: TextAlign.right),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
