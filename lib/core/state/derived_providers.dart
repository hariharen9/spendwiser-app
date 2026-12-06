import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/finance_snapshot.dart';
import '../../data/models/subscription.dart';
import '../../data/services/finance_calculator.dart';
import '../utils/date_helpers.dart';
import 'providers.dart';

/// Memoized cash-runway projection; recomputes only when the snapshot or the
/// user's excluded-balance accounts change.
final cashRunwayProvider = Provider<CashRunway>((ref) {
  final snapshot = ref.watch(financeSnapshotProvider);
  final excluded = ref.watch(
    settingsProvider.select((s) => s.excludedBalanceAccountIds),
  );
  return FinanceCalculator.cashRunway(
    snapshot,
    excludedAccountIds: excluded,
  );
});

/// Memoized financial health score; recomputes only when [financeSnapshotProvider]
/// emits a new snapshot.
final healthReportProvider = Provider<HealthReport>((ref) {
  final snapshot = ref.watch(financeSnapshotProvider);
  return FinanceCalculator.health(snapshot);
});

@immutable
class BudgetOverview {
  const BudgetOverview({
    required this.month,
    required this.categoryLimit,
    required this.limit,
    required this.spent,
    required this.left,
    required this.income,
    required this.daysLeft,
    required this.history,
    required this.historyLabels,
  });

  final DateTime month;
  final double categoryLimit;
  final double limit;
  final double spent;
  final double left;
  final double income;
  final int daysLeft;
  final List<double> history;
  final List<String> historyLabels;
}

/// Memoized monthly budget totals and 6-month spending history, keyed by month.
final budgetOverviewProvider = Provider.family<BudgetOverview, DateTime>((
  ref,
  rawMonth,
) {
  final month = DateTime(rawMonth.year, rawMonth.month, 1);
  final snapshot = ref.watch(financeSnapshotProvider);
  final budgets = snapshot.budgets;
  final categoryLimit = budgets.fold<double>(0, (sum, b) => sum + b.limit);
  final limit = snapshot.totalBudgetLimit;
  final spent = snapshot.hasTotalBudget
      ? snapshot.expensesIn(month)
      : budgets.fold<double>(
          0,
          (sum, b) => sum + snapshot.spentIn(b.category, month),
        );
  final left = limit - spent;
  final income = snapshot.flow(month).income;
  final daysLeft = daysLeftInMonth(month);
  final history = [
    for (var k = 5; k >= 0; k--)
      snapshot.hasTotalBudget
          ? snapshot.expensesIn(DateTime(month.year, month.month - k, 1))
          : snapshot.flow(DateTime(month.year, month.month - k, 1)).expense,
  ];
  final historyLabels = [
    for (var k = 5; k >= 0; k--)
      monthShort[DateTime(month.year, month.month - k, 1).month - 1],
  ];
  return BudgetOverview(
    month: month,
    categoryLimit: categoryLimit,
    limit: limit,
    spent: spent,
    left: left,
    income: income,
    daysLeft: daysLeft,
    history: history,
    historyLabels: historyLabels,
  );
});

@immutable
class SubscriptionSummary {
  const SubscriptionSummary({
    required this.all,
    required this.active,
    required this.paused,
    required this.dueSoon,
    required this.monthlyTotal,
    required this.yearlyTotal,
    required this.dueSoonTotal,
  });

  final List<Subscription> all;
  final List<Subscription> active;
  final List<Subscription> paused;
  final List<Subscription> dueSoon;
  final double monthlyTotal;
  final double yearlyTotal;
  final double dueSoonTotal;

  static int daysLeft(Subscription s) {
    final date = s.renewalDate;
    if (date == null) return s.renewsInDays;
    return math.max(
      0,
      dateOnly(date).difference(dateOnly(DateTime.now())).inDays,
    );
  }
}

/// Memoized subscription totals and buckets; recomputes only when
/// [FinanceSnapshot.subscriptions] changes.
final subscriptionSummaryProvider = Provider<SubscriptionSummary>((ref) {
  final subs = ref.watch(
    financeSnapshotProvider.select((s) => s.subscriptions),
  );
  final active = subs.where((s) => s.active).toList(growable: false);
  final paused = subs.where((s) => !s.active).toList(growable: false);
  final monthlyTotal = active.fold<double>(
    0,
    (sum, s) => sum + s.monthlyPrice,
  );
  final yearlyTotal = monthlyTotal * 12;
  final dueSoon = active
      .where((s) => SubscriptionSummary.daysLeft(s) <= 7)
      .toList(growable: false);
  final dueSoonTotal = dueSoon.fold<double>(
    0,
    (sum, s) => sum + s.monthlyPrice,
  );
  return SubscriptionSummary(
    all: subs,
    active: active,
    paused: paused,
    dueSoon: dueSoon,
    monthlyTotal: monthlyTotal,
    yearlyTotal: yearlyTotal,
    dueSoonTotal: dueSoonTotal,
  );
});
