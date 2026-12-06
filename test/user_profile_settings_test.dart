import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/firebase/user_profile_repository.dart';
import 'package:spendwiser_app/data/models/app_settings.dart';
import 'package:spendwiser_app/features/shell/app_module.dart';

void main() {
  group('user profile settings persistence', () {
    test('balance exclusions survive a relaunch', () {
      const settings = AppSettings(
        excludedBalanceAccountIds: ['hdfc-savings', 'cash-wallet'],
      );

      final reloaded = FirestoreUserProfileRepository.decode(
        FirestoreUserProfileRepository.encode(
          settings,
          name: settings.userName,
        ),
        exists: true,
      );

      expect(reloaded.excludedBalanceAccountIds, [
        'hdfc-savings',
        'cash-wallet',
      ]);
    });

    test('clearing every exclusion persists as an empty list', () {
      final settings = const AppSettings(
        excludedBalanceAccountIds: ['hdfc-savings'],
        budgetAlerts: false,
      ).copyWith(excludedBalanceAccountIds: const []);

      final reloaded = FirestoreUserProfileRepository.decode(
        FirestoreUserProfileRepository.encode(
          settings,
          name: settings.userName,
        ),
        exists: true,
      );

      expect(reloaded.excludedBalanceAccountIds, isEmpty);
      expect(reloaded.budgetAlerts, isFalse);
    });

    test('every settings field round-trips through the user document', () {
      final settings = AppSettings(
        theme: AppThemeMode.light,
        accent: const Color(0xFF4DABF7),
        font: AppFontMode.serif,
        navigation: AppNavigationMode.navbar,
        navbarLeft: const [
          AppModule.home,
          AppModule.ledger,
          AppModule.accounts,
        ],
        userName: 'Meera',
        hideBalances: true,
        haptics: false,
        budgetAlerts: false,
        onboardingSeen: true,
        roundUps: true,
        monthStart: 5,
        hiddenWidgets: const {HomeWidget.streak},
        billReminders: false,
        dailyReminder: false,
        weeklyDigest: true,
        smsCaptureEnabled: false,
        reminderHour: 22,
        reminderMinute: 15,
        aiProvider: AiProvider.gemini,
        aiApiKey: 'key',
        aiModel: 'gemini-2.5-flash',
        excludedBalanceAccountIds: const ['acc-1', 'acc-2'],
      );

      final reloaded = FirestoreUserProfileRepository.decode(
        FirestoreUserProfileRepository.encode(
          settings,
          name: settings.userName,
        ),
        exists: true,
      );

      expect(reloaded.theme, settings.theme);
      expect(reloaded.font, settings.font);
      expect(reloaded.navigation, settings.navigation);
      expect(reloaded.userName, settings.userName);
      expect(reloaded.hideBalances, settings.hideBalances);
      expect(reloaded.haptics, settings.haptics);
      expect(reloaded.budgetAlerts, settings.budgetAlerts);
      expect(reloaded.onboardingSeen, settings.onboardingSeen);
      expect(reloaded.roundUps, settings.roundUps);
      expect(reloaded.monthStart, settings.monthStart);
      expect(reloaded.hiddenWidgets, settings.hiddenWidgets);
      expect(reloaded.billReminders, settings.billReminders);
      expect(reloaded.dailyReminder, settings.dailyReminder);
      expect(reloaded.weeklyDigest, settings.weeklyDigest);
      expect(reloaded.smsCaptureEnabled, settings.smsCaptureEnabled);
      expect(reloaded.reminderHour, settings.reminderHour);
      expect(reloaded.reminderMinute, settings.reminderMinute);
      expect(reloaded.aiProvider, settings.aiProvider);
      // API keys are device-local and intentionally excluded from Firestore sync.
      expect(reloaded.aiApiKey, isEmpty);
      expect(reloaded.aiModel, settings.aiModel);
      expect(
        reloaded.excludedBalanceAccountIds,
        settings.excludedBalanceAccountIds,
      );
    });

    test('documents written before the feature default to no exclusions', () {
      final old = {
        'name': 'Arjun',
        'themePreference': 'dark',
        'mobilePrefs': {'haptics': true},
      };

      final decoded = FirestoreUserProfileRepository.decode(old, exists: true);

      expect(decoded.excludedBalanceAccountIds, isEmpty);
    });
  });
}
