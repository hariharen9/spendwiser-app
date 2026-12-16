import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/state/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/custom_painters/health_score_gauge.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';

// =============================================================================
// HEALTH TAB: 5-Pillar Score, Radial Gauge, Actionable Prescriptions & Ratios
// =============================================================================
class HealthTab extends StatelessWidget {
  const HealthTab({super.key, required this.snapshot});

  final FinanceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final excluded = ProviderScope.containerOf(
      context,
    ).read(settingsProvider).excludedBalanceAccountIds;
    final report = FinanceCalculator.health(
      snapshot,
      excludedAccountIds: excluded,
    );
    final score = report.score;

    final (tierLabel, tierColor) = score >= 85
        ? ('Exceptional', incomeGreen)
        : score >= 70
            ? ('Healthy', incomeGreen)
            : score >= 50
                ? ('Moderate', const Color(0xFFF59E0B))
                : ('At Risk', expenseRed);

    // Key financial ratios
    final monthlyBurn = math.max(1.0, FinanceCalculator.avgMonthlySpend(snapshot));
    final emergencyRunwayMonths = (snapshot.liquidAssetsFor(excluded) / monthlyBurn)
        .toStringAsFixed(1);
    final cardUtil = snapshot.cardLimitTotal > 0
        ? (snapshot.cardDues / snapshot.cardLimitTotal * 100).round()
        : 0;
    final totalAssets = snapshot.accountsTotal + snapshot.investmentsValue;
    final totalDebt = snapshot.cardDues + snapshot.loanOutstanding;
    final debtToAsset = totalAssets > 0 ? (totalDebt / totalAssets * 100).round() : 0;

    // Actionable Prescriptions Engine
    final prescriptions = <String>[];
    for (final comp in report.components) {
      if (comp.score < 60) {
        if (comp.label.contains('Savings')) {
          prescriptions.add('Automate savings: Aim to transfer 20%+ of income on payday before discretionary spending.');
        } else if (comp.label.contains('Safety')) {
          prescriptions.add('Build liquid reserves: You have under 3 months of emergency expenses. Direct funds to savings.');
        } else if (comp.label.contains('Card')) {
          prescriptions.add('Lower card utilization: Keep card balances below 30% of limit to improve credit standing.');
        } else if (comp.label.contains('Debt')) {
          prescriptions.add('Heavy loan burden: EMIs consume a high share of income. Consider paying extra toward principal.');
        } else if (comp.label.contains('Budget')) {
          prescriptions.add('Envelope overshoots: Tighten overspending categories or adjust realistic budget envelopes.');
        }
      }
    }
    if (prescriptions.isEmpty) {
      prescriptions.add('Outstanding financial discipline! All core health pillars meet or exceed recommended benchmarks.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Health Score Gauge Hero
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            children: [
              HealthScoreGauge(score: score, size: 180, strokeWidth: 10),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$tierLabel Status',
                  style: AppTypography.sans(
                    size: 12,
                    weight: FontWeight.w700,
                    color: tierColor,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Composite of 5 foundational financial pillars',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. The 5 Core Health Pillars
        const SectionCaption('Core diagnostic pillars'),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              for (var i = 0; i < report.components.length; i++) ...[
                _HealthPillarRow(component: report.components[i]),
                if (i < report.components.length - 1)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 18),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Actionable Financial Prescriptions
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.tips_and_updates_rounded,
                    size: 18,
                    color: Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Prescriptions & Next Steps',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final tip in prescriptions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4, right: 6),
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.mu,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          tip,
                          style: AppTypography.sans(size: 12, color: c.tx),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. Financial Ratios Matrix
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'EMERGENCY BUFFER',
                value: '$emergencyRunwayMonths mo',
                subLabel: 'Recommended: 6 mo',
                subColor: double.parse(emergencyRunwayMonths) >= 6
                    ? incomeGreen
                    : const Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'CARD UTILIZATION',
                value: '$cardUtil%',
                subLabel: 'Target: < 30%',
                subColor: cardUtil <= 30 ? incomeGreen : expenseRed,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'DEBT TO ASSET',
                value: '$debtToAsset%',
                subLabel: 'Solvency check',
                subColor: debtToAsset <= 40 ? incomeGreen : expenseRed,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HealthPillarRow extends StatelessWidget {
  const _HealthPillarRow({required this.component});

  final HealthComponent component;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final score = component.score.round();
    final color = score >= 70
        ? incomeGreen
        : score >= 50
            ? const Color(0xFFF59E0B)
            : expenseRed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              component.label,
              style: AppTypography.sans(
                size: 13,
                weight: FontWeight.w600,
                color: c.tx,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '$score / 100',
                style: AppTypography.sans(
                  size: 11,
                  weight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (component.score / 100).clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: c.c2,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          component.detail,
          style: AppTypography.sans(size: 11, color: c.mu),
        ),
      ],
    );
  }
}

