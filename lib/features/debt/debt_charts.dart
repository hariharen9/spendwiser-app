import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Soft area chart of the projected balance running down to zero.
class DebtBalanceCurve extends StatelessWidget {
  const DebtBalanceCurve({
    super.key,
    required this.values,
    required this.color,
    this.height = 96,
    this.startLabel = '',
    this.endLabel = '',
  });

  final List<double> values;
  final Color color;
  final double height;
  final String startLabel;
  final String endLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _CurvePainter(
          values: values,
          color: color,
          grid: c.ln,
          dot: c.tx,
          labelColor: c.mu,
          startLabel: startLabel,
          endLabel: endLabel,
        ),
      ),
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.values,
    required this.color,
    required this.grid,
    required this.dot,
    required this.labelColor,
    required this.startLabel,
    required this.endLabel,
  });

  final List<double> values;
  final Color color;
  final Color grid;
  final Color dot;
  final Color labelColor;
  final String startLabel;
  final String endLabel;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    const labelH = 14.0;
    final rect = Rect.fromLTWH(0, 8, size.width, size.height - labelH - 12);
    final max = values.reduce(math.max);
    final range = max <= 0 ? 1.0 : max;
    double xFor(int i) => rect.left + (i / (values.length - 1)) * rect.width;
    double yFor(double v) => rect.bottom - (v / range) * rect.height;

    // Baseline grid.
    for (final t in const [0.33, 0.66]) {
      final y = rect.bottom - t * rect.height;
      for (double x = rect.left; x < rect.right; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, rect.right), y),
          Paint()
            ..color = grid
            ..strokeWidth = 1,
        );
      }
    }

    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final p = Offset(xFor(i), yFor(values[i]));
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }

    final area = Path.from(path)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.26), color.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.drawCircle(
      Offset(rect.left, yFor(values.first)),
      3.5,
      Paint()..color = dot,
    );

    TextPainter label(String text) {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }

    if (startLabel.isNotEmpty) {
      label(startLabel).paint(canvas, Offset(0, size.height - labelH + 2));
    }
    if (endLabel.isNotEmpty) {
      final painter = label(endLabel);
      painter.paint(
        canvas,
        Offset(rect.right - painter.width, size.height - labelH + 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

/// Thin horizontal tick strip for the next 12 months of EMIs.
class EmiCalendarStrip extends StatelessWidget {
  const EmiCalendarStrip({
    super.key,
    required this.months,
    required this.amounts,
    required this.color,
    this.mutedColor,
    this.overdueMonths = const <int>{},
    this.height = 34,
  });

  /// 0–11 month offsets from this month.
  final List<int> months;
  final List<double> amounts;
  final Color color;
  final Color? mutedColor;
  final Set<int> overdueMonths;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _StripPainter(
          months: months,
          amounts: amounts,
          color: color,
          muted: mutedColor ?? c.mu,
          overdue: overdueMonths,
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter({
    required this.months,
    required this.amounts,
    required this.color,
    required this.muted,
    required this.overdue,
  });

  final List<int> months;
  final List<double> amounts;
  final Color color;
  final Color muted;
  final Set<int> overdue;

  @override
  void paint(Canvas canvas, Size size) {
    if (months.isEmpty) return;
    final slot = size.width / months.length;

    final track = Paint()
      ..color = muted.withValues(alpha: 0.16)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(slot / 2, size.height * 0.42),
      Offset(size.width - slot / 2, size.height * 0.42),
      track,
    );

    for (var i = 0; i < months.length; i++) {
      final x = slot * (i + 0.5);
      final isOverdue = overdue.contains(months[i]);
      final isLast = i == months.length - 1;
      final r = months[i] == 0 ? 5.0 : (isLast ? 5.0 : 3.6);
      final paint = Paint()
        ..color = isOverdue ? color.withValues(alpha: 0.95) : color.withValues(alpha: 0.55);
      canvas.drawCircle(Offset(x, size.height * 0.42), r, paint);
      if (isOverdue) {
        canvas.drawCircle(
          Offset(x, size.height * 0.42),
          r + 3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = color.withValues(alpha: 0.5),
        );
      }
    }

    // Only draw the month ticks that fit comfortably.
    for (var i = 0; i < months.length; i++) {
      if (i % 3 != 0 && i != months.length - 1) continue;
      final date = DateTime(DateTime.now().year, DateTime.now().month + months[i]);
      final painter = TextPainter(
        text: TextSpan(
          text: _short(date.month),
          style: TextStyle(
            color: i == 0 ? color : muted,
            fontSize: 9,
            fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(slot * (i + 0.5) - painter.width / 2, size.height - 11),
      );
    }
  }

  String _short(int month) => const [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ][month - 1];

  @override
  bool shouldRepaint(covariant _StripPainter oldDelegate) => true;
}
