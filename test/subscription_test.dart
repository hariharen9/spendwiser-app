import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/mock/mock_finance_store.dart';
import 'package:spendwiser_app/data/models/subscription.dart';

/// The demo seed ships with subscriptions of its own, so every test adds a
/// uniquely named one and looks it up by name.
Subscription _sub(MockFinanceStore store, String name) =>
    store.current.subscriptions.firstWhere((s) => s.name == name);

void main() {
  group('subscription renewal date', () {
    test('an added subscription keeps the exact renewal date', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(
        name: 'Sub A',
        price: 649,
        renewsInDays: 0,
        renewalDate: DateTime(2025, 3, 25),
      );
      final sub = _sub(store, 'Sub A');
      expect(sub.renewalDate, DateTime(2025, 3, 25));
      expect(sub.renewsInDays, 15);
    });

    test('editing the renewal date does not drift over days (regression #1)',
        () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(
        name: 'Sub B',
        price: 649,
        renewsInDays: 2,
        renewalDate: DateTime(2025, 3, 12),
      );
      // The user picks 15 April and saves.
      await store.updateSubscription(
        _sub(store, 'Sub B').copyWith(renewalDate: DateTime(2025, 4, 15)),
      );
      expect(_sub(store, 'Sub B').renewalDate, DateTime(2025, 4, 15));

      // A later save with a stale day count must not move the date.
      await store.updateSubscription(
        _sub(store, 'Sub B').copyWith(renewsInDays: 999),
      );
      expect(_sub(store, 'Sub B').renewalDate, DateTime(2025, 4, 15));
    });

    test('the recurring rule is aligned to the renewal date', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(
        name: 'Sub C',
        price: 119,
        renewsInDays: 0,
        renewalDate: DateTime(2025, 4, 1),
      );
      final rule = store.current.recurring.firstWhere((r) => r.name == 'Sub C');
      expect(rule.startDate, DateTime(2025, 4, 1));
      expect(rule.active, isTrue);
    });

    test('a subscription source can be a credit card and survives edits',
        () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final card = store.current.cards.first;
      await store.addSubscription(
        name: 'Sub Card',
        price: 199,
        renewsInDays: 5,
        accountId: card.id,
      );
      expect(_sub(store, 'Sub Card').accountId, card.id);
      expect(
        store.current.recurring
            .firstWhere((r) => r.name == 'Sub Card')
            .accountId,
        card.id,
      );
      await store.updateSubscription(
        _sub(store, 'Sub Card').copyWith(clearAccountId: true),
      );
      expect(_sub(store, 'Sub Card').accountId, isNull);
      expect(
        store.current.recurring
            .firstWhere((r) => r.name == 'Sub Card')
            .accountId,
        isNull,
      );
    });

    test('a renewal today is zero days away', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(
        name: 'Sub D',
        price: 75,
        renewsInDays: 0,
        renewalDate: DateTime(2025, 3, 10),
      );
      expect(_sub(store, 'Sub D').renewsInDays, 0);
    });
  });

  group('billing cycle and price', () {
    test('yearly plans keep their real price (regression #2)', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(
        name: 'Yearly E',
        price: 2400,
        renewsInDays: 0,
        renewalDate: DateTime(2025, 6, 1),
        frequency: RecurringFrequency.yearly,
      );
      final sub = _sub(store, 'Yearly E');
      expect(sub.price, 2400);
      expect(sub.frequency, RecurringFrequency.yearly);
      expect(sub.monthlyPrice, closeTo(200, 0.01));
      final rule = store.current.recurring.firstWhere((r) => r.name == 'Yearly E');
      expect(rule.amount, -2400);
      expect(rule.frequency, RecurringFrequency.yearly);
    });

    test('monthly price equals its own monthly value', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(name: 'Monthly F', price: 800, renewsInDays: 10);
      final sub = _sub(store, 'Monthly F');
      expect(sub.monthlyPrice, 800);
      expect(sub.price, 800);
    });
  });

  group('toggle and delete', () {
    test('toggling pauses both the subscription and its rule', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(name: 'Toggle G', price: 299, renewsInDays: 5);
      final sub = _sub(store, 'Toggle G');

      await store.toggleSubscription(sub.id);
      expect(_sub(store, 'Toggle G').active, isFalse);
      expect(
        store.current.recurring.firstWhere((r) => r.name == 'Toggle G').active,
        isFalse,
      );

      await store.toggleSubscription(sub.id);
      expect(_sub(store, 'Toggle G').active, isTrue);
      expect(
        store.current.recurring.firstWhere((r) => r.name == 'Toggle G').active,
        isTrue,
      );
    });

    test('deleting removes the subscription and its rule', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final beforeRules = store.current.recurring.length;
      await store.addSubscription(name: 'Temp H', price: 100, renewsInDays: 3);
      final sub = _sub(store, 'Temp H');
      expect(store.current.recurring.length, beforeRules + 1);

      await store.removeSubscription(sub.id);
      expect(store.current.subscriptions.any((s) => s.id == sub.id), isFalse);
      expect(store.current.recurring.length, beforeRules);
    });

    test('editing name, price and pause updates the rule too', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      await store.addSubscription(name: 'Old I', price: 100, renewsInDays: 3);
      await store.updateSubscription(
        _sub(store, 'Old I').copyWith(name: 'New I', price: 150, active: false),
      );
      final rule = store.current.recurring.firstWhere((r) => r.name == 'New I');
      expect(rule.amount, -150);
      expect(rule.active, isFalse);
    });
  });

  group('recurring next renewal', () {
    test('monthly plan advances by calendar month', () {
      final rule = RecurringTransaction(
        id: 'r',
        name: 'X',
        amount: -100,
        frequency: RecurringFrequency.monthly,
        isIncome: false,
        startDate: DateTime(2025, 1, 1),
      );
      expect(rule.nextRenewal(DateTime(2025, 1, 15)), DateTime(2025, 2, 1));
    });

    test('paused rules have no next renewal', () {
      final rule = RecurringTransaction(
        id: 'r',
        name: 'X',
        amount: -100,
        frequency: RecurringFrequency.monthly,
        isIncome: false,
        startDate: DateTime(2025, 1, 1),
        active: false,
      );
      expect(rule.nextRenewal(DateTime(2025, 1, 15)), isNull);
    });

    test('yearly plan advances by a year', () {
      final rule = RecurringTransaction(
        id: 'r',
        name: 'X',
        amount: -100,
        frequency: RecurringFrequency.yearly,
        isIncome: false,
        startDate: DateTime(2024, 6, 15),
      );
      expect(rule.nextRenewal(DateTime(2025, 3, 1)), DateTime(2025, 6, 15));
    });
  });
}
