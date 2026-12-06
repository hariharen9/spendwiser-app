
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/month_navigator.dart';
import '../../core/widgets/section_caption.dart';
import '../shell/app_module.dart';
import 'ask_spendwiser_sheet.dart';
import 'insight_sheets.dart';
import 'tabs/spend_tab.dart';
import 'tabs/trends_tab.dart';
import 'tabs/forecast_tab.dart';
import 'tabs/health_tab.dart';
import 'tabs/patterns_tab.dart';
import 'tabs/merchants_tab.dart';
import 'tabs/net_worth_tab.dart';



enum _InsightTab {
  spend('Spend'),
  trends('Trends'),
  forecast('Forecast'),
  health('Health'),
  patterns('Patterns'),
  merchants('Merchants'),
  netWorth('Net worth');

  const _InsightTab(this.label);
  final String label;
}

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key, required this.onNavigate});

  final ValueChanged<AppModule> onNavigate;

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  _InsightTab _tab = _InsightTab.spend;
  int _monthOffset = 0;
  int _cut = 15;

  DateTime get _month =>
      DateTime(DateTime.now().year, DateTime.now().month - _monthOffset, 1);

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final snapshot = ref.watch(financeSnapshotProvider);
    final month = _month;

    return ScreenScroll(
      children: [
        const PageHeader(
          title: 'Insights',
          subtitle: 'Deep financial analysis & projections',
        ),
        BleedRow(
          height: 36,
          children: [
            AppPill(
              label: 'Ask Spendwiser',
              active: true,
              onTap: () => showAskSpendwiserSheet(
                context,
                onOpenLedger: () => widget.onNavigate(AppModule.ledger),
              ),
            ),
            AppPill(
              label: 'Monthly report',
              onTap: () => showMonthlyReportSheet(context, month),
            ),
            AppPill(
              label: 'Year in review',
              onTap: () => showYearInReview(context, snapshot),
            ),
          ],
        ),
        const SizedBox(height: 10),
        MonthNavigator(
          month: month,
          onPrevious: () => setState(() => _monthOffset++),
          onNext: _monthOffset == 0
              ? null
              : () => setState(() => _monthOffset--),
          canGoNext: _monthOffset > 0,
        ),
        const SizedBox(height: 8),
        BleedRow(
          height: 34,
          children: [
            for (final tab in _InsightTab.values)
              AppPill(
                label: tab.label,
                active: _tab == tab,
                onTap: () {
                  if (_tab == tab) return;
                  Haptics.selection();
                  setState(() => _tab = tab);
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.025),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey('${_tab.name}-$_monthOffset'),
            child: switch (_tab) {
              _InsightTab.spend => SpendTab(snapshot: snapshot, month: month),
              _InsightTab.trends => TrendsTab(snapshot: snapshot, month: month),
              _InsightTab.forecast => ForecastTab(
                snapshot: snapshot,
                month: month,
                cut: _cut,
                onCut: (value) => setState(() => _cut = value),
              ),
              _InsightTab.health => HealthTab(snapshot: snapshot),
              _InsightTab.patterns => PatternsTab(
                snapshot: snapshot,
                month: month,
              ),
              _InsightTab.merchants => MerchantsTab(
                snapshot: snapshot,
                month: month,
              ),
              _InsightTab.netWorth => NetWorthTab(snapshot: snapshot),
            },
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Analysis recalculates dynamically with every transaction.',
          textAlign: TextAlign.center,
          style: AppTypography.sans(size: 11, color: c.mu),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

