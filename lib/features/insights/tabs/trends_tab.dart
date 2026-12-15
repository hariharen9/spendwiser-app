import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/custom_painters/charts.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/models/transaction.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';

// =============================================================================
// TRENDS TAB: Multi-Month Cash Flow, Growth, Lifestyle Creep & Savings Volatility
// =============================================================================
class TrendsTab extends StatelessWidget {
  const TrendsTab({super.key, required this.snapshot, required this.month});

  final FinanceSnapshot snapshot;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final months = [
      for (var k = 5; k >= 0; k--) DateTime(month.year, month.month - k, 1),
    ];
    final flows = [for (final m in months) snapshot.flow(m)];
    final totalIncome = flows.fold<double>(0, (sum, f) => sum + f.income);
    final totalExpense = flows.fold<double>(0, (sum, f) => sum + f.expense);
    final totalSaved = totalIncome - totalExpense;
    final avgSavingsRate = totalIncome > 0 ? (totalSaved / totalIncome * 100) : 0.0;

    final incomeGrowth = FinanceCalculator.incomeGrowth(snapshot);
    final lifestyleCreep = FinanceCalculator.lifestyleCreep(snapshot);

    var bestIndex = 0;
    var highestExpenseIndex = 0;
    for (var i = 1; i < flows.length; i++) {
      if (flows[i].saved > flows[bestIndex].saved) bestIndex = i;
      if (flows[i].expense > flows[highestExpenseIndex].expense) {
        highestExpenseIndex = i;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 6-Month Metric Summary Strip
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'AVG SAVINGS RATE',
                value: '${avgSavingsRate.round()}%',
                subLabel: '${formatINR(totalSaved)} 6-mo net',
                subColor: avgSavingsRate >= 0 ? incomeGreen : expenseRed,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'INCOME GROWTH',
                value: '${incomeGrowth >= 0 ? '+' : ''}${incomeGrowth.round()}%',
                subLabel: 'vs prior quarter',
                subColor: incomeGrowth >= 0 ? incomeGreen : expenseRed,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'LIFESTYLE CREEP',
                value: '${lifestyleCreep >= 0 ? '+' : ''}${lifestyleCreep.round()}%',
                subLabel: 'Expense acceleration',
                subColor: lifestyleCreep > 5 ? expenseRed : incomeGreen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 2. 6-Month In vs Out Grouped Bar Chart
        AppCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Cash flow · 6 months',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Row(
                    children: [
                      LegendPill(color: incomeGreen, label: 'Income'),
                      const SizedBox(width: 10),
                      LegendPill(color: expenseRed, label: 'Expense'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GroupedBarChart(
                income: [for (final f in flows) f.income],
                expense: [for (final f in flows) f.expense],
                labels: [for (final m in months) monthShort[m.month - 1]],
                incomeColor: incomeGreen,
                expenseColor: expenseRed,
                height: 165,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Month by Month Performance Grid
        const SectionCaption('Monthly cash flow ledger'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              for (var i = months.length - 1; i >= 0; i--) ...[
                _MonthlyFlowRow(
                  month: months[i],
                  flow: flows[i],
                  isBestMonth: i == bestIndex && flows[i].saved > 0,
                  isHighestBurn: i == highestExpenseIndex,
                ),
                if (i > 0)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 4. Milestone Highlights
        Row(
          children: [
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          size: 16,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Best Month',
                          style: AppTypography.sans(
                            size: 11,
                            color: c.mu,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${monthShort[months[bestIndex].month - 1]} ${months[bestIndex].year}',
                      style: AppTypography.sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                    Text(
                      'Saved ${formatINR(flows[bestIndex].saved)} (${flows[bestIndex].savingsRate.round()}%)',
                      style: AppTypography.sans(size: 11, color: incomeGreen),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          size: 16,
                          color: expenseRed,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Peak Outflow',
                          style: AppTypography.sans(
                            size: 11,
                            color: c.mu,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${monthShort[months[highestExpenseIndex].month - 1]} ${months[highestExpenseIndex].year}',
                      style: AppTypography.sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                    Text(
                      'Spent ${formatINR(flows[highestExpenseIndex].expense)}',
                      style: AppTypography.sans(size: 11, color: expenseRed),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MonthlyFlowRow extends StatelessWidget {
  const _MonthlyFlowRow({
    required this.month,
    required this.flow,
    this.isBestMonth = false,
    this.isHighestBurn = false,
  });

  final DateTime month;
  final MonthFlow flow;
  final bool isBestMonth;
  final bool isHighestBurn;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final isPositive = flow.saved >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  monthShort[month.month - 1],
                  style: AppTypography.sans(
                    size: 13,
                    weight: FontWeight.w700,
                    color: c.tx,
                  ),
                ),
                Text(
                  '${month.year}',
                  style: AppTypography.sans(size: 10, color: c.mu),
                ),
              ],
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatINR(flow.income),
                        style: AppTypography.sans(
                          size: 12,
                          color: incomeGreen,
                          weight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        formatINR(flow.expense),
                        style: AppTypography.sans(
                          size: 12,
                          color: expenseRed,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isPositive ? '+' : ''}${formatINR(flow.saved)}',
                      style: AppTypography.sans(
                        size: 13,
                        weight: FontWeight.w700,
                        color: isPositive ? incomeGreen : expenseRed,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: (isPositive ? incomeGreen : expenseRed)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${flow.savingsRate.round()}% saved',
                        style: AppTypography.sans(
                          size: 10,
                          weight: FontWeight.w600,
                          color: isPositive ? incomeGreen : expenseRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

