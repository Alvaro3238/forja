import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../coach/coach.dart';
import '../data/exercises.dart';
import '../health/health_service.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'setup_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  String get _healthName => Platform.isIOS ? 'Salud de Apple' : 'Health Connect';

  Future<void> _toggleHealth(bool on) async {
    final st = AppScope.read(context);
    if (!on) {
      await st.setHealthEnabled(false);
      return;
    }
    setState(() => _busy = true);
    final hs = HealthService.instance;
    final avail = await hs.availability();
    if (!mounted) return;
    if (avail == HealthAvailability.notInstalled) {
      setState(() => _busy = false);
      final ok = await confirm(context,
          title: 'Falta Health Connect',
          message: 'Para leer tu reloj y tu báscula, instala Health Connect '
              'desde Google Play y vuelve a activar esta opción.',
          confirmLabel: 'Instalar');
      if (ok) await hs.installHealthConnect();
      return;
    }
    if (avail == HealthAvailability.unsupported) {
      setState(() => _busy = false);
      return;
    }
    final granted = await hs.connect();
    if (!mounted) return;
    if (granted) {
      HapticFeedback.mediumImpact();
      await st.setHealthEnabled(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Sin permiso no puedo leer tus datos. Puedes darlo '
            'más tarde desde $_healthName.'),
      ));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _editBirthYear() async {
    final st = AppScope.read(context);
    final year = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (_) => _YearSheet(initial: st.birthYear),
    );
    if (year != null) await st.setBirthYear(year);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar.large(title: Text('Ajustes')),
          SliverList.list(children: [
            const SectionTitle('Entrenamiento'),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.calendar_view_week),
              title: const Text('Plan'),
              subtitle: Text(st.plan.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const SetupScreen(editing: true),
              )),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.cake_outlined),
              title: const Text('Año de nacimiento'),
              subtitle: Text(st.birthYear == null
                  ? 'Sin indicar: necesario para tus zonas de pulso'
                  : '${st.birthYear} · FC máxima estimada '
                      '${st.hrMax!.round()} ppm'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _editBirthYear,
            ),
            const SectionTitle('Motivación'),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Recordatorios'),
              subtitle: const Text(
                  'Como mucho uno al día, una hora antes de tu hora habitual, '
                  'y solo si te queda algún entreno esa semana.'),
              value: st.notificationsEnabled,
              onChanged: _busy
                  ? null
                  : (on) async {
                      setState(() => _busy = true);
                      final ok = await st.setNotificationsEnabled(on);
                      if (!mounted) return;
                      setState(() => _busy = false);
                      if (!ok) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                    'Sin permiso de notificaciones. Puedes '
                                    'darlo en los ajustes del móvil.')));
                      }
                    },
            ),
            if (st.extraSets.values.any((v) => v > 0))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.playlist_add),
                title: const Text('Series extra del informe'),
                subtitle: Text(st.extraSets.entries
                    .where((e) => e.value > 0)
                    .map((e) => '${exerciseFor(e.key).name} +${e.value}')
                    .join(', ')),
                trailing: TextButton(
                  onPressed: () async {
                    final ok = await confirm(context,
                        title: '¿Quitar las series extra?',
                        message: 'El plan vuelve a sus series originales.',
                        confirmLabel: 'Quitar');
                    if (ok) await st.resetExtraSets();
                  },
                  child: const Text('Quitar'),
                ),
              ),
            const SectionTitle('Coach con IA'),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: const Icon(Icons.forum_outlined),
              title: const Text('Servidor del coach'),
              subtitle: Text(st.coachConfigured
                  ? st.coachUrl
                  : 'Sin configurar: mira el README del proyecto'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                useSafeArea: true,
                builder: (_) => _CoachConfigSheet(
                    url: st.coachUrl, token: st.coachToken),
              ),
            ),
            const SectionTitle('Reloj y báscula'),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              secondary: const Icon(Icons.favorite_outline),
              title: Text('Conectar con $_healthName'),
              subtitle: const Text(
                  'Lee pulso, recuperación, peso y calorías. '
                  'Guarda tus entrenos de fuerza.'),
              value: st.healthEnabled,
              onChanged: _busy ? null : _toggleHealth,
            ),
            if (st.healthEnabled)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.sync),
                title: const Text('Sincronizar ahora'),
                onTap: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await st.syncHealth(force: true);
                        if (mounted) setState(() => _busy = false);
                      },
                trailing: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2))
                    : null,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                'Tus datos se quedan en el móvil. La FC máxima se estima con '
                'la fórmula de Tanaka (208 − 0,7 × edad), que puede desviarse '
                'unos 10 ppm en cualquier persona. Las calorías del reloj se '
                'muestran como rango porque los relojes suelen sobrestimarlas.',
                style: quiet,
              ),
            ),
            if (st.hrMax != null) ...[
              const SectionTitle('Tus zonas de pulso'),
              for (var z = 0; z < 5; z++)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: CircleAvatar(
                    radius: 14,
                    child: Text('${z + 1}'),
                  ),
                  title: Text('${50 + z * 10}–${z == 4 ? 100 : 59 + z * 10} %'),
                  trailing: Text(
                    '${(st.hrMax! * (0.5 + z * 0.1)).round()}–'
                    '${(st.hrMax! * (z == 4 ? 1.0 : 0.59 + z * 0.1)).round()} ppm',
                  ),
                ),
            ],
            const SizedBox(height: 32),
          ]),
        ],
      ),
    );
  }
}

class _CoachConfigSheet extends StatefulWidget {
  const _CoachConfigSheet({required this.url, required this.token});
  final String url;
  final String token;

  @override
  State<_CoachConfigSheet> createState() => _CoachConfigSheetState();
}

class _CoachConfigSheetState extends State<_CoachConfigSheet> {
  late final _url = TextEditingController(
      text: widget.url.isEmpty ? 'http://192.168.1.' : widget.url);
  late final _token = TextEditingController(text: widget.token);
  String? _status;
  bool _testing = false;
  bool _ok = false;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    try {
      final model = await CoachClient(_url.text, _token.text).health();
      if (!mounted) return;
      setState(() {
        _ok = true;
        _status = 'Conectado. Modelo: $model';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _status = e is CoachException ? e.message : '$e';
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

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
          Text('Servidor del coach',
              style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'Dirección', hintText: 'http://192.168.1.20:8000'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            autocorrect: false,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'Token (FORJA_TOKEN del servidor)'),
          ),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_status!,
                  style: TextStyle(
                      color: _ok
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error)),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _testing ? null : _test,
                  child: Text(_testing ? 'Probando…' : 'Probar conexión'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    await AppScope.read(context)
                        .setCoachConfig(_url.text, _token.text);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text('Guardar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Selector de año con rueda, como los selectores nativos.
class _YearSheet extends StatefulWidget {
  const _YearSheet({this.initial});
  final int? initial;

  @override
  State<_YearSheet> createState() => _YearSheetState();
}

class _YearSheetState extends State<_YearSheet> {
  static const _span = 80;
  late final int _first = DateTime.now().year - 90;
  late int _year = widget.initial ?? DateTime.now().year - 30;
  late final FixedExtentScrollController _ctrl =
      FixedExtentScrollController(initialItem: (_year - _first).clamp(0, _span - 1).toInt());

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Año de nacimiento',
                style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            SizedBox(
              height: 220,
              child: ListWheelScrollView.useDelegate(
                controller: _ctrl,
                itemExtent: 44,
                perspective: 0.003,
                physics: const FixedExtentScrollPhysics(),
                onSelectedItemChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _year = _first + i);
                },
                childDelegate: ListWheelChildBuilderDelegate(
                  childCount: _span,
                  builder: (c, i) => Center(
                    child: Text(
                      '${_first + i}',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight:
                            _first + i == _year ? FontWeight.w700 : FontWeight.w400,
                        color: _first + i == _year
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_year),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Texto corto para una sesión con datos del reloj.
String heartLine(double avgHr, double maxHr, double? kcal) {
  final base = 'Pulso medio ${avgHr.round()} ppm · máx. ${maxHr.round()}';
  if (kcal == null) return base;
  final (lo, hi) = kcalRange(kcal);
  return '$base · $lo–$hi kcal';
}
