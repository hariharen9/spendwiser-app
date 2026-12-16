import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/mock/mock_finance_store.dart';
import 'package:spendwiser_app/data/models/loan.dart';
import 'package:spendwiser_app/data/repositories/i_loan_repository.dart';
import 'package:spendwiser_app/data/services/loan_engine.dart';

/// A loan anchored at [anchor] on [anchorDate] with the given terms.
Loan _loan({
  String id = 'l1',
  double anchor = 100000,
  double? original,
  double rate = 12,
  double emi = 5000,
  int emiDay = 5,
  DateTime? anchorDate,
  DateTime? startDate,
  List<LoanPayment> payments = const [],
  DateTime? nextDueOverride,
  bool completed = false,
}) {
  final date = anchorDate ?? DateTime(2025, 1, 1);
  final loan = Loan(
    id: id,
    name: 'Test loan',
    lender: 'Test bank',
    type: LoanType.personal,
    outstanding: anchor,
    original: original ?? math.max(anchor, 100000),
    rate: rate,
    emi: emi,
    emiDay: emiDay,
    tenureMonths: null,
    startDate: startDate ?? DateTime(date.year, date.month - 1, emiDay),
    // The first EMI is always in the anchor's month at [emiDay]: every test
    // controls exactly which month is "current".
    firstEmiDate: DateTime(date.year, date.month, emiDay),
    payments: payments,
    nextDueOverride: nextDueOverride,
    completed: completed,
  );
  return LoanEngine.anchored(loan, balance: anchor, date: date);
}

double _sumPrincipal(Iterable<LoanPayment> payments) =>
    payments.fold<double>(0, (s, p) => s + p.principal);

void main() {
  group('emiFor / tenure', () {
    test('standard reducing-balance EMI', () {
      // ₹10,00,000 @ 9% for 20 years ≈ ₹8,997/mo.
      final emi = LoanEngine.emiFor(1000000, 9, 240);
      expect(emi, closeTo(8997, 5));
    });

    test('zero rate is a plain division', () {
      expect(LoanEngine.emiFor(120000, 0, 12), closeTo(10000, 0.001));
    });

    test('tenureFor inverts emiFor', () {
      final emi = LoanEngine.emiFor(500000, 10.5, 120);
      expect(LoanEngine.tenureFor(500000, 10.5, emi), inInclusiveRange(119, 121));
    });

    test('tenureFor is 0 when the EMI cannot cover interest', () {
      expect(LoanEngine.tenureFor(100000, 12, 800), 0);
    });

    test('rounded EMI matches the rupee quote', () {
      expect(
        LoanEngine.roundedEmi(1000000, 9, 240),
        LoanEngine.emiFor(1000000, 9, 240).roundToDouble(),
      );
    });
  });

  group('billing day clamping', () {
    test('day 31 clamps in short months', () {
      expect(LoanEngine.dateInMonth(2025, 2, 31).day, 28);
      expect(LoanEngine.dateInMonth(2024, 2, 31).day, 29);
      expect(LoanEngine.dateInMonth(2025, 4, 31).day, 30);
      expect(LoanEngine.dateInMonth(2025, 1, 31).day, 31);
      expect(LoanEngine.dateInMonth(2025, 3, 0).day, 1);
    });
  });

  group('balance invariant', () {
    test('balance = anchor − Σ principal since the anchor', () {
      var loan = _loan(anchor: 200000, rate: 10, emi: 6000, emiDay: 5);
      final dates = [
        DateTime(2025, 2, 5),
        DateTime(2025, 3, 5),
        DateTime(2025, 4, 5),
      ];
      for (final date in dates) {
        final split = LoanEngine.split(loan: loan, amount: 6000, date: date);
        loan = LoanEngine.addPayment(
          loan,
          LoanPayment(
            date: date,
            amount: split.amount,
            interest: split.interest,
            principal: split.principal,
          ),
        );
      }
      final expected =
          200000 - _sumPrincipal(loan.paymentsSinceAnchor);
      expect(loan.outstanding, closeTo(expected, 0.01));
      expect(LoanEngine.state(loan).currentBalance, closeTo(expected, 0.01));
    });

    test('a payment on the anchor day is applied after the anchor', () {
      var loan = _loan(anchor: 100000, anchorDate: DateTime(2025, 3, 5));
      final split = LoanEngine.split(
        loan: loan,
        amount: 5000,
        date: DateTime(2025, 3, 5),
        kind: LoanPaymentKind.prepayment,
      );
      loan = LoanEngine.addPayment(
        loan,
        LoanPayment(
          date: DateTime(2025, 3, 5),
          amount: 5000,
          interest: 0,
          principal: split.principal,
          kind: LoanPaymentKind.prepayment,
        ),
      );
      expect(loan.outstanding, 95000);
    });

    test('payments before the anchor are ignored by the balance', () {
      final earlier = LoanPayment(
        date: DateTime(2024, 12, 5),
        amount: 5000,
        interest: 1000,
        principal: 4000,
      );
      final loan = LoanEngine.normalized(
        _loan(anchor: 90000, anchorDate: DateTime(2025, 1, 1), payments: [earlier]),
      );
      expect(loan.outstanding, 90000);
    });

    test('out-of-order dates are stored sorted and still exact', () {
      var loan = _loan(anchor: 100000, rate: 0);
      for (final date in [
        DateTime(2025, 3, 5),
        DateTime(2025, 1, 5),
        DateTime(2025, 2, 5),
      ]) {
        loan = LoanEngine.addPayment(
          loan,
          LoanPayment(
            date: date,
            amount: 1000,
            interest: 0,
            principal: 1000,
          ),
        );
      }
      expect(loan.outstanding, 97000);
      expect(
        loan.payments.map((p) => p.date.month),
        [1, 2, 3],
      );
    });
  });

  group('payment split', () {
    test('EMI splits one month of interest and the rest as principal', () {
      final loan = _loan(anchor: 100000, rate: 12);
      final split = LoanEngine.split(loan: loan, amount: 5000, date: DateTime(2025, 2, 5));
      expect(split.interest, 1000); // 100000 × 12 / 1200
      expect(split.principal, 4000);
    });

    test('prepayment and partial payments are 100% principal', () {
      final loan = _loan(anchor: 100000, rate: 12);
      final split = LoanEngine.split(
        loan: loan,
        amount: 25000,
        date: DateTime(2025, 2, 5),
        kind: LoanPaymentKind.prepayment,
      );
      expect(split.interest, 0);
      expect(split.principal, 25000);
    });

    test('underpayment below interest never increases the balance', () {
      final loan = _loan(anchor: 100000, rate: 12);
      final split = LoanEngine.split(loan: loan, amount: 800, date: DateTime(2025, 2, 5));
      expect(split.interest, 800); // capped at the amount
      expect(split.principal, 0);
    });

    test('explicit interest override is honoured', () {
      final loan = _loan(anchor: 100000, rate: 12);
      final split = LoanEngine.split(
        loan: loan,
        amount: 5000,
        date: DateTime(2025, 2, 5),
        interestOverride: 1200,
      );
      expect(split.interest, 1200);
      expect(split.principal, 3800);
    });

    test('0% loans never charge interest', () {
      final loan = _loan(anchor: 100000, rate: 0);
      final split = LoanEngine.split(loan: loan, amount: 5000, date: DateTime(2025, 2, 5));
      expect(split.interest, 0);
      expect(split.principal, 5000);
    });
  });

  group('next EMI', () {
    test('unpaid EMI this month is due this month', () {
      final loan = _loan(anchorDate: DateTime(2025, 1, 1), emiDay: 15);
      final due = LoanEngine.nextEmi(loan, now: DateTime(2025, 1, 10));
      expect(due!.date, DateTime(2025, 1, 15));
      expect(due.days, 5);
      expect(due.overdue, isFalse);
    });

    test('past unpaid EMI is in the same window and overdue', () {
      // First EMI is on the 5th; today is the 20th, so January's EMI has
      // slipped past its day but its month is not over yet.
      final loan = _loan(anchorDate: DateTime(2024, 12, 20), emiDay: 5);
      final due = LoanEngine.nextEmi(loan, now: DateTime(2025, 1, 20));
      expect(due!.date, DateTime(2025, 1, 5));
      expect(due.overdue, isTrue);
      expect(due.missed, 1);
    });

    test('paid this month → next due next month', () {
      final jan = LoanPayment(
        date: DateTime(2025, 1, 15),
        amount: 5000,
        interest: 1000,
        principal: 4000,
      );
      final loan = LoanEngine.normalized(
        _loan(anchorDate: DateTime(2025, 1, 1), emiDay: 15, payments: [jan]),
      );
      final due = LoanEngine.nextEmi(loan, now: DateTime(2025, 1, 16));
      expect(due!.date, DateTime(2025, 2, 15));
      expect(due.overdue, isFalse);
      expect(due.missed, 0);
    });

    test('multiple missed months are counted', () {
      final loan = _loan(anchorDate: DateTime(2025, 1, 1), emiDay: 15);
      final due = LoanEngine.nextEmi(loan, now: DateTime(2025, 4, 1));
      expect(due!.date, DateTime(2025, 4, 15));
      expect(due.missed, 3); // Jan, Feb, Mar
    });

    test('an override suppresses inference entirely', () {
      final loan = _loan(
        anchorDate: DateTime(2025, 1, 1),
        emiDay: 15,
        nextDueOverride: DateTime(2025, 6, 5),
      );
      final due = LoanEngine.nextEmi(loan, now: DateTime(2025, 4, 1));
      expect(due!.date, DateTime(2025, 6, 5));
      expect(due.overridden, isTrue);
      expect(due.missed, 0);
    });

    test('a payment in the first billing window is outstanding for that month', () {
      // No first EMI date: the loan bills from the month after its start, so
      // a Jan start bills first in Feb.
      final loan = Loan(
        id: 'x',
        name: 'Auto',
        lender: '',
        type: LoanType.car,
        outstanding: 100000,
        original: 100000,
        rate: 12,
        emi: 5000,
        emiDay: 31,
        tenureMonths: null,
        startDate: DateTime(2025, 1, 10),
      );
      final anchored = LoanEngine.anchored(loan, balance: 100000, date: DateTime(2025, 1, 10));
      final due = LoanEngine.nextEmi(anchored, now: DateTime(2025, 2, 2));
      expect(due!.date, DateTime(2025, 2, 28));
      expect(due.overdue, isFalse);
    });

    test('day-31 billing clamps to short months', () {
      final loan = Loan(
        id: 'x',
        name: 'Home',
        lender: '',
        type: LoanType.home,
        outstanding: 100000,
        original: 100000,
        rate: 9,
        emi: 5000,
        emiDay: 31,
        tenureMonths: null,
        startDate: DateTime(2025, 1, 10),
        firstEmiDate: DateTime(2025, 2, 28),
      );
      final anchored = LoanEngine.anchored(loan, balance: 100000, date: DateTime(2025, 1, 10));
      final due = LoanEngine.nextEmi(anchored, now: DateTime(2025, 2, 2));
      expect(due!.date, DateTime(2025, 2, 28));
      expect(due.overdue, isFalse);
    });

    test('catch-up returns each unpaid due date, oldest first', () {
      final loan = _loan(anchorDate: DateTime(2025, 1, 1), emiDay: 15);
      final dates = LoanEngine.unpaidEmiDatesBefore(
        loan,
        DateTime(2025, 4, 20),
        count: 3,
      );
      expect(dates, [
        DateTime(2025, 2, 15),
        DateTime(2025, 3, 15),
        DateTime(2025, 4, 15),
      ]);
    });
  });

  group('schedule projection', () {
    test('projection clears the balance and splits every EMI exactly', () {
      final loan = _loan(anchor: 500000, rate: 9, emi: 10000, anchorDate: DateTime(2025, 1, 1));
      final schedule = LoanEngine.state(loan).schedule;
      expect(schedule.stalled, isFalse);
      expect(schedule.entries.last.balanceAfter, 0);
      for (final entry in schedule.entries) {
        expect(entry.interest + entry.principal, closeTo(entry.amount, 0.01));
        expect(entry.closing || entry.amount <= loan.emi + 0.01, isTrue);
      }
      final totalInterest = schedule.entries.fold<double>(0, (s, e) => s + e.interest);
      expect(schedule.totalInterest, closeTo(totalInterest, 0.01));
    });

    test('projection principal sums to the balance', () {
      final schedule = LoanEngine.project(
        balance: 500000,
        annualRate: 9,
        emi: 10000,
        emiDay: 5,
        from: DateTime(2025, 1, 1),
      );
      final principal = schedule.entries.fold<double>(0, (s, e) => s + e.principal);
      expect(principal, closeTo(500000, 0.5));
    });

    test('0% loan pays down linearly', () {
      final schedule = LoanEngine.project(
        balance: 120000,
        annualRate: 0,
        emi: 10000,
        emiDay: 1,
        from: DateTime(2024, 12, 1),
      );
      expect(schedule.months, 12);
      expect(schedule.totalInterest, 0);
      expect(schedule.entries.first.date, DateTime(2025, 1, 1));
      expect(schedule.entries.last.date, DateTime(2025, 12, 1));
    });

    test('an EMI below the monthly interest is flagged stalled, never faked', () {
      final loan = _loan(anchor: 100000, rate: 12, emi: 800, anchorDate: DateTime(2025, 1, 1));
      final state = LoanEngine.state(loan);
      expect(state.schedule.stalled, isTrue);
      expect(state.schedule.months, 0);
      expect(state.schedule.entries.first.interest, 1000);
      expect(state.schedule.entries.first.principal, 0);
    });

    test('closing EMI is smaller than the contract EMI', () {
      final schedule = LoanEngine.project(
        balance: 10500,
        annualRate: 0,
        emi: 10000,
        emiDay: 1,
        from: DateTime(2025, 1, 1),
      );
      expect(schedule.entries.length, 2);
      expect(schedule.entries.last.amount, closeTo(500, 0.01));
      expect(schedule.entries.last.closing, isTrue);
    });

    test('the schedule starts on the next unpaid date after the last paid EMI', () {
      final jan = LoanPayment(
        date: DateTime(2025, 1, 5),
        amount: 9000,
        interest: 9000 * 0.01,
        principal: 9000 - 90,
      );
      final loan = LoanEngine.normalized(
        _loan(anchor: 300000, rate: 12, emi: 9000, anchorDate: DateTime(2025, 1, 1), payments: [jan]),
      );
      final state = LoanEngine.state(loan);
      expect(state.schedule.entries.first.date, DateTime(2025, 2, 5));
    });
  });

  group('book totals', () {
    test('totals sum balances, EMIs and overdue loans', () {
      final a = _loan(id: 'a', anchor: 100000, emi: 5000, anchorDate: DateTime(2024, 12, 1), emiDay: 1);
      final b = _loan(id: 'b', anchor: 50000, emi: 2000, anchorDate: DateTime(2024, 12, 1), emiDay: 1);
      final c = _loan(id: 'c', anchor: 0, completed: true);
      final totals = LoanEngine.totals([a, b, c], now: DateTime(2025, 1, 10));
      expect(totals.outstanding, 150000);
      expect(totals.monthlyEmi, 7000);
      expect(totals.open.length, 2);
      expect(totals.closed.length, 1);
      expect(totals.overdueCount, 2);
    });
  });

  group('mock store semantics', () {
    test('a payment reduces the balance and writes the engine split', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final loan = await store.addLoan(_loan(anchor: 100000, rate: 12, emi: 5000, anchorDate: DateTime(2025, 3, 1)));
      final before = store.current.transactions.length;
      final after = await store.recordLoanPayment(
        LoanPaymentRequest(
          loanId: loan.id,
          amount: 5000,
          date: DateTime(2025, 3, 5),
          accountId: 'hdfc',
        ),
      );
      expect(after.outstanding, 96000);
      final stored = store.current.loanById(loan.id)!;
      final payment = stored.payments.single;
      expect(payment.interest, closeTo(payment.amount * 0 + (100000 * 0.01), 0.01));
      expect(payment.principal, closeTo(5000 - 1000, 0.01));
      expect(store.current.transactions.length, before + 1);
    });

    test('a payment sourced from a credit card charges that card', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final card = store.current.cards.first;
      final before = card.outstanding;
      final loan = await store.addLoan(
        _loan(
          anchor: 100000,
          rate: 0,
          emi: 5000,
          anchorDate: DateTime(2025, 3, 1),
        ),
      );
      await store.recordLoanPayment(
        LoanPaymentRequest(
          loanId: loan.id,
          amount: 5000,
          date: DateTime(2025, 3, 5),
          accountId: card.id,
        ),
      );
      final tx = store.current.transactions.firstWhere(
        (t) => t.cardId == card.id && t.merchant.contains(loan.name),
      );
      expect(tx.accountId, isNull);
      expect(tx.amount, -5000);
      final after = store.current.cards.firstWhere((c) => c.id == card.id);
      expect(after.outstanding, closeTo(before + 5000, 0.01));
    });

    test('deleting a payment restores exactly its principal and its ledger row', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final loan = await store.addLoan(_loan(anchor: 100000, rate: 0, emi: 10000, anchorDate: DateTime(2025, 3, 1)));
      await store.recordLoanPayment(
        LoanPaymentRequest(loanId: loan.id, amount: 10000, date: DateTime(2025, 3, 5), accountId: 'hdfc'),
      );
      expect(store.current.loanById(loan.id)!.outstanding, 90000);
      final before = store.current.transactions.length;
      await store.deleteLoanPayment(loan.id, 0);
      expect(store.current.loanById(loan.id)!.outstanding, 100000);
      expect(store.current.transactions.length, before - 1);
    });

    test('editing a payment re-splits it exactly', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final loan = await store.addLoan(_loan(anchor: 100000, rate: 0, emi: 10000, anchorDate: DateTime(2025, 3, 1)));
      await store.recordLoanPayment(
        LoanPaymentRequest(loanId: loan.id, amount: 10000, date: DateTime(2025, 3, 5), accountId: 'hdfc'),
      );
      final edited = await store.editLoanPayment(
        loanId: loan.id,
        index: 0,
        amount: 25000,
        date: DateTime(2025, 3, 6),
        kind: LoanPaymentKind.prepayment,
      );
      expect(edited.outstanding, 75000);
      expect(edited.payments.single.principal, 25000);
    });

    test('reconciling moves the anchor to the bank figure', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 10));
      final loan = await store.addLoan(_loan(anchor: 100000, rate: 0, emi: 10000, anchorDate: DateTime(2025, 3, 1)));
      await store.recordLoanPayment(
        LoanPaymentRequest(loanId: loan.id, amount: 10000, date: DateTime(2025, 3, 5), accountId: 'hdfc'),
      );
      final reconciled = await store.reconcileLoan(
        loanId: loan.id,
        balance: 92000,
        date: DateTime(2025, 3, 8),
      );
      expect(reconciled.outstanding, 92000);
      expect(reconciled.anchorBalance, 92000);
    });

    test('catch-up records each missed EMI on its own due date', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 20));
      final loan = await store.addLoan(
        _loan(anchor: 100000, rate: 0, emi: 5000, emiDay: 5, anchorDate: DateTime(2025, 1, 1)),
      );
      final after = await store.recordLoanPayment(
        LoanPaymentRequest(
          loanId: loan.id,
          amount: 15000,
          date: DateTime(2025, 3, 20),
          accountId: 'hdfc',
          catchUpCount: 3,
        ),
      );
      expect(after.payments.length, 3);
      expect(
        after.payments.map((p) => p.date),
        [DateTime(2025, 1, 5), DateTime(2025, 2, 5), DateTime(2025, 3, 5)],
      );
      expect(after.outstanding, 85000);
    });

    test('closing a loan removes it from dues', () async {
      final store = MockFinanceStore.seeded(now: DateTime(2025, 3, 1));
      final loan = await store.addLoan(
        _loan(anchor: 10000, rate: 0, emi: 1000, anchorDate: DateTime(2025, 3, 1)),
      );
      final closed = await store.setLoanCompleted(loanId: loan.id, completed: true);
      expect(closed.completed, isTrue);
      expect(LoanEngine.totals([closed]).open, isEmpty);
    });
  });

  group('dashboard figures', () {
    test('year buckets split principal and interest and reconcile', () {
      final loan = _loan(
        anchor: 500000,
        rate: 9,
        emi: 10000,
        anchorDate: DateTime(2025, 1, 1),
      );
      final schedule = LoanEngine.state(loan, now: DateTime(2025, 1, 1)).schedule;
      final byYear = <int, ({double principal, double interest})>{};
      for (final e in schedule.entries) {
        final current = byYear[e.date.year] ?? (principal: 0.0, interest: 0.0);
        byYear[e.date.year] = (
          principal: current.principal + e.principal,
          interest: current.interest + e.interest,
        );
      }
      final principal = byYear.values.fold<double>(0, (s, y) => s + y.principal);
      final interest = byYear.values.fold<double>(0, (s, y) => s + y.interest);
      expect(principal, closeTo(500000, 0.5));
      expect(interest, closeTo(schedule.totalInterest, 0.5));
      // Early years cost more interest than later years.
      final years = byYear.keys.toList()..sort();
      expect(
        byYear[years.first]!.interest,
        greaterThan(byYear[years.last]!.interest),
      );
    });

    test('EMI calendar puts unpaid backlog in the current month', () {
      final loan = _loan(
        anchor: 120000,
        rate: 0,
        emi: 10000,
        emiDay: 5,
        anchorDate: DateTime(2025, 1, 1),
      );
      final now = DateTime(2025, 3, 20);
      final state = LoanEngine.state(loan, now: now);
      final due = state.nextEmi!;
      expect(due.missed, 3); // Jan, Feb, Mar
      final backlog = (due.missed + 1) * due.amount;
      expect(backlog, 40000);
    });

    test('next EMIs across loans are ordered and overdue ones come first', () {
      final early = _loan(
        id: 'early',
        anchor: 10000,
        emi: 1000,
        emiDay: 1,
        anchorDate: DateTime(2025, 3, 1),
      );
      final late = _loan(
        id: 'late',
        anchor: 10000,
        emi: 2000,
        emiDay: 25,
        anchorDate: DateTime(2025, 3, 1),
      );
      final totals = LoanEngine.totals([late, early], now: DateTime(2025, 3, 10));
      final ordered = [
        for (final s in totals.open)
          if (s.nextEmi != null) s,
      ]..sort((a, b) => a.nextEmi!.days.compareTo(b.nextEmi!.days));
      expect(ordered.first.loan.id, 'early');
      expect(ordered.first.nextEmi!.overdue, isTrue);
      expect(ordered.last.nextEmi!.overdue, isFalse);
    });
  });
}
