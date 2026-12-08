import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/plans.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';

/// Configuración inicial y cambio de plan.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, this.editing = false});

  /// true cuando se abre desde Ajustes (no en el primer arranque).
  final bool editing;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late String _planId;
  final _weight = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _planId = AppScope.read(context).planId;
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final state = AppScope.read(context);
    final kg = parseNum(_weight.text);
    if (kg != null && kg > 20 && kg < 400) {
      await state.db.upsertWeight(DateTime.now(), kg);
    }
    await state.completeSetup(_planId);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    if (widget.editing) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            title: Text(widget.editing ? 'Tu plan' : 'Bienvenido a Forja'),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.list(children: [
              if (!widget.editing)
                Text(
                  'Plan para ganar fuerza y masa muscular. Cada semana la app '
                  'te propone cargas según lo que hiciste la anterior.',
                  style: theme.textTheme.bodyLarge,
                ),
              const SizedBox(height: 24),
              Text('¿Cuántos días puedes entrenar?',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              for (final p in plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _PlanCard(
                    plan: p,
                    selected: p.id == _planId,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _planId = p.id);
                    },
                  ),
                ),
              if (!widget.editing) ...[
                const SizedBox(height: 12),
                Text('Tu peso de hoy (opcional)',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'Sirve para calcular tu proteína diaria y vigilar el ritmo '
                  'de subida de peso.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _weight,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(suffixText: 'kg'),
                  ),
                ),
              ],
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
                child: Text(widget.editing ? 'Guardar' : 'Empezar'),
              ),
              if (widget.editing)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Si cambias de plan, empezarás por su primer día.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 40),
            ]),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(
      {required this.plan, required this.selected, required this.onTap});
  final Plan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(plan.name,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(plan.summary),
                    const SizedBox(height: 8),
                    Text(
                      plan.days.map((d) => d.name).join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? scheme.primary : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
