import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/custom_painters/debt_amortization_chart.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';

// =============================================================================
// NET WORTH TAB: Balance Sheet, 6-Month Trajectory, Solvency & Debt Payoff Engine
// =============================================================================
class NetWorthTab extends StatelessWidget {
  const NetWorthTab({super.key, required this.snapshot});

  final FinanceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final values = FinanceCalculator.netWorthSeries(snapshot);
    final labels = [
      for (var k = 5; k >= 0; k--)
        monthShort[DateTime(
              DateTime.now().year,
              DateTime.now().month - k,
              1,
            ).month -
            1],
    ];

    // Assets breakdown
    final liquidCash = snapshot.accountsTotal;
    final investments = snapshot.investmentsValue;
    final fixedAssets = FinanceSnapshot.propertyValue;
    final totalAssets = liquidCash + investments + fixedAssets;

    // Liabilities breakdown
    final cardDues = snapshot.cardDues;
    final loans = snapshot.loanOutstanding;
    final totalLiabilities = cardDues + loans;

    final netWorth = snapshot.netWorth;
    final initialNW = values.isNotEmpty ? values.first : netWorth;
    final nwDelta = netWorth - initialNW;
    final nwDeltaPercent = initialNW > 0 ? (nwDelta / initialNW * 100) : 0.0;

    final solvencyRatio = totalLiabilities > 0
        ? (totalAssets / totalLiabilities).toStringAsFixed(1)
        : '∞';

    // Payoff strategies if debt exists
    final hasDebt = totalLiabilities > 0;
    final strategies = hasDebt ? FinanceCalculator.strategies(snapshot) : <StrategyResult>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Net Worth Hero Card with 6-Month Area Chart
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'LIQUID NET WORTH',
                    style: AppTypography.sans(
                      size: 10,
                      color: c.mu,
                      letterSpacing: 1.1,
                      weight: FontWeight.w600,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: (nwDelta >= 0 ? incomeGreen : expenseRed)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${nwDelta >= 0 ? '+' : ''}${formatINR(nwDelta)} (${nwDeltaPercent.round()}%) 6mo',
                      style: AppTypography.sans(
                        size: 10,
                        weight: FontWeight.w700,
                        color: nwDelta >= 0 ? incomeGreen : expenseRed,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              AnimatedAmount(
                value: netWorth,
                formatter: (value) => formatINR(value),
                style: AppTypography.serif(
                  size: 40,
                  color: c.tx,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 12),
              AreaLineChart(
                values: values,
                color: nwDelta >= 0 ? incomeGreen : c.ac,
                height: 135,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final label in labels)
                    Text(
                      label,
                      style: AppTypography.sans(size: 10, color: c.mu),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Comprehensive Balance Sheet: Assets vs Liabilities
        const SectionCaption('Balance sheet breakdown'),
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              // ASSETS
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TOTAL ASSETS',
                    style: AppTypography.sans(
                      size: 11,
                      weight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: incomeGreen,
                    ),
                  ),
                  Text(
                    formatINR(totalAssets),
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w700,
                      color: incomeGreen,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _BalanceSheetItem(
                label: 'Bank accounts & cash',
                value: formatINR(liquidCash),
              ),
              _BalanceSheetItem(
                label: 'Investments & portfolio',
                value: formatINR(investments),
              ),
              _BalanceSheetItem(
                label: 'Real estate / fixed assets',
                value: formatINR(fixedAssets),
              ),
              Divider(color: c.ln, height: 20),

              // LIABILITIES
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TOTAL LIABILITIES',
                    style: AppTypography.sans(
                      size: 11,
                      weight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: expenseRed,
                    ),
                  ),
                  Text(
                    '−${formatINR(totalLiabilities)}',
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w700,
                      color: expenseRed,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _BalanceSheetItem(
                label: 'Credit card dues',
                value: formatINR(cardDues),
                isLiability: true,
              ),
              _BalanceSheetItem(
                label: 'Outstanding loans',
                value: formatINR(loans),
                isLiability: true,
              ),
              Divider(color: c.ln, height: 20),

              // SOLVENCY RATIO
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Asset Coverage Multiplier',
                    style: AppTypography.sans(size: 12, color: c.mu),
                  ),
                  Text(
                    '${solvencyRatio}x solvency',
                    style: AppTypography.sans(
                      size: 12,
                      weight: FontWeight.w700,
                      color: incomeGreen,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Debt Payoff Projection Engine (Snowball vs Avalanche)
        if (hasDebt) ...[
          const SectionCaption('Debt freedom payoff engine'),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Accelerated Payoff Strategies',
                  style: AppTypography.sans(
                    size: 13,
                    weight: FontWeight.w600,
                    color: c.tx,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Simulated with +₹5,000 extra monthly prepayment',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
                const SizedBox(height: 12),
                for (final strategy in strategies)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.c2,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strategy.name,
                                style: AppTypography.sans(
                                  size: 13,
                                  weight: FontWeight.w600,
                                  color: c.tx,
                                ),
                              ),
                              Text(
                                'Debt free in ${FinanceCalculator.resultLabel(strategy.result.months)}',
                                style: AppTypography.sans(size: 10, color: c.mu),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatINR(strategy.result.interest),
                                style: AppTypography.sans(
                                  size: 12,
                                  weight: FontWeight.w700,
                                  color: c.tx,
                                ),
                              ),
                              Text(
                                'Total interest',
                                style: AppTypography.sans(size: 9, color: c.mu),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ] else ...[
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  size: 24,
                  color: incomeGreen,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '100% Debt-Free',
                        style: AppTypography.sans(
                          size: 14,
                          weight: FontWeight.w700,
                          color: incomeGreen,
                        ),
                      ),
                      Text(
                        'No outstanding credit card dues or active loans detected.',
                        style: AppTypography.sans(size: 11, color: c.mu),
                      ),
                    ],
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

class _BalanceSheetItem extends StatelessWidget {
  const _BalanceSheetItem({
    required this.label,
    required this.value,
    this.isLiability = false,
  });

  final String label;
  final String value;
  final bool isLiability;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTypography.sans(size: 12, color: c.mu),
          ),
          Text(
            value,
            style: AppTypography.sans(
              size: 12,
              weight: FontWeight.w500,
              color: isLiability ? expenseRed : c.tx,
            ),
          ),
        ],
      ),
    );
  }
}

