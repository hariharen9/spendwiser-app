import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/skin/spend_skin.dart';
import 'pressable.dart';

class SegmentedOption<T> {
  const SegmentedOption(this.value, this.label);
  final T value;
  final String label;
}

class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.margin = const EdgeInsets.symmetric(vertical: 12),
    this.height = 38,
  });

  final List<SegmentedOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final EdgeInsetsGeometry margin;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.c1,
        borderRadius: BorderRadius.circular(s.isNeobrutalism ? 16 : 14),
        border: Border.all(
          color: s.isNeobrutalism ? s.border : c.ln,
          width: s.isNeobrutalism ? s.borderWidth : 1,
        ),
        boxShadow: s.isNeobrutalism ? s.hardShadow(offset: const Offset(3, 3)) : null,
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: Pressable(
                onTap: () {
                  if (option.value == selected) return;
                  onChanged(option.value);
                },
                scale: 0.96,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  height: height,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option.value == selected
                        ? (s.isNeobrutalism ? s.primary : c.tx)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(
                      s.isNeobrutalism ? 11 : 11,
                    ),
                    border: s.isNeobrutalism && option.value == selected
                        ? Border.all(color: s.border, width: 2)
                        : null,
                  ),
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sans(
                      size: 12,
                      color: option.value == selected
                          ? (s.isNeobrutalism ? s.bentoInk : c.bg)
                          : c.mu,
                      weight: option.value == selected || s.isNeobrutalism
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
