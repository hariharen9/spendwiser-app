part of '../subscriptions_screen.dart';

// ---------------------------------------------------------------------------
// Main UI Building Blocks
// ---------------------------------------------------------------------------

class _SubscriptionHeroCard extends StatelessWidget {
  const _SubscriptionHeroCard({
    required this.monthlyTotal,
    required this.yearlyTotal,
    required this.activeCount,
    required this.pausedCount,
    required this.dueSoonCount,
    required this.dueSoonTotal,
    required this.onAddTap,
  });

  final double monthlyTotal;
  final double yearlyTotal;
  final int activeCount;
  final int pausedCount;
  final int dueSoonCount;
  final double dueSoonTotal;
  final VoidCallback onAddTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final s = context.skin;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: s.useGradients ? null : s.bentoColor(1),
        borderRadius: BorderRadius.circular(s.isNeobrutalism ? s.heroRadius : 24),
        border: s.isNeobrutalism
            ? Border.all(color: s.border, width: s.borderWidth)
            : null,
        gradient: s.useGradients
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  c.ac.withValues(alpha: 0.95),
                  Color.lerp(c.ac, Colors.black, 0.65)!,
                ],
              )
            : null,
        boxShadow: s.isNeobrutalism
            ? s.cardShadow
            : [
                BoxShadow(
                  color: c.ac.withValues(alpha: 0.22),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MONTHLY COMMITMENT',
                style: AppTypography.sans(
                  size: 11,
                  color: c.aci.withValues(alpha: 0.8),
                  letterSpacing: 1.2,
                  weight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.aci.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${rupee(yearlyTotal)} / yr',
                  style: AppTypography.sans(
                    size: 11,
                    color: c.aci,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          AnimatedAmount(
            value: monthlyTotal,
            style: AppTypography.serif(
              size: 44,
              color: c.aci,
              height: 1.05,
              weight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _HeroBadge(
                icon: 'check',
                text: '$activeCount active',
                color: c.aci,
              ),
              if (pausedCount > 0)
                _HeroBadge(
                  icon: 'pause',
                  text: '$pausedCount paused',
                  color: c.aci.withValues(alpha: 0.7),
                ),
              if (dueSoonCount > 0)
                _HeroBadge(
                  icon: 'bell',
                  text: '$dueSoonCount renews this week (${rupee(dueSoonTotal)})',
                  color: Colors.amberAccent,
                  isWarning: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({
    required this.icon,
    required this.text,
    required this.color,
    this.isWarning = false,
  });

  final String icon;
  final String text;
  final Color color;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isWarning
            ? Colors.black.withValues(alpha: 0.45)
            : Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: isWarning
            ? Border.all(color: Colors.amberAccent.withValues(alpha: 0.6))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SpendIcon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: AppTypography.sans(
              size: 11,
              color: color,
              weight: isWarning ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecurringHeroBanner extends StatelessWidget {
  const _RecurringHeroBanner({
    required this.monthlyIn,
    required this.monthlyOut,
    required this.netRecurring,
    required this.onAddTap,
  });

  final double monthlyIn;
  final double monthlyOut;
  final double netRecurring;
  final VoidCallback onAddTap;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final isPositive = netRecurring >= 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.c1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.ln),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: MetricTile(
                  label: 'Scheduled In / mo',
                  amount: monthlyIn,
                  formatter: rupee,
                  valueColor: _inGreen,
                ),
              ),
              Container(width: 1, height: 42, color: c.ln),
              Expanded(
                child: MetricTile(
                  label: 'Scheduled Out / mo',
                  amount: monthlyOut,
                  formatter: rupee,
                  valueColor: c.co,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: (isPositive ? _inGreen : c.co).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Net recurring balance',
                  style: AppTypography.sans(size: 12, color: c.tx),
                ),
                Text(
                  '${isPositive ? '+' : ''}${rupee(netRecurring)} / mo',
                  style: AppTypography.sans(
                    size: 13,
                    weight: FontWeight.w600,
                    color: isPositive ? _inGreen : c.co,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.label,
    required this.count,
    this.badgeColor,
    this.isMuted = false,
  });

  final String label;
  final int count;
  final Color? badgeColor;
  final bool isMuted;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Row(
        children: [
          Text(
            label.toUpperCase(),
            style: AppTypography.sans(
              size: 11,
              weight: FontWeight.w600,
              letterSpacing: 1.1,
              color: isMuted ? c.mu : c.tx,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
            decoration: BoxDecoration(
              color: (badgeColor ?? c.mu).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: AppTypography.sans(
                size: 10,
                weight: FontWeight.w700,
                color: badgeColor ?? c.mu,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionCardGroup extends StatelessWidget {
  const _SubscriptionCardGroup({
    required this.items,
    required this.daysLeft,
    required this.onTap,
    required this.onToggle,
  });

  final List<Subscription> items;
  final int Function(Subscription) daysLeft;
  final ValueChanged<Subscription> onTap;
  final ValueChanged<Subscription> onToggle;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++)
            _SubscriptionRow(
              subscription: items[i],
              daysLeft: daysLeft(items[i]),
              showDivider: i < items.length - 1,
              onTap: () => onTap(items[i]),
              onToggle: () => onToggle(items[i]),
            ),
        ],
      ),
    );
  }
}

class _SubscriptionRow extends StatelessWidget {
  const _SubscriptionRow({
    required this.subscription,
    required this.daysLeft,
    required this.showDivider,
    required this.onTap,
    required this.onToggle,
  });

  final Subscription subscription;
  final int daysLeft;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final isDueSoon = subscription.active && daysLeft <= 7;
    final isDueToday = subscription.active && daysLeft == 0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Opacity(
        opacity: subscription.active ? 1.0 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: showDivider
                ? Border(bottom: BorderSide(color: c.ln.withValues(alpha: 0.6)))
                : null,
          ),
          child: Row(
            children: [
              MerchantAvatar(
                merchant: subscription.name,
                category: subscription.category.isNotEmpty
                    ? subscription.category
                    : 'Fun',
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            subscription.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sans(
                              size: 14,
                              weight: FontWeight.w600,
                              color: c.tx,
                            ),
                          ),
                        ),
                        if (subscription.category.isNotEmpty &&
                            subscription.category != 'Other') ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: c.c2,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              subscription.category,
                              style: AppTypography.sans(size: 10, color: c.mu),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (subscription.active) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDueToday
                                  ? c.co.withValues(alpha: 0.18)
                                  : isDueSoon
                                      ? Colors.amber.withValues(alpha: 0.15)
                                      : c.c2,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isDueToday
                                  ? 'Renews today!'
                                  : daysLeft == 1
                                      ? 'Renews tomorrow'
                                      : 'in $daysLeft days',
                              style: AppTypography.sans(
                                size: 11,
                                weight: isDueSoon
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: isDueToday
                                    ? c.co
                                    : isDueSoon
                                        ? Colors.amber[300] ?? c.co
                                        : c.mu,
                              ),
                            ),
                          ),
                          if (subscription.note != null &&
                              subscription.note!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                subscription.note!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.sans(size: 11, color: c.mu),
                              ),
                            ),
                          ],
                        ] else
                          Text(
                            'Paused',
                            style: AppTypography.sans(size: 11, color: c.mu),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyText(
                    rupee(subscription.price),
                    style: AppTypography.sans(
                      size: 14,
                      weight: FontWeight.w600,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    '/mo',
                    style: AppTypography.sans(size: 10, color: c.mu),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              AppToggle(
                value: subscription.active,
                onChanged: (_) => onToggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecurringRow extends StatelessWidget {
  const _RecurringRow({
    required this.recurring,
    required this.showDivider,
    required this.onTap,
    required this.onToggle,
  });

  final RecurringTransaction recurring;
  final bool showDivider;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Opacity(
        opacity: recurring.active ? 1.0 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: showDivider
                ? Border(bottom: BorderSide(color: c.ln.withValues(alpha: 0.6)))
                : null,
          ),
          child: Row(
            children: [
              MerchantAvatar(
                merchant: recurring.name,
                category: recurring.isIncome ? 'Income' : recurring.category,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recurring.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: c.c2,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            recurring.frequency.label,
                            style: AppTypography.sans(size: 10, color: c.mu),
                          ),
                        ),
                        if (recurring.category.isNotEmpty &&
                            recurring.category != 'Other') ...[
                          const SizedBox(width: 6),
                          Text(
                            recurring.category,
                            style: AppTypography.sans(size: 11, color: c.mu),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MoneyText(
                '${recurring.isIncome ? '+' : '-'}${rupee(recurring.amount.abs())}',
                style: AppTypography.sans(
                  size: 14,
                  weight: FontWeight.w600,
                  color: recurring.isIncome ? _inGreen : c.co,
                ),
              ),
              const SizedBox(width: 10),
              AppToggle(
                value: recurring.active,
                onChanged: (_) => onToggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Rebuilt Add Recurring Sheet
// ---------------------------------------------------------------------------

