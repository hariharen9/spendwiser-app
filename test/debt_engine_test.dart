import 'package:flutter_test/flutter_test.dart';
import 'package:spendwiser_app/data/models/loan.dart';
import 'package:spendwiser_app/data/mock/mock_finance_store.dart';
import 'package:spendwiser_app/data/services/finance_calculator.dart';

Loan _loan({
  double outstanding = 100000,
  double original = 100000,
  double rate = 12,
  double emi = 5000,
  int emiDay = 5,
  DateTime? start,
  List<LoanPayment> payments = const [],
}) {
  return Loan(
    id: 'l1',
    name: 'Test loan',
    lender: 'Test bank',
    type: LoanType.personal,
    outstanding: outstanding,
    original: original,
    rate: rate,
    emi: emi,
    emiDay: emiDay,
    tenureMonths: null,
    startDate: start ?? DateTime(2025, 1, 1),
    payments: payments,
  );
}

void main() {
  group('emiFor', () {
    test('standard reducing balance EMI', () {
      // ₹10,00,000 @ 9% for 20 years ≈ ₹8,997
      final emi = FinanceCalculator.emiFor(1000000, 9, 240);
      expect(emi, closeTo(8997, 1));
    });

    test('zero rate is a plain division', () {
      expect(FinanceCalculator.emiFor(120000, 0, 12), 10000);
    });
  });

  group('amortize', () {
    test('pays off exactly at tenure for a standard loan', () {
      final result = FinanceCalculator.amortize(
        balance: 120000,
        annualRate: 12,
        emi: FinanceCalculator.emiFor(120000, 12, 12),
        firstDue: DateTime(2025, 1, 5),
      );
      expect(result.sustainable, isTrue);
      expect(result.months, 12);
      expect(result.entries.last.balance, lessThan(1));
      expect(result.interest, greaterThan(0));
    });

    test('handles 0% rate (interest-free hand loans)', () {
      final result = FinanceCalculator.amortize(
        balance: 50000,
        annualRate: 0,
        emi: 10000,
        firstDue: DateTime(2025, 1, 5),
      );
      expect(result.sustainable, isTrue);
      expect(result.months, 5);
      expect(result.interest, 0);
    });

    test('flags negative amortization instead of ending silently', () {
      // EMI 500 < monthly interest 1000 → balance grows, never clears.
      final result = FinanceCalculator.amortize(
        balance: 100000,
        annualRate: 12,
        emi: 500,
        firstDue: DateTime(2025, 1, 5),
      );
      expect(result.sustainable, isFalse);
      expect(result.entries, isNotEmpty);
      // Balance grows over time.
      expect(
        result.entries.last.balance,
        greaterThan(result.entries.first.balance),
      );
    });

    test('clamps EMI day 31 to the month length', () {
      final result = FinanceCalculator.amortize(
        balance: 100,
        annualRate: 0,
        emi: 100,
        firstDue: DateTime(2025, 1, 31),
      );
      expect(result.entries.single.date, DateTime(2025, 1, 31));
    });
  });

  group('emiDateInMonth', () {
    test('day 31 in a 30-day month becomes the 30th', () {
      expect(
        FinanceCalculator.emiDateInMonth(DateTime(2025, 4), 31),
        DateTime(2025, 4, 30),
      );
    });

    test('day 31 in February becomes the 28th', () {
      expect(
        FinanceCalculator.emiDateInMonth(DateTime(2025, 2), 31),
        DateTime(2025, 2, 28),
      );
    });
  });

  group('loanDue', () {
    test('next due this month when unpaid', () {
      final due = FinanceCalculator.loanDue(
        _loan(),
        now: DateTime(2025, 3, 3, 15),
      );
      expect(due.date, DateTime(2025, 3, 5));
      // First EMI is the month after start (Feb); Feb slot unpaid.
      expect(due.missedEmis, 1);
      expect(due.overdue, isTrue);
    });

    test('paid this month → next due next month', () {
      final due = FinanceCalculator.loanDue(
        _loan(
          payments: [
            LoanPayment(
              date: DateTime(2025, 3, 2),
              amount: 5000,
              type: LoanPaymentType.emi,
              interest: 900,
              principal: 4100,
            ),
          ],
        ),
        now: DateTime(2025, 3, 3, 15),
      );
      expect(due.date, DateTime(2025, 4, 5));
      expect(due.missedEmis, 1); // Feb still missed
    });

    test('new loan created today is never instantly overdue', () {
      final due = FinanceCalculator.loanDue(
        _loan(start: DateTime(2025, 3, 1)),
        now: DateTime(2025, 3, 3, 15),
      );
      expect(due.missedEmis, 0);
      expect(due.overdue, isFalse);
      expect(due.date, DateTime(2025, 4, 5)); // first EMI: month after start
    });

    test('fully on track → no missed EMIs', () {
      final due = FinanceCalculator.loanDue(
        _loan(
          start: DateTime(2025, 1, 1),
          payments: [
            LoanPayment(
              date: DateTime(2025, 1, 5),
              amount: 5000,
              type: LoanPaymentType.emi,
              interest: 900,
              principal: 4100,
            ),
            LoanPayment(
              date: DateTime(2025, 2, 5),
              amount: 5000,
              type: LoanPaymentType.emi,
              interest: 900,
              principal: 4100,
            ),
          ],
        ),
        now: DateTime(2025, 3, 3, 15),
      );
      expect(due.date, DateTime(2025, 3, 5));
      expect(due.missedEmis, 0);
      expect(due.overdue, isFalse);
    });

    test('EMI day 31 works in short months', () {
      final due = FinanceCalculator.loanDue(
        _loan(emiDay: 31, start: DateTime(2025, 2, 1)),
        now: DateTime(2025, 3, 10, 15),
      );
      // First EMI is March; day 31 stays Mar 31 (not Feb 28).
      expect(due.missedEmis, 0);
      expect(due.date, DateTime(2025, 3, 31));
    });
  });

  group('recentEmiDates', () {
    test('returns the last N due dates, oldest first', () {
      final dates = FinanceCalculator.recentEmiDates(
        _loan(emiDay: 10, start: DateTime(2025, 1, 1)),
        3,
        now: DateTime(2025, 4, 20, 15),
      );
      expect(dates, [
        DateTime(2025, 2, 10),
        DateTime(2025, 3, 10),
        DateTime(2025, 4, 10),
      ]);
    });
  });

  group('solveTenureMonths', () {
    test('recovers the tenure from the standard EMI', () {
      final emi = FinanceCalculator.emiFor(120000, 12, 12);
      expect(
        FinanceCalculator.solveTenureMonths(120000, 12, emi),
        12,
      );
    });

    test('returns 0 when the EMI cannot cover interest', () {
      expect(FinanceCalculator.solveTenureMonths(100000, 12, 500), 0);
    });
  });

  group('payment recording (MockFinanceStore)', () {
    test('underpayment never increases the outstanding', () async {
      final store = MockFinanceStore.seeded(
        now: DateTime(2025, 3, 10),
      );
      final loan = await store.addLoan(
        _loan(outstanding: 100000, original: 100000, rate: 12, emi: 5000),
      );
      // ₹1,000 < monthly interest ₹1,000 → principal must be 0, not negative.
      await store.recordLoanPayment(
        loanId: loan.id,
        amount: 1000,
        type: LoanPaymentType.emi,
        date: DateTime(2025, 3, 5),
        accountId: 'acc',
      );
      expect(loan.outstanding, 100000);
    });

    test('delete uses the linked ledger transaction', () async {
      final store = MockFinanceStore.seeded(
        now: DateTime(2025, 3, 10),
      );
      final loan = await store.addLoan(
        _loan(outstanding: 100000, original: 100000, rate: 0, emi: 10000),
      );
      await store.recordLoanPayment(
        loanId: loan.id,
        amount: 10000,
        type: LoanPaymentType.emi,
        date: DateTime(2025, 3, 5),
        accountId: 'acc',
      );
      expect(loan.outstanding, 90000);
      final before = store.current.transactions.length;
      await store.deleteLoanPayment(loan.id, 0);
      expect(loan.outstanding, 100000);
      expect(store.current.transactions.length, before - 1);
    });

    test('mid-tenure add: 5-year loan with 3y3m pending tracks cleanly',
        () async {
      final store = MockFinanceStore.seeded(
        now: DateTime(2025, 7, 10),
      );
      // ₹10,00,000 @ 9% for 5 years, started 2023-10-01 → 21 EMIs paid
      // (Nov 2023 – Jul 2025), ~39 EMIs (3 years 3 months) pending.
      final original = 1000000.0;
      final rate = 9.0;
      final emi = FinanceCalculator.emiFor(original, rate, 60).roundToDouble();
      final schedule = FinanceCalculator.amortize(
        balance: original,
        annualRate: rate,
        emi: emi,
        firstDue: DateTime(2023, 11, 1),
      );
      final outstanding = schedule.entries[20].balance; // 21st payment
      // 60 exact months; the rupee-rounded EMI leaves a residual 61st month.
      expect(schedule.months, inInclusiveRange(60, 61));

      final payments = <LoanPayment>[
        for (var i = 0; i < 21; i++)
          LoanPayment(
            date: schedule.entries[i].date,
            amount: emi,
            type: LoanPaymentType.emi,
            interest: schedule.entries[i].interest,
            principal: schedule.entries[i].principal,
            imported: true,
          ),
      ];
      final loan = await store.addLoan(
        Loan(
          id: '',
          name: 'Home loan',
          lender: 'HDFC',
          type: LoanType.home,
          outstanding: outstanding,
          original: original,
          rate: rate,
          emi: emi,
          emiDay: 1,
          tenureMonths: 60,
          startDate: DateTime(2023, 10, 1),
          customEmi: true,
          payments: payments,
        ),
      );

      // Remaining schedule ≈ 39 EMIs (3 years 3 months).
      final left = FinanceCalculator.solveTenureMonths(
        loan.outstanding,
        loan.rate,
        loan.emi,
      );
      expect(left, inInclusiveRange(38, 40));
      // Backfilled history means nothing is falsely flagged as missed.
      final due = FinanceCalculator.loanDue(
        loan,
        now: DateTime(2025, 7, 10, 15),
      );
      expect(due.missedEmis, 0);
      expect(due.overdue, isFalse);
      // Progress reflects the true original principal (~35% repaid).
      expect(loan.repaidRatio, greaterThan(0.30));
      expect(loan.repaidRatio, lessThan(0.40));
      // Imported payments carry no ledger transaction to delete.
      expect(loan.payments.every((p) => p.imported), isTrue);
    });
  });
}
