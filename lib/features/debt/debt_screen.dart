import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/section_caption.dart';
import '../../core/widgets/segmented_control.dart';
import '../../data/models/finance_snapshot.dart';
import '../../data/models/loan.dart';
import '../../data/services/loan_engine.dart';
import 'debt_progress.dart';
import 'debt_dashboard.dart';
import 'debt_sheets.dart';
import 'debt_widgets.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Debt root
// ═══════════════════════════════════════════════════════════════════════════

class DebtScreen extends ConsumerStatefulWidget {
  const DebtScreen({super.key});

  @override
  ConsumerState<DebtScreen> createState() => _DebtScreenState();
}

class _DebtScreenState extends ConsumerState<DebtScreen> {
  String? _selectedId;
  bool _overview = true;

  void _open(Loan loan) {
    Haptics.light();
    setState(() => _selectedId = loan.id);
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(financeSnapshotProvider);
    final selected =
        _selectedId == null ? null : snapshot.loanById(_selectedId!);
    if (selected != null) {
      return _LoanDetail(
        loan: selected,
        onBack: () => setState(() => _selectedId = null),
      );
    }
    return DebtHome(
      snapshot: snapshot,
      overview: _overview,
      onToggleOverview: (value) => setState(() => _overview = value),
      onOpen: _open,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Debt home
// ═══════════════════════════════════════════════════════════════════════════

class DebtHome extends ConsumerWidget {
  const DebtHome({
    super.key,
    required this.snapshot,
    required this.onOpen,
    this.overview = true,
    this.onToggleOverview,
  });

  final FinanceSnapshot snapshot;
  final ValueChanged<Loan> onOpen;
  final bool overview;
  final ValueChanged<bool>? onToggleOverview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final now = DateTime.now();
    final states = [
      for (final loan in snapshot.loans) LoanEngine.state(loan, now: now),
    ];
    final items = states.where((s) => !s.settled).toList()
      ..sort((a, b) {
        final da = a.nextEmi?.days ?? 1 << 30;
        final db = b.nextEmi?.days ?? 1 << 30;
        if (da != db) return da.compareTo(db);
        return b.currentBalance.compareTo(a.currentBalance);
      });
    final closed = states.where((s) => s.settled).toList();
    final totals = LoanEngine.totals(snapshot.loans, now: now);
    final overdue = items.where((s) => s.nextEmi?.overdue ?? false).length;
    final stalled = items.where((s) => s.schedule.stalled).length;

    return ScreenScroll(
      children: [
        PageHeader(
          title: 'Debt',
          subtitle: 'Loans & EMIs',
          trailing: Pressable(
            onTap: () => showLoanFormSheet(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                gradient: c.accentGradient,
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: c.ac.withValues(alpha: 0.3),
                    blurRadius: 22,
                    spreadRadius: -8,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpendIcon('plus', size: 14, color: c.aci, strokeWidth: 2.2),
                  const SizedBox(width: 6),
                  Text(
                    'Add loan',
                    style: AppTypography.sans(
                      size: 13,
                      color: c.aci,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (items.isNotEmpty || closed.isNotEmpty)
          SegmentedControl<String>(
            margin: const EdgeInsets.only(top: 6, bottom: 2),
            options: const [
              SegmentedOption('overview', 'Overview'),
              SegmentedOption('loans', 'Loans'),
            ],
            selected: overview ? 'overview' : 'loans',
            onChanged: (value) => onToggleOverview?.call(value == 'overview'),
          ),
        if (overview) ...[
          if (items.isEmpty && closed.isEmpty)
            EmptyState(
              title: 'Track your first loan',
              message:
                  'Add a home, car, personal or hand loan. Log EMIs and payments '
                  'to see exactly where you stand and what is left.',
              actionLabel: 'Add a loan',
              onAction: () => showLoanFormSheet(context),
            )
          else ...[
            DebtDashboard(
              snapshot: snapshot,
              onOpenLoan: (id) {
                final loan = snapshot.loanById(id);
                if (loan != null) onOpen(loan);
              },
              onAddLoan: () => showLoanFormSheet(context),
            ),
            AddTile(
              label: 'Add another loan',
              onTap: () => showLoanFormSheet(context),
            ),
          ],
        ] else ...[
          _HomeHero(totals: totals, count: items.length),
          if (overdue > 0)
            _Notice(
              icon: 'info',
              color: c.co,
              title: '$overdue loan${overdue == 1 ? '' : 's'} overdue',
              message: 'An EMI is past its due date. Open it to catch up.',
            ),
          if (stalled > 0) ...[
            const SizedBox(height: 10),
            _Notice(
              icon: 'info',
              color: c.co,
              title: 'An EMI can\'t repay its interest',
              message:
                  'One loan\'s EMI is lower than its monthly interest, so it will '
                  'never finish. Raise the EMI or prepay.',
            ),
          ],
          if (items.isNotEmpty) ...[
            const DebtSectionHeader(title: 'Your loans'),
            for (final item in items)
              _LoanCard(state: item, onTap: () => onOpen(item.loan)),
          ],
          if (closed.isNotEmpty) ...[
            DebtSectionHeader(title: 'Closed · ${closed.length}'),
            _ClosedGroup(closed: closed, onOpen: onOpen),
          ],
          AddTile(
            label: 'Add another loan',
            onTap: () => showLoanFormSheet(context),
          ),
        ],
      ],
    );
  }
}

class _HomeHero extends StatelessWidget {
  const _HomeHero({required this.totals, required this.count});

  final LoanBookTotals totals;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final repaid = totals.repaidRatio;
    return DebtHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow('Total outstanding')),
              if (count > 0)
                Text(
                  '$count active loan${count == 1 ? '' : 's'}',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
            ],
          ),
          const SizedBox(height: 4),
          AnimatedAmount(
            value: totals.outstanding,
            style: AppTypography.serif(
              size: 44,
              color: c.tx,
              letterSpacing: -1.2,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: repaid,
              minHeight: 6,
              backgroundColor: c.c2,
              valueColor: AlwaysStoppedAnimation(c.ac),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            totals.totalOriginal > 0
                ? '${(repaid * 100).toStringAsFixed(1)}% of '
                    '${money(totals.totalOriginal)} repaid'
                : 'No loans tracked yet',
            style: AppTypography.sans(size: 12, color: c.mu),
          ),
          if (count > 0) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _HeroMetric(
                    label: 'Monthly EMIs',
                    value: compactINR(totals.monthlyEmi),
                    sub: 'every month',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _HeroMetric(
                    label: 'Interest left',
                    value: compactINR(totals.interestRemaining),
                    sub: totals.payoffDate == null
                        ? 'projected'
                        : 'free by ${monthLabel(totals.payoffDate!)}',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({
    required this.label,
    required this.value,
    required this.sub,
  });

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.c2.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.ln),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(label),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.serif(size: 24, color: c.tx, height: 1.05),
            ),
          ),
          const SizedBox(height: 1),
          Text(sub, style: AppTypography.sans(size: 10, color: c.mu)),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final String icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: SpendIcon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.sans(
                    size: 13,
                    color: c.tx,
                    weight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.state, required this.onTap});

  final LoanState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = state.loan;
    final progress = loan.original <= 0
        ? 0.0
        : (1 - state.currentBalance / loan.original).clamp(0.0, 1.0);
    final due = state.nextEmi;
    final interestFree = LoanEngine.isInterestFree(loan);
    final rateLabel = interestFree
        ? 'Interest-free'
        : '${loan.rate.toStringAsFixed(loan.rate % 1 == 0 ? 0 : 2)}%';
    final end = state.schedule.stalled || state.schedule.endDate == null
        ? 'EMI too low to finish'
        : 'ends ${monthLabel(state.schedule.endDate!)}';

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 15, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: 'loan', color: loan.type.color, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(
                        size: 15,
                        color: c.tx,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (loan.lender.isNotEmpty) loan.lender,
                        loan.type.label,
                        rateLabel,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (due != null) DuePill(due: due, compact: true),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Balance',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                    MoneyText(
                      rupee(state.currentBalance),
                      style: AppTypography.serif(size: 26, color: c.tx),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    interestFree ? 'Monthly' : 'EMI',
                    style: AppTypography.sans(size: 11, color: c.mu),
                  ),
                  MoneyText(
                    rupee(loan.emi),
                    style: AppTypography.sans(
                      size: 15,
                      color: c.tx,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: c.c2,
              valueColor: AlwaysStoppedAnimation(
                loan.type.color.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${(progress * 100).round()}% of ${money(loan.original)} repaid',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
              ),
              Text(
                end,
                style: AppTypography.sans(
                  size: 11,
                  color: state.schedule.stalled ? c.co : c.mu,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClosedGroup extends StatelessWidget {
  const _ClosedGroup({required this.closed, required this.onOpen});

  final List<LoanState> closed;
  final ValueChanged<Loan> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            iconColor: c.mu,
            collapsedIconColor: c.mu,
            title: Row(
              children: [
                SpendIcon('check', size: 15, color: c.ac),
                const SizedBox(width: 8),
                Text(
                  'Paid off or closed',
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
                const Spacer(),
                Text(
                  '${closed.length}',
                  style: AppTypography.sans(size: 12, color: c.mu),
                ),
              ],
            ),
            children: [
              for (final state in closed)
                InkWell(
                  onTap: () => onOpen(state.loan),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        IconTile(
                          icon: 'loan',
                          color: state.loan.type.color,
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            state.loan.name,
                            style: AppTypography.sans(size: 13, color: c.tx),
                          ),
                        ),
                        Text(
                          rupee(state.currentBalance),
                          style: AppTypography.sans(size: 13, color: c.mu),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Loan detail
// ═══════════════════════════════════════════════════════════════════════════

class _LoanDetail extends ConsumerStatefulWidget {
  const _LoanDetail({required this.loan, required this.onBack});

  final Loan loan;
  final VoidCallback onBack;

  @override
  ConsumerState<_LoanDetail> createState() => _LoanDetailState();
}

class _LoanDetailState extends ConsumerState<_LoanDetail> {
  Loan get loan => widget.loan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final state = LoanEngine.state(loan);
    final interestFree = LoanEngine.isInterestFree(loan);

    return ScreenScroll(
      children: [
        Row(
          children: [
            _BackPill(label: 'All loans', onTap: widget.onBack),
            const Spacer(),
            _DetailMenu(loan: loan),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            IconTile(icon: 'loan', color: loan.type.color, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    loan.name,
                    style: AppTypography.serif(
                      size: 28,
                      color: c.tx,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (loan.lender.isNotEmpty) loan.lender,
                      loan.type.label,
                      interestFree
                          ? 'Interest-free'
                          : '${loan.rate.toStringAsFixed(loan.rate % 1 == 0 ? 0 : 2)}% p.a.',
                    ].join(' · '),
                    style: AppTypography.sans(size: 12, color: c.mu),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _BalanceCard(state: state),
        const SizedBox(height: 10),
        _NextEmiCard(loan: loan, state: state),
        const SizedBox(height: 10),
        _OverviewCard(state: state),
        const SizedBox(height: 10),
        _ScheduleCard(state: state),
        const SizedBox(height: 10),
        _PaymentsCard(loan: loan),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Edit loan',
                centered: true,
                onTap: () => showLoanFormSheet(context, loan: loan),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: 'Log payment',
                primary: true,
                centered: true,
                onTap: () => showLogPaymentSheet(context, loan.id),
              ),
            ),
          ],
        ),
        if (!state.settled)
          AppButton(
            label: loan.completed ? 'Reopen loan' : 'Mark as paid off',
            centered: true,
            onTap: () => _setCompleted(!loan.completed),
          ),
      ],
    );
  }

  Future<void> _setCompleted(bool on) async {
    await ref.read(loanRepositoryProvider).setLoanCompleted(
      loanId: loan.id,
      completed: on,
    );
    if (!mounted) return;
    ref.read(toastProvider.notifier).show(
      on ? 'Loan marked as paid off' : 'Loan reopened',
    );
  }
}

class _BackPill extends StatelessWidget {
  const _BackPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: c.ln),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpendIcon('chevronLeft', size: 14, color: c.tx),
            const SizedBox(width: 4),
            Text(label, style: AppTypography.sans(size: 12, color: c.tx)),
          ],
        ),
      ),
    );
  }
}

class _DetailMenu extends StatelessWidget {
  const _DetailMenu({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: () => _open(context),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: c.c1,
          shape: BoxShape.circle,
          border: Border.all(color: c.ln),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 3.2,
                height: 3.2,
                margin: const EdgeInsets.symmetric(horizontal: 1.3),
                decoration: BoxDecoration(
                  color: c.tx,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    if (!context.mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _MenuSheet(loan: loan),
    );
    if (action == null || !context.mounted) return;
    final ref = container;
    switch (action) {
      case 'edit':
        await showLoanFormSheet(context, loan: loan);
      case 'reconcile':
        await showReconcileSheet(context, loan.id);
      case 'complete':
        await ref.read(loanRepositoryProvider).setLoanCompleted(
          loanId: loan.id,
          completed: true,
        );
      case 'reopen':
        await ref.read(loanRepositoryProvider).setLoanCompleted(
          loanId: loan.id,
          completed: false,
        );
      case 'delete':
        await _delete(context, ref);
    }
  }

  Future<void> _delete(BuildContext context, ProviderContainer ref) async {
    final c = context.spend;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: c.c1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'Delete ${loan.name}?',
          style: AppTypography.serif(size: 22, color: c.tx),
        ),
        content: Text(
          'This removes the loan and its payment history. Ledger entries already '
          'recorded stay in your transactions.',
          style: AppTypography.sans(size: 13, color: c.mu, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('Cancel', style: AppTypography.sans(size: 14, color: c.mu)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Delete',
              style: AppTypography.sans(
                size: 14,
                color: c.co,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(loanRepositoryProvider).removeLoan(loan.id);
    if (!context.mounted) return;
    ref.read(toastProvider.notifier).show('Loan removed');
  }
}

class _MenuSheet extends StatelessWidget {
  const _MenuSheet({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final items = <(String, String, String, Color?)>[
      ('edit', 'Edit loan details', 'pencil', null),
      ('reconcile', 'Reconcile with the bank', 'refresh', null),
      if (loan.completed)
        ('reopen', 'Reopen this loan', 'refresh', null)
      else
        ('complete', 'Mark as paid off', 'check', null),
    ];
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: c.ln),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.c2,
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            const SizedBox(height: 8),
            for (final item in items)
              ListTile(
                leading: SpendIcon(item.$3, size: 18, color: c.tx),
                title: Text(
                  item.$2,
                  style: AppTypography.sans(size: 14, color: c.tx),
                ),
                onTap: () => Navigator.of(context).pop(item.$1),
              ),
            ListTile(
              leading: SpendIcon('trash', size: 18, color: c.co),
              title: Text(
                'Delete loan',
                style: AppTypography.sans(size: 14, color: c.co),
              ),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Balance card ─────────────────────────────────────────────────────────────

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.state});

  final LoanState state;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = state.loan;
    final progress = loan.original <= 0
        ? 0.0
        : (1 - state.currentBalance / loan.original).clamp(0.0, 1.0);
    return DebtHero(
      margin: const EdgeInsets.only(top: 0, bottom: 0),
      tint: loan.type.color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow('Outstanding balance')),
              Pressable(
                onTap: () => showReconcileSheet(context, loan.id),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fullDate(state.anchorDate),
                      style: AppTypography.sans(size: 11, color: c.tx),
                    ),
                    const SizedBox(width: 4),
                    SpendIcon('refresh', size: 12, color: c.mu),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          AnimatedAmount(
            value: state.currentBalance,
            style: AppTypography.serif(
              size: 42,
              color: c.tx,
              letterSpacing: -1.2,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: c.c2,
              valueColor: AlwaysStoppedAnimation(loan.type.color),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${(progress * 100).round()}% repaid of ${rupee(loan.original)}  '
            '·  ${rupee(state.currentBalance)} to go',
            style: AppTypography.sans(size: 11, color: c.mu),
          ),
          const SizedBox(height: 10),
          FormulaNote(
            title: 'How this balance is worked out',
            formula: LoanEngine.balanceExplanation(state),
            explanation:
                'You told the app the balance is ${rupee(state.anchor)} on '
                '${fullDate(state.anchorDate)}. Every payment after that reduces '
                'the principal. Change it any time by tapping the date — the app '
                'trusts your lender\'s number.',
          ),
        ],
      ),
    );
  }
}

// ── Next EMI card ────────────────────────────────────────────────────────────

class _NextEmiCard extends StatelessWidget {
  const _NextEmiCard({required this.loan, required this.state});

  final Loan loan;
  final LoanState state;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final due = state.nextEmi;
    if (state.settled) {
      return AppCard(
        child: Row(
          children: [
            IconTile(icon: 'check', color: c.ac, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                loan.completed || state.currentBalance <= 1
                    ? 'This loan is paid off. Nothing more is due.'
                    : 'No further EMIs scheduled.',
                style: AppTypography.sans(size: 13, color: c.mu),
              ),
            ),
          ],
        ),
      );
    }
    if (due == null) return const SizedBox.shrink();
    final late = due.overdue;
    return AppCard(
      border: late ? Border.all(color: c.co.withValues(alpha: 0.5)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                icon: 'calendar',
                color: late ? c.co : c.ac,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      late ? 'EMI overdue' : 'Next EMI',
                      style: AppTypography.sans(
                        size: 11,
                        color: late ? c.co : c.mu,
                        weight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${rupee(due.amount)} · ${fullDate(due.date)}',
                      style: AppTypography.sans(
                        size: 16,
                        color: c.tx,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              DuePill(due: due),
            ],
          ),
          if (due.missed > 0) ...[
            const SizedBox(height: 10),
            Text(
              '${due.missed} earlier EMI${due.missed == 1 ? '' : 's'} unpaid. '
              'Logging a catch-up records each on its own due date.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
          if (due.overridden) ...[
            const SizedBox(height: 10),
            Text(
              'This date was set manually, so no EMI is flagged as missed.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: due.missed > 0 ? 'Catch up' : 'Log this EMI',
                  primary: true,
                  centered: true,
                  onTap: () => showLogPaymentSheet(context, loan.id),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'Part / prepay',
                  centered: true,
                  onTap: () => showLogPaymentSheet(
                    context,
                    loan.id,
                    kind: LoanPaymentKind.partial,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Snapshot of the numbers ──────────────────────────────────────────────────

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.state});

  final LoanState state;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final loan = state.loan;
    final schedule = state.schedule;
    final stalled = schedule.stalled;
    final interestFree = LoanEngine.isInterestFree(loan);
    final t = LoanEngine.totals([loan]);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('This EMI'),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(child: Eyebrow('Interest')),
                        Text(
                          interestFree
                              ? '—'
                              : rupee(
                                  LoanEngine.interestOn(
                                      loan, state.currentBalance),
                                ),
                          style: AppTypography.sans(
                            size: 14,
                            color: c.co,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(child: Eyebrow('Principal')),
                        Text(
                          rupee(
                            math.max(
                              0,
                              loan.emi -
                                  LoanEngine.interestOn(
                                    loan,
                                    state.currentBalance,
                                  ),
                            ),
                          ),
                          style: AppTypography.sans(
                            size: 14,
                            color: c.ac,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      interestFree
                          ? 'No interest — the full EMI pays down principal.'
                          : 'Interest = balance × rate ÷ 12. Principal is the '
                              'rest of your EMI.',
                      style: AppTypography.sans(
                        size: 11,
                        color: c.mu,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 96,
                height: 96,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    ProgressRing(
                      fraction: loan.original <= 0
                          ? 0
                          : (1 - state.currentBalance / loan.original)
                              .clamp(0.0, 1.0),
                      color: loan.type.color,
                      track: c.c2,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            loan.original <= 0
                                ? '0%'
                                : '${((1 - state.currentBalance / loan.original) * 100).round()}%',
                            style: AppTypography.serif(
                              size: 20,
                              color: c.tx,
                              height: 1,
                            ),
                          ),
                          Text(
                            'repaid',
                            style: AppTypography.sans(size: 9, color: c.mu),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const DashedDivider(),
          const SizedBox(height: 8),
          DetailRow(label: 'Monthly EMI', value: rupee(loan.emi)),
          DetailRow(
            label: interestFree ? 'Monthly interest' : 'Rate',
            value: interestFree
                ? 'None'
                : '${loan.rate.toStringAsFixed(loan.rate % 1 == 0 ? 0 : 2)}% p.a.',
          ),
          if (loan.tenureMonths != null)
            DetailRow(
              label: 'Contracted tenure',
              value: monthsLabel(loan.tenureMonths!),
            ),
          DetailRow(
            label: 'EMIs left',
            value: stalled ? '—' : '${schedule.months}',
            valueColor: stalled ? c.co : null,
          ),
          DetailRow(
            label: stalled ? 'Payoff' : 'Loan ends',
            value: stalled
                ? 'Never at this EMI'
                : schedule.endDate == null
                    ? '—'
                    : monthLabel(schedule.endDate!),
            valueColor: stalled ? c.co : null,
          ),
          DetailRow(
            label: 'Interest remaining',
            value: rupee(schedule.totalInterest),
          ),
          DetailRow(
            label: 'Total still to pay',
            value: rupee(state.remainingPayable),
            border: false,
          ),
          if (t.payoffDate != null) ...[
            const SizedBox(height: 8),
            Text(
              'These figures assume you keep paying ₹${formatNumber(loan.emi)} '
              'every month at the current rate. A prepayment or a rate change '
              'updates them instantly.',
              style: AppTypography.sans(size: 11, color: c.mu, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Schedule ─────────────────────────────────────────────────────────────────

class _ScheduleCard extends StatefulWidget {
  const _ScheduleCard({required this.state});

  final LoanState state;

  @override
  State<_ScheduleCard> createState() => _ScheduleCardState();
}

class _ScheduleCardState extends State<_ScheduleCard> {
  int _year = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final state = widget.state;
    final entries = state.schedule.entries;
    final years = <int>{
      for (final e in entries) e.date.year,
    }.toList()
      ..sort();
    if (years.isEmpty) {
      return SectionCard(
        child: Text(
          'No future EMIs — this loan is settled.',
          style: AppTypography.sans(size: 13, color: c.mu),
        ),
      );
    }
    final index = _year.clamp(0, years.length - 1);
    final year = years[index];
    final yearEntries = entries.where((e) => e.date.year == year).toList();
    final interest = yearEntries.fold<double>(0, (s, e) => s + e.interest);
    final principal = yearEntries.fold<double>(0, (s, e) => s + e.principal);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCardHeader(
            title: 'Repayment schedule',
            subtitle: 'Projected from today\'s balance',
            trailing: state.schedule.stalled
                ? AppPill(label: 'Stalled', color: c.co)
                : null,
          ),
          const SizedBox(height: 12),
          if (years.length > 1)
            Row(
              children: [
                Pressable(
                  onTap: index > 0 ? () => setState(() => _year = index - 1) : null,
                  child: SpendIcon(
                    'chevronLeft',
                    size: 18,
                    color: index > 0 ? c.tx : c.mu.withValues(alpha: 0.4),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < years.length; i++) ...[
                          AppPill(
                            label: '${years[i]}',
                            active: i == index,
                            onTap: () => setState(() => _year = i),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                Pressable(
                  onTap: index < years.length - 1
                      ? () => setState(() => _year = index + 1)
                      : null,
                  child: SpendIcon(
                    'chevronRight',
                    size: 18,
                    color: index < years.length - 1
                        ? c.tx
                        : c.mu.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          if (years.length > 1) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(flex: 3, child: Eyebrow('Month')),
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Eyebrow('EMI'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Eyebrow('Balance'),
                  ),
                ),
              ],
            ),
          ),
          for (final entry in yearEntries) _ScheduleRow(entry: entry),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${yearEntries.length} EMIs in $year',
                  style: AppTypography.sans(size: 11, color: c.mu),
                ),
              ),
              Text(
                '${rupee(principal)} principal · ${rupee(interest)} interest',
                style: AppTypography.sans(size: 11, color: c.mu),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.entry});

  final ScheduleEntry entry;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 30,
            decoration: BoxDecoration(
              color: entry.closing
                  ? c.ac
                  : (entry.index % 12 == 1 ? c.ac : c.ln),
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  monthShortYear(entry.date),
                  style: AppTypography.sans(
                    size: 13,
                    color: c.tx,
                    weight: entry.closing ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                Text(
                  dayMonth(entry.date),
                  style: AppTypography.sans(size: 10, color: c.mu),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  rupee(entry.amount),
                  style: AppTypography.sans(size: 13, color: c.tx),
                ),
                Text(
                  '${rupee(entry.interest)} int',
                  style: AppTypography.sans(size: 10, color: c.co),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  rupee(entry.balanceAfter),
                  style: AppTypography.sans(
                    size: 13,
                    color: c.tx,
                    weight: FontWeight.w500,
                  ),
                ),
                Text(
                  entry.closing ? 'Final EMI' : 'balance',
                  style: AppTypography.sans(size: 10, color: c.mu),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Payments log ─────────────────────────────────────────────────────────────

class _PaymentsCard extends StatelessWidget {
  const _PaymentsCard({required this.loan});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final payments = [...loan.payments.indexed]
        .map((e) => (index: e.$1, payment: e.$2))
        .toList()
      ..sort((a, b) => b.payment.date.compareTo(a.payment.date));
    final logged = loan.payments.fold<double>(0, (s, p) => s + p.amount);
    final interest = loan.payments.fold<double>(0, (s, p) => s + p.interest);
    final principal = loan.payments.fold<double>(0, (s, p) => s + p.principal);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCardHeader(
            title: 'Payments',
            subtitle: loan.payments.isEmpty
                ? 'No payments logged yet'
                : '${loan.payments.length} recorded · ${rupee(logged)} paid',
          ),
          if (loan.payments.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Principal',
                    value: rupee(principal),
                    color: c.ac,
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Interest',
                    value: rupee(interest),
                    color: c.co,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const DashedDivider(),
          ],
          if (payments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Tap "Log this EMI" above to start tracking what you pay.',
                style: AppTypography.sans(size: 12, color: c.mu),
              ),
            )
          else
            for (var i = 0; i < payments.length; i++)
              _PaymentRow(
                payment: payments[i].payment,
                onTap: () => showPaymentDetailSheet(
                  context,
                  loanId: loan.id,
                  index: payments[i].index,
                ),
              ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTypography.caption(c.mu)),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.sans(
            size: 16,
            color: color,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment, required this.onTap});

  final LoanPayment payment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final color = switch (payment.kind) {
      LoanPaymentKind.emi => c.ac,
      LoanPaymentKind.partial => c.mu,
      LoanPaymentKind.prepayment => c.co,
    };
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.ln)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                payment.kind.label,
                style: AppTypography.sans(
                  size: 10,
                  color: color,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fullDate(payment.date),
                    style: AppTypography.sans(size: 13, color: c.tx),
                  ),
                  Text(
                    '${rupee(payment.interest)} interest · '
                    '${rupee(payment.principal)} principal',
                    style: AppTypography.sans(size: 10, color: c.mu),
                  ),
                ],
              ),
            ),
            Text(
              rupee(payment.amount),
              style: AppTypography.sans(
                size: 14,
                color: c.tx,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            SpendIcon('chevronRight', size: 14, color: c.mu),
          ],
        ),
      ),
    );
  }
}
