import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/progress.dart';

/// Gráfica de línea sencilla: una línea principal y, opcionalmente, puntos
/// sueltos (por ejemplo, pesajes diarios bajo la media móvil).
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.line,
    this.dots = const [],
    this.unit = 'kg',
    this.height = 190,
  });

  final List<Point> line;
  final List<Point> dots;
  final String unit;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (line.isEmpty && dots.isEmpty) {
      return SizedBox(
        height: height * 0.6,
        child: Center(
          child: Text('Aún no hay datos',
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _ChartPainter(
          line: line,
          dots: dots,
          unit: unit,
          lineColor: theme.colorScheme.primary,
          dotColor: theme.colorScheme.primary.withValues(alpha: 0.35),
          gridColor: theme.colorScheme.outlineVariant,
          labelStyle: theme.textTheme.labelSmall!
              .copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.line,
    required this.dots,
    required this.unit,
    required this.lineColor,
    required this.dotColor,
    required this.gridColor,
    required this.labelStyle,
  });

  final List<Point> line;
  final List<Point> dots;
  final String unit;
  final Color lineColor;
  final Color dotColor;
  final Color gridColor;
  final TextStyle labelStyle;

  static const double _left = 44;
  static const double _bottom = 22;
  static const double _top = 8;
  static const double _right = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...line, ...dots];
    var minX = all.map((p) => p.x.millisecondsSinceEpoch).reduce(math.min);
    var maxX = all.map((p) => p.x.millisecondsSinceEpoch).reduce(math.max);
    var minY = all.map((p) => p.y).reduce(math.min);
    var maxY = all.map((p) => p.y).reduce(math.max);
    if (maxX == minX) {
      minX -= const Duration(days: 1).inMilliseconds;
      maxX += const Duration(days: 1).inMilliseconds;
    }
    final spanY = maxY - minY;
    final pad = spanY == 0 ? math.max(1.0, maxY.abs() * 0.05) : spanY * 0.15;
    minY -= pad;
    maxY += pad;

    final w = size.width - _left - _right;
    final h = size.height - _top - _bottom;
    Offset toPx(Point p) => Offset(
          _left + (p.x.millisecondsSinceEpoch - minX) / (maxX - minX) * w,
          _top + (1 - (p.y - minY) / (maxY - minY)) * h,
        );

    // Rejilla y etiquetas del eje Y (3 líneas).
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final v = minY + (maxY - minY) * i / 2;
      final y = _top + (1 - i / 2) * h;
      canvas.drawLine(Offset(_left, y), Offset(size.width - _right, y), grid);
      _text(canvas, fmtKg(v), Offset(0, y - 7), width: _left - 6,
          align: TextAlign.right);
    }

    // Fechas de inicio y fin.
    final first = DateTime.fromMillisecondsSinceEpoch(minX);
    final last = DateTime.fromMillisecondsSinceEpoch(maxX);
    _text(canvas, fmtShortDate(first), Offset(_left, size.height - 16));
    _text(canvas, fmtShortDate(last),
        Offset(size.width - _right - 60, size.height - 16),
        width: 60, align: TextAlign.right);

    // Puntos sueltos.
    final dotPaint = Paint()..color = dotColor;
    for (final p in dots) {
      canvas.drawCircle(toPx(p), 3, dotPaint);
    }

    // Línea principal.
    if (line.isNotEmpty) {
      final path = Path()..moveTo(toPx(line.first).dx, toPx(line.first).dy);
      for (final p in line.skip(1)) {
        final o = toPx(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      final lastPx = toPx(line.last);
      canvas.drawCircle(lastPx, 4.5, Paint()..color = lineColor);
    }
  }

  void _text(Canvas canvas, String s, Offset at,
      {double? width, TextAlign align = TextAlign.left}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: labelStyle),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(minWidth: width ?? 0, maxWidth: width ?? 200);
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.line != line ||
      old.dots != dots ||
      old.lineColor != lineColor ||
      old.gridColor != gridColor;
}
