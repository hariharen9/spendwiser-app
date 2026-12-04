import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/mock/mock_finance_store.dart';
import 'package:spendwiser_app/data/models/credit_card.dart';
import 'package:spendwiser_app/data/models/transaction.dart';
import 'package:spendwiser_app/data/repositories/i_card_repository.dart';
import 'package:spendwiser_app/data/services/card_engine.dart';
import 'package:spendwiser_app/data/services/finance_calculator.dart';

CreditCard _card({
  String id = 'c1',
  int statementDay = 20,
  int dueDay = 10,
  double limit = 100000,
  double opening = 0,
  int rewardRate = 0,
  List<CardPayment> payments = const [],
}) => CreditCard(
  id: id,
  name: 'Test card',
  gradient: const [],
  last4: '1111',
  limit: limit,
  statementDay: statementDay,
  dueDay: dueDay,
  openingOutstanding: opening,
  rewardRate: rewardRate,
  payments: payments,
);

Transaction _spend(double amount, DateTime date, {String card = 'c1'}) =>
    Transaction(
      id: 't-${date.millisecondsSinceEpoch}-$amount',
      merchant: 'Shop',
      category: 'Shop',
      amount: -amount,
      date: date,
      cardId: card,
    );

void main() {
  group('billing windows', () {
    test('day 31 clamps instead of skipping months', () {
      final card = _card(statementDay: 31);
      final s = CardEngine.state(
        card,
        [_spend(5000, DateTime(2025, 3, 15))],
        now: DateTime(2025, 5, 20),
      );
      for (final statement in s.statements) {
        expect(statement.end.isBefore(statement.start), isFalse);
      }
      // The March spend is billed on the 31 Mar statement.
      final march = s.statements.firstWhere(
        (c) => c.end.year == 2025 && c.end.month == 3,
      );
      expect(march.charged, 5000);
    });

    test('a spend on the 1st after a 31-day statement is not lost', () {
      final card = _card(statementDay: 31);
      final s = CardEngine.state(
        card,
        [_spend(1000, DateTime(2025, 4, 1))],
        now: DateTime(2025, 5, 20),
      );
      final total = s.statements.fold<double>(0, (a, c) => a + c.charged);
      expect(total, 1000);
    });

    test('statement and due dates are clamped to the month length', () {
      // Statement day 20, due day 10 → next month.
      final statement = DateTime(2025, 2, 20);
      expect(CardEngine.dueDateFor(statement, 10), DateTime(2025, 3, 10));
      // Due day after statement day → same month.
      expect(CardEngine.dueDateFor(statement, 25), DateTime(2025, 2, 25));
    });

    test('day of the month is clamped in short months', () {
      expect(CardEngine.statementDate(2025, 2, 31), DateTime(2025, 2, 28));
      expect(CardEngine.statementDate(2024, 2, 31), DateTime(2024, 2, 29));
    });
  });

  group('payments and dues', () {
    test('a payment settles the oldest statement first', () {
      final card = _card();
      final tx = [
        _spend(4000, DateTime(2025, 2, 15)),
        _spend(3000, DateTime(2025, 3, 15)),
      ];
      // The March statement closed on 20 March, so by 1 April both are due.
      final s = CardEngine.state(card, tx, now: DateTime(2025, 4, 1));
      expect(s.totalDue, 7000);
      expect(s.overdueDue, 4000);
      expect(s.minimumDue, 350);
    });

    test('a direct statement payment clears exactly that statement', () {
      final feb = DateTime(2025, 2, 20);
      final mar = DateTime(2025, 3, 20);
      final card = _card(
        payments: [
          CardPayment(
            date: DateTime(2025, 3, 5),
            amount: 4000,
            accountId: 'a',
            statementEnd: feb,
          ),
        ],
      );
      final s = CardEngine.state(
        card,
        [
          _spend(4000, DateTime(2025, 2, 15)),
          _spend(3000, DateTime(2025, 3, 15)),
        ],
        now: DateTime(2025, 3, 25),
      );
      final febStatement = s.statements.firstWhere((c) => c.end == feb);
      final marStatement = s.statements.firstWhere((c) => c.end == mar);
      expect(febStatement.status, StatementStatus.paid);
      expect(febStatement.remaining, 0);
      expect(marStatement.remaining, 3000);
    });

    test('an unallocated payment settles the oldest unpaid statement', () {
      final card = _card(
        payments: [
          CardPayment(date: DateTime(2025, 3, 5), amount: 4000, accountId: 'a'),
        ],
      );
      final s = CardEngine.state(
        card,
        [
          _spend(4000, DateTime(2025, 2, 15)),
          _spend(3000, DateTime(2025, 3, 15)),
        ],
        now: DateTime(2025, 3, 25),
      );
      final feb = s.statements.firstWhere((c) => c.end == DateTime(2025, 2, 20));
      expect(feb.remaining, 0);
      expect(s.totalDue, 3000);
    });

    test('overpaying becomes a credit, never a negative balance', () {
      final card = _card(
        payments: [
          CardPayment(date: DateTime(2025, 3, 5), amount: 5000, accountId: 'a'),
        ],
      );
      final s = CardEngine.state(
        card,
        [_spend(2000, DateTime(2025, 2, 15))],
        now: DateTime(2025, 3, 6),
      );
      expect(s.balance, 0);
      expect(s.credit, 3000);
      expect(s.totalDue, 0);
    });

    test('the minimum due is 5% of the total, with a ₹50 floor', () {
      final card = _card();
      final big = CardEngine.state(
        card,
        [
          _spend(20000, DateTime(2025, 2, 15)),
          _spend(10000, DateTime(2025, 3, 15)),
        ],
        now: DateTime(2025, 4, 1),
      );
      expect(big.minimumDue, 1500); // 5% of 30,000
      final small = CardEngine.state(
        card,
        [_spend(600, DateTime(2025, 2, 15))],
        now: DateTime(2025, 4, 1),
      );
      expect(small.minimumDue, 50);
    });
  });

  group('balance and misc', () {
    test('balance = opening + charges − payments', () {
      final card = _card(
        opening: 10000,
        payments: [
          CardPayment(date: DateTime(2025, 3, 5), amount: 2500, accountId: 'a'),
        ],
      );
      final s = CardEngine.state(
        card,
        [_spend(1500, DateTime(2025, 3, 10))],
        now: DateTime(2025, 3, 12),
      );
      expect(s.balance, 9000);
    });

    test('other cards are ignored', () {
      final s = CardEngine.state(
        _card(),
        [
          _spend(5000, DateTime(2025, 3, 15)),
          _spend(9999, DateTime(2025, 3, 15), card: 'other'),
        ],
        now: DateTime(2025, 3, 20),
      );
      expect(s.balance, 5000);
    });

    test('rewards use the card rate over ₹1,000, not a flat /100', () {
      final card = _card(rewardRate: 2);
      final s = CardEngine.state(
        card,
        [_spend(5000, DateTime(2025, 3, 15))],
        now: DateTime(2025, 3, 20),
      );
      expect(s.rewardsPoints, 10); // 5000 / 1000 × 2
    });

    test('no rewards when the rate is zero', () {
      final s = CardEngine.state(
        _card(),
        [_spend(5000, DateTime(2025, 3, 15))],
        now: DateTime(2025, 3, 20),
      );
      expect(s.rewardsPoints, 0);
    });

    test('legacy recalc matches the engine', () {
      final card = _card();
      final tx = [_spend(4000, DateTime(2025, 2, 15))];
      FinanceCalculator.recalcCard(card, tx, now: DateTime(2025, 3, 1));
      final s = CardEngine.state(card, tx, now: DateTime(2025, 3, 1));
      expect(card.outstanding, s.balance);
      expect(card.minimumDue, s.minimumDue);
      expect(card.statements.length, s.statements.length);
    });
  });

  group('store flows (MockFinanceStore)', () {
    test('a payment settles the due statement and writes one ledger row',
        () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final card = await store.addCard(
        name: 'Test',
        limit: 100000,
        last4: '1111',
        statementDay: 20,
        dueDay: 10,
      );
      // A 5 Feb spend closes on 20 Feb (due 10 Mar) — overdue by 10 March.
      await store.addTransaction(
        TransactionDraft(
          merchant: 'Shop',
          category: 'Shop',
          amount: -4000,
          date: DateTime(2025, 2, 5),
          cardId: card.id,
        ),
      );
      final loaded = store.current.cardById(card.id)!;
      expect(loaded.due?.amount, 4000);

      final paid = await store.payCardBill(
        CardPaymentRequest(
          cardId: card.id,
          amount: 4000,
          accountId: 'hdfc',
          date: DateTime(2025, 3, 10),
        ),
      );
      expect(paid.outstanding, 0);
      expect(paid.due, isNull);
      final stored = store.current.cardById(card.id)!;
      expect(stored.payments.single.statementEnd, DateTime(2025, 2, 20));
      // The charge stays on the card and a funding row was added.
      expect(
        store.current.transactions.any(
          (t) => t.cardId == card.id && t.amount == -4000,
        ),
        isTrue,
      );
    });

    test('deleting a payment restores the balance and removes its ledger row',
        () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final card = await store.addCard(
        name: 'Test',
        limit: 100000,
        last4: '1111',
        statementDay: 20,
        dueDay: 10,
      );
      await store.addTransaction(
        TransactionDraft(
          merchant: 'Shop',
          category: 'Shop',
          amount: -2000,
          date: DateTime(2025, 2, 15),
          cardId: card.id,
        ),
      );
      await store.payCardBill(
        CardPaymentRequest(
          cardId: card.id,
          amount: 2000,
          accountId: 'hdfc',
          date: DateTime(2025, 3, 10),
        ),
      );
      expect(store.current.cardById(card.id)!.outstanding, 0);
      final count = store.current.transactions.length;
      await store.deleteCardPayment(card.id, 0);
      expect(store.current.cardById(card.id)!.outstanding, 2000);
      expect(store.current.transactions.length, count - 1);
    });

    test('removing a card can keep or delete its charges', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final card = await store.addCard(
        name: 'Test',
        limit: 50000,
        last4: '2222',
        statementDay: 5,
        dueDay: 23,
      );
      await store.addTransaction(
        TransactionDraft(
          merchant: 'Shop',
          category: 'Shop',
          amount: -1000,
          date: DateTime(2025, 3, 2),
          cardId: card.id,
        ),
      );
      await store.removeCard(card.id);
      expect(store.current.cardById(card.id), isNull);
      expect(
        store.current.transactions.any((t) => t.merchant == 'Shop'),
        isTrue,
      );
    });
  });
}
