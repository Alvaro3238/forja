// Revisión de técnica en tiempo real con la cámara y la detección de pose de
// ML Kit (33 puntos del cuerpo). Todo se procesa en el móvil: no se graba ni
// se envía ningún vídeo.

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../form/form_rules.dart';

class FormCheckScreen extends StatefulWidget {
  const FormCheckScreen({super.key, required this.analyzer});
  final FormAnalyzer analyzer;

  @override
  State<FormCheckScreen> createState() => _FormCheckScreenState();
}

class _FormCheckScreenState extends State<FormCheckScreen>
    with WidgetsBindingObserver {
  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  final PoseDetector _detector = PoseDetector(
    options: PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: PoseDetectionModel.base,
    ),
  );

  List<CameraDescription> _cameras = [];
  int _camIndex = 0;
  CameraController? _ctrl;
  String? _error;

  bool _busy = false;
  bool _started = false;
  Pose? _pose;
  Size? _imageSize;
  InputImageRotation _rotation = InputImageRotation.rotation0deg;
  TechniqueState? _state;
  int _lastReps = 0;

  FormAnalyzer get _a => widget.analyzer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closeCamera();
    _detector.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _closeCamera();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed) {
      if (_ctrl == null && _cameras.isNotEmpty) _open();
    }
  }

  Future<void> _init() async {
    try {
      _cameras = await availableCameras();
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = e.description ?? 'No se pudo abrir la cámara.');
      return;
    }
    if (!mounted) return;
    if (_cameras.isEmpty) {
      setState(() => _error = 'Este dispositivo no tiene cámara.');
      return;
    }
    // Por defecto la frontal: así ves los avisos mientras entrenas.
    final front = _cameras
        .indexWhere((c) => c.lensDirection == CameraLensDirection.front);
    _camIndex = front < 0 ? 0 : front;
    await _open();
  }

  void _closeCamera() {
    final c = _ctrl;
    _ctrl = null;
    if (c == null) return;
    if (c.value.isStreamingImages) {
      c.stopImageStream().whenComplete(c.dispose);
    } else {
      c.dispose();
    }
  }

  Future<void> _open() async {
    _closeCamera();
    final c = CameraController(
      _cameras[_camIndex],
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );
    try {
      await c.initialize();
      await c.startImageStream(_onImage);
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

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    HapticFeedback.selectionClick();
    _camIndex = (_camIndex + 1) % _cameras.length;
    _pose = null;
    await _open();
  }

  /// Conversión de la imagen de la cámara al formato de ML Kit, según la
  /// documentación de google_mlkit_commons.
  InputImage? _toInput(CameraImage image, CameraController c) {
    final camera = c.description;
    final sensor = camera.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensor);
    } else if (Platform.isAndroid) {
      var comp = _orientations[c.value.deviceOrientation];
      if (comp == null) return null;
      comp = camera.lensDirection == CameraLensDirection.front
          ? (sensor + comp) % 360
          : (sensor - comp + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(comp);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;
    _rotation = rotation;
    _imageSize = Size(image.width.toDouble(), image.height.toDouble());
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _onImage(CameraImage image) async {
    final c = _ctrl;
    if (_busy || c == null) return;
    _busy = true;
    try {
      final input = _toInput(image, c);
      if (input == null) return;
      final poses = await _detector.processImage(input);
      if (!mounted) return;
      final pose = poses.isEmpty ? null : poses.first;
      TechniqueState? st = _state;
      if (_started) {
        st = _a.update(pose);
        if (st.reps > _lastReps) {
          _lastReps = st.reps;
          if (st.good) {
            HapticFeedback.lightImpact();
          } else {
            HapticFeedback.heavyImpact();
          }
        }
      }
      setState(() {
        _pose = pose;
        _state = st;
      });
    } catch (_) {
      // Un fotograma fallido no debe parar el análisis.
    } finally {
      _busy = false;
    }
  }

  void _toggleStart() {
    HapticFeedback.mediumImpact();
    setState(() {
      if (_started) {
        _started = false;
      } else {
        _a.reset();
        _lastReps = 0;
        _state = null;
        _started = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    final st = _state;
    final scheme = Theme.of(context).colorScheme;
    final cueColor = st == null
        ? Colors.white24
        : !st.visible
            ? Colors.orange.shade700
            : st.good
                ? Colors.green.shade700
                : Colors.red.shade700;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    color: Colors.white,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(_a.name,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    color: Colors.white,
                    tooltip: 'Cambiar de cámara',
                    icon: const Icon(Icons.cameraswitch_outlined),
                    onPressed: _cameras.length < 2 ? null : _switchCamera,
                  ),
                ],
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
                                  if (_pose != null && _imageSize != null)
                                    CustomPaint(
                                      painter: _SkeletonPainter(
                                        pose: _pose!,
                                        imageSize: _imageSize!,
                                        rotation: _rotation,
                                        lens: c.description.lensDirection,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  if (_started)
                                    Positioned(
                                      top: 12,
                                      right: 16,
                                      child: Text(
                                        '${st?.reps ?? 0}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 72,
                                          fontWeight: FontWeight.w800,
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
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity,
                color: cueColor,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Text(
                  _started ? (st?.cue ?? 'Empieza cuando quieras.') : _a.setup,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        st == null || st.history.isEmpty
                            ? 'Los umbrales son orientativos y están pendientes '
                                'de revisión profesional.'
                            : '${st.history.where((r) => r.good).length} de '
                                '${st.history.length} repeticiones sin avisos',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: c == null ? null : _toggleStart,
                      child: Text(_started ? 'Parar' : 'Empezar'),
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

/// Dibuja el esqueleto sobre la vista de la cámara. La traslación de
/// coordenadas sigue el ejemplo oficial de los plugins de ML Kit.
class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter({
    required this.pose,
    required this.imageSize,
    required this.rotation,
    required this.lens,
    required this.color,
  });

  final Pose pose;
  final Size imageSize;
  final InputImageRotation rotation;
  final CameraLensDirection lens;
  final Color color;

  static const _bones = [
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder],
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow],
    [PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist],
    [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow],
    [PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist],
    [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip],
    [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip],
    [PoseLandmarkType.leftHip, PoseLandmarkType.rightHip],
    [PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee],
    [PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle],
    [PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee],
    [PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle],
  ];

  bool get _sideways =>
      rotation == InputImageRotation.rotation90deg ||
      rotation == InputImageRotation.rotation270deg;

  double _x(double x, Size canvas) {
    final w = _sideways
        ? (Platform.isIOS ? imageSize.width : imageSize.height)
        : imageSize.width;
    final v = x * canvas.width / w;
    return lens == CameraLensDirection.back ? v : canvas.width - v;
  }

  double _y(double y, Size canvas) {
    final h = _sideways
        ? (Platform.isIOS ? imageSize.height : imageSize.width)
        : imageSize.height;
    return y * canvas.height / h;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final dot = Paint()..color = Colors.white;
    Offset at(PoseLandmark p) => Offset(_x(p.x, size), _y(p.y, size));

    for (final b in _bones) {
      final a = pose.landmarks[b[0]];
      final c = pose.landmarks[b[1]];
      if (a == null || c == null) continue;
      if (a.likelihood < 0.5 || c.likelihood < 0.5) continue;
      canvas.drawLine(at(a), at(c), line);
    }
    for (final p in pose.landmarks.values) {
      if (p.likelihood < 0.5) continue;
      if (p.type.index < PoseLandmarkType.leftShoulder.index) continue;
      if (p.type.index > PoseLandmarkType.rightWrist.index &&
          p.type.index < PoseLandmarkType.leftHip.index) {
        continue;
      }
      canvas.drawCircle(at(p), 5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _SkeletonPainter old) => old.pose != pose;
}
