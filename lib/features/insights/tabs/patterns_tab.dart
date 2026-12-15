import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helpers.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/custom_painters/charts.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/models/transaction.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';

// =============================================================================
// PATTERNS TAB: Weekday Velocity, Heatmap Calendar, No-Spend Streak & Ticket Sizes
// =============================================================================
class PatternsTab extends StatefulWidget {
  const PatternsTab({super.key, required this.snapshot, required this.month});

  final FinanceSnapshot snapshot;
  final DateTime month;

  @override
  State<PatternsTab> createState() => _PatternsTabState();
}

class _PatternsTabState extends State<PatternsTab> {
  int? _selectedDay;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final averages = FinanceCalculator.weekdayAverages(widget.snapshot);
    final maxAverage = averages.reduce(math.max);
    final busiest = averages.indexOf(maxAverage);

    final weekdayAvg = (averages[1] + averages[2] + averages[3] + averages[4] + averages[5]) / 5;
    final weekendAvg = (averages[0] + averages[6]) / 2;

    final intensity = FinanceCalculator.spendIntensity(widget.snapshot, widget.month);
    final maxIntensity = intensity.isEmpty
        ? 1.0
        : math.max(1.0, intensity.values.reduce(math.max));

    final days = daysInMonth(widget.month.year, widget.month.month);
    final now = DateTime.now();
    final elapsed = isCurrentMonth(widget.month, now: now) ? now.day : days;
    final noSpendDays = List.generate(elapsed, (i) => i + 1)
        .where((day) => (intensity[day] ?? 0) <= 0)
        .length;
    final streak = FinanceCalculator.streak(widget.snapshot);

    // Ticket Size Breakdown
    final monthTxs = widget.snapshot
        .inMonth(widget.month)
        .where((t) => t.amount < 0 && t.category != 'Transfer')
        .toList();
    final smallTxs = monthTxs.where((t) => -t.amount < 500).toList();
    final midTxs = monthTxs.where((t) => -t.amount >= 500 && -t.amount < 2500).toList();
    final largeTxs = monthTxs.where((t) => -t.amount >= 2500).toList();

    Transaction? largestTx;
    for (final t in monthTxs) {
      if (largestTx == null || t.amount < largestTx.amount) largestTx = t;
    }

    // Calendar layout: first day of month weekday offset (Sunday = 0)
    final firstWeekday = DateTime(widget.month.year, widget.month.month, 1).weekday % 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Day of Week Velocity Chart
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Average spend by day of week',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    'Last 90 days',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SimpleBarChart(
                values: averages,
                labels: const ['S', 'M', 'T', 'W', 'T', 'F', 'S'],
                height: 130,
                highlightIndex: busiest,
                highlightColor: c.ac,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${weekdayFullSun[busiest]} is your highest spend day (${formatINR(maxAverage)} avg)',
                    style: AppTypography.sans(
                      size: 11,
                      color: c.tx,
                      weight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Weekday: ${compactINR(weekdayAvg)} · Weekend: ${compactINR(weekendAvg)}',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Spend Intensity Heatmap (Calendar view)
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Daily Spend Heatmap · ${monthFull[widget.month.month - 1]}',
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    '$noSpendDays zero-spend days',
                    style: AppTypography.sans(size: 11, color: incomeGreen),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Weekday header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: const [
                  _CalendarHeaderCell('S'),
                  _CalendarHeaderCell('M'),
                  _CalendarHeaderCell('T'),
                  _CalendarHeaderCell('W'),
                  _CalendarHeaderCell('T'),
                  _CalendarHeaderCell('F'),
                  _CalendarHeaderCell('S'),
                ],
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemCount: firstWeekday + days,
                itemBuilder: (context, index) {
                  if (index < firstWeekday) return const SizedBox.shrink();
                  final day = index - firstWeekday + 1;
                  final daySpend = intensity[day] ?? 0.0;
                  final isElapsed = day <= elapsed;
                  final isSelected = _selectedDay == day;

                  final tileColor = !isElapsed
                      ? c.c2.withValues(alpha: 0.3)
                      : daySpend <= 0
                          ? c.c2
                          : Color.lerp(
                              c.co.withValues(alpha: 0.28),
                              c.co,
                              (daySpend / maxIntensity).clamp(0.0, 1.0),
                            )!;

                  return GestureDetector(
                    onTap: isElapsed
                        ? () => setState(
                              () => _selectedDay =
                                  _selectedDay == day ? null : day,
                            )
                        : null,
                    child: Container(
                      decoration: BoxDecoration(
                        color: tileColor,
                        borderRadius: BorderRadius.circular(6),
                        border: isSelected
                            ? Border.all(color: c.tx, width: 1.5)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$day',
                        style: AppTypography.sans(
                          size: 10,
                          weight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isElapsed
                              ? (daySpend > maxIntensity * 0.5 ? Colors.white : c.tx)
                              : c.mu.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (_selectedDay != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.c2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${monthShort[widget.month.month - 1]} $_selectedDay spend',
                        style: AppTypography.sans(size: 12, color: c.tx),
                      ),
                      Text(
                        formatINR(intensity[_selectedDay] ?? 0.0),
                        style: AppTypography.sans(
                          size: 12,
                          weight: FontWeight.w700,
                          color: (intensity[_selectedDay] ?? 0) > 0
                              ? expenseRed
                              : incomeGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. No-Spend Habit Stats
        Row(
          children: [
            Expanded(
              child: MetricCard(
                label: 'ZERO-SPEND DAYS',
                value: '$noSpendDays of $elapsed',
                subLabel: '${elapsed > 0 ? (noSpendDays / elapsed * 100).round() : 0}% of days',
                subColor: incomeGreen,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MetricCard(
                label: 'ACTIVE STREAK',
                value: '$streak day${streak == 1 ? '' : 's'}',
                subLabel: 'Under daily budget',
                subColor: streak > 2 ? incomeGreen : c.mu,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 4. Ticket Size Distribution & Largest Outflow
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Transaction Size Distribution',
                style: AppTypography.sans(
                  size: 13,
                  weight: FontWeight.w600,
                  color: c.tx,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _TicketTierCol(
                      label: '< ₹500',
                      subLabel: 'Micro',
                      count: smallTxs.length,
                      total: smallTxs.fold(0.0, (sum, t) => sum - t.amount),
                    ),
                  ),
                  Expanded(
                    child: _TicketTierCol(
                      label: '₹500 – ₹2.5k',
                      subLabel: 'Medium',
                      count: midTxs.length,
                      total: midTxs.fold(0.0, (sum, t) => sum - t.amount),
                    ),
                  ),
                  Expanded(
                    child: _TicketTierCol(
                      label: '> ₹2.5k',
                      subLabel: 'Large',
                      count: largeTxs.length,
                      total: largeTxs.fold(0.0, (sum, t) => sum - t.amount),
                    ),
                  ),
                ],
              ),
              if (largestTx != null) ...[
                const SizedBox(height: 12),
                Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Month\'s largest single purchase: ${largestTx.merchant} (${formatINR(-largestTx.amount)})',
                        style: AppTypography.sans(size: 12, color: c.tx),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CalendarHeaderCell extends StatelessWidget {
  const _CalendarHeaderCell(this.day);
  final String day;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        day,
        style: AppTypography.sans(size: 10, color: context.spend.mu),
      ),
    );
  }
}

class _TicketTierCol extends StatelessWidget {
  const _TicketTierCol({
    required this.label,
    required this.subLabel,
    required this.count,
    required this.total,
  });

  final String label;
  final String subLabel;
  final int count;
  final double total;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.sans(size: 12, weight: FontWeight.w700, color: c.tx),
        ),
        Text(
          '$count txs · ${compactINR(total)}',
          style: AppTypography.sans(size: 10, color: c.mu),
        ),
      ],
    );
  }
}

