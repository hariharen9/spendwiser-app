import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icons.dart';
import '../../../core/widgets/custom_painters/charts.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/budget.dart';
import '../../../data/models/finance_snapshot.dart';
import 'insight_helpers.dart';

// =============================================================================
// SPEND TAB: Categorical breakdown, Needs vs Wants, Velocity & MoM Movers
// =============================================================================
class SpendTab extends StatelessWidget {
  const SpendTab({super.key, required this.snapshot, required this.month});

  final FinanceSnapshot snapshot;
  final DateTime month;

  static const essentials = {
    'Bills',
    'Groceries',
    'Rent',
    'Utilities',
    'Health',
    'Healthcare',
    'Medical',
    'Education',
    'EMI',
    'Loan',
    'Insurance',
    'Transport',
    'Fuel',
    'Transit',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final spends = snapshot.spendByCategory(month);
    final total = spends.fold<double>(0, (sum, s) => sum + s.amount);
    final totalTxs = spends.fold<int>(0, (sum, s) => sum + s.count);

    final days = daysInMonth(month.year, month.month);
    final now = DateTime.now();
    final elapsed = isCurrentMonth(month, now: now) ? now.day : days;
    final dailyAvg = elapsed > 0 ? total / elapsed : 0.0;
    final avgTxSize = totalTxs > 0 ? total / totalTxs : 0.0;

    // Previous month comparison
    final prevMonth = DateTime(month.year, month.month - 1, 1);
    final prevFlow = snapshot.flow(prevMonth);
    final prevSpends = snapshot.spendByCategory(prevMonth);
    final prevTotal = prevFlow.expense;
    final momDelta = total - prevTotal;
    final momPercent = prevTotal > 0 ? (momDelta / prevTotal * 100) : 0.0;

    // MoM Category Movers
    final prevMap = {for (final s in prevSpends) s.category: s.amount};
    MapEntry<String, double>? biggestSpike;
    MapEntry<String, double>? biggestSaved;

    for (final s in spends) {
      final prevAmt = prevMap[s.category] ?? 0.0;
      final diff = s.amount - prevAmt;
      if (diff > 0 && (biggestSpike == null || diff > biggestSpike.value)) {
        biggestSpike = MapEntry(s.category, diff);
      }
    }
    for (final entry in prevMap.entries) {
      final currentCategorySpend = spends.cast<CategorySpend?>().firstWhere(
        (s) => s?.category == entry.key,
        orElse: () => null,
      );
      final currAmt = currentCategorySpend?.amount ?? 0.0;
      final saved = entry.value - currAmt;
      if (saved > 0 && (biggestSaved == null || saved > biggestSaved.value)) {
        biggestSaved = MapEntry(entry.key, saved);
      }
    }

    // Needs vs Wants calculation
    var needsTotal = 0.0;
    var wantsTotal = 0.0;
    for (final s in spends) {
      if (essentials.contains(s.category)) {
        needsTotal += s.amount;
      } else {
        wantsTotal += s.amount;
      }
    }
    final needsRatio = total > 0 ? (needsTotal / total).clamp(0.0, 1.0) : 0.5;

    // Budget envelope mapping
    final budgetMap = {for (final b in snapshot.budgets) b.category: b};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. KPI Metric Strip
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'TOTAL SPENT',
                value: formatINR(total),
                subLabel:
                    '${momDelta >= 0 ? '+' : ''}${formatINR(momDelta)} (${momPercent >= 0 ? '+' : ''}${momPercent.round()}%) MoM',
                subColor: momDelta > 0 ? expenseRed : incomeGreen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'DAILY BURN',
                value: formatINR(dailyAvg),
                subLabel: 'Across $elapsed days',
                subColor: c.mu,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'AVG TICKET',
                value: formatINR(avgTxSize),
                subLabel: '$totalTxs transactions',
                subColor: c.mu,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. Donut Breakdown Hero
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Column(
            children: [
              total == 0
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'No expenses recorded in ${monthFull[month.month - 1]}',
                        style: AppTypography.sans(size: 14, color: c.mu),
                      ),
                    )
                  : DonutChart(
                      size: 210,
                      strokeWidth: 20,
                      segments: [
                        for (final spend in spends)
                          DonutSegment(
                            value: spend.amount,
                            color: AppColors.category(spend.category),
                          ),
                      ],
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'OUTFLOW',
                            style: AppTypography.sans(
                              size: 10,
                              color: c.mu,
                              letterSpacing: 1.2,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          AnimatedAmount(
                            value: total,
                            formatter: compactINR,
                            style: AppTypography.serif(
                              size: 24,
                              color: c.tx,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            '${spends.length} categories',
                            style: AppTypography.sans(size: 10, color: c.mu),
                          ),
                        ],
                      ),
                    ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Needs vs Wants Split (50/30/20 guideline)
        if (total > 0)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Needs vs Wants Breakdown',
                      style: AppTypography.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                    Text(
                      '50/30/20 Guideline',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 8,
                    child: Row(
                      children: [
                        Expanded(
                          flex: math.max(1, (needsRatio * 100).round()),
                          child: const ColoredBox(color: Color(0xFF3B82F6)),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          flex: math.max(1, ((1 - needsRatio) * 100).round()),
                          child: const ColoredBox(color: Color(0xFFF59E0B)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF3B82F6),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Essentials: ${formatINR(needsTotal)} (${(needsRatio * 100).round()}%)',
                          style: AppTypography.sans(size: 11, color: c.mu),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Discretionary: ${formatINR(wantsTotal)} (${((1 - needsRatio) * 100).round()}%)',
                          style: AppTypography.sans(size: 11, color: c.mu),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),

        // 4. MoM Movers & Anomalies
        if (biggestSpike != null || biggestSaved != null)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Month-over-Month Velocity',
                  style: AppTypography.sans(
                    size: 13,
                    weight: FontWeight.w600,
                    color: c.tx,
                  ),
                ),
                const SizedBox(height: 8),
                if (biggestSpike != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.trending_up_rounded,
                          size: 18,
                          color: expenseRed,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${biggestSpike.key} surged by ${formatINR(biggestSpike.value)} vs last month.',
                            style: AppTypography.sans(size: 12, color: c.tx),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (biggestSaved != null)
                  Row(
                    children: [
                      const Icon(
                        Icons.trending_down_rounded,
                        size: 18,
                        color: incomeGreen,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${biggestSaved.key} dropped by ${formatINR(biggestSaved.value)} (saved vs last mo).',
                          style: AppTypography.sans(size: 12, color: c.tx),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        const SizedBox(height: 10),

        // 5. Category Details List with Budget Envelope Trackers
        const SectionCaption('Category breakdown & envelopes'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < spends.length; i++) ...[
                _CategoryDetailRow(
                  spend: spends[i],
                  totalSpend: total,
                  budget: budgetMap[spends[i].category],
                ),
                if (i < spends.length - 1)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
              ],
              if (spends.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No categorized spend for this month.',
                    style: AppTypography.sans(size: 13, color: c.mu),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryDetailRow extends StatelessWidget {
  const _CategoryDetailRow({
    required this.spend,
    required this.totalSpend,
    this.budget,
  });

  final CategorySpend spend;
  final double totalSpend;
  final Budget? budget;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final percent = totalSpend > 0 ? (spend.amount / totalSpend * 100).round() : 0;
    final hasBudget = budget != null && budget!.limit > 0;
    final budgetRatio = hasBudget ? (spend.amount / budget!.limit).clamp(0.0, 1.5) : 0.0;
    final isOverBudget = hasBudget && spend.amount > budget!.limit;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Row(
            children: [
              MerchantAvatar(
                merchant: spend.category,
                category: spend.category,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            spend.category,
                            style: AppTypography.sans(
                              size: 13,
                              weight: FontWeight.w600,
                              color: c.tx,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: c.c2,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${spend.count} txs',
                            style: AppTypography.sans(size: 10, color: c.mu),
                          ),
                        ),
                      ],
                    ),
                    if (hasBudget)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          isOverBudget
                              ? 'Exceeded by ${formatINR(spend.amount - budget!.limit)}'
                              : '${formatINR(budget!.limit - spend.amount)} left of ${compactINR(budget!.limit)}',
                          style: AppTypography.sans(
                            size: 10,
                            color: isOverBudget ? expenseRed : c.mu,
                            weight: isOverBudget ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyText(
                    formatINR(spend.amount),
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    '$percent% of total',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ],
          ),
          if (hasBudget) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (budgetRatio).clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: c.c2,
                valueColor: AlwaysStoppedAnimation(
                  isOverBudget ? expenseRed : AppColors.category(spend.category),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

