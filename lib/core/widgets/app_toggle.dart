import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/skin/spend_skin.dart';
import 'pressable.dart';

class AppToggle extends StatelessWidget {
  const AppToggle({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return Pressable(
      onTap: () => onChanged(!value),
      scale: 0.92,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
        width: 48,
        height: 28,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: s.useGradients ? null : (value ? c.ac : c.c2),
          gradient: s.useGradients
              ? (value ? c.accentGradient : LinearGradient(colors: [c.c2, c.c2]))
              : null,
          borderRadius: BorderRadius.circular(99),
          border: s.isNeobrutalism
              ? Border.all(color: s.border, width: s.thinBorderWidth)
              : null,
          boxShadow: s.isNeobrutalism
              ? (value ? s.hardShadow(offset: s.smallShadowOffset) : null)
              : (value
                    ? [
                        BoxShadow(
                          color: c.ac.withValues(alpha: 0.2),
                          blurRadius: 12,
                          spreadRadius: -2,
                        ),
                      ]
                    : null),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: s.isNeobrutalism ? (value ? s.bentoInk : c.tx) : (value ? c.aci : c.tx),
              shape: BoxShape.circle,
              border: s.isNeobrutalism
                  ? Border.all(color: s.border, width: 1.5)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
