import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/state/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/custom_painters/cash_runway_chart.dart';
import '../../../core/widgets/custom_painters/debt_amortization_chart.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';
import 'spend_tab.dart';

// =============================================================================
// FORECAST TAB: Month-End Spend Projection, Cash Runway & What-If Simulator
// =============================================================================
class ForecastTab extends StatelessWidget {
  const ForecastTab({
    super.key,
    required this.snapshot,
    required this.month,
    required this.cut,
    required this.onCut,
  });

  final FinanceSnapshot snapshot;
  final DateTime month;
  final int cut;
  final ValueChanged<int> onCut;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final now = DateTime.now();
    final days = daysInMonth(month.year, month.month);
    final current = isCurrentMonth(month, now: now) ? now.day : days;
    final daysLeft = math.max(0, days - current);

    final daily = snapshot
        .inMonth(month)
        .where((t) => t.amount < 0 && t.category != 'Transfer');
    final spendByDay = List<double>.filled(days + 1, 0);
    for (final t in daily) {
      spendByDay[t.date.day] -= t.amount;
    }
    final cumulative = List<double>.filled(days + 1, 0);
    for (var day = 1; day <= days; day++) {
      cumulative[day] = cumulative[day - 1] + spendByDay[day];
    }
    final spent = cumulative[current];
    final burnRate = spent / math.max(1, current);
    final projected = (spent + burnRate * daysLeft).roundToDouble();
    final budget = snapshot.totalBudgetLimit;
    final hasBudget = budget > 0;
    final isUnderBudget = hasBudget && projected <= budget;
    final safeDailySpend = daysLeft > 0 && hasBudget
        ? math.max(0.0, (budget - spent) / daysLeft)
        : 0.0;

    // Cumulative chart trajectory values
    final chartValues = <double>[];
    for (var day = 0; day <= days; day++) {
      if (day <= current) {
        chartValues.add(cumulative[day]);
      } else {
        final step = (projected - spent) / math.max(1, daysLeft);
        chartValues.add(spent + step * (day - current));
      }
    }

    // 30-Day Cash Runway Projection
    final runway = FinanceCalculator.cashRunway(
      snapshot,
      excludedAccountIds: ProviderScope.containerOf(
        context,
      ).read(settingsProvider).excludedBalanceAccountIds,
    );
    final runwayValues = runway.points.map((p) => p.balance).toList();
    var lowestIndex = 0;
    for (var i = 1; i < runwayValues.length; i++) {
      if (runwayValues[i] < runwayValues[lowestIndex]) lowestIndex = i;
    }
    final paydayIndex = runway.payday != null
        ? runway.points.indexWhere(
            (p) => isSameDay(p.date, runway.payday!),
          )
        : null;

    final billIndices = <int>{};
    for (final event in runway.events) {
      if (!event.isIncome) {
        final idx = runway.points.indexWhere(
          (p) => isSameDay(p.date, event.date),
        );
        if (idx != -1) billIndices.add(idx);
      }
    }

    // Scenario Planning: Discretionary spend reduction
    final spends = snapshot.spendByCategory(month);
    const essentials = SpendTab.essentials;
    final discretionaryMonthly = spends
        .where((s) => !essentials.contains(s.category))
        .fold<double>(0, (sum, s) => sum + s.amount);
    final monthlySaving = (discretionaryMonthly * cut / 100).roundToDouble();
    final yearlySaving = monthlySaving * 12;
    final runwayExtensionDays = burnRate > 0 ? (monthlySaving / burnRate).round() : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Month-End Run-Rate Forecast Card
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'PROJECTED MONTH-END OUTFLOW',
                    style: AppTypography.sans(
                      size: 10,
                      color: c.mu,
                      letterSpacing: 1.1,
                      weight: FontWeight.w600,
                    ),
                  ),
                  if (hasBudget)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (isUnderBudget ? incomeGreen : expenseRed)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isUnderBudget
                            ? '−${formatINR(budget - projected)} Under Budget'
                            : '+${formatINR(projected - budget)} Overshoot',
                        style: AppTypography.sans(
                          size: 10,
                          weight: FontWeight.w700,
                          color: isUnderBudget ? incomeGreen : expenseRed,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              AnimatedAmount(
                value: projected,
                formatter: (value) => formatINR(value),
                style: AppTypography.serif(
                  size: 38,
                  color: c.tx,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 12),
              AreaLineChart(
                values: chartValues,
                color: isUnderBudget ? incomeGreen : expenseRed,
                height: 145,
                budgetValue: hasBudget ? budget : null,
                budgetLabel: hasBudget ? 'Budget ${compactINR(budget)}' : null,
                forecastFrom: current,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ForecastMetricCol(
                    label: 'Current spend',
                    value: formatINR(spent),
                  ),
                  _ForecastMetricCol(
                    label: 'Daily burn rate',
                    value: '${formatINR(burnRate)}/day',
                  ),
                  if (hasBudget && daysLeft > 0)
                    _ForecastMetricCol(
                      label: 'Safe daily pace',
                      value: '${formatINR(safeDailySpend)}/day',
                      color: isUnderBudget ? incomeGreen : expenseRed,
                    )
                  else
                    _ForecastMetricCol(
                      label: 'Days remaining',
                      value: '$daysLeft days',
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 30-Day Cash Runway Projection (Checking & Cash balance)
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '30-Day Cash Runway Curve',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  if (runway.isShortfall)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: expenseRed.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Shortfall Risk',
                        style: AppTypography.sans(
                          size: 10,
                          weight: FontWeight.w700,
                          color: expenseRed,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Starting balance: ${formatINR(runway.startingBalance)} · Lowest: ${formatINR(runway.lowestBalance)} on ${monthShort[runway.lowestDate.month - 1]} ${runway.lowestDate.day}',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
              const SizedBox(height: 10),
              CashRunwayChart(
                values: runwayValues,
                lowestIndex: lowestIndex,
                color: runway.isShortfall ? expenseRed : incomeGreen,
                billIndices: billIndices,
                paydayIndex: paydayIndex != -1 ? paydayIndex : null,
                height: 130,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    runway.hasPayday
                        ? 'Next payday: ${monthShort[runway.payday!.month - 1]} ${runway.payday!.day} (+${formatINR(runway.expectedIncome)})'
                        : 'No recurring payday detected in window',
                    style: AppTypography.sans(
                      size: 11,
                      color: runway.hasPayday ? incomeGreen : c.mu,
                      weight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '${runway.events.length} commitments',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Upcoming Runway Commitments (Bills, EMIs, Subscriptions)
        if (runway.events.isNotEmpty) ...[
          const SectionCaption('Upcoming commitments in window'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < math.min(5, runway.events.length); i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: (runway.events[i].isIncome
                                    ? incomeGreen
                                    : expenseRed)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            runway.events[i].isIncome
                                ? Icons.arrow_downward_rounded
                                : Icons.receipt_long_rounded,
                            size: 15,
                            color: runway.events[i].isIncome
                                ? incomeGreen
                                : expenseRed,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                runway.events[i].label,
                                style: AppTypography.sans(
                                  size: 13,
                                  weight: FontWeight.w500,
                                  color: c.tx,
                                ),
                              ),
                              Text(
                                '${monthShort[runway.events[i].date.month - 1]} ${runway.events[i].date.day}',
                                style: AppTypography.sans(size: 10, color: c.mu),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${runway.events[i].isIncome ? '+' : '−'}${formatINR(runway.events[i].amount.abs())}',
                          style: AppTypography.sans(
                            size: 13,
                            weight: FontWeight.w600,
                            color: runway.events[i].isIncome
                                ? incomeGreen
                                : c.tx,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < math.min(5, runway.events.length) - 1)
                    Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 4. Interactive "What-If" Scenario Simulator
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'What-If: Trim Discretionary Spend',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.ac.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Trim $cut%',
                      style: AppTypography.sans(
                        size: 11,
                        weight: FontWeight.w700,
                        color: c.ac,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Simulate trimming dining, shopping & entertainment',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
              const SizedBox(height: 6),
              SliderTheme(
                data: Theme.of(context).sliderTheme.copyWith(
                  trackHeight: 4,
                  activeTrackColor: c.ac,
                  inactiveTrackColor: c.c2,
                  thumbColor: c.ac,
                  overlayColor: c.ac.withValues(alpha: 0.14),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                  ),
                ),
                child: Slider(
                  value: cut.toDouble(),
                  min: 0,
                  max: 50,
                  divisions: 10,
                  onChanged: (value) => onCut(value.round()),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ForecastMetricCol(
                    label: 'Monthly savings',
                    value: '+${formatINR(monthlySaving)}',
                    color: incomeGreen,
                  ),
                  _ForecastMetricCol(
                    label: 'Annual potential',
                    value: '+${formatINR(yearlySaving)}',
                    color: incomeGreen,
                  ),
                  _ForecastMetricCol(
                    label: 'Runway extended',
                    value: '+$runwayExtensionDays days',
                    color: c.ac,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ForecastMetricCol extends StatelessWidget {
  const _ForecastMetricCol({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.sans(size: 10, color: c.mu),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.sans(
            size: 13,
            weight: FontWeight.w600,
            color: color ?? c.tx,
          ),
        ),
      ],
    );
  }
}

