import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/skin/spend_skin.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/app_toggle.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/premium_sheet.dart';
import '../../core/widgets/section_caption.dart';
import '../../core/widgets/segmented_control.dart';
import '../../data/models/subscription.dart';
import '../insights/services/ask_ai_client.dart';
import '../insights/widgets/formatted_ai_response.dart';
import 'subscription_sheets.dart';

part 'widgets/subscription_cards.dart';
part 'widgets/recurring_sheets.dart';

enum _SubFilter { all, dueSoon, active, paused }
enum _SubSort { renewsSoonest, costHighToLow, nameAZ }
enum _RecFilter { all, income, expense, active, paused }

const _inGreen = Color(0xFF34D399);

class SubscriptionsScreen extends ConsumerStatefulWidget {
  const SubscriptionsScreen({super.key});

  @override
  ConsumerState<SubscriptionsScreen> createState() =>
      _SubscriptionsScreenState();
}

class _SubscriptionsScreenState extends ConsumerState<SubscriptionsScreen> {
  bool _recurringMode = false;
  _SubFilter _subFilter = _SubFilter.all;
  _SubSort _subSort = _SubSort.renewsSoonest;
  _RecFilter _recFilter = _RecFilter.all;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final subSummary = ref.watch(subscriptionSummaryProvider);

    final subs = subSummary.all;
    final activeSubs = subSummary.active;
    final pausedSubs = subSummary.paused;
    int daysLeft(Subscription s) => SubscriptionSummary.daysLeft(s);

    final monthlyTotal = subSummary.monthlyTotal;
    final yearlyTotal = subSummary.yearlyTotal;

    final dueSoonSubs = subSummary.dueSoon;
    final dueSoonTotal = subSummary.dueSoonTotal;

    // Apply sorting
    final sortedSubs = [...subs];
    switch (_subSort) {
      case _SubSort.renewsSoonest:
        sortedSubs.sort((a, b) {
          if (a.active != b.active) return a.active ? -1 : 1;
          return daysLeft(a).compareTo(daysLeft(b));
        });
      case _SubSort.costHighToLow:
        sortedSubs.sort((a, b) => b.price.compareTo(a.price));
      case _SubSort.nameAZ:
        sortedSubs.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    }

    // Apply filter
    final filteredSubs = sortedSubs.where((s) {
      return switch (_subFilter) {
        _SubFilter.all => true,
        _SubFilter.dueSoon => s.active && daysLeft(s) <= 7,
        _SubFilter.active => s.active,
        _SubFilter.paused => !s.active,
      };
    }).toList();

    // Grouping
    final groupDueSoon = filteredSubs
        .where((s) => s.active && daysLeft(s) <= 7)
        .toList();
    final groupThisMonth = filteredSubs
        .where((s) => s.active && daysLeft(s) > 7 && daysLeft(s) <= 30)
        .toList();
    final groupLater = filteredSubs
        .where((s) => s.active && daysLeft(s) > 30)
        .toList();
    final groupPaused = filteredSubs.where((s) => !s.active).toList();

    // Recurring items
    final recurring = snapshot.recurring;
    final monthlyIn = recurring
        .where((r) => r.active && r.isIncome)
        .fold<double>(0, (sum, r) => sum + r.monthlyAmount);
    final monthlyOut = recurring
        .where((r) => r.active && !r.isIncome)
        .fold<double>(0, (sum, r) => sum + r.monthlyAmount);
    final netRecurring = monthlyIn - monthlyOut;

    final filteredRecurring = recurring.where((r) {
      return switch (_recFilter) {
        _RecFilter.all => true,
        _RecFilter.income => r.isIncome,
        _RecFilter.expense => !r.isIncome,
        _RecFilter.active => r.active,
        _RecFilter.paused => !r.active,
      };
    }).toList();

    final hasAi = ref.watch(settingsProvider).hasAiKey;

    return ScreenScroll(
      children: [
        PageHeader(
          title: 'Subscriptions',
          subtitle: _recurringMode
              ? 'Predictable inflows & outflows'
              : '${rupee(monthlyTotal)} / month · ${rupee(yearlyTotal)} / year',
          trailing: hasAi
              ? AppPill(
                  label: 'Audit leaks',
                  active: true,
                  leading: SpendIcon('sparkle', size: 13, color: c.aci),
                  onTap: () => _showSubscriptionAudit(context),
                )
              : null,
        ),
        SegmentedControl<bool>(
          options: [
            SegmentedOption(false, 'Subscriptions (${activeSubs.length})'),
            SegmentedOption(true, 'Recurring rules (${recurring.length})'),
          ],
          selected: _recurringMode,
          onChanged: (value) => setState(() => _recurringMode = value),
        ),
        const SizedBox(height: 12),
        if (!_recurringMode) ...[
          // Subscriptions Hero Card
          _SubscriptionHeroCard(
            monthlyTotal: monthlyTotal,
            yearlyTotal: yearlyTotal,
            activeCount: activeSubs.length,
            pausedCount: pausedSubs.length,
            dueSoonCount: dueSoonSubs.length,
            dueSoonTotal: dueSoonTotal,
            onAddTap: () => _addSubscription(context),
          ),
          const SizedBox(height: 14),

          // Filters & Sort
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppPill(
                        label: 'All (${subs.length})',
                        active: _subFilter == _SubFilter.all,
                        onTap: () => setState(() => _subFilter = _SubFilter.all),
                      ),
                      const SizedBox(width: 6),
                      AppPill(
                        label: 'Due soon (${dueSoonSubs.length})',
                        active: _subFilter == _SubFilter.dueSoon,
                        color: dueSoonSubs.isNotEmpty ? c.co : null,
                        onTap: () => setState(() => _subFilter = _SubFilter.dueSoon),
                      ),
                      const SizedBox(width: 6),
                      AppPill(
                        label: 'Active (${activeSubs.length})',
                        active: _subFilter == _SubFilter.active,
                        onTap: () => setState(() => _subFilter = _SubFilter.active),
                      ),
                      const SizedBox(width: 6),
                      AppPill(
                        label: 'Paused (${pausedSubs.length})',
                        active: _subFilter == _SubFilter.paused,
                        onTap: () => setState(() => _subFilter = _SubFilter.paused),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<_SubSort>(
                tooltip: 'Sort subscriptions',
                initialValue: _subSort,
                onSelected: (sort) => setState(() => _subSort = sort),
                color: c.c1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: c.ln),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: c.c2,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.ln),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SpendIcon('filter', size: 13, color: c.mu),
                      const SizedBox(width: 4),
                      Text(
                        switch (_subSort) {
                          _SubSort.renewsSoonest => 'Soonest',
                          _SubSort.costHighToLow => 'Cost',
                          _SubSort.nameAZ => 'A-Z',
                        },
                        style: AppTypography.sans(size: 11, color: c.tx),
                      ),
                    ],
                  ),
                ),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _SubSort.renewsSoonest,
                    child: Text('Renews soonest'),
                  ),
                  const PopupMenuItem(
                    value: _SubSort.costHighToLow,
                    child: Text('Cost: High to low'),
                  ),
                  const PopupMenuItem(
                    value: _SubSort.nameAZ,
                    child: Text('Name: A to Z'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (filteredSubs.isEmpty)
            EmptyState(
              title: subs.isEmpty ? 'No subscriptions tracked' : 'No matching subscriptions',
              message: subs.isEmpty
                  ? 'Track Netflix, Spotify, cloud plans and never get surprised by auto-renewals.'
                  : 'Try changing your filter to view all subscriptions.',
              actionLabel: '+ Add subscription',
              onAction: () => _addSubscription(context),
            )
          else ...[
            if (_subFilter == _SubFilter.all) ...[
              if (groupDueSoon.isNotEmpty) ...[
                _SectionTitle(
                  label: 'Due this week',
                  count: groupDueSoon.length,
                  badgeColor: c.co,
                ),
                _SubscriptionCardGroup(
                  items: groupDueSoon,
                  daysLeft: daysLeft,
                  onTap: (sub) => _editSubscription(context, sub),
                  onToggle: (sub) => ref
                      .read(subscriptionRepositoryProvider)
                      .toggleSubscription(sub.id),
                ),
                const SizedBox(height: 14),
              ],
              if (groupThisMonth.isNotEmpty) ...[
                _SectionTitle(
                  label: 'Renewing this month',
                  count: groupThisMonth.length,
                ),
                _SubscriptionCardGroup(
                  items: groupThisMonth,
                  daysLeft: daysLeft,
                  onTap: (sub) => _editSubscription(context, sub),
                  onToggle: (sub) => ref
                      .read(subscriptionRepositoryProvider)
                      .toggleSubscription(sub.id),
                ),
                const SizedBox(height: 14),
              ],
              if (groupLater.isNotEmpty) ...[
                _SectionTitle(
                  label: 'Later / Annual',
                  count: groupLater.length,
                ),
                _SubscriptionCardGroup(
                  items: groupLater,
                  daysLeft: daysLeft,
                  onTap: (sub) => _editSubscription(context, sub),
                  onToggle: (sub) => ref
                      .read(subscriptionRepositoryProvider)
                      .toggleSubscription(sub.id),
                ),
                const SizedBox(height: 14),
              ],
              if (groupPaused.isNotEmpty) ...[
                _SectionTitle(
                  label: 'Paused subscriptions',
                  count: groupPaused.length,
                  isMuted: true,
                ),
                _SubscriptionCardGroup(
                  items: groupPaused,
                  daysLeft: daysLeft,
                  onTap: (sub) => _editSubscription(context, sub),
                  onToggle: (sub) => ref
                      .read(subscriptionRepositoryProvider)
                      .toggleSubscription(sub.id),
                ),
              ],
            ] else ...[
              _SubscriptionCardGroup(
                items: filteredSubs,
                daysLeft: daysLeft,
                onTap: (sub) => _editSubscription(context, sub),
                onToggle: (sub) => ref
                    .read(subscriptionRepositoryProvider)
                    .toggleSubscription(sub.id),
              ),
            ],
            const SizedBox(height: 16),
            AppButton(
              label: '+ Add subscription',
              onTap: () => _addSubscription(context),
            ),
          ],
        ] else ...[
          // Recurring Mode
          _RecurringHeroBanner(
            monthlyIn: monthlyIn,
            monthlyOut: monthlyOut,
            netRecurring: netRecurring,
            onAddTap: () => _addRecurring(context),
          ),
          const SizedBox(height: 14),

          // Filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                AppPill(
                  label: 'All (${recurring.length})',
                  active: _recFilter == _RecFilter.all,
                  onTap: () => setState(() => _recFilter = _RecFilter.all),
                ),
                const SizedBox(width: 6),
                AppPill(
                  label: 'Income (${recurring.where((r) => r.isIncome).length})',
                  active: _recFilter == _RecFilter.income,
                  color: _inGreen,
                  onTap: () => setState(() => _recFilter = _RecFilter.income),
                ),
                const SizedBox(width: 6),
                AppPill(
                  label: 'Expense (${recurring.where((r) => !r.isIncome).length})',
                  active: _recFilter == _RecFilter.expense,
                  color: c.co,
                  onTap: () => setState(() => _recFilter = _RecFilter.expense),
                ),
                const SizedBox(width: 6),
                AppPill(
                  label: 'Active (${recurring.where((r) => r.active).length})',
                  active: _recFilter == _RecFilter.active,
                  onTap: () => setState(() => _recFilter = _RecFilter.active),
                ),
                const SizedBox(width: 6),
                AppPill(
                  label: 'Paused (${recurring.where((r) => !r.active).length})',
                  active: _recFilter == _RecFilter.paused,
                  onTap: () => setState(() => _recFilter = _RecFilter.paused),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (filteredRecurring.isEmpty)
            EmptyState(
              title: recurring.isEmpty ? 'No recurring rules tracked' : 'No matching recurring items',
              message: recurring.isEmpty
                  ? 'Add your salary, house rent, EMIs or SIPs to automatically forecast cash flow.'
                  : 'Try changing your filter to view all recurring rules.',
              actionLabel: '+ Add recurring rule',
              onAction: () => _addRecurring(context),
            )
          else ...[
            AppCard(
              child: Column(
                children: [
                  for (var i = 0; i < filteredRecurring.length; i++)
                    _RecurringRow(
                      recurring: filteredRecurring[i],
                      showDivider: i < filteredRecurring.length - 1,
                      onTap: () => _editRecurring(context, filteredRecurring[i]),
                      onToggle: () {
                        ref.read(subscriptionRepositoryProvider).updateRecurring(
                              filteredRecurring[i].copyWith(
                                active: !filteredRecurring[i].active,
                              ),
                            );
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: '+ Add recurring rule',
              onTap: () => _addRecurring(context),
            ),
          ],
        ],
      ],
    );
  }

  void _addSubscription(BuildContext context) {
    showAddSubscriptionSheet(context);
  }

  void _editSubscription(BuildContext context, Subscription subscription) {
    showEditSubscriptionSheet(context, subscription);
  }

  void _addRecurring(BuildContext context) {
    showAppSheet<void>(context, (_) => const _AddRecurringSheet());
  }

  void _editRecurring(BuildContext context, RecurringTransaction recurring) {
    showAppSheet<void>(
      context,
      (_) => _EditRecurringSheet(recurring: recurring),
    );
  }

  void _showSubscriptionAudit(BuildContext context) {
    final settings = ref.read(settingsProvider);
    final snapshot = ref.read(financeSnapshotProvider);
    final future = AskAiClient.auditSubscriptions(
      provider: settings.aiProvider,
      apiKey: settings.aiApiKey.trim(),
      model: settings.effectiveAiModel,
      snapshot: snapshot,
    );
    showAppSheet<void>(
      context,
      (sheetContext) => FutureBuilder<String>(
        future: future,
        builder: (context, snap) {
          final c = context.spend;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SpendIcon('sparkle', size: 18, color: c.ac),
                  const SizedBox(width: 8),
                  Text(
                    'Subscription & Leak Audit',
                    style: AppTypography.serif(size: 22, color: c.tx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snap.connectionState == ConnectionState.waiting)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.ac,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Auditing recurring charges...',
                        style: AppTypography.sans(size: 13, color: c.mu),
                      ),
                    ],
                  ),
                )
              else if (snap.hasError)
                Text(
                  snap.error.toString().replaceFirst('Exception: ', ''),
                  style: AppTypography.sans(size: 13, color: c.co),
                )
              else
                FormattedAiResponse(text: snap.data ?? ''),
            ],
          );
        },
      ),
    );
  }
}

