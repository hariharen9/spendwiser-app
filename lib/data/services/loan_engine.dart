/// Pure, transparent loan math.
///
/// Every number the Debt section shows is produced here, from the loan's
/// anchor (balance + date) and its payment log. Nothing in this file touches
/// storage or widgets, so the same functions are unit-tested exactly.
///
/// Conventions (industry-standard, and what the app documents on screen):
/// * Monthly rate = annual rate ÷ 12 ÷ 100.
/// * One EMI per calendar month on the loan's billing day (clamped to month
///   end).
/// * Each EMI: interest = balance × monthly rate; principal = EMI − interest.
///   The closing EMI never exceeds the remaining balance + that month's
///   interest, so the balance never goes negative.
/// * Partial payments and prepayments carry an explicit interest amount
///   (0 by default); the rest reduces principal.
/// * Live balance = anchor − Σ principal of payments dated on/after the anchor.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/loan.dart';

/// The tolerance in rupees for "fully paid" comparisons.
const double _kEpsilon = 1.0;

double _round2(double value) => (value * 100).roundToDouble() / 100;

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

int _cmpDate(DateTime a, DateTime b) => _dateOnly(a).compareTo(_dateOnly(b));

/// True when the payment is applied *after* the anchor (same day included:
/// a bank's quote is the morning balance, before that day's EMI lands).
bool _countsSinceAnchor(LoanPayment payment, DateTime anchor) =>
    !_dateOnly(payment.date).isBefore(anchor);

/// A read-only snapshot of a loan, produced once per screen build so every
/// card on the page shows the same figures.
@immutable
class LoanState {
  const LoanState({
    required this.loan,
    required this.now,
    required this.currentBalance,
    required this.settled,
    required this.anchor,
    required this.anchorDate,
    required this.paidSinceAnchor,
    required this.principalPaidSinceAnchor,
    required this.interestPaidSinceAnchor,
    required this.schedule,
    required this.paidCount,
    required this.lastPayment,
    required this.nextEmi,
  });

  final Loan loan;
  final DateTime now;

  /// The live balance: anchor − principal paid since the anchor.
  final double currentBalance;

  /// The loan is closed or its balance has reached zero.
  final bool settled;

  /// The balance on [anchorDate] the user reconciled to.
  final double anchor;
  final DateTime anchorDate;

  final double paidSinceAnchor;
  final double principalPaidSinceAnchor;
  final double interestPaidSinceAnchor;

  /// Projection of the remaining EMIs from today's balance.
  final LoanSchedule schedule;

  /// Number of payments counted since the anchor.
  final int paidCount;

  /// The most recent payment (any kind), if any.
  final LoanPayment? lastPayment;

  /// The next EMI expected (null once settled).
  final EmiDue? nextEmi;

  double get remainingInterest => schedule.totalInterest;

  /// Projected amount still to be paid out of pocket.
  double get remainingPayable => currentBalance + remainingInterest;
}

/// A scheduled EMI: what it costs, its split and where it leaves the balance.
@immutable
class ScheduleEntry {
  const ScheduleEntry({
    required this.index,
    required this.date,
    required this.amount,
    required this.interest,
    required this.principal,
    required this.balanceAfter,
    required this.closing,
  });

  /// 1-based position in the schedule.
  final int index;
  final DateTime date;

  /// The EMI paid in this month (smaller on the closing month).
  final double amount;
  final double interest;
  final double principal;

  /// Balance remaining after this EMI.
  final double balanceAfter;

  /// True for the final EMI that clears the loan.
  final bool closing;

  /// True when the EMI does not cover the interest — the balance cannot fall.
  bool get stalled => principal <= 0 && !closing;
}

/// The projection of the remaining balance at the loan's current EMI.
@immutable
class LoanSchedule {
  const LoanSchedule({
    required this.entries,
    required this.totalInterest,
    required this.stalled,
    required this.months,
  });

  final List<ScheduleEntry> entries;

  /// Sum of interest across every projected EMI (including the closing one).
  final double totalInterest;

  /// True when the EMI cannot cover one month's interest — the loan would
  /// never end. [entries] then previews only the stall.
  final bool stalled;

  /// Number of EMIs from now to payoff (0 when stalled).
  final int months;

  DateTime? get endDate => entries.isEmpty ? null : entries.last.date;
}

/// The next EMI due, inferred from payments and the loan's billing rhythm.
@immutable
class EmiDue {
  const EmiDue({
    required this.date,
    required this.amount,
    required this.days,
    required this.overdue,
    required this.missed,
    required this.overridden,
    this.interestFree = false,
  });

  final DateTime date;

  /// The amount due for this occurrence (the closing EMI may be smaller).
  final double amount;

  /// Calendar days until [date] (negative when it is in the past).
  final int days;

  /// True when the EMI is due today or earlier and unpaid.
  final bool overdue;

  /// Number of monthly EMIs that came due before this one and are unpaid.
  final int missed;

  /// True when the date came from the user's "next EMI" override.
  final bool overridden;

  /// True when the loan charges no interest, so splitting is unnecessary.
  final bool interestFree;

  /// "In 4 days", "Due today", "2 days late".
  String get relativeLabel {
    if (days < 0) return '${-days} ${-days == 1 ? 'day' : 'days'} late';
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    return 'In $days days';
  }
}

/// Totals for a set of loans (the Debt home).
@immutable
class LoanBookTotals {
  const LoanBookTotals({
    required this.open,
    required this.closed,
    required this.outstanding,
    required this.monthlyEmi,
    required this.weightedRate,
    required this.nextEmi,
    required this.overdueCount,
    required this.totalOriginal,
    required this.interestRemaining,
    required this.payoffDate,
    required this.stalledCount,
  });

  final List<LoanState> open;
  final List<LoanState> closed;
  final double outstanding;
  final double monthlyEmi;

  /// Balance-weighted average rate across open loans.
  final double weightedRate;

  /// The earliest unpaid EMI across open loans.
  final EmiDue? nextEmi;
  final int overdueCount;
  final double totalOriginal;
  final double interestRemaining;
  final DateTime? payoffDate;
  final int stalledCount;

  bool get isEmpty => open.isEmpty && closed.isEmpty;

  /// 0..1 of the original principal repaid across open loans.
  double get repaidRatio =>
      totalOriginal <= 0 ? 0 : (1 - outstanding / totalOriginal).clamp(0, 1);
}

/// Public helper used by repositories to write a live payment.
@immutable
class PaymentSplit {
  const PaymentSplit({
    required this.amount,
    required this.interest,
    required this.principal,
    required this.balanceBefore,
    required this.balanceAfter,
  });

  final double amount;
  final double interest;
  final double principal;
  final double balanceBefore;
  final double balanceAfter;
}

/// The pure loan engine. All methods are static and side-effect free.
abstract final class LoanEngine {
  // ---------------------------------------------------------------- rhythm ---

  /// A day-of-month on a given month, clamped to the month's length.
  static DateTime dateInMonth(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, lastDay));
  }

  /// The day of the month this loan bills on.
  static int billingDay(Loan loan) =>
      (loan.firstEmiDate?.day ?? loan.emiDay).clamp(1, 31);

  /// The first billing month. A known first-EMI date is authoritative;
  /// otherwise the loan bills from the month after it started (banks bill the
  /// first EMI about a month after disbursal).
  static DateTime firstBillingMonth(Loan loan) {
    final first = loan.firstEmiDate;
    if (first != null) return DateTime(first.year, first.month);
    return DateTime(loan.startDate.year, loan.startDate.month + 1);
  }

  /// The k-th scheduled EMI date (k = 0 is the first EMI of the loan).
  static DateTime emiDateFor(Loan loan, int k) {
    final m = firstBillingMonth(loan);
    return dateInMonth(m.year, m.month + k, billingDay(loan));
  }

  /// `2026-03-05`
  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------- interest ---

  static bool isInterestFree(Loan loan) => loan.rate <= 0.0001;

  static double monthlyRate(Loan loan) => math.max(0, loan.rate) / 1200;

  /// One month's interest on [balance] at the loan's rate ("balance × rate ÷
  /// 100 ÷ 12"), rounded to paise. Capped at the balance: you can never owe
  /// interest on more than you owe.
  static double interestOn(Loan loan, double balance) {
    final safe = math.max(0.0, balance);
    return _round2(math.min(safe, safe * monthlyRate(loan)));
  }

  /// Standard amortising EMI. Returns 0 for invalid terms.
  static double emiFor(double principal, double annualRate, int months) {
    if (principal <= 0 || months <= 0) return 0;
    final r = math.max(0, annualRate) / 1200;
    if (r == 0) return principal / months;
    final factor = math.pow(1 + r, months).toDouble();
    return principal * r * factor / (factor - 1);
  }

  /// EMI rounded to the rupee, the way banks quote it.
  static double roundedEmi(double principal, double annualRate, int months) =>
      emiFor(principal, annualRate, months).roundToDouble();

  /// Closed-form tenure (months) for an EMI: n = −ln(1 − r·B/E) / ln(1 + r).
  /// Returns 0 when the EMI cannot cover the interest.
  static int tenureFor(double balance, double annualRate, double emi) {
    if (balance <= 0 || emi <= 0) return 0;
    final r = math.max(0, annualRate) / 1200;
    if (r == 0) return (balance / emi).ceil();
    final interest = balance * r;
    if (emi <= interest) return 0;
    final n = -math.log(1 - interest / emi) / math.log(1 + r);
    if (n.isNaN || n.isInfinite || n <= 0) return 0;
    return n.ceil();
  }

  /// Total interest for [balance] at [emi] over its full payoff.
  static double totalInterestFor(
    double balance,
    double annualRate,
    double emi,
  ) => project(
    balance: balance,
    annualRate: annualRate,
    emi: emi,
    emiDay: 1,
    from: DateTime(2000),
  ).totalInterest;

  // ------------------------------------------------------------- schedule ---

  /// Project future EMIs from [from] (the date whose interest is already paid)
  /// at the loan's terms.
  ///
  /// The first projected EMI sits on the next billing date after [from]. Every
  /// EMI, including the closing one, pays interest on the balance *before* it.
  static LoanSchedule project({
    required double balance,
    required double annualRate,
    required double emi,
    required int emiDay,
    required DateTime from,
  }) {
    final r = math.max(0, annualRate) / 1200;
    if (balance <= _kEpsilon) {
      return const LoanSchedule(
        entries: [],
        totalInterest: 0,
        stalled: false,
        months: 0,
      );
    }
    final start = _dateOnly(from);
    var first = dateInMonth(start.year, start.month, emiDay);
    if (!first.isAfter(start)) {
      first = dateInMonth(start.year, start.month + 1, emiDay);
    }
    if (emi <= 0) {
      final interest = _round2(balance * r);
      return LoanSchedule(
        entries: [
          ScheduleEntry(
            index: 1,
            date: first,
            amount: interest,
            interest: interest,
            principal: 0,
            balanceAfter: _round2(balance),
            closing: false,
          ),
        ],
        totalInterest: interest,
        stalled: true,
        months: 0,
      );
    }
    final stalled = balance * r > emi + _kEpsilon;

    final entries = <ScheduleEntry>[];
    var remaining = balance;
    var totalInterest = 0.0;
    var index = 0;
    final cap = stalled ? 12 : 1200;
    while (remaining > _kEpsilon && index < cap) {
      index++;
      final interest = _round2(remaining * r);
      final owed = _round2(remaining + interest);
      final amount = stalled ? _round2(emi) : math.min(emi, owed);
      final principal = _round2(amount - interest);
      final after = math.max(0.0, _round2(remaining - principal));
      totalInterest += interest;
      entries.add(
        ScheduleEntry(
          index: index,
          date: dateInMonth(first.year, first.month + index - 1, emiDay),
          amount: _round2(amount),
          interest: interest,
          principal: math.max(0, principal),
          balanceAfter: after,
          closing: after <= _kEpsilon,
        ),
      );
      remaining = after;
      if (remaining <= _kEpsilon) break;
    }
    final closing = entries.isNotEmpty && entries.last.closing;
    return LoanSchedule(
      entries: entries,
      totalInterest: _round2(totalInterest),
      stalled: stalled,
      months: stalled ? 0 : (closing ? entries.length : entries.length + 1),
    );
  }

  // ---------------------------------------------------------------- state ---

  /// Read-only snapshot of a loan for the UI, as of [now].
  static LoanState state(Loan loan, {DateTime? now}) {
    final n = _dateOnly(now ?? DateTime.now());
    final anchor = loan.anchorDate;
    var balance = loan.anchorBalance;
    var principalPaid = 0.0;
    var interestPaid = 0.0;
    var paid = 0.0;
    LoanPayment? last;
    // The most recent EMI whose interest is already paid. The projection
    // starts there, so the first projected EMI lands on the true next date.
    LoanPayment? lastEmi;
    for (final p in loan.payments) {
      if (!_countsSinceAnchor(p, anchor)) continue;
      balance -= p.principal;
      principalPaid += p.principal;
      interestPaid += p.interest;
      paid += p.amount;
      final d = _dateOnly(p.date);
      if (last == null || d.isAfter(_dateOnly(last.date))) last = p;
      if (p.kind == LoanPaymentKind.emi &&
          (lastEmi == null || d.isAfter(_dateOnly(lastEmi.date)))) {
        lastEmi = p;
      }
    }
    balance = _round2(math.max(0, balance));

    final schedule = project(
      balance: balance,
      annualRate: loan.rate,
      emi: loan.emi,
      emiDay: billingDay(loan),
      from: lastEmi != null && lastEmi.interest > _kEpsilon
          ? _dateOnly(lastEmi.date)
          : anchor,
    );

    final settled = loan.completed || balance <= _kEpsilon;
    EmiDue? next;
    if (!settled) {
      next = nextEmi(loan, now: n);
      if (next != null && !schedule.stalled && schedule.entries.isNotEmpty) {
        final first = schedule.entries.first;
        // Quote the schedule's amount when it is the immediate EMI (the
        // closing EMI can be smaller than the contract).
        if (!_dateOnly(first.date).isAfter(next.date)) {
          next = EmiDue(
            date: next.date,
            amount: first.amount,
            days: next.days,
            overdue: next.overdue,
            missed: next.missed,
            overridden: next.overridden,
            interestFree: isInterestFree(loan),
          );
        }
      }
    }

    return LoanState(
      loan: loan,
      now: n,
      currentBalance: balance,
      settled: settled,
      anchor: loan.anchorBalance,
      anchorDate: anchor,
      paidSinceAnchor: _round2(paid),
      principalPaidSinceAnchor: _round2(principalPaid),
      interestPaidSinceAnchor: _round2(interestPaid),
      schedule: schedule,
      paidCount: loan.paymentsSinceAnchor.length,
      lastPayment: last,
      nextEmi: next,
    );
  }

  /// Aggregate view used by the Debt home.
  static LoanBookTotals totals(List<Loan> loans, {DateTime? now}) {
    final states = [for (final loan in loans) state(loan, now: now)];
    final open = states.where((s) => !s.settled).toList()
      ..sort((a, b) {
        final da = a.nextEmi?.days ?? 1 << 30;
        final db = b.nextEmi?.days ?? 1 << 30;
        if (da != db) return da.compareTo(db);
        return b.currentBalance.compareTo(a.currentBalance);
      });
    final closed = states.where((s) => s.settled).toList()
      ..sort((a, b) => b.currentBalance.compareTo(a.currentBalance));

    var outstanding = 0.0;
    var monthlyEmi = 0.0;
    var weighted = 0.0;
    var original = 0.0;
    var interest = 0.0;
    DateTime? payoff;
    var overdue = 0;
    var stalled = 0;
    EmiDue? next;
    for (final s in open) {
      outstanding += s.currentBalance;
      monthlyEmi += s.loan.emi;
      weighted += s.currentBalance * math.max(0, s.loan.rate);
      original += math.max(s.loan.original, s.currentBalance);
      interest += s.schedule.totalInterest;
      if (s.schedule.stalled) stalled++;
      final due = s.nextEmi;
      if (due != null) {
        if (due.overdue) overdue++;
        if (next == null || due.days < next.days) next = due;
      }
      final end = s.schedule.endDate;
      if (end != null && (payoff == null || end.isAfter(payoff))) payoff = end;
    }
    return LoanBookTotals(
      open: open,
      closed: closed,
      outstanding: _round2(outstanding),
      monthlyEmi: _round2(monthlyEmi),
      weightedRate: outstanding <= 0 ? 0 : weighted / outstanding,
      nextEmi: next,
      overdueCount: overdue,
      totalOriginal: original,
      interestRemaining: _round2(interest),
      payoffDate: payoff,
      stalledCount: stalled,
    );
  }

  /// Whether an EMI is due (or overdue) within [windowDays] — used by the
  /// cash-flow forecast so loans with far-off next EMIs don't distort it.
  static bool inCashFlowWindow(Loan loan, {DateTime? now, int windowDays = 30}) {
    final due = nextEmi(loan, now: now);
    return due != null && due.days <= windowDays;
  }

  // -------------------------------------------------------------- next EMI ---

  /// The next EMI expected for [loan] as of [now].
  ///
  /// * With a "next EMI" override, that date is the answer (nothing inferred).
  /// * Otherwise: the first scheduled month at/after the later of the anchor
  ///   and today that has not been paid. Scheduled months between the anchor
  ///   and it that are unpaid count as missed.
  static EmiDue? nextEmi(Loan loan, {DateTime? now}) {
    final n = _dateOnly(now ?? DateTime.now());
    final override = loan.nextDueOverride;
    if (override != null) {
      final d = _dateOnly(override);
      final days = d.difference(n).inDays;
      return EmiDue(
        date: d,
        amount: loan.emi,
        days: days,
        overdue: days <= 0,
        missed: 0,
        overridden: true,
        interestFree: isInterestFree(loan),
      );
    }

    final anchor = loan.anchorDate;
    final start = anchor.isAfter(n) ? anchor : n;
    final paid = <DateTime>{
      for (final p in loan.payments)
        if (p.kind == LoanPaymentKind.emi)
          DateTime(p.date.year, p.date.month),
    };
    final firstMonth = firstBillingMonth(loan);
    final day = billingDay(loan);

    /// The scheduled EMI date for billing month [k].
    DateTime scheduled(int k) {
      final month = DateTime(firstMonth.year, firstMonth.month + k);
      return dateInMonth(month.year, month.month, day);
    }

    /// The calendar month a billing index falls in.
    DateTime monthOf(int k) => DateTime(firstMonth.year, firstMonth.month + k);

    final startMonth = DateTime(start.year, start.month);
    final offset =
        (startMonth.year - firstMonth.year) * 12 +
        startMonth.month -
        firstMonth.month;
    var k = offset.clamp(0, 1200);

    // The first unpaid billing month at or after `start`.
    while (k < 1200) {
      if (monthOf(k).isBefore(startMonth) || paid.contains(monthOf(k))) {
        k++;
        continue;
      }
      break;
    }

    var dueDate = scheduled(k);
    if (dueDate.isBefore(start)) {
      // The scheduled day has passed within this month (or the window started
      // days after it): it is still this month's EMI, so keep the real
      // scheduled date and let it read as overdue.
      final fallback = dateInMonth(start.year, start.month, day);
      dueDate = fallback.isBefore(start) && k < 1200 ? scheduled(k) : fallback;
    }
    final days = dueDate.difference(n).inDays;

    var missed = 0;
    for (var i = 0; i < k; i++) {
      final month = monthOf(i);
      // Only months whose EMI date is already behind us are late.
      if (month.isBefore(anchor) || paid.contains(month)) continue;
      if (scheduled(i).isBefore(n)) missed++;
    }
    if (dueDate.isBefore(n)) missed++;

    return EmiDue(
      date: dueDate,
      amount: loan.emi,
      days: days,
      overdue: days < 0,
      missed: missed,
      overridden: false,
      interestFree: isInterestFree(loan),
    );
  }

  // -------------------------------------------------------------- payments ---

  /// Split a payment of [amount] made on [date] into interest and principal.
  ///
  /// * EMI: interest is one month at the loan's rate on the balance before the
  ///   payment, capped at the amount and at the balance.
  /// * Partial / prepayment: [interestOverride] (0 when absent).
  /// * Principal is capped at the balance before the payment, so the balance
  ///   never goes below zero — for any amount, any date, any order.
  ///
  /// [excludeTxId] leaves one existing payment out (used when editing it).
  static PaymentSplit split({
    required Loan loan,
    required double amount,
    required DateTime date,
    LoanPaymentKind kind = LoanPaymentKind.emi,
    double? interestOverride,
    String? excludeTxId,
  }) {
    final amt = math.max(0.0, _round2(amount));
    final day = _dateOnly(date);
    final balanceBefore = math.max(
      0.0,
      _round2(anchorMinusPrincipalThrough(loan, day, excludeTxId: excludeTxId)),
    );
    // The most a payment can ever clear: the balance plus one month's interest.
    final owed = _round2(balanceBefore + interestOn(loan, balanceBefore));
    final applied = math.min(amt, owed);
    double interest;
    if (interestOverride != null) {
      interest = interestOverride.clamp(0.0, math.min(applied, balanceBefore));
    } else if (kind == LoanPaymentKind.emi) {
      // One month at the rate, capped at the amount, at the balance, and at
      // what is actually owed.
      interest = math.min(
        math.min(interestOn(loan, balanceBefore), balanceBefore),
        applied,
      );
    } else {
      interest = 0;
    }
    interest = _round2(interest);
    final principal = math.min(
      balanceBefore,
      math.max(0.0, _round2(applied - interest)),
    );
    return PaymentSplit(
      amount: _round2(applied),
      interest: interest,
      principal: _round2(principal),
      balanceBefore: balanceBefore,
      balanceAfter: _round2(math.max(0, balanceBefore - principal)),
    );
  }

  /// The balance the loan had just before [day]: anchor minus the principal of
  /// every payment dated on/before [day] (optionally excluding one).
  static double anchorMinusPrincipalThrough(
    Loan loan,
    DateTime day, {
    String? excludeTxId,
  }) {
    final d = _dateOnly(day);
    var since = 0.0;
    for (final p in loan.payments) {
      if (excludeTxId != null && p.ledgerTxId == excludeTxId) continue;
      if (!_countsSinceAnchor(p, loan.anchorDate)) continue;
      if (_dateOnly(p.date).isAfter(d)) continue;
      since += p.principal;
    }
    return loan.anchorBalance - since;
  }

  /// Interest suggested for a payment entered on [date].
  static double suggestedInterest(
    Loan loan, {
    required DateTime date,
    required LoanPaymentKind kind,
    String? excludeTxId,
  }) {
    if (kind != LoanPaymentKind.emi) return 0;
    final balance = math.max(
      0.0,
      anchorMinusPrincipalThrough(loan, date, excludeTxId: excludeTxId),
    );
    return math.min(balance, interestOn(loan, balance));
  }

  /// Build the [LoanPayment] for an entry, with the engine's exact split.
  static LoanPayment makePayment({
    required Loan loan,
    required double amount,
    required DateTime date,
    required LoanPaymentKind kind,
    double? interestOverride,
    String? ledgerTxId,
    bool imported = false,
    String? excludeTxId,
  }) {
    final s = split(
      loan: loan,
      amount: amount,
      date: date,
      kind: kind,
      interestOverride: interestOverride,
      excludeTxId: excludeTxId,
    );
    return LoanPayment(
      date: _dateOnly(date),
      amount: s.amount,
      interest: s.interest,
      principal: s.principal,
      kind: kind,
      ledgerTxId: ledgerTxId,
      imported: imported,
    );
  }

  /// The EMI dates that come due up to and including [date] and are still
  /// unpaid, oldest first, at most [count] of them. Used by "catch-up": each
  /// missed EMI is recorded on its real due date.
  static List<DateTime> unpaidEmiDatesBefore(
    Loan loan,
    DateTime date, {
    int count = 1,
  }) {
    final day = _dateOnly(date);
    final anchor = loan.anchorDate;
    final paid = <DateTime>{
      for (final p in loan.payments)
        if (p.kind == LoanPaymentKind.emi)
          DateTime(p.date.year, p.date.month),
    };
    final firstMonth = firstBillingMonth(loan);
    final slots = <DateTime>[];
    final offset =
        (day.year - firstMonth.year) * 12 + day.month - firstMonth.month;
    for (var i = offset; i >= 0 && slots.length < count; i--) {
      final month = DateTime(firstMonth.year, firstMonth.month + i);
      final scheduled = dateInMonth(month.year, month.month, billingDay(loan));
      if (scheduled.isAfter(day)) continue;
      if (scheduled.isBefore(anchor)) break;
      if (paid.contains(month)) continue;
      slots.add(scheduled);
    }
    return slots.reversed.toList(growable: false);
  }

  /// The last few EMI due dates on or before [now], oldest first — used to
  /// pre-select catch-up payments.
  static List<DateTime> recentEmiDates(Loan loan, int count, {DateTime? now}) {
    final n = _dateOnly(now ?? DateTime.now());
    final anchor = loan.anchorDate;
    final paid = <DateTime>{
      for (final p in loan.payments)
        if (p.kind == LoanPaymentKind.emi)
          DateTime(p.date.year, p.date.month),
    };
    final firstMonth = firstBillingMonth(loan);
    final slots = <DateTime>[];
    final offset =
        (n.year - firstMonth.year) * 12 + n.month - firstMonth.month;
    for (var i = offset; i >= 0 && slots.length < count; i--) {
      final month = DateTime(firstMonth.year, firstMonth.month + i);
      final scheduled = dateInMonth(month.year, month.month, billingDay(loan));
      if (scheduled.isAfter(n)) continue;
      if (scheduled.isBefore(anchor)) break;
      if (paid.contains(month)) continue;
      slots.add(scheduled);
    }
    return slots.reversed.toList(growable: false);
  }

  // --------------------------------------------------------------- anchor ---

  /// Live balance (anchor − principal since anchor), never negative.
  static double balanceOf(Loan loan) {
    final since = loan.paymentsSinceAnchor.fold<double>(
      0,
      (sum, p) => sum + p.principal,
    );
    return _round2(math.max(0, loan.anchorBalance - since));
  }

  /// The stored form of a loan: payments in date order and `outstanding` equal
  /// to the engine's balance for the loan's own anchor. Every write goes
  /// through this, so the stored figure can never drift from the log.
  static Loan normalized(Loan loan) {
    final sorted = [...loan.payments]
      ..sort((a, b) => _cmpDate(a.date, b.date));
    final clean = loan.copyWith(payments: sorted);
    final outstanding = _recompute(clean);
    final original = math.max(clean.original, outstanding);
    return Loan(
      id: clean.id,
      name: clean.name,
      lender: clean.lender,
      type: clean.type,
      outstanding: outstanding,
      original: original,
      rate: clean.rate,
      emi: clean.emi,
      emiDay: clean.emiDay,
      tenureMonths: clean.tenureMonths,
      startDate: clean.startDate,
      payments: sorted,
      customEmi: clean.customEmi,
      firstEmiDate: clean.firstEmiDate,
      balanceDate: clean.balanceDate,
      anchor: clean.anchor,
      nextDueOverride: clean.nextDueOverride,
      completed: clean.completed,
      completedOn: clean.completedOn,
    );
  }

  static double _recompute(Loan loan) {
    final since = loan.paymentsSinceAnchor.fold<double>(
      0,
      (sum, p) => sum + p.principal,
    );
    return _round2(math.max(0, loan.anchorBalance - since));
  }

  /// Loan with [payment] added (its split is kept exactly as given).
  static Loan addPayment(Loan loan, LoanPayment payment) =>
      normalized(loan.copyWith(payments: [...loan.payments, payment]));

  /// Loan with the payment at [index] removed (0-based, oldest first).
  static Loan removePayment(Loan loan, int index) {
    if (index < 0 || index >= loan.payments.length) return loan;
    return normalized(
      loan.copyWith(payments: [...loan.payments]..removeAt(index)),
    );
  }

  /// Loan with the payment at [index] replaced.
  static Loan replacePayment(Loan loan, int index, LoanPayment payment) {
    if (index < 0 || index >= loan.payments.length) return loan;
    final next = [...loan.payments]..[index] = payment;
    return normalized(loan.copyWith(payments: next));
  }

  /// "The bank says the balance is [balance] as of [date]": the anchor becomes
  /// [balance] on [date]; payments on/after that day keep applying on top.
  static Loan reconcile(
    Loan loan, {
    required double balance,
    required DateTime date,
  }) {
    final safe = math.max(0.0, _round2(balance));
    final d = _dateOnly(date);
    var after = 0.0;
    for (final p in loan.payments) {
      if (_countsSinceAnchor(p, d)) after += p.principal;
    }
    return normalized(
      loan.copyWith(
        anchor: _round2(safe + after),
        balanceDate: d,
        original: math.max(loan.original, safe),
      ),
    );
  }

  /// Start tracking at [balance] on [date] (no earlier payments counted).
  static Loan anchored(
    Loan loan, {
    required double balance,
    required DateTime date,
  }) {
    final safe = math.max(0.0, _round2(balance));
    return normalized(
      loan.copyWith(
        anchor: safe,
        balanceDate: _dateOnly(date),
        original: math.max(loan.original, safe),
      ),
    );
  }

  /// Close a loan (paid off / settled) as of [on].
  static Loan complete(Loan loan, {DateTime? on}) =>
      loan.copyWith(completed: true, completedOn: _dateOnly(on ?? DateTime.now()));

  /// Re-open a closed loan.
  static Loan reopen(Loan loan) =>
      loan.copyWith(completed: false, clearCompletedOn: true);

  /// Plain-language explanation of the current balance, built only from the
  /// loan's own numbers (shown under the balance card).
  static String balanceExplanation(LoanState s) {
    final n = s.paidCount;
    if (n == 0) {
      return 'Balance as of ${isoDate(s.anchorDate)} — no payments logged since.';
    }
    return '${short(s.anchor)} on ${isoDate(s.anchorDate)} − '
        '${short(s.principalPaidSinceAnchor)} principal repaid across '
        '$n payment${n == 1 ? '' : 's'}.';
  }

  static String short(double value) =>
      '₹${value.round()}';

  /// Months between two dates rounded up to whole months, for "x of y EMIs".
  static int monthsBetween(DateTime from, DateTime to) {
    final a = _dateOnly(from);
    final b = _dateOnly(to);
    var months = (b.year - a.year) * 12 + b.month - a.month;
    if (b.day < a.day) months -= 1;
    return math.max(0, months);
  }
}
