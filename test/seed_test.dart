import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/mock/mock_finance_store.dart';
import 'package:spendwiser_app/data/services/finance_calculator.dart';

void main() {
  test('seed matches the reference prototype snapshot', () async {
    // The three demo loans are anchored at the prototype's balances on the
    // first of this month and log later EMIs on top, so the balance is that
    // reference figure minus only the principal already paid this month.
    final store = MockFinanceStore.seeded(now: DateTime(2026, 11, 9, 14, 20));
    final s = store.current;

    expect(s.transactions.length, 128);
    expect(s.loanOutstanding, closeTo(2710729.17, 1));
    expect(s.netWorth, closeTo(1026760.83, 1));
    expect(s.cardDues, 62270);
    expect(s.totalBudgetLimit, 88000);
    expect(s.totalBudgetSpent, 61780);

    final safe = FinanceCalculator.safeToSpend(s, now: DateTime(2026, 11, 9));
    expect(safe.perDay, 1190);
    expect(safe.daysLeft, 22);

    final runway = FinanceCalculator.cashRunway(s, now: DateTime(2026, 11, 9));
    expect(runway.points.length, runway.days + 1);
    expect(runway.payday, isNotNull);
    expect(runway.expectedIncome, greaterThan(0));

    final icici = s.cards.first;
    // Anchor (₹14,170) plus this month's unwritten spend; the billed history
    // is settled in full.
    expect(icici.outstanding, closeTo(38380, 0.5));
    expect(icici.due?.amount, closeTo(24210, 0.5));
    expect(icici.minimumDue, 1220);

    final flow = s.flow(DateTime(2026, 11, 1));
    expect(flow.income, 142000);
    expect(flow.expense, 86280);

    final health = FinanceCalculator.health(s, now: DateTime(2026, 11, 9));
    expect(health.score, 63);

    expect(FinanceCalculator.streak(s, now: DateTime(2026, 11, 9)), 5);
  });
}
