import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'pos_store.dart';

class ChartPoint {
  final String label;
  final int valueSen;

  /// Optional opposite value drawn below zero, as a positive amount.
  final int negativeSen;
  const ChartPoint(this.label, this.valueSen, {this.negativeSen = 0});
}

/// A real X-Y graph with labelled axes, RM tick values and optional legend.
/// When [line] is true it draws a line with points; otherwise it draws bars.
class XyChart extends StatelessWidget {
  final List<ChartPoint> points;
  final String xAxisLabel, yAxisLabel;
  final Color? color;
  final String? positiveLegend, negativeLegend;
  final double height;
  final bool line;
  const XyChart({
    super.key,
    required this.points,
    required this.xAxisLabel,
    required this.yAxisLabel,
    this.color,
    this.positiveLegend,
    this.negativeLegend,
    this.height = 260,
    this.line = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = context.jpos;
    final positive = color ?? (negativeLegend != null ? palette.cashIn : scheme.primary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (positiveLegend != null || negativeLegend != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Wrap(
              spacing: 16,
              children: [
                if (positiveLegend != null)
                  _Legend(color: positive, text: positiveLegend!),
                if (negativeLegend != null)
                  _Legend(color: palette.cashOut, text: negativeLegend!),
              ],
            ),
          ),
        SizedBox(
          height: height,
          child: CustomPaint(
            painter: _XyPainter(
              points: points,
              xAxisLabel: xAxisLabel,
              yAxisLabel: yAxisLabel,
              color: positive,
              negativeColor: palette.cashOut,
              textColor: scheme.onSurface,
              mutedColor: scheme.onSurfaceVariant,
              gridColor: scheme.outlineVariant,
              axisColor: scheme.outline,
              signed: negativeLegend != null,
              line: line,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  const _Legend({required this.color, required this.text});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: color),
      const SizedBox(width: 6),
      Text(text),
    ],
  );
}

class _XyPainter extends CustomPainter {
  final List<ChartPoint> points;
  final String xAxisLabel, yAxisLabel;
  final Color color, negativeColor, textColor, mutedColor, gridColor, axisColor;
  final bool signed, line;
  _XyPainter({
    required this.points,
    required this.xAxisLabel,
    required this.yAxisLabel,
    required this.color,
    required this.negativeColor,
    required this.textColor,
    required this.mutedColor,
    required this.gridColor,
    required this.axisColor,
    required this.signed,
    required this.line,
  });

  TextPainter _layout(
    String text, {
    double size = 11,
    required Color paintColor,
    FontWeight weight = FontWeight.normal,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontSize: size, color: paintColor, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  static double _niceMax(double value) {
    if (value <= 0) return 1;
    final exponent = (log(value) / ln10).floor();
    final fraction = value / pow(10, exponent);
    final nice = fraction <= 1
        ? 1
        : fraction <= 2
        ? 2
        : fraction <= 5
        ? 5
        : 10;
    return (nice * pow(10, exponent)).toDouble();
  }

  static String _rm(double sen) {
    final value = sen.abs() / 100;
    final digits = value >= 10000 ? 0 : 2;
    return '${sen < 0 ? '-' : ''}RM${value.toStringAsFixed(digits)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 78.0, right = 12.0, top = 30.0, bottom = 58.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      max(left + 10, size.width - right),
      max(top + 10, size.height - bottom),
    );
    final axis = Paint()
      ..color = axisColor
      ..strokeWidth = 1.4;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    final maxValue = points.fold<int>(0, (m, p) => max(m, p.valueSen));
    final minValue = points.fold<int>(0, (m, p) => max(m, p.negativeSen));
    final high = _niceMax(max(1000, maxValue).toDouble());
    final low = signed ? -_niceMax(max(1000, minValue).toDouble()) : 0.0;
    double yOf(double value) =>
        plot.bottom - (value - low) / (high - low) * plot.height;

    // Horizontal grid, tick marks and Y-axis RM labels.
    const ticks = 4;
    for (var i = 0; i <= ticks; i++) {
      final value = low + (high - low) * i / ticks;
      final y = yOf(value);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      canvas.drawLine(
        Offset(plot.left - 4, y),
        Offset(plot.left, y),
        axis,
      );
      final label = _layout(_rm(value), size: 10, paintColor: mutedColor);
      label.paint(
        canvas,
        Offset(max(0, plot.left - 8 - label.width), y - 7),
      );
    }
    if (low < 0) {
      final zeroY = yOf(0);
      canvas.drawLine(
        Offset(plot.left, zeroY),
        Offset(plot.right, zeroY),
        Paint()
          ..color = axisColor
          ..strokeWidth = 1.2,
      );
    }
    // X and Y axes.
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, axis);
    canvas.drawLine(plot.bottomLeft, plot.topLeft, axis);

    if (points.isNotEmpty) {
      final slot = plot.width / points.length;
      final zeroY = yOf(0);
      if (line) {
        final stroke = Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
        final path = Path();
        final positions = <Offset>[];
        for (var i = 0; i < points.length; i++) {
          final p = points[i];
          final offset = Offset(
            plot.left + slot * (i + 0.5),
            yOf(p.valueSen.toDouble()),
          );
          positions.add(offset);
          if (i == 0) {
            path.moveTo(offset.dx, offset.dy);
          } else {
            path.lineTo(offset.dx, offset.dy);
          }
        }
        canvas.drawPath(path, stroke);
        final dot = Paint()..color = color;
        for (var i = 0; i < points.length; i++) {
          final value = points[i].valueSen;
          if (value <= 0) continue;
          final at = positions[i];
          canvas.drawCircle(at, 3.5, dot);
          if (slot >= 44) {
            final label = _layout(money(value), size: 9, paintColor: textColor);
            final dx = (at.dx - label.width / 2)
                .clamp(2.0, max(2.0, size.width - label.width - 2))
                .toDouble();
            label.paint(canvas, Offset(dx, max(2.0, at.dy - 19)));
          }
        }
      } else {
        final barWidth = max(2.0, min(28.0, slot * 0.62));
        final positive = Paint()..color = color;
        final negative = Paint()..color = negativeColor;
        for (var i = 0; i < points.length; i++) {
          final p = points[i];
          final x = plot.left + slot * (i + 0.5);
          if (p.valueSen > 0) {
            final half = p.negativeSen > 0 ? barWidth / 2 : barWidth;
            canvas.drawRect(
              Rect.fromLTRB(
                x - half,
                yOf(p.valueSen.toDouble()),
                x + half,
                zeroY,
              ),
              positive,
            );
            if (points.length <= 10) {
              final label = _layout(
                money(p.valueSen),
                size: 9,
                paintColor: textColor,
              );
              label.paint(
                canvas,
                Offset(
                  (x - label.width / 2)
                      .clamp(2.0, max(2.0, size.width - label.width - 2))
                      .toDouble(),
                  max(2.0, yOf(p.valueSen.toDouble()) - 16),
                ),
              );
            }
          }
          if (p.negativeSen > 0) {
            final half = p.valueSen > 0 ? barWidth / 2 : barWidth;
            canvas.drawRect(
              Rect.fromLTRB(
                x - half,
                zeroY,
                x + half,
                yOf(-p.negativeSen.toDouble()),
              ),
              negative,
            );
            if (points.length <= 10) {
              final label = _layout(
                money(p.negativeSen),
                size: 9,
                paintColor: textColor,
              );
              final y = yOf(-p.negativeSen.toDouble()) + 4;
              label.paint(
                canvas,
                Offset(
                  (x - label.width / 2)
                      .clamp(2.0, max(2.0, size.width - label.width - 2))
                      .toDouble(),
                  min(size.height - 14, y),
                ),
              );
            }
          }
        }
      }
      // X-axis labels, spaced to fit the available width.
      var widest = 0.0;
      final labels = <TextPainter>[];
      for (final p in points) {
        final tp = _layout(p.label, size: 10, paintColor: mutedColor);
        labels.add(tp);
        widest = max(widest, tp.width);
      }
      final every = max(1, ((widest + 16) / slot).ceil());
      for (var i = 0; i < points.length; i += every) {
        final tp = labels[i];
        final x = plot.left + slot * (i + 0.5);
        final dx = (x - tp.width / 2)
            .clamp(2.0, max(2.0, size.width - tp.width - 2))
            .toDouble();
        tp.paint(canvas, Offset(dx, plot.bottom + 8));
      }
    } else {
      final empty = _layout(
        'No data.',
        size: 12,
        paintColor: mutedColor,
      );
      empty.paint(
        canvas,
        Offset(
          plot.center.dx - empty.width / 2,
          plot.center.dy - empty.height / 2,
        ),
      );
    }
    // Axis titles.
    final yTitle = _layout(
      yAxisLabel,
      size: 11,
      paintColor: textColor,
      weight: FontWeight.bold,
    );
    yTitle.paint(
      canvas,
      Offset(left.clamp(0.0, max(0.0, size.width - yTitle.width)), 8),
    );
    final xTitle = _layout(
      xAxisLabel,
      size: 11,
      paintColor: textColor,
      weight: FontWeight.bold,
    );
    final xTitleX = (plot.center.dx - xTitle.width / 2)
        .clamp(0.0, max(0.0, size.width - xTitle.width))
        .toDouble();
    xTitle.paint(
      canvas,
      Offset(xTitleX, size.height - xTitle.height - 4),
    );
  }

  @override
  bool shouldRepaint(covariant _XyPainter old) =>
      old.points != points ||
      old.xAxisLabel != xAxisLabel ||
      old.yAxisLabel != yAxisLabel ||
      old.color != color ||
      old.negativeColor != negativeColor ||
      old.textColor != textColor ||
      old.mutedColor != mutedColor ||
      old.gridColor != gridColor ||
      old.axisColor != axisColor ||
      old.signed != signed ||
      old.line != line;
}
