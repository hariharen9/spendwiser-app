import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/state/providers.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../theme/skin/spend_skin.dart';

class DonutSegment {
  const DonutSegment({required this.value, required this.color, this.label});
  final double value;
  final Color color;
  final String? label;
}

class DonutChart extends StatefulWidget {
  const DonutChart({
    super.key,
    required this.segments,
    required this.size,
    this.strokeWidth = 20,
    this.child,
    this.onSelect,
  });

  final List<DonutSegment> segments;
  final double size;
  final double strokeWidth;
  final Widget? child;
  final ValueChanged<int?>? onSelect;

  @override
  State<DonutChart> createState() => _DonutChartState();
}

class _DonutChartState extends State<DonutChart> {
  int? _selectedIndex;

  void _handleTap(Offset localPosition) {
    final total = widget.segments.fold<double>(
      0,
      (sum, s) => sum + math.max(0, s.value),
    );
    if (total <= 0) return;

    final center = Offset(widget.size / 2, widget.size / 2);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    final outer = widget.size / 2 + 8;
    final inner = math.max(0.0, widget.size / 2 - widget.strokeWidth - 10);
    if (dist < inner || dist > outer) {
      if (_selectedIndex != null) {
        setState(() => _selectedIndex = null);
        widget.onSelect?.call(null);
      }
      return;
    }

    var angle = math.atan2(dy, dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var start = 0.0;
    int? hit;
    for (var i = 0; i < widget.segments.length; i++) {
      final sweep = (math.max(0, widget.segments[i].value) / total) * 2 * math.pi;
      if (sweep <= 0) continue;
      if (angle >= start && angle <= start + sweep) {
        hit = i;
        break;
      }
      start += sweep;
    }

    if (hit == null) return;
    Haptics.selection();
    final next = _selectedIndex == hit ? null : hit;
    setState(() => _selectedIndex = next);
    widget.onSelect?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final selected = (_selectedIndex != null &&
            _selectedIndex! < widget.segments.length)
        ? widget.segments[_selectedIndex!]
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _handleTap(details.localPosition),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: DonutPainter(
                      segments: widget.segments,
                      trackColor: c.c2,
                      strokeWidth: widget.strokeWidth,
                      selectedIndex: _selectedIndex,
                    ),
                  ),
                ),
                ?widget.child,
              ],
            ),
          ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.c2,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected.color.withValues(alpha: 0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: selected.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  selected.label != null
                      ? '${selected.label} · ${compactINR(selected.value)}'
                      : compactINR(selected.value),
                  style: AppTypography.sans(
                    size: 11,
                    color: c.tx,
                    weight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class DonutPainter extends CustomPainter {
  DonutPainter({
    required this.segments,
    required this.trackColor,
    required this.strokeWidth,
    this.selectedIndex,
  });

  final List<DonutSegment> segments;
  final Color trackColor;
  final double strokeWidth;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final total = segments.fold<double>(
      0,
      (sum, s) => sum + math.max(0, s.value),
    );
    if (total <= 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..color = trackColor,
      );
      return;
    }

    var start = -math.pi / 2;
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      final sweep = (math.max(0, segment.value) / total) * 2 * math.pi;
      if (sweep <= 0) continue;
      final isSelected = selectedIndex == i;
      final dimmed = selectedIndex != null && !isSelected;
      final gap = 0.018;
      canvas.drawArc(
        rect,
        start + gap,
        math.max(0, sweep - gap * 2),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? strokeWidth + 3 : strokeWidth
          ..strokeCap = StrokeCap.butt
          ..color = dimmed
              ? segment.color.withValues(alpha: 0.35)
              : segment.color,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant DonutPainter oldDelegate) {
    if (oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.segments.length != segments.length) {
      return true;
    }
    for (var i = 0; i < segments.length; i++) {
      if (oldDelegate.segments[i].value != segments[i].value ||
          oldDelegate.segments[i].color != segments[i].color) {
        return true;
      }
    }
    return false;
  }
}

class SimpleBarChart extends StatefulWidget {
  const SimpleBarChart({
    super.key,
    required this.values,
    required this.labels,
    this.colors,
    this.height = 100,
    this.highlightIndex,
    this.highlightColor,
    this.budgetValue,
    this.budgetColor,
    this.barWidth = 28,
  });

  final List<double> values;
  final List<String> labels;
  final List<Color>? colors;
  final double height;
  final int? highlightIndex;
  final Color? highlightColor;
  final double? budgetValue;
  final Color? budgetColor;
  final double barWidth;

  @override
  State<SimpleBarChart> createState() => _SimpleBarChartState();
}

class _SimpleBarChartState extends State<SimpleBarChart> {
  int? _selectedIndex;

  void _selectAt(double dx, double width, {bool toggle = true}) {
    if (widget.values.isEmpty || width <= 0) return;
    final slot = width / widget.values.length;
    final idx = (dx / slot).floor().clamp(0, widget.values.length - 1);
    if (toggle && _selectedIndex == idx) {
      setState(() => _selectedIndex = null);
      Haptics.selection();
      return;
    }
    if (_selectedIndex != idx) {
      Haptics.selection();
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    final hasSelection =
        _selectedIndex != null && _selectedIndex! < widget.values.length;
    final selectedLabel = hasSelection && _selectedIndex! < widget.labels.length
        ? widget.labels[_selectedIndex!]
        : null;
    final selectedValue = hasSelection ? widget.values[_selectedIndex!] : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasSelection && selectedValue != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.c2,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: s.isNeobrutalism
                            ? s.border
                            : c.ac.withValues(alpha: 0.45),
                        width: s.isNeobrutalism ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      selectedLabel != null
                          ? '$selectedLabel · ${compactINR(selectedValue)}'
                          : compactINR(selectedValue),
                      style: AppTypography.sans(
                        size: 11,
                        color: c.tx,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _selectAt(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) =>
                  _selectAt(d.localPosition.dx, width, toggle: false),
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: CustomPaint(
                  painter: SimpleBarPainter(
                    values: widget.values,
                    labels: widget.labels,
                    colors: widget.colors,
                    accent: c.ac,
                    accent2: c.ac2,
                    coral: c.co,
                    track: c.c2,
                    labelColor: c.mu,
                    highlightIndex: _selectedIndex ?? widget.highlightIndex,
                    highlightColor: widget.highlightColor,
                    budgetValue: widget.budgetValue,
                    budgetColor: widget.budgetColor ?? c.co,
                    barWidth: widget.barWidth,
                    useGradients: s.useGradients,
                    outlineColor: s.border,
                    outlineWidth: s.chartBarOutlineWidth,
                    barRadius: s.chartBarRadius,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class SimpleBarPainter extends CustomPainter {
  SimpleBarPainter({
    required this.values,
    required this.labels,
    required this.accent,
    required this.accent2,
    required this.coral,
    required this.track,
    required this.labelColor,
    required this.budgetColor,
    required this.barWidth,
    this.colors,
    this.highlightIndex,
    this.highlightColor,
    this.budgetValue,
    this.useGradients = true,
    this.outlineColor = Colors.black,
    this.outlineWidth = 0,
    this.barRadius = 6,
  });

  final List<double> values;
  final List<String> labels;
  final List<Color>? colors;
  final Color accent;
  final Color accent2;
  final Color coral;
  final Color track;
  final Color labelColor;
  final Color budgetColor;
  final int? highlightIndex;
  final Color? highlightColor;
  final double? budgetValue;
  final double barWidth;
  final bool useGradients;
  final Color outlineColor;
  final double outlineWidth;
  final double barRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const labelHeight = 16.0;
    final chartHeight = size.height - labelHeight;
    var maxValue = values.reduce(math.max);
    if (budgetValue != null) maxValue = math.max(maxValue, budgetValue!);
    if (maxValue <= 0) maxValue = 1;

    final slot = size.width / values.length;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      final barHeight = math.max(1.0, value / maxValue * (chartHeight - 8));
      final x = i * slot + (slot - barWidth) / 2;
      final y = chartHeight - barHeight;
      final isHighlight = highlightIndex == i;
      final hasCustomColor = colors != null && i < colors!.length;
      final color = hasCustomColor
          ? colors![i]
          : (isHighlight ? (highlightColor ?? coral) : accent);
      final rect = Rect.fromLTWH(x, y, barWidth, barHeight);
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(barRadius));
      final paint = Paint()..style = PaintingStyle.fill;
      if (useGradients && !hasCustomColor && !isHighlight) {
        paint.shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            accent.withValues(alpha: 0.52),
            accent2.withValues(alpha: 0.92),
          ],
        ).createShader(rect);
      } else {
        paint.color = useGradients
            ? color.withValues(alpha: isHighlight ? 1 : 0.58)
            : color;
      }
      canvas.drawRRect(rrect, paint);
      if (outlineWidth > 0 && barHeight > 2) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = outlineWidth
            ..color = outlineColor,
        );
      }
      if (labels.length > i) {
        final text = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(color: labelColor, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(i * slot + slot / 2 - text.width / 2, size.height - 12),
        );
      }
    }

    if (budgetValue != null) {
      final y = chartHeight - budgetValue! / maxValue * (chartHeight - 8);
      final paint = Paint()
        ..color = budgetColor
        ..strokeWidth = 1;
      for (double x = 0; x < size.width; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, size.width), y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant SimpleBarPainter oldDelegate) {
    if (oldDelegate.highlightIndex != highlightIndex ||
        oldDelegate.budgetValue != budgetValue ||
        oldDelegate.barWidth != barWidth ||
        oldDelegate.accent != accent ||
        oldDelegate.values.length != values.length) {
      return true;
    }
    for (var i = 0; i < values.length; i++) {
      if (oldDelegate.values[i] != values[i]) return true;
    }
    return false;
  }
}

class GroupedBarChart extends StatelessWidget {
  const GroupedBarChart({
    super.key,
    required this.income,
    required this.expense,
    required this.labels,
    this.height = 170,
    this.budgetValue,
    this.incomeColor,
    this.incomeColor2,
    this.expenseColor,
    this.expenseColor2,
  });

  final List<double> income;
  final List<double> expense;
  final List<String> labels;
  final double height;
  final double? budgetValue;
  final Color? incomeColor;
  final Color? incomeColor2;
  final Color? expenseColor;
  final Color? expenseColor2;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    final inColor = incomeColor ?? c.ac;
    final inColor2 = incomeColor2 ?? c.ac2;
    final exColor = expenseColor ?? c.co;
    final exColor2 = expenseColor2 ?? AppColors.accentSecondary(exColor);

    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _GroupedBarPainter(
          income: income,
          expense: expense,
          labels: labels,
          accent: inColor,
          accent2: inColor2,
          coral: exColor,
          coral2: exColor2,
          labelColor: c.mu,
          budgetValue: budgetValue,
          budgetColor: exColor,
          useGradients: s.useGradients,
          outlineColor: s.border,
          outlineWidth: s.chartBarOutlineWidth,
          barRadius: s.chartBarRadius,
        ),
      ),
    );
  }
}

class _GroupedBarPainter extends CustomPainter {
  _GroupedBarPainter({
    required this.income,
    required this.expense,
    required this.labels,
    required this.accent,
    required this.accent2,
    required this.coral,
    required this.coral2,
    required this.labelColor,
    required this.budgetValue,
    required this.budgetColor,
    required this.useGradients,
    required this.outlineColor,
    required this.outlineWidth,
    required this.barRadius,
  });

  final List<double> income;
  final List<double> expense;
  final List<String> labels;
  final Color accent;
  final Color accent2;
  final Color coral;
  final Color coral2;
  final Color labelColor;
  final double? budgetValue;
  final Color budgetColor;
  final bool useGradients;
  final Color outlineColor;
  final double outlineWidth;
  final double barRadius;

  @override
  void paint(Canvas canvas, Size size) {
    const labelHeight = 20.0;
    final chartHeight = size.height - labelHeight;
    var maxValue = 1.0;
    for (final v in [...income, ...expense]) {
      maxValue = math.max(maxValue, v);
    }
    if (budgetValue != null) maxValue = math.max(maxValue, budgetValue!);
    final slot = size.width / math.max(1, income.length);

    for (var i = 0; i < income.length; i++) {
      final groupX = i * slot + 6;
      final barWidth = math.min(16.0, (slot - 14) / 2);
      final incomeHeight = income[i] / maxValue * (chartHeight - 6);
      final expenseHeight = expense[i] / maxValue * (chartHeight - 6);
      final incomeRect = Rect.fromLTWH(
        groupX,
        chartHeight - incomeHeight,
        barWidth,
        incomeHeight,
      );
      final expenseRect = Rect.fromLTWH(
        groupX + barWidth + 3,
        chartHeight - expenseHeight,
        barWidth,
        expenseHeight,
      );
      final inRRect = RRect.fromRectAndRadius(
        incomeRect,
        Radius.circular(barRadius),
      );
      final exRRect = RRect.fromRectAndRadius(
        expenseRect,
        Radius.circular(barRadius),
      );
      canvas.drawRRect(
        inRRect,
        useGradients
            ? (Paint()
                ..shader = LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [accent, accent2],
                ).createShader(incomeRect))
            : (Paint()..color = accent),
      );
      canvas.drawRRect(
        exRRect,
        useGradients
            ? (Paint()
                ..shader = LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [coral, coral2],
                ).createShader(expenseRect))
            : (Paint()..color = coral),
      );
      if (outlineWidth > 0) {
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outlineWidth
          ..color = outlineColor;
        if (incomeHeight > 2) canvas.drawRRect(inRRect, stroke);
        if (expenseHeight > 2) canvas.drawRRect(exRRect, stroke);
      }
      if (labels.length > i) {
        final text = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(color: labelColor, fontSize: 10),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(i * slot + slot / 2 - text.width / 2, size.height - 14),
        );
      }
    }

    if (budgetValue != null) {
      final y = chartHeight - budgetValue! / maxValue * (chartHeight - 6);
      final paint = Paint()
        ..color = budgetColor
        ..strokeWidth = 1;
      for (double x = 0; x < size.width; x += 7) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, size.width), y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GroupedBarPainter oldDelegate) => true;
}
