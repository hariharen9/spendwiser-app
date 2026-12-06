part of '../home_screen.dart';

class _CashRunwayHero extends ConsumerWidget {
  const _CashRunwayHero({required this.snapshot, required this.onOpen});

  final FinanceSnapshot snapshot;
  final VoidCallback onOpen;

  String _money(double value) => '${value < 0 ? '−' : ''}${compactINR(value)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.spend;
    final runway = ref.watch(cashRunwayProvider);
    final shortfall = runway.isShortfall;
    final noData = snapshot.accounts.isEmpty && snapshot.transactions.isEmpty;
    final tight = !shortfall && runway.lowestBalance < runway.dailySpend * 7;
    final status = noData
        ? 'No data'
        : shortfall
        ? 'Shortfall'
        : tight
        ? 'Tight'
        : 'Covered';
    final accent = shortfall ? c.co : c.ac;
    final lowIndex = runway.points.indexWhere(
      (point) => point.date == runway.lowestDate,
    );
    final billIndices = <int>{
      for (final event in runway.events.where((event) => !event.isIncome))
        event.date.difference(runway.startDate).inDays,
    };
    final paydayIndex = runway.paydayInWindow
        ? runway.payday!.difference(runway.startDate).inDays
        : null;

    return Pressable(
      onTap: () => showCashRunwaySheet(context),
      scale: 0.995,
      child: GlowCard(
        color: accent,
        margin: const EdgeInsets.only(top: 16, bottom: 8),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'CASH RUNWAY',
                  style: AppTypography.sans(
                    size: 11,
                    color: c.mu,
                    letterSpacing: 1.32,
                  ),
                ),
                const SizedBox(width: 6),
                SpendIcon('info', size: 13, color: c.mu),
                const Spacer(),
                AppPill(
                  label: status,
                  active: status == 'Covered',
                  textColor: status == 'Covered' ? null : accent,
                  borderColor: status == 'Covered'
                      ? null
                      : accent.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 8),
                Pressable(
                  onTap: onOpen,
                  child: Text(
                    'Calendar →',
                    style: AppTypography.sans(size: 12, color: c.ac),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shortfall
                            ? runway.paydayInWindow
                                  ? 'Shortfall before payday'
                                  : 'Shortfall in ${runway.days} days'
                            : runway.paydayInWindow
                            ? 'Lowest before payday'
                            : 'Lowest in ${runway.days} days',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                      AnimatedAmount(
                        value: runway.lowestBalance,
                        formatter: (value) => formatINR(value),
                        style: AppTypography.serif(
                          size: 42,
                          color: shortfall ? c.co : c.tx,
                          letterSpacing: -1,
                          height: 1.05,
                        ),
                      ),
                      Text(
                        runway.paydayInWindow
                            ? '${dayMonth(runway.lowestDate)} · payday ${dayMonth(runway.payday!)}'
                            : '${dayMonth(runway.lowestDate)} · next ${runway.days} days',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      runway.paydayInWindow ? 'at payday' : 'now',
                      style: AppTypography.sans(size: 10, color: c.mu),
                    ),
                    Text(
                      _money(
                        runway.paydayInWindow
                            ? runway.endingBalance
                            : runway.startingBalance,
                      ),
                      style: AppTypography.serif(
                        size: 20,
                        color: c.tx,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 720),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.scale(
                  scale: 0.985 + 0.015 * value,
                  alignment: Alignment.center,
                  child: child,
                ),
              ),
              child: CashRunwayChart(
                values: [for (final point in runway.points) point.balance],
                lowestIndex: lowIndex < 0 ? 0 : lowIndex,
                billIndices: billIndices,
                paydayIndex: paydayIndex,
                color: accent,
                height: 128,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _RunwayMetric(
                  label: 'Bills',
                  value: compactINR(runway.totalBills),
                ),
                const _RunwayDivider(),
                _RunwayMetric(
                  label: 'Typical spend',
                  value: '${compactINR(runway.dailySpend)}/day',
                ),
                const _RunwayDivider(),
                _RunwayMetric(
                  label: runway.paydayInWindow ? 'Payday' : 'Window',
                  value: runway.paydayInWindow
                      ? _money(runway.expectedIncome)
                      : '${runway.days} days',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RunwayMetric extends StatelessWidget {
  const _RunwayMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.sans(size: 9, color: c.mu, letterSpacing: 0.8),
          ),
          const SizedBox(height: 3),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTypography.sans(
                size: 13,
                color: c.tx,
                weight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RunwayDivider extends StatelessWidget {
  const _RunwayDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: context.spend.ln,
    );
  }
}

class _ComingUp extends ConsumerWidget {
  const _ComingUp({required this.snapshot, required this.onOpen});

  final FinanceSnapshot snapshot;
  final VoidCallback onOpen;

  Future<void> _logDueSubscription(
    BuildContext context,
    WidgetRef ref,
    BillItem bill,
  ) async {
    Haptics.light();
    final repo = ref.read(transactionRepositoryProvider);
    final now = DateTime.now();
    final tx = await repo.addTransaction(
      TransactionDraft(
        merchant: bill.name,
        category: 'Bills',
        amount: -bill.amount,
        date: DateTime(now.year, now.month, now.day, 12),
        addedAt: now,
        note: 'Subscription due',
      ),
    );
    if (!context.mounted) return;
    ref.read(toastProvider.notifier).show(
          'Logged ${bill.name} · ${rupee(bill.amount)}',
          undoLabel: 'Undo',
          onUndo: () => repo.deleteTransaction(tx.id),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bills = FinanceCalculator.bills(snapshot)
        .where((b) => b.days <= 14)
        .take(8)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Coming up',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        if (bills.isEmpty)
          AppCard(
            child: EmptyState(
              title: 'No bills in the next two weeks',
              message: 'Track upcoming subscriptions, cards, and EMIs.',
              actionLabel: 'Open Calendar',
              onAction: onOpen,
            ),
          )
        else
          BleedRow(
            height: 108,
            alignment: CrossAxisAlignment.stretch,
            children: [
              for (final bill in bills)
                _BillCard(
                  bill: bill,
                  onTap: onOpen,
                  onLog: bill.kind == BillKind.subscription && bill.days <= 0
                      ? () => _logDueSubscription(context, ref, bill)
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}

class _BillCard extends StatelessWidget {
  const _BillCard({
    required this.bill,
    required this.onTap,
    this.onLog,
  });

  final BillItem bill;
  final VoidCallback onTap;
  final VoidCallback? onLog;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.c1,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.ln),
          gradient: c.dark ? c.cardGradient : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bill.relativeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sans(
                      size: 11.5,
                      color: bill.days <= 0 ? c.co : c.mu,
                    ),
                  ),
                ),
                if (onLog != null)
                  GestureDetector(
                    onTap: onLog,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.ac.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Log',
                        style: AppTypography.sans(
                          size: 10,
                          color: c.ac,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              rupee(bill.amount),
              style: AppTypography.serif(
                size: 22,
                color: c.tx,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              bill.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.sans(size: 12, color: c.tx),
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakAndBuffer extends StatelessWidget {
  const _StreakAndBuffer({required this.snapshot});

  final FinanceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final now = DateTime.now();
    final buffer = FinanceCalculator.bufferDays(
      snapshot,
      now: now,
      excludedAccountIds: ProviderScope.containerOf(
        context,
      ).read(settingsProvider).excludedBalanceAccountIds,
    ).round();
    final creep = FinanceCalculator.lifestyleCreep(snapshot, now: now);
    final incomeGrowth = FinanceCalculator.incomeGrowth(snapshot, now: now);
    final streak = FinanceCalculator.streak(snapshot, now: now);
    final flow = snapshot.flow(monthStart(now));
    final badges = <(String, bool)>[
      ('$streak-day streak', streak >= 3),
      (
        'Budget keeper',
        snapshot.budgets.isNotEmpty &&
            snapshot.budgets.every((b) => b.spent <= b.limit),
      ),
      ('20% saver', flow.income > 0 && flow.savingsRate >= 20),
      ('Debt slayer', snapshot.loans.isEmpty),
      ('Week of goals', snapshot.goals.any((g) => g.isReached)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Streak & buffer',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        BleedRow(
          height: 42,
          children: [
            for (final badge in badges)
              Opacity(
                opacity: badge.$2 ? 1 : 0.4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.c1,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.ln),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpendIcon(
                        badge.$2 ? 'goal' : 'vault',
                        size: 16,
                        color: badge.$2 ? c.ac : c.mu,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        badge.$1,
                        style: AppTypography.sans(size: 12, color: c.tx),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AppCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Days of buffer',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$buffer',
                              style: AppTypography.serif(
                                size: 38,
                                color: c.tx,
                                height: 1.1,
                              ),
                            ),
                            TextSpan(
                              text: ' days',
                              style: AppTypography.sans(size: 12, color: c.mu),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: LinearProgressIndicator(
                          value: (buffer / 180).clamp(0, 1),
                          minHeight: 6,
                          backgroundColor: c.c2,
                          valueColor: AlwaysStoppedAnimation(c.ac),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppCard(
                  margin: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lifestyle creep',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                      Text(
                        '${creep >= 0 ? '+' : '−'}${creep.abs().toStringAsFixed(1)}%',
                        style: AppTypography.serif(
                          size: 38,
                          color: creep > incomeGrowth ? c.co : c.ac,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        'spend vs ${incomeGrowth >= 0 ? '+' : '−'}${incomeGrowth.abs().toStringAsFixed(1)}% income',
                        style: AppTypography.sans(size: 12, color: c.mu),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GoalsStrip extends StatelessWidget {
  const _GoalsStrip({required this.snapshot, required this.onOpen});

  final FinanceSnapshot snapshot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final goals = snapshot.goals.take(2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Goals',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        if (goals.isEmpty)
          AppCard(
            child: EmptyState(
              title: 'No goals yet',
              message: 'Set a savings target to track your progress.',
              actionLabel: 'Create goal',
              onAction: onOpen,
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            onTap: onOpen,
            child: Column(
              children: [for (final goal in goals) _GoalRow(goal: goal)],
            ),
          ),
      ],
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.name,
                  style: AppTypography.sans(size: 14, color: c.tx),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: LinearProgressIndicator(
                    value: goal.progress,
                    minHeight: 6,
                    backgroundColor: c.c2,
                    valueColor: AlwaysStoppedAnimation(goal.color),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            '${(goal.progress * 100).round()}%',
            style: AppTypography.sans(size: 12, color: c.mu),
          ),
        ],
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({required this.snapshot, required this.onAdd});

  final FinanceSnapshot snapshot;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final recent = snapshot.transactions.take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionCaption(
          'Recent',
          margin: EdgeInsets.only(top: 22, bottom: 8),
        ),
        if (recent.isEmpty)
          AppCard(
            child: EmptyState(
              title: 'No transactions yet',
              message: 'Add your first',
              actionLabel: 'Add transaction',
              onAction: onAdd,
            ),
          )
        else
          AppCard(
            child: Column(
              children: [
                for (var i = 0; i < recent.length; i++)
                  TransactionRow(
                    transaction: recent[i],
                    showDivider: i < recent.length - 1,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
