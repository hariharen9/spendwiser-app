import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/state/auth_provider.dart';
import 'core/state/providers.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_typography.dart';
import 'data/models/app_settings.dart';
import 'data/models/finance_snapshot.dart';
import 'data/services/notifications_service.dart';
import 'data/sms/sms_inbox.dart';
import 'features/auth/auth_gate.dart';

class SpendwiserApp extends ConsumerStatefulWidget {
  const SpendwiserApp({super.key});

  @override
  ConsumerState<SpendwiserApp> createState() => _SpendwiserAppState();
}

class _SpendwiserAppState extends ConsumerState<SpendwiserApp> {
  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _applyGlobalSettings(settings);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncServices(
        uid: ref.read(authUidProvider),
        settings: ref.read(settingsProvider),
        snapshot: ref.read(financeSnapshotProvider),
      );
    });
  }

  void _applyGlobalSettings(AppSettings settings) {
    AppTypography.fontMode = settings.font;
    AppTypography.skinId = settings.effectiveSkin;
    AppColors.dynamicCategories = Map.of(settings.categories);
    Haptics.enabled = settings.haptics;
  }

  void _syncServices({
    required String? uid,
    required AppSettings settings,
    required FinanceSnapshot snapshot,
  }) {
    if (uid == null) return;
    SmsInbox.syncEnabled(settings.smsCaptureEnabled);
    NotificationsService.reschedule(snapshot, settings);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppSettings>(settingsProvider, (prev, next) {
      _applyGlobalSettings(next);
      _syncServices(
        uid: ref.read(authUidProvider),
        settings: next,
        snapshot: ref.read(financeSnapshotProvider),
      );
    });
    ref.listen<String?>(authUidProvider, (prev, next) {
      _syncServices(
        uid: next,
        settings: ref.read(settingsProvider),
        snapshot: ref.read(financeSnapshotProvider),
      );
    });
    ref.listen<FinanceSnapshot>(financeSnapshotProvider, (prev, next) {
      _syncServices(
        uid: ref.read(authUidProvider),
        settings: ref.read(settingsProvider),
        snapshot: next,
      );
    });

    final settings = ref.watch(settingsProvider);
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: settings.isDark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: settings.isDark
          ? Brightness.dark
          : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: settings.isDark
          ? Brightness.light
          : Brightness.dark,
    );

    return MaterialApp(
      title: 'Spendwiser',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(settings),
      home: const AuthGate(),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: MediaQuery(
            data: media.copyWith(textScaler: TextScaler.noScaling),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}
