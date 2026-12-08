import 'package:flutter/material.dart';

import '../data/exercises.dart';
import '../form/form_rules.dart';
import 'common.dart';
import 'form_check_screen.dart';

class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({super.key});

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final filtered = exercises
        .where((e) =>
            q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.primary.label.toLowerCase().contains(q) ||
            e.equipment.toLowerCase().contains(q))
        .toList();

    final byMuscle = <Muscle, List<Exercise>>{};
    for (final e in filtered) {
      byMuscle.putIfAbsent(e.primary, () => []).add(e);
    }

    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            const SliverAppBar.large(title: Text('Ejercicios')),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar por nombre, músculo o material',
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
            ),
            if (filtered.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('Ningún ejercicio coincide.')),
              ),
            for (final m in Muscle.values)
              if (byMuscle[m] != null) ...[
                SliverToBoxAdapter(child: SectionTitle(m.label)),
                SliverList.builder(
                  itemCount: byMuscle[m]!.length,
                  itemBuilder: (context, i) {
                    final e = byMuscle[m]![i];
                    return ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(e.name),
                      subtitle: Text(e.equipment),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ExerciseDetailScreen(exercise: e),
                        ),
                      ),
                    );
                  },
                ),
              ],
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({super.key, required this.exercise});
  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final e = exercise;

    Widget bullets(List<String> items, IconData icon, Color color) => Column(
          children: [
            for (final t in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: color),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t, style: theme.textTheme.bodyLarge)),
                  ],
                ),
              ),
          ],
        );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(title: Text(e.name)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.list(children: [
              // Hueco del vídeo: se grabará con un profesional (dos ángulos).
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_circle_outline,
                          size: 48, color: scheme.onSurfaceVariant),
                      const SizedBox(height: 8),
                      Text('Vídeo pendiente de grabar',
                          style: TextStyle(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
              if (hasFormCheck(e.id)) ...[
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      fullscreenDialog: true,
                      builder: (_) =>
                          FormCheckScreen(analyzer: analyzerFor(e.id)!),
                    ),
                  ),
                  icon: const Icon(Icons.accessibility_new),
                  label: const Text('Revisar técnica con la cámara'),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text(e.primary.label)),
                  for (final m in e.secondary)
                    Chip(
                      label: Text(m.label),
                      backgroundColor: scheme.surfaceContainerLow,
                    ),
                  Chip(
                    avatar: const Icon(Icons.fitness_center, size: 16),
                    label: Text(e.equipment),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Claves de técnica', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              bullets(e.cues, Icons.check_circle_outline, scheme.primary),
              const SizedBox(height: 16),
              Text('Errores comunes', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              bullets(e.mistakes, Icons.error_outline, scheme.error),
              if (e.easier != null || e.harder != null) ...[
                const SizedBox(height: 16),
                Text('Variantes', style: theme.textTheme.titleMedium),
                if (e.easier != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.south_east),
                    title: Text(e.easier!),
                    subtitle: const Text('Más fácil'),
                  ),
                if (e.harder != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.north_east),
                    title: Text(e.harder!),
                    subtitle: const Text('Más difícil'),
                  ),
              ],
              const SizedBox(height: 24),
              Text(
                'Contenido pendiente de revisión por un profesional titulado.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 32),
            ]),
          ),
        ],
      ),
    );
  }
}
