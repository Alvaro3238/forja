import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../coach/coach.dart';
import '../data/db.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'settings_screen.dart';

class _Msg {
  _Msg(this.role, this.text);
  final String role; // 'user' | 'assistant'
  final String text;
}

class CoachScreen extends StatefulWidget {
  const CoachScreen({super.key});

  @override
  State<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends State<CoachScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _chat = [];
  bool _loadingWeekly = false;
  bool _sending = false;

  static const _suggestions = [
    '¿Cómo voy?',
    '¿Qué debería mejorar esta semana?',
    '¿Voy bien de ritmo de peso?',
    '¿Por qué no subo en press banca?',
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _weekKey => dateKey(weekStart(DateTime.now()));

  void _error(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(e is CoachException ? e.message : 'Algo ha fallado: $e'),
    ));
  }

  Future<void> _weekly() async {
    final st = AppScope.read(context);
    setState(() => _loadingWeekly = true);
    try {
      final summary = await buildCoachSummary(st);
      final text = await CoachClient(st.coachUrl, st.coachToken)
          .ask(mode: 'weekly', summary: summary);
      await st.saveCoachWeekly(_weekKey, text);
      HapticFeedback.lightImpact();
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _loadingWeekly = false);
    }
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final st = AppScope.read(context);
    setState(() {
      _chat.add(_Msg('user', text));
      _sending = true;
      _input.clear();
    });
    _toBottom();
    try {
      final summary = await buildCoachSummary(st);
      final history = _chat.length > 12 ? _chat.sublist(_chat.length - 12) : _chat;
      final reply = await CoachClient(st.coachUrl, st.coachToken).ask(
        mode: 'chat',
        summary: summary,
        messages: [
          for (final m in history) {'role': m.role, 'content': m.text},
        ],
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _chat.add(_Msg('assistant', reply)));
      _toBottom();
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (!st.coachConfigured) {
      return Scaffold(
        appBar: AppBar(title: const Text('Coach')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.forum_outlined, size: 56, color: scheme.primary),
              const SizedBox(height: 16),
              Text('Conecta tu servidor del coach',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'El coach usa la IA de Anthropic a través de un pequeño servidor '
                'en Python que guarda tu clave de API. Las instrucciones están '
                'en el README del proyecto.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const SettingsScreen())),
                child: const Text('Ir a Ajustes'),
              ),
            ],
          ),
        ),
      );
    }

    final hasWeekly = st.coachWeekKey == _weekKey && st.coachWeekText != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Coach')),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              behavior: HitTestBehavior.translucent,
              child: ListView(
                controller: _scroll,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Card(
                    elevation: 0,
                    color: scheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tu mensaje de la semana',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onPrimaryContainer)),
                          const SizedBox(height: 8),
                          if (_loadingWeekly)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: LinearProgressIndicator(),
                            )
                          else
                            Text(
                              hasWeekly
                                  ? st.coachWeekText!
                                  : 'Te escribo un resumen con tus cifras reales '
                                      'y un foco para esta semana.',
                              style: theme.textTheme.bodyLarge
                                  ?.copyWith(color: scheme.onPrimaryContainer),
                            ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _loadingWeekly ? null : _weekly,
                              child: Text(hasWeekly ? 'Actualizar' : 'Generar'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final m in _chat) _Bubble(msg: m),
                  if (_sending)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2),
                        ),
                      ),
                    ),
                  if (_chat.isEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in _suggestions)
                          ActionChip(
                              label: Text(s), onPressed: () => _send(s)),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Se envía un resumen de tus cifras (sin fotos ni nombre) a '
                    'tu servidor y a la API de Anthropic. El coach no da consejo '
                    'médico.',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                          hintText: 'Pregunta a tu coach'),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _send(),
                    icon: const Icon(Icons.arrow_upward),
                    tooltip: 'Enviar',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg});
  final _Msg msg;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = msg.role == 'user';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        decoration: BoxDecoration(
          color: mine ? scheme.primary : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: SelectableText(
          msg.text,
          style: TextStyle(
              color: mine ? scheme.onPrimary : scheme.onSurface, fontSize: 16),
        ),
      ),
    );
  }
}
