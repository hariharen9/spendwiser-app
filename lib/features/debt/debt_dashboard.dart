import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/section_caption.dart';
import '../../data/models/finance_snapshot.dart';
import '../../data/services/finance_calculator.dart';
import '../../data/services/loan_engine.dart';
import 'debt_charts.dart';
import 'debt_progress.dart';
import 'debt_widgets.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Debt dashboard (the "Overview" view of the Debt page)
// ═══════════════════════════════════════════════════════════════════════════

class DebtDashboard extends StatelessWidget {
  const DebtDashboard({
    super.key,
    required this.snapshot,
    required this.onOpenLoan,
    required this.onAddLoan,
  });

  final FinanceSnapshot snapshot;
  final ValueChanged<String> onOpenLoan;
  final VoidCallback onAddLoan;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final totals = LoanEngine.totals(snapshot.loans, now: now);
    if (totals.isEmpty) {
      return EmptyState(
        title: 'No loans to chart yet',
        message: 'Add a loan and this dashboard fills in: what you owe, what '
            'is due next, and how it all comes down over time.',
        actionLabel: 'Add a loan',
        onAction: onAddLoan,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RepaymentGaugeCard(totals: totals, now: now),
        const SizedBox(height: 10),
        _KeyNumbers(snapshot: snapshot, totals: totals, now: now),
        const SizedBox(height: 10),
        _NextEmisCard(totals: totals, now: now, onOpenLoan: onOpenLoan),
        const SizedBox(height: 10),
        _CalendarCard(totals: totals, now: now),
        const SizedBox(height: 10),
        _YearlyBreakdownCard(totals: totals, now: now),
        if (totals.closed.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ClosedSummary(closed: totals.closed, onOpenLoan: onOpenLoan),
        ],
      ],
    );
  }
}

// ── Hero: total owed + repayment ring + balance curve ───────────────────────

class _RepaymentGaugeCard extends StatelessWidget {
  const _RepaymentGaugeCard({required this.totals, required this.now});

  final LoanBookTotals totals;
  final DateTime now;

  /// Coarse projection of the total balance for the curve. Every point is the
  /// sum of each loan's scheduled balance at the end of that month.
  List<double> _curve() {
    final local = <(LoanState, Map<int, double>)>[];
    for (final s in totals.open) {
      final perMonth = <int, double>{};
      var prev = s.currentBalance;
      final anchorMonth = DateTime(now.year, now.month);
      for (final e in s.schedule.entries) {
        final offset =
            (e.date.year - anchorMonth.year) * 12 + e.date.month - anchorMonth.month;
        perMonth[offset] = e.balanceAfter;
      }
      local.add((s, perMonth));
      // Unused for loans without entries: keep the current balance.
      perMonth.putIfAbsent(0, () => prev);
    }
    final horizon = math.min(
      60,
      math.max(
        12,
        totals.open.fold<int>(0, (m, s) {
          final last = s.schedule.endDate;
          if (last == null) return m;
          return math.max(
            m,
            (last.year - now.year) * 12 + last.month - now.month,
          );
        }),
      ),
    );
    final values = <double>[];
    for (var m = 0; m <= horizon; m++) {
      var sum = 0.0;
      for (final (state, perMonth) in local) {
        final keys = perMonth.keys.toList()..sort();
        var balance = state.currentBalance;
        for (final k in keys) {
          if (k <= m) balance = perMonth[k]!;
        }
        sum += balance;
      }
      values.add(sum);
    }
    return values;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final repaid = totals.repaidRatio;
    final interestFree = totals.weightedRate <= 0.0001;
    final curve = _curve();
    return DebtHero(
      tint: c.ac,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Total owed'),
                    const SizedBox(height: 4),
                    Text(
                      rupee(totals.outstanding),
                      style: AppTypography.serif(
                        size: 40,
                        color: c.tx,
                        letterSpacing: -1.2,
                        height: 1.03,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${(repaid * 100).toStringAsFixed(1)}% of '
                      '${money(totals.totalOriginal)} repaid',
                      style: AppTypography.sans(size: 12, color: c.mu),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ProgressRing(
                fraction: repaid,
                color: c.ac,
                track: c.c2,
                size: 88,
                strokeWidth: 7,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(repaid * 100).round()}%',
                      style: AppTypography.serif(size: 19, color: c.tx, height: 1),
                    ),
                    Text(
                      'repaid',
                      style: AppTypography.sans(size: 8.5, color: c.mu),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DebtBalanceCurve(
            values: curve,
            color: c.ac,
            startLabel: monthLabel(now),
            endLabel: totals.payoffDate == null
                ? ''
                : monthLabel(totals.payoffDate!),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              _Stat(
                label: 'Interest left',
                value: rupee(totals.interestRemaining),
              ),
              _Stat(
                label: interestFree ? 'Rate' : 'Avg rate',
                value: interestFree
                    ? '0%'
                    : '${totals.weightedRate.toStringAsFixed(2)}%',
                align: _Align.center,
              ),
              _Stat(
                label: 'Free by',
                value: totals.payoffDate == null
                    ? '—'
                    : monthLabel(totals.payoffDate!),
                align: _Align.end,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Align { start, center, end }

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.align = _Align.start,
  });

  final String label;
  final String value;
  final _Align align;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final cross = switch (align) {
      _Align.start => CrossAxisAlignment.start,
      _Align.center => CrossAxisAlignment.center,
      _Align.end => CrossAxisAlignment.end,
    };
    final textAlign = switch (align) {
      _Align.start => TextAlign.left,
      _Align.center => TextAlign.center,
      _Align.end => TextAlign.right,
    };
    return Expanded(
      child: Column(
        crossAxisAlignment: cross,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: switch (align) {
              _Align.start => Alignment.centerLeft,
              _Align.center => Alignment.center,
              _Align.end => Alignment.centerRight,
            },
            child: Text(
              label.toUpperCase(),
              style: AppTypography.sans(
                size: 9,
                color: c.mu,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: switch (align) {
              _Align.start => Alignment.centerLeft,
              _Align.center => Alignment.center,
              _Align.end => Alignment.centerRight,
            },
            child: Text(
              value,
              textAlign: textAlign,
              style: AppTypography.sans(
                size: 14,
                color: c.tx,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Key numbers grid ────────────────────────────────────────────────────────

class _KeyNumbers extends StatelessWidget {
  const _KeyNumbers({
    required this.snapshot,
    required this.totals,
    required this.now,
  });

  final FinanceSnapshot snapshot;
  final LoanBookTotals totals;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final income = FinanceCalculator.avgMonthlyIncome(snapshot, now: now);
    final dti = income <= 0 ? 0.0 : totals.monthlyEmi / income;
    final next = totals.nextEmi;
    final tiles = <Widget>[
      _Metric(
        label: 'Monthly EMIs',
        value: rupee(totals.monthlyEmi),
        sub: '${totals.open.length} loan${totals.open.length == 1 ? '' : 's'}',
      ),
      _Metric(
        label: 'Debt-to-income',
        value: '${(dti * 100).round()}%',
        sub: dti > 0.4 ? 'High' : (dti > 0.25 ? 'Watch it' : 'Healthy'),
        valueColor: dti > 0.4 ? c.co : null,
      ),
      _Metric(
        label: 'Next EMI',
        value: next == null ? '—' : rupee(next.amount),
        sub: next == null
            ? 'Nothing due'
            : (next.overdue
                ? '${-next.days}d overdue'
                : next.days == 0
                    ? 'Due today'
                    : 'in ${next.days}d'),
        valueColor: (next?.overdue ?? false) ? c.co : null,
      ),
      _Metric(
        label: 'Overdue',
        value: '${totals.overdueCount}',
        sub: totals.overdueCount == 0 ? 'All on track' : 'loans late',
        valueColor: totals.overdueCount > 0 ? c.co : null,
      ),
    ];
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[0]),
              const SizedBox(width: 8),
              Expanded(child: tiles[1]),
            ],
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: tiles[2]),
              const SizedBox(width: 8),
              Expanded(child: tiles[3]),
            ],
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
  });

  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return AppCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(label),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.serif(
                size: 22,
                color: valueColor ?? c.tx,
                height: 1.05,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(sub, style: AppTypography.sans(size: 10.5, color: c.mu)),
        ],
      ),
    );
  }
}

// ── Next EMIs list ──────────────────────────────────────────────────────────

class _NextEmisCard extends StatelessWidget {
  const _NextEmisCard({
    required this.totals,
    required this.now,
    required this.onOpenLoan,
  });

  final LoanBookTotals totals;
  final DateTime now;
  final ValueChanged<String> onOpenLoan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final upcoming = [
      for (final s in totals.open)
        if (s.nextEmi != null) s,
    ]..sort((a, b) => a.nextEmi!.days.compareTo(b.nextEmi!.days));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCardHeader(
            title: 'Upcoming EMIs',
            subtitle: 'Oldest first — tap to pay or catch up',
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < upcoming.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.ln),
            _EmiRow(
              state: upcoming[i],
              onTap: () => onOpenLoan(upcoming[i].loan.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmiRow extends StatelessWidget {
  const _EmiRow({required this.state, required this.onTap});

  final LoanState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = state.loan;
    final due = state.nextEmi!;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconTile(icon: 'loan', color: loan.type.color, size: 36),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loan.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sans(
                      size: 13.5,
                      color: c.tx,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    due.missed > 0
                        ? '${fullDate(due.date)} · ${due.missed} unpaid'
                        : fullDate(due.date),
                    style: AppTypography.sans(
                      size: 11,
                      color: due.missed > 0 ? c.co : c.mu,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  rupee(due.amount),
                  style: AppTypography.sans(
                    size: 13.5,
                    color: c.tx,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                DuePill(due: due, compact: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── 12-month calendar strip ─────────────────────────────────────────────────

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({required this.totals, required this.now});

  final LoanBookTotals totals;
  final DateTime now;

  /// How many EMIs fall in each of the next 12 months, and the per-month total.
  ({List<int> months, List<double> amounts, Set<int> overdue}) _data() {
    final amounts = List<double>.filled(12, 0);
    final months = List<int>.generate(12, (i) => i);
    final overdue = <int>{};
    for (final s in totals.open) {
      final due = s.nextEmi;
      if (due == null) continue;
      // Include the unpaid backlog in month 0 (they are due now).
      final backlog = due.missed + 1;
      amounts[0] += due.amount * backlog;
      if (due.overdue) overdue.add(0);
      final base = DateTime(now.year, now.month);
      for (final e in s.schedule.entries) {
        final offset =
            (e.date.year - base.year) * 12 + e.date.month - base.month;
        if (offset <= 0) continue;
        if (offset > 11) break;
        amounts[offset] += e.amount;
      }
    }
    // If everything lands in month 0 the strip still reads fine.
    if (amounts.every((a) => a == 0)) {
      for (var i = 0; i < 12; i++) {
        amounts[i] = 1;
      }
    }
    return (months: months, amounts: amounts, overdue: overdue);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final data = _data();
    final thisMonth = data.amounts.first;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCardHeader(
            title: 'EMI calendar',
            subtitle: 'The next 12 months',
            trailing: AppPill(
              label: '${rupee(thisMonth)} now',
              color: c.ac,
            ),
          ),
          const SizedBox(height: 10),
          EmiCalendarStrip(
            months: data.months,
            amounts: data.amounts,
            color: c.ac,
            overdueMonths: data.overdue,
          ),
          const SizedBox(height: 6),
          Text(
            'Dots are scheduled EMIs. A ring means that month is overdue. The '
            'curve follows your current plan — prepay or change an EMI and it '
            'redraws.',
            style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
          ),
        ],
      ),
    );
  }
}

// ── Year-by-year interest vs principal ──────────────────────────────────────

class _YearlyBreakdownCard extends StatelessWidget {
  const _YearlyBreakdownCard({required this.totals, required this.now});

  final LoanBookTotals totals;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final years = <int, ({double principal, double interest})>{};
    for (final s in totals.open) {
      for (final e in s.schedule.entries) {
        final current = years[e.date.year] ?? (principal: 0.0, interest: 0.0);
        years[e.date.year] = (
          principal: current.principal + e.principal,
          interest: current.interest + e.interest,
        );
      }
    }
    if (years.isEmpty) return const SizedBox.shrink();
    final keys = years.keys.toList()..sort();
    final totalPrincipal = years.values.fold<double>(0, (s, y) => s + y.principal);
    final totalInterest = years.values.fold<double>(0, (s, y) => s + y.interest);
    final total = math.max(1.0, totalPrincipal + totalInterest);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCardHeader(
            title: 'Where your money goes',
            subtitle: 'Principal vs interest, year by year',
          ),
          const SizedBox(height: 14),
          for (final year in keys)
            _YearRow(
              year: year,
              principal: years[year]!.principal,
              interest: years[year]!.interest,
              total: total,
              isCurrent: year == now.year,
            ),
          const SizedBox(height: 10),
          const DashedDivider(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _LegendDot(color: c.ac, label: 'Principal ${money(totalPrincipal)}'),
              ),
              Expanded(
                child: _LegendDot(
                  color: c.co,
                  label: 'Interest ${money(totalInterest)}',
                  alignEnd: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${((totalInterest / total) * 100).round()}% of everything still to '
            'pay is interest. Every extra rupee of principal removes some of it.',
            style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _YearRow extends StatelessWidget {
  const _YearRow({
    required this.year,
    required this.principal,
    required this.interest,
    required this.total,
    required this.isCurrent,
  });

  final int year;
  final double principal;
  final double interest;
  final double total;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final share = (principal + interest) / total;
    final interestShare = (principal + interest) == 0
        ? 0.0
        : interest / (principal + interest);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '$year',
                style: AppTypography.sans(
                  size: 12,
                  color: isCurrent ? c.tx : c.mu,
                  weight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const Spacer(),
              Text(
                money(principal + interest),
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
            ],
          ),
          const SizedBox(height: 5),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = math.max(0.0, constraints.maxWidth * share);
              final barWidth = width.clamp(0.03, constraints.maxWidth);
              return Container(
                height: 8,
                decoration: BoxDecoration(
                  color: c.c2,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: barWidth,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Row(
                      children: [
                        Expanded(
                          flex: ((1 - interestShare) * 1000).round().clamp(1, 1000),
                          child: Container(color: c.ac),
                        ),
                        Expanded(
                          flex: (interestShare * 1000).round(),
                          child: Container(color: c.co),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.alignEnd = false,
  });

  final Color color;
  final String label;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Row(
      mainAxisAlignment:
          alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppTypography.sans(size: 11, color: c.mu)),
      ],
    );
  }
}

// ── Closed loans summary ────────────────────────────────────────────────────

class _ClosedSummary extends StatelessWidget {
  const _ClosedSummary({required this.closed, required this.onOpenLoan});

  final List<LoanState> closed;
  final ValueChanged<String> onOpenLoan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final stem = closed.fold<double>(0, (s, l) => s + l.loan.original);
    return AppCard(
      onTap: null,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconTile(icon: 'check', color: c.ac, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${closed.length} loan${closed.length == 1 ? '' : 's'} closed',
                  style: AppTypography.sans(
                    size: 14,
                    color: c.tx,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${money(stem)} of principal fully repaid',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
              ],
            ),
          ),
          Pressable(
            onTap: () => onOpenLoan(closed.first.loan.id),
            child: Text(
              'View',
              style: AppTypography.sans(
                size: 12,
                color: c.ac,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Home dashboard cards
// ═══════════════════════════════════════════════════════════════════════════

/// Compact "Debt" card for the Home screen: total owed, this month's EMIs and
/// the next due loan.
class HomeDebtCard extends StatelessWidget {
  const HomeDebtCard({
    super.key,
    required this.snapshot,
    required this.onOpen,
  });

  final FinanceSnapshot snapshot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final now = DateTime.now();
    final totals = LoanEngine.totals(snapshot.loans, now: now);
    if (totals.open.isEmpty) return const SizedBox.shrink();
    final next = totals.nextEmi;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Debt',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        AppCard(
          onTap: onOpen,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(icon: 'debt', color: c.co, size: 38),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Eyebrow('Total owed'),
                        const SizedBox(height: 1),
                        Text(
                          rupee(totals.outstanding),
                          style: AppTypography.serif(
                            size: 26,
                            color: c.tx,
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  ProgressRing(
                    fraction: totals.repaidRatio,
                    color: c.ac,
                    track: c.c2,
                    size: 54,
                    strokeWidth: 5,
                    child: Text(
                      '${(totals.repaidRatio * 100).round()}%',
                      style: AppTypography.sans(
                        size: 11,
                        color: c.tx,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: LinearProgressIndicator(
                  value: totals.repaidRatio,
                  minHeight: 5,
                  backgroundColor: c.c2,
                  valueColor: AlwaysStoppedAnimation(c.ac),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${rupee(totals.monthlyEmi)}/mo · '
                      '${totals.open.length} loan${totals.open.length == 1 ? '' : 's'}',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ),
                  if (next != null)
                    Text(
                      next.overdue
                          ? '${next.missed + 1} overdue'
                          : 'Next ${dayMonth(next.date)}',
                      style: AppTypography.sans(
                        size: 11,
                        color: next.overdue ? c.co : c.mu,
                        weight: next.overdue ? FontWeight.w600 : FontWeight.w400,
                      ),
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

/// Horizontal strip of the next few EMIs for the Home screen.
class HomeEmiStrip extends StatelessWidget {
  const HomeEmiStrip({
    super.key,
    required this.snapshot,
    required this.onOpen,
  });

  final FinanceSnapshot snapshot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final totals = LoanEngine.totals(snapshot.loans, now: now);
    final upcoming = [
      for (final s in totals.open)
        if (s.nextEmi != null) s,
    ]..sort((a, b) => a.nextEmi!.days.compareTo(b.nextEmi!.days));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Next EMIs',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        BleedRow(
            height: 96,
            alignment: CrossAxisAlignment.stretch,
            children: [
              for (final s in upcoming.take(6))
                _EmiChip(state: s, onTap: onOpen),
            ],
          ),
      ],
    );
  }
}

class _EmiChip extends StatelessWidget {
  const _EmiChip({required this.state, required this.onTap});

  final LoanState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final due = state.nextEmi!;
    final late = due.overdue;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 140,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: late ? c.co.withValues(alpha: 0.5) : c.ln,
          ),
          gradient: c.dark ? c.cardGradient : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(
                  icon: 'loan',
                  color: state.loan.type.color,
                  size: 22,
                  backgroundOpacity: 0.18,
                ),
                const Spacer(),
                if (due.missed > 0)
                  Text(
                    '${due.missed} late',
                    style: AppTypography.sans(
                      size: 9.5,
                      color: c.co,
                      weight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              rupee(due.amount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sans(
                size: 15,
                color: c.tx,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${state.loan.name} · ${dayMonth(due.date)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sans(size: 10, color: c.mu),
            ),
          ],
        ),
      ),
    );
  }
}
