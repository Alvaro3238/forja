// Fotos de progreso: cámara con plantilla, galería y comparador.
// Las fotos se guardan solo en el móvil, dentro de la carpeta de la app.

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/db.dart';
import '../logic/progress.dart';
import '../state/app_state.dart';
import 'common.dart';

/// Las rutas se guardan relativas: en iOS la carpeta de la app cambia de
/// ruta absoluta al actualizarla.
Future<String> _root() async => (await getApplicationDocumentsDirectory()).path;

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen>
    with RevisionWatcher<PhotosScreen> {
  Future<(String, List<ProgressPhoto>)>? _future;
  bool _selecting = false;
  final List<ProgressPhoto> _selected = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final st = AppScope.of(context);
    if (revisionChanged(st.revision)) _future = _load(st);
  }

  Future<(String, List<ProgressPhoto>)> _load(AppState st) async =>
      (await _root(), await st.db.photos());

  Future<void> _newPhoto(String root, List<ProgressPhoto> photos) async {
    final ghost = photos.isEmpty ? null : p.join(root, photos.first.path);
    final rel = await Navigator.of(context).push<String>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CaptureScreen(ghostPath: ghost),
    ));
    if (rel == null || !mounted) return;
    final st = AppScope.read(context);
    await st.db.insertPhoto(DateTime.now(), rel);
    st.changed();
  }

  void _tap(String root, ProgressPhoto photo) {
    if (_selecting) {
      HapticFeedback.selectionClick();
      setState(() {
        if (_selected.contains(photo)) {
          _selected.remove(photo);
        } else if (_selected.length < 2) {
          _selected.add(photo);
        }
      });
      if (_selected.length == 2) {
        final sorted = [..._selected]..sort((a, b) => a.date.compareTo(b.date));
        Navigator.of(context)
            .push(MaterialPageRoute<void>(
              builder: (_) => CompareScreen(
                root: root,
                before: sorted[0],
                after: sorted[1],
              ),
            ))
            .then((_) {
          if (mounted) {
            setState(() {
              _selecting = false;
              _selected.clear();
            });
          }
        });
      }
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _PhotoViewer(root: root, photo: photo),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<(String, List<ProgressPhoto>)>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        final root = data?.$1 ?? '';
        final photos = data?.$2 ?? const <ProgressPhoto>[];
        return Scaffold(
          appBar: AppBar(
            title: Text(_selecting
                ? 'Elige 2 fotos (${_selected.length}/2)'
                : 'Fotos de progreso'),
            actions: [
              if (photos.length >= 2)
                TextButton(
                  onPressed: () => setState(() {
                    _selecting = !_selecting;
                    _selected.clear();
                  }),
                  child: Text(_selecting ? 'Cancelar' : 'Comparar'),
                ),
            ],
          ),
          floatingActionButton: data == null || _selecting
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _newPhoto(root, photos),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Nueva foto'),
                ),
          body: data == null
              ? const Center(child: CircularProgressIndicator.adaptive())
              : photos.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Hazte la primera foto. A partir de la segunda, la '
                          'cámara te mostrará la anterior en transparencia para '
                          'que repitas la misma pose y el mismo encuadre.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3 / 4.6,
                      ),
                      itemCount: photos.length,
                      itemBuilder: (context, i) {
                        final ph = photos[i];
                        final sel = _selected.contains(ph);
                        return GestureDetector(
                          onTap: () => _tap(root, ph),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.file(
                                        File(p.join(root, ph.path)),
                                        fit: BoxFit.cover,
                                        cacheWidth: 360,
                                        errorBuilder: (_, __, ___) =>
                                            const ColoredBox(
                                                color: Colors.black12),
                                      ),
                                      if (sel)
                                        ColoredBox(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.35),
                                          child: const Center(
                                            child: Icon(Icons.check_circle,
                                                color: Colors.white, size: 36),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(fmtShortDate(ph.date),
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelMedium),
                            ],
                          ),
                        );
                      },
                    ),
        );
      },
    );
  }
}

// ---------- Cámara ----------

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, this.ghostPath});

  /// Foto anterior que se muestra en transparencia como plantilla.
  final String? ghostPath;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _ctrl;
  int _camIndex = 0;
  String? _error;
  bool _showGhost = true;
  int _timer = 10;
  int? _countdown;
  Timer? _tick;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  // El plugin no gestiona el ciclo de vida: liberamos la cámara al salir de
  // la app y la recuperamos al volver.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final c = _ctrl;
      if (c == null || !c.value.isInitialized) return;
      _ctrl = null;
      c.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      if (_ctrl == null && _cameras.isNotEmpty) _open();
    }
  }

  Future<void> _init() async {
    try {
      _cameras = await availableCameras();
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _error = e.description ?? 'No se pudo abrir la cámara.');
      }
      return;
    }
    if (!mounted) return;
    if (_cameras.isEmpty) {
      setState(() => _error = 'Este dispositivo no tiene cámara.');
      return;
    }
    final back = _cameras
        .indexWhere((c) => c.lensDirection == CameraLensDirection.back);
    _camIndex = back < 0 ? 0 : back;
    await _open();
  }

  Future<void> _open() async {
    if (_cameras.isEmpty) return;
    final old = _ctrl;
    _ctrl = null;
    await old?.dispose();
    final c = CameraController(
      _cameras[_camIndex],
      ResolutionPreset.high,
      enableAudio: false,
    );
    try {
      await c.initialize();
    } on CameraException catch (e) {
      await c.dispose();
      if (mounted) {
        setState(() => _error = e.code == 'CameraAccessDenied'
            ? 'Sin permiso de cámara. Actívalo en los ajustes del móvil.'
            : (e.description ?? 'No se pudo abrir la cámara.'));
      }
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() {
      _ctrl = c;
      _error = null;
    });
  }

  Future<void> _switch() async {
    if (_cameras.length < 2) return;
    HapticFeedback.selectionClick();
    _camIndex = (_camIndex + 1) % _cameras.length;
    await _open();
  }

  void _shoot() {
    if (_countdown != null || _saving) return;
    if (_timer == 0) {
      _take();
      return;
    }
    setState(() => _countdown = _timer);
    HapticFeedback.selectionClick();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final next = (_countdown ?? 1) - 1;
      if (next <= 0) {
        t.cancel();
        setState(() => _countdown = null);
        _take();
      } else {
        HapticFeedback.selectionClick();
        setState(() => _countdown = next);
      }
    });
  }

  Future<void> _take() async {
    final c = _ctrl;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) return;
    setState(() => _saving = true);
    try {
      final shot = await c.takePicture();
      final root = await _root();
      final dir = Directory(p.join(root, 'photos'));
      await dir.create(recursive: true);
      final name = 'foto_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(shot.path).copy(p.join(dir.path, name));
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(p.join('photos', name));
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(e.description ?? 'No se pudo hacer la foto.'),
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              // Barra superior
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    IconButton(
                      color: Colors.white,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    if (widget.ghostPath != null)
                      IconButton(
                        color: Colors.white,
                        tooltip: 'Foto anterior en transparencia',
                        icon: Icon(_showGhost
                            ? Icons.layers
                            : Icons.layers_clear_outlined),
                        onPressed: () =>
                            setState(() => _showGhost = !_showGhost),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      onPressed: () => setState(() {
                        _timer = _timer == 10 ? 3 : (_timer == 3 ? 0 : 10);
                      }),
                      icon: const Icon(Icons.timer_outlined),
                      label: Text(_timer == 0 ? 'No' : '$_timer s'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white)),
                        ),
                      )
                    : c == null || !c.value.isInitialized
                        ? const Center(
                            child: CircularProgressIndicator.adaptive())
                        : Center(
                            child: AspectRatio(
                              aspectRatio: 1 / c.value.aspectRatio,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CameraPreview(c),
                                  if (_showGhost && widget.ghostPath != null)
                                    IgnorePointer(
                                      child: Opacity(
                                        opacity: 0.35,
                                        child: Image.file(
                                          File(widget.ghostPath!),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  const IgnorePointer(
                                      child: CustomPaint(painter: _GuidePainter())),
                                  if (_countdown != null)
                                    Center(
                                      child: Text(
                                        '$_countdown',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 120,
                                          fontWeight: FontWeight.w700,
                                          shadows: [
                                            Shadow(
                                                blurRadius: 12,
                                                color: Colors.black54),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                child: Column(
                  children: [
                    const Text(
                      'Misma luz y misma pose cada vez. La cabeza y los pies '
                      'entre las dos líneas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SizedBox(width: 48),
                        GestureDetector(
                          onTap: _shoot,
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            padding: const EdgeInsets.all(4),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _saving || _countdown != null
                                    ? Colors.white54
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          color: Colors.white,
                          iconSize: 30,
                          tooltip: 'Cambiar de cámara',
                          icon: const Icon(Icons.cameraswitch_outlined),
                          onPressed: _cameras.length < 2 ? null : _switch,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plantilla fija: línea de la cabeza, línea de los pies y eje central.
class _GuidePainter extends CustomPainter {
  const _GuidePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.5;
    final top = size.height * 0.08;
    final bottom = size.height * 0.94;
    canvas.drawLine(Offset(size.width * 0.15, top),
        Offset(size.width * 0.85, top), paint);
    canvas.drawLine(Offset(size.width * 0.15, bottom),
        Offset(size.width * 0.85, bottom), paint);
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..strokeWidth = 1;
    for (var y = top; y < bottom; y += 14) {
      canvas.drawLine(Offset(size.width / 2, y),
          Offset(size.width / 2, y + 7), dash);
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter oldDelegate) => false;
}

// ---------- Visor y comparador ----------

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.root, required this.photo});
  final String root;
  final ProgressPhoto photo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(fmtDate(photo.date)),
        actions: [
          IconButton(
            tooltip: 'Borrar foto',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(context,
                  title: '¿Borrar esta foto?',
                  message: 'Se eliminará del móvil.',
                  confirmLabel: 'Borrar',
                  destructive: true);
              if (!ok || !context.mounted) return;
              final st = AppScope.read(context);
              await st.db.deletePhoto(photo.id);
              final f = File(p.join(root, photo.path));
              if (await f.exists()) await f.delete();
              st.changed();
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: InteractiveViewer(
        maxScale: 4,
        child: Center(
          child: Image.file(File(p.join(root, photo.path)),
              fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class CompareScreen extends StatefulWidget {
  const CompareScreen(
      {super.key,
      required this.root,
      required this.before,
      required this.after});
  final String root;
  final ProgressPhoto before;
  final ProgressPhoto after;

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  double _pos = 0.5;

  @override
  Widget build(BuildContext context) {
    final before = File(p.join(widget.root, widget.before.path));
    final after = File(p.join(widget.root, widget.after.path));
    final days = widget.after.date.difference(widget.before.date).inDays;
    const label = TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.w600,
      shadows: [Shadow(blurRadius: 8, color: Colors.black)],
    );
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('$days días de diferencia'),
      ),
      body: LayoutBuilder(
        builder: (context, cons) {
          final w = cons.maxWidth;
          final h = cons.maxHeight;
          void move(Offset local) =>
              setState(() => _pos = (local.dx / w).clamp(0.0, 1.0).toDouble());
          return GestureDetector(
            onHorizontalDragUpdate: (d) => move(d.localPosition),
            onTapDown: (d) => move(d.localPosition),
            child: Stack(
              children: [
                Positioned.fill(
                    child: Image.file(after, fit: BoxFit.contain)),
                Positioned.fill(
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: _pos,
                      child: SizedBox(
                        width: w,
                        height: h,
                        child: Image.file(before, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: w * _pos - 1,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2, color: Colors.white),
                ),
                Positioned(
                  left: (w * _pos - 22).clamp(0.0, w - 44).toDouble(),
                  top: h / 2 - 22,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.compare_arrows, color: Colors.black),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 16,
                  child: Text('Antes · ${fmtShortDate(widget.before.date)}',
                      style: label),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: Text('Después · ${fmtShortDate(widget.after.date)}',
                      style: label),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
