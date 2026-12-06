import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/core/theme/app_theme.dart';
import 'package:spendwiser_app/core/widgets/custom_painters/charts.dart';
import 'package:spendwiser_app/data/models/app_settings.dart';
import 'package:spendwiser_app/data/persistence/ai_key_vault.dart';
import 'package:spendwiser_app/data/persistence/merchant_category_memory.dart';
import 'package:spendwiser_app/data/sms/bank_sms_parser.dart';
import 'package:spendwiser_app/data/sms/sms_inbox.dart';
import 'package:spendwiser_app/features/budgets/budgets_screen.dart';
import 'package:spendwiser_app/features/insights/insights_screen.dart';

void main() {
  group('MerchantCategoryMemory & adaptive BankSmsParser', () {
    setUp(() async {
      await MerchantCategoryMemory.clear();
    });

    test('learns user category override for SMS merchants', () async {
      final msg = SmsMessage(
        id: 'sms-1',
        sender: 'AD-HDFCBK',
        body: 'Rs.420.00 debited from a/c XX1234 on 06-12-26 to BLUE TOKAI. '
            'Avl Bal: INR 12,340.00',
        receivedAt: DateTime(2026, 12, 6, 10, 0),
      );

      final before = BankSmsParser.parse(msg);
      expect(before, isNotNull);
      expect(before!.merchant, 'Blue Tokai');
      expect(before.category, 'Food & Dining');

      await MerchantCategoryMemory.learn('Blue Tokai', 'Fun');
      final after = BankSmsParser.parse(msg);
      expect(after, isNotNull);
      expect(after!.category, 'Fun');
    });
  });

  group('AiKeyVault', () {
    test('stores and migrates local API key', () async {
      await AiKeyVault.write('');
      expect(AiKeyVault.read(), isEmpty);

      final migrated = await AiKeyVault.migrateIfEmpty('  test-key-123  ');
      expect(migrated, 'test-key-123');
      expect(AiKeyVault.read(), 'test-key-123');

      // Does not overwrite an existing key.
      final kept = await AiKeyVault.migrateIfEmpty('other-key');
      expect(kept, 'test-key-123');
    });
  });

  group('Widget & CustomPainter smoke tests', () {
    testWidgets('DonutChart paints segments without errors', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const AppSettings()),
          home: const Scaffold(
            body: Center(
              child: DonutChart(
                size: 120,
                segments: [
                  DonutSegment(value: 60, color: Color(0xFFD4FF3A)),
                  DonutSegment(value: 40, color: Color(0xFFFF6B4A)),
                ],
                child: Text('60%'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('60%'), findsOneWidget);
      expect(find.byType(DonutChart), findsOneWidget);
    });

    testWidgets('BudgetsScreen renders monthly summary', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.build(const AppSettings()),
            home: const Scaffold(body: BudgetsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('Monthly total'), findsOneWidget);
    });

    testWidgets('InsightsScreen renders tabs and header', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.build(const AppSettings()),
            home: Scaffold(
              body: InsightsScreen(onNavigate: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Insights'), findsOneWidget);
      expect(find.text('Ask Spendwiser'), findsOneWidget);
      expect(find.text('Spend'), findsOneWidget);
    });
  });
}
