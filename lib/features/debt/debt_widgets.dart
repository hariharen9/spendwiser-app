import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icons.dart';
import '../../../core/widgets/pressable.dart';
import '../../../data/models/loan.dart';
import '../../../data/services/loan_engine.dart';

/// "12 Mar 2026"
String fullDate(DateTime date) => shortDate(date);

/// "Mar 2026"
String monthLabel(DateTime date) => monthShortYear(date);

/// "₹1,20,000" without the sign, for internal numbers.
String amount(double value) => rupee(value);

/// Compact money with a real unit: `₹2.45L`, `₹42k`, `₹850`.
String money(double value) {
  final n = value.abs();
  if (n >= 10000000) return '₹${(n / 10000000).toStringAsFixed(2)}Cr';
  return compactINR(n);
}

/// "13 months", "2 yr 1 mo"
String monthsLabel(int months) {
  if (months <= 0) return '—';
  if (months < 12) return '$months month${months == 1 ? '' : 's'}';
  final years = months ~/ 12;
  final rest = months % 12;
  final head = '$years yr${years == 1 ? '' : 's'}';
  return rest == 0 ? head : '$head $rest mo';
}

/// The colour of a loan type that stays legible on both themes.
Color loanTint(LoanType type) => type.color;

/// Small square icon for a loan type (cupboard icon family).
String loanIcon(LoanType type) => 'loan';

/// A compact label/value pair used in dense rows.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.valueColor,
    this.bold = false,
    this.border = true,
    this.leading,
  });

  final String label;
  final String value;
  final String? sub;
  final Color? valueColor;
  final bool bold;
  final bool border;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: border
            ? Border(bottom: BorderSide(color: c.ln, width: 1))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.sans(size: 13, color: c.mu),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    sub!,
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.sans(
                size: bold ? 15 : 14,
                color: valueColor ?? c.tx,
                weight: bold ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tappable explainer: a line of text that expands to show the formula.
class FormulaNote extends StatefulWidget {
  const FormulaNote({
    super.key,
    required this.title,
    required this.formula,
    this.explanation,
  });

  final String title;
  final String formula;
  final String? explanation;

  @override
  State<FormulaNote> createState() => _FormulaNoteState();
}

class _FormulaNoteState extends State<FormulaNote> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: () => setState(() => _open = !_open),
      haptic: false,
      scale: 0.995,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.c2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.ln),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: SpendIcon('info', size: 13, color: c.mu),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: AppTypography.sans(
                      size: 11,
                      color: c.mu,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.formula,
                    style: AppTypography.sans(
                      size: 12,
                      color: c.tx,
                      height: 1.35,
                    ),
                  ),
                  if (_open && widget.explanation != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.explanation!,
                      style: AppTypography.sans(
                        size: 11,
                        color: c.mu,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Balance-derived pill: "In 4 days", "Due today", "3 days late".
class DuePill extends StatelessWidget {
  const DuePill({super.key, required this.due, this.compact = false});

  final EmiDue due;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final late = due.overdue;
    final today = due.days == 0;
    final color = late ? c.co : (today ? c.tx : c.ac);
    final label = late
        ? '${-due.days}d overdue'
        : (today ? 'Due today' : due.relativeLabel);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: late || today ? color.withValues(alpha: 0.14) : null,
        border: late || today ? null : Border.all(color: c.ln),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: AppTypography.sans(
          size: compact ? 10 : 11,
          color: color,
          weight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Section header with an optional count / action.
class DebtSectionHeader extends StatelessWidget {
  const DebtSectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.margin = const EdgeInsets.only(top: 22, bottom: 10),
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: AppTypography.caption(c.mu)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A horizontal split bar: interest vs principal, or repaid vs left.
class SplitBar extends StatelessWidget {
  const SplitBar({
    super.key,
    required this.leadingShare,
    required this.leadingColor,
    required this.trailingColor,
    this.height = 8,
  });

  final double leadingShare;
  final Color leadingColor;
  final Color trailingColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final share = leadingShare.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: height,
        color: trailingColor.withValues(alpha: c.dark ? 0.22 : 0.16),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: share == 0 ? 0.0001 : share,
          child: Container(color: leadingColor),
        ),
      ),
    );
  }
}

/// A soft, glowing "glass" panel unique to the debt section.
class DebtHero extends StatelessWidget {
  const DebtHero({
    super.key,
    required this.child,
    this.tint,
    this.margin = const EdgeInsets.only(top: 14, bottom: 12),
  });

  final Widget child;
  final Color? tint;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final glow = tint ?? c.co;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: c.c1,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: c.ln),
        boxShadow: [
          BoxShadow(
            color: c.shadow,
            blurRadius: 40,
            spreadRadius: -24,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(1.1, -1.05),
                  radius: 1.5,
                  colors: [
                    glow.withValues(alpha: c.dark ? 0.24 : 0.14),
                    glow.withValues(alpha: 0),
                  ],
                  stops: const [0, 0.75],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.glassTop, c.glassBottom],
                ),
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.all(20), child: child),
        ],
      ),
    );
  }
}

/// A dashed "add" tile.
class AddTile extends StatelessWidget {
  const AddTile({super.key, required this.label, required this.onTap, this.icon = 'plus'});

  final String label;
  final VoidCallback onTap;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: AppCard(
        dashed: true,
        shadow: false,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SpendIcon(icon, size: 16, color: c.ac),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTypography.sans(
                size: 14,
                color: c.tx,
                weight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uppercase eyebrow label used inside the hero.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Text(
      text.toUpperCase(),
      style: AppTypography.sans(
        size: 10,
        color: color ?? c.mu,
        letterSpacing: 1.3,
        weight: FontWeight.w500,
      ),
    );
  }
}
