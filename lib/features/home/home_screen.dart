import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/auth_provider.dart';
import '../../core/state/providers.dart';
import '../../core/utils/category_aliases.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/skin/spend_skin.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_icons.dart';
import '../../core/widgets/app_pill.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/custom_painters/cash_runway_chart.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/profile_avatar.dart';
import '../../core/widgets/section_caption.dart';
import '../../core/widgets/transaction_row.dart';
import '../../data/models/account.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/bill.dart';
import '../../data/models/finance_snapshot.dart';
import '../../data/models/goal.dart';
import '../../data/models/transaction.dart';
import '../../data/services/finance_calculator.dart';
import '../../data/services/shortcut_parser.dart';
import '../shell/app_module.dart';
import '../debt/debt_dashboard.dart';
import '../sms/sms_review_sheet.dart';
import '../transactions/add_transaction_sheet.dart';
import 'customize_home_sheet.dart';
import 'services/capture_parser.dart';
import 'widgets/cash_runway_sheet.dart';
import 'widgets/receipt_scanner_sheet.dart';
import 'widgets/voice_capture_sheet.dart';

part 'widgets/home_net_worth_hero.dart';
part 'widgets/home_capture_bar.dart';
part 'widgets/home_runway_and_strips.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onNavigate});

  final ValueChanged<AppModule> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(financeSnapshotProvider);
    final settings = ref.watch(settingsProvider);
    final photoUrl = ref.watch(authStateProvider).value?.photoURL;
    final widgets = settings.homeWidgets
        .where(
          (widget) =>
              widget != HomeWidget.forecast &&
              !settings.hiddenWidgets.contains(widget),
        )
        .toList();

    final builders = <HomeWidget, Widget>{
      HomeWidget.netWorth: _NetWorthHero(
        snapshot: snapshot,
        onInsights: () => onNavigate(AppModule.insights),
      ),
      HomeWidget.quickAdd: _CaptureBar(snapshot: snapshot),
      HomeWidget.safeRing: _CashRunwayHero(
        snapshot: snapshot,
        onOpen: () => onNavigate(AppModule.calendar),
      ),
      HomeWidget.comingUp: _ComingUp(
        snapshot: snapshot,
        onOpen: () => onNavigate(AppModule.calendar),
      ),
      HomeWidget.debt: HomeDebtCard(
        snapshot: snapshot,
        onOpen: () => onNavigate(AppModule.debt),
      ),
      HomeWidget.emis: HomeEmiStrip(
        snapshot: snapshot,
        onOpen: () => onNavigate(AppModule.debt),
      ),
      HomeWidget.streak: _StreakAndBuffer(snapshot: snapshot),
      HomeWidget.goals: _GoalsStrip(
        snapshot: snapshot,
        onOpen: () => onNavigate(AppModule.goals),
      ),
      HomeWidget.recent: _RecentList(
        snapshot: snapshot,
        onAdd: () => showAddTransactionSheet(context),
      ),
    };

    return ScreenScroll(
      children: [
        _HomeHeader(
          settings: settings,
          photoUrl: photoUrl,
          onAvatar: () => onNavigate(AppModule.settings),
        ),
        const SmsReviewBanner(),
        for (var i = 0; i < widgets.length; i++)
          Reveal(index: i + 1, child: builders[widgets[i]]!),
        Reveal(
          index: widgets.length + 1,
          child: AppButton(
            label: 'Customize Home',
            centered: true,
            onTap: () => showCustomizeHomeSheet(context),
            margin: const EdgeInsets.only(top: 14),
          ),
        ),
      ],
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.settings,
    required this.photoUrl,
    required this.onAvatar,
  });

  final AppSettings settings;
  final String? photoUrl;
  final VoidCallback onAvatar;

  @override
  Widget build(BuildContext context) {
    final c = context.spend;
    final now = DateTime.now();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                longDate(now),
                style: AppTypography.sans(size: 12, color: c.mu),
              ),
              Text(
                'Good ${timeGreeting(now: now)}, ${settings.userName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.serif(size: 26, color: c.tx, height: 1.15),
              ),
            ],
          ),
        ),
        ProfileAvatar(
          photoUrl: photoUrl,
          size: 42,
          onTap: onAvatar,
          fallback: AppPill(
            label: settings.initials,
            textColor: c.tx,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

