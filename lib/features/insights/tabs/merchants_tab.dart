import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icons.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/section_caption.dart';
import '../../../data/models/finance_snapshot.dart';
import '../../../data/services/finance_calculator.dart';
import 'insight_helpers.dart';

// =============================================================================
// MERCHANTS TAB: Top Vendors, Concentration Analysis & Recurring Subscriptions
// =============================================================================
class MerchantsTab extends StatelessWidget {
  const MerchantsTab({super.key, required this.snapshot, required this.month});

  final FinanceSnapshot snapshot;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final merchants = FinanceCalculator.topMerchants(snapshot, month, limit: 10);
    final monthTxs = snapshot.inMonth(month);
    final categories = <String, String>{
      for (final t in monthTxs) t.merchant: t.category,
    };
    final maxAmount = merchants.isEmpty ? 1.0 : merchants.first.value;
    final totalSpent = snapshot.expensesIn(month);

    // Concentration analysis: Top 3 share
    final top3Sum = merchants.take(3).fold<double>(0, (sum, m) => sum + m.value);
    final top3Share = totalSpent > 0 ? (top3Sum / totalSpent * 100).round() : 0;

    // Active subscriptions & recurring commitments
    final recurring = snapshot.recurring.where((r) => r.active && !r.isIncome).toList();
    final subscriptions = snapshot.subscriptions.where((s) => s.active).toList();
    final monthlyFixedCost = snapshot.monthlySubscriptionCost +
        recurring.fold<double>(0, (sum, r) => sum + r.amount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Merchant Concentration Risk Banner
        AppCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (top3Share > 55 ? expenseRed : c.ac)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.pie_chart_rounded,
                  size: 20,
                  color: top3Share > 55 ? expenseRed : c.ac,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Top 3 Merchants: $top3Share% of Outflow',
                      style: AppTypography.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                    ),
                    Text(
                      top3Share > 55
                          ? 'High concentration: significant spend absorbed by few vendors.'
                          : 'Healthy vendor distribution across diverse merchants.',
                      style: AppTypography.sans(size: 11, color: c.mu),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Top Merchants Leaderboard
        const SectionCaption('Top merchants leaderboard'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < merchants.length; i++) ...[
                _MerchantLeaderboardRow(
                  rank: i + 1,
                  merchant: merchants[i].key,
                  amount: merchants[i].value,
                  maxAmount: maxAmount,
                  totalSpent: totalSpent,
                  category: categories[merchants[i].key] ?? 'Food',
                  txCount: monthTxs
                      .where(
                        (t) =>
                            t.merchant == merchants[i].key &&
                            t.amount < 0 &&
                            t.category != 'Transfer',
                      )
                      .length,
                ),
                if (i < merchants.length - 1)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
              ],
              if (merchants.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No merchant expenses this month.',
                    style: AppTypography.sans(size: 13, color: c.mu),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Fixed Recurring & Subscriptions
        SectionCaption(
          'Active subscriptions & recurring (${formatINR(monthlyFixedCost)}/mo)',
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < subscriptions.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      MerchantAvatar(
                        merchant: subscriptions[i].name,
                        category: 'Bills',
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subscriptions[i].name,
                              style: AppTypography.sans(
                                size: 13,
                                weight: FontWeight.w600,
                                color: c.tx,
                              ),
                            ),
                            Text(
                              'Renews in ${subscriptions[i].renewsInDays} days · ${subscriptions[i].category}',
                              style: AppTypography.sans(size: 10, color: c.mu),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${formatINR(subscriptions[i].price)}/mo',
                        style: AppTypography.sans(
                          size: 13,
                          weight: FontWeight.w600,
                          color: c.tx,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < subscriptions.length - 1 || recurring.isNotEmpty)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
              ],
              for (var i = 0; i < recurring.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      MerchantAvatar(
                        merchant: recurring[i].name,
                        category: recurring[i].category,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              recurring[i].name,
                              style: AppTypography.sans(
                                size: 13,
                                weight: FontWeight.w600,
                                color: c.tx,
                              ),
                            ),
                            Text(
                              'Recurring ${recurring[i].frequency.name}',
                              style: AppTypography.sans(size: 10, color: c.mu),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatINR(recurring[i].amount),
                        style: AppTypography.sans(
                          size: 13,
                          weight: FontWeight.w600,
                          color: c.tx,
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < recurring.length - 1)
                  Divider(color: c.ln.withValues(alpha: 0.6), height: 1),
              ],
              if (subscriptions.isEmpty && recurring.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No recurring subscriptions detected.',
                    style: AppTypography.sans(size: 12, color: c.mu),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MerchantLeaderboardRow extends StatelessWidget {
  const _MerchantLeaderboardRow({
    required this.rank,
    required this.merchant,
    required this.amount,
    required this.maxAmount,
    required this.totalSpent,
    required this.category,
    required this.txCount,
  });

  final int rank;
  final String merchant;
  final double amount;
  final double maxAmount;
  final double totalSpent;
  final String category;
  final int txCount;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final percent = totalSpent > 0 ? (amount / totalSpent * 100).round() : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 20,
                child: Text(
                  '$rank',
                  style: AppTypography.sans(
                    size: 12,
                    weight: FontWeight.w700,
                    color: c.mu,
                  ),
                ),
              ),
              MerchantAvatar(merchant: merchant, category: category),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      merchant,
                      style: AppTypography.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: c.tx,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$category · $txCount transactions',
                      style: AppTypography.sans(size: 10, color: c.mu),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyText(
                    formatINR(amount),
                    style: AppTypography.sans(
                      size: 13,
                      weight: FontWeight.w700,
                      color: c.tx,
                    ),
                  ),
                  Text(
                    '$percent% of spend',
                    style: AppTypography.sans(size: 10, color: c.mu),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: (amount / maxAmount).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: c.c2,
              valueColor: AlwaysStoppedAnimation(AppColors.category(category)),
            ),
          ),
        ],
      ),
    );
  }
}

