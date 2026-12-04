/// Pure, transparent credit-card math.
///
/// Everything the Cards section shows is computed here from three inputs:
/// the card's billing setup, the card's charges (transactions), and its
/// payments. Nothing in this file touches storage or widgets, so it can be
/// unit-tested exactly.
///
/// Conventions (what a real issuer does, and what the app documents):
/// * A billing cycle runs from the day **after** statement day in one month to
///   statement day of the next; the statement for a cycle is due in the
///   following month if the due day is earlier than the statement day,
///   otherwise in the same month. Statement day 29–31 clamps to the month's
///   last day, never rolls over.
/// * A charge counts in the cycle whose window contains its date.
/// * A payment is applied to a specific statement (`statementEnd`) when known.
///   The amount not yet allocated (`unallocated`) reduces the balance and is
///   applied to the oldest unpaid statement first, so the due amount is
///   always `max(0, statement amount − its allocations)`.
/// * The live balance is `opening + Σ charges − Σ payments` (never below 0);
///   over-payments are surfaced as a credit balance.
/// * The minimum due is 5% of the **total** due (₹50 floor), as issuers do —
///   not 5% of one statement.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/credit_card.dart';
import '../models/transaction.dart';

const double _kMinPaymentFloor = 50;
const double _kMinPaymentRate = 0.05;

double _round2(double value) => (value * 100).roundToDouble() / 100;

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int _cmpDate(DateTime a, DateTime b) => _dateOnly(a).compareTo(_dateOnly(b));

/// A day-of-month in a month, clamped to the month's length (31 → 30/29/28).
DateTime _dayInMonth(int year, int month, int day) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day.clamp(1, lastDay));
}

/// One full billing cycle, plus the amounts that ended up on its statement.
@immutable
class CardCycleInfo {
  const CardCycleInfo({
    required this.start,
    required this.end,
    required this.dueDate,
    required this.charged,
    required this.paid,
    required this.remaining,
    required this.status,
    required this.daysUntilClose,
    required this.daysUntilDue,
    required this.closed,
  });

  final DateTime start;
  final DateTime end;
  final DateTime dueDate;

  /// Total charges in the cycle.
  final double charged;

  /// Payments applied to this statement (allocated + auto-applied).
  final double paid;

  /// Amount still unpaid on this statement.
  final double remaining;
  final StatementStatus status;

  /// Days until the cycle closes (0 on the closing day).
  final int daysUntilClose;

  /// Days until the due date (negative once past it).
  final int daysUntilDue;

  /// True once the cycle has closed (its statement is issued).
  final bool closed;

  double get paidRatio => charged <= 0 ? 0 : (paid / charged).clamp(0, 1);

  bool get overdue => status == StatementStatus.overdue;

  CardStatement toStatement(int index) => CardStatement(
    index: index,
    start: start,
    end: end,
    dueDate: dueDate,
    amount: charged,
    paid: paid,
    remaining: remaining,
    status: status,
  );
}

/// A complete, read-only snapshot of a card for the UI.
@immutable
class CardState {
  const CardState({
    required this.card,
    required this.now,
    required this.balance,
    required this.credit,
    required this.utilisation,
    required this.openCycle,
    required this.statements,
    required this.totalDue,
    required this.overdueDue,
    required this.minimumDue,
    required this.nextPayment,
    required this.spendThisCycle,
    required this.spendThisMonth,
    required this.rewardsPoints,
    required this.lastPayment,
  });

  final CreditCard card;
  final DateTime now;

  /// Live outstanding balance (never negative).
  final double balance;

  /// Amount overpaid — shown as a credit, not a negative balance.
  final double credit;
  final double utilisation;

  /// The cycle in progress (unbilled so far).
  final CardCycleInfo openCycle;

  /// Closed statements, newest first.
  final List<CardCycleInfo> statements;

  /// Sum of every statement's remaining amount.
  final double totalDue;

  /// The part of [totalDue] already past its due date.
  final double overdueDue;

  final double minimumDue;

  /// The most urgent unpaid statement (what "due" means on the card).
  final CardCycleInfo? nextPayment;

  final double spendThisCycle;
  final double spendThisMonth;

  /// Points earned at the card's rate for spending since the reward anchor.
  final int rewardsPoints;

  final CardPayment? lastPayment;

  bool get hasDue => totalDue > 0.5;
  bool get isOverdue => overdueDue > 0.5;

  double get available => math.max(0, card.limit - balance);
}

/// The pure card engine. Static and side-effect free.
abstract final class CardEngine {
  // ---------------------------------------------------------------- dates ---

  static DateTime dayInMonth(int year, int month, int day) =>
      _dayInMonth(year, month, day);

  /// The statement-day date in a given month, clamped (never rolls over).
  static DateTime statementDate(int year, int month, int statementDay) =>
      _dayInMonth(year, month, statementDay);

  /// The cycle whose statement closes on [endDate]: from the day after the
  /// previous month's statement day through [endDate].
  static (DateTime, DateTime) windowFor(DateTime endDate, int statementDay) {
    final previous = statementDate(endDate.year, endDate.month - 1, statementDay);
    final start = DateTime(previous.year, previous.month, previous.day + 1);
    return (start, _dateOnly(endDate));
  }

  /// The statement date of the cycle that closes strictly after [date], i.e.
  /// the first statement day at or after [date] is the *next* close.
  static DateTime nextStatementDate(DateTime date, int statementDay) {
    final d = _dateOnly(date);
    final thisMonth = statementDate(d.year, d.month, statementDay);
    if (thisMonth.isAfter(d)) return thisMonth;
    return statementDate(d.year, d.month + 1, statementDay);
  }

  /// The most recent statement date on/before [date] (the open cycle starts
  /// the day after it).
  static DateTime lastStatementDate(DateTime date, int statementDay) {
    final d = _dateOnly(date);
    final thisMonth = statementDate(d.year, d.month, statementDay);
    if (!thisMonth.isAfter(d)) return thisMonth;
    return statementDate(d.year, d.month - 1, statementDay);
  }

  /// The due date for a statement closing on [statementDate]. If the due day
  /// is later in the month than the statement day it falls the same month;
  /// otherwise the next month. Always clamped to the month length.
  static DateTime dueDateFor(DateTime statementDate, int dueDay) {
    final s = _dateOnly(statementDate);
    if (dueDay > s.day) {
      return _dayInMonth(s.year, s.month, dueDay);
    }
    return _dayInMonth(s.year, s.month + 1, dueDay);
  }

  static bool _inWindow(DateTime date, DateTime start, DateTime end) {
    final d = _dateOnly(date);
    return !d.isBefore(start) && !d.isAfter(end);
  }

  // ------------------------------------------------------------- payments ---

  /// The charges (card spends) for one card, oldest first.
  static List<Transaction> chargesFor(
    CreditCard card,
    Iterable<Transaction> transactions,
  ) {
    final list = transactions
        .where((t) => t.cardId == card.id && t.amount < 0)
        .toList()
      ..sort((a, b) => _cmpDate(a.date, b.date));
    return list;
  }

  /// Payments in date order.
  static List<CardPayment> _sortedPayments(CreditCard card) =>
      [...card.payments]..sort((a, b) => _cmpDate(a.date, b.date));

  /// Total amount paid into the card.
  static double totalPaid(CreditCard card) =>
      card.payments.fold<double>(0, (sum, p) => sum + p.amount);

  /// How much of each statement is paid when unallocated payments are applied
  /// oldest-first. Returns statement end date → paid amount.
  static Map<DateTime, double> _allocatedPayments(
    CreditCard card,
    List<Transaction> charges,
    List<DateTime> statementEnds,
  ) {
    // Direct allocations first.
    final allocated = <DateTime, double>{};
    var unallocated = 0.0;
    for (final payment in card.payments) {
      final end = payment.statementEnd;
      if (end == null) {
        unallocated += payment.amount;
        continue;
      }
      final key = _dateOnly(end);
      allocated[key] = (allocated[key] ?? 0) + payment.amount;
    }

    // Anything not pinned to a statement settles the oldest unpaid one.
    if (unallocated > 0) {
      for (final end in statementEnds) {
        if (unallocated <= 0) break;
        final charged = _chargedAmount(charges, card, end);
        if (charged <= 0) continue;
        final already = allocated[end] ?? 0;
        final remaining = math.max(0.0, charged - already);
        if (remaining <= 0) continue;
        final applied = math.min(unallocated, remaining);
        allocated[end] = already + applied;
        unallocated -= applied;
      }
    }
    return allocated;
  }

  static double _chargedAmount(
    List<Transaction> charges,
    CreditCard card,
    DateTime statementEnd,
  ) {
    final (start, end) = windowFor(statementEnd, card.statementDay);
    var amount = 0.0;
    for (final t in charges) {
      if (_inWindow(t.date, start, end)) amount -= t.amount;
    }
    return _round2(amount);
  }

  // ----------------------------------------------------------------- state ---

  /// Full computed snapshot of a card. [transactions] may contain other
  /// cards' entries; only this card's charges are used.
  static CardState state(
    CreditCard card,
    Iterable<Transaction> transactions, {
    DateTime? now,
    int statementCount = 13,
  }) {
    final n = _dateOnly(now ?? DateTime.now());
    final charges = chargesFor(card, transactions);

    // Statement ends: newest first, ending on the most recent statement day.
    final lastEnd = lastStatementDate(n, card.statementDay);
    final ends = <DateTime>[
      for (var i = 0; i < statementCount; i++)
        statementDate(lastEnd.year, lastEnd.month - i + 1, card.statementDay),
    ];
    // Allocations run oldest-first, so build them over the oldest end first.
    final allocation = _allocatedPayments(
      card,
      charges,
      ends.reversed.toList(growable: false),
    );

    final cycles = <CardCycleInfo>[];
    for (final end in ends) {
      final (start, close) = windowFor(end, card.statementDay);
      final due = dueDateFor(close, card.dueDay);
      var charged = 0.0;
      for (final t in charges) {
        if (_inWindow(t.date, start, close)) charged -= t.amount;
      }
      charged = _round2(charged);
      final paid = _round2(math.min(allocation[end] ?? 0, math.max(0, charged)));
      final remaining = _round2(math.max(0, charged - paid));
      final daysUntilDue = due.difference(n).inDays;
      final status = charged <= 0
          ? StatementStatus.nil
          : remaining <= 0
          ? StatementStatus.paid
          : daysUntilDue < 0
          ? StatementStatus.overdue
          : StatementStatus.due;
      cycles.add(
        CardCycleInfo(
          start: start,
          end: close,
          dueDate: due,
          charged: charged,
          paid: paid,
          remaining: remaining,
          status: status,
          daysUntilClose: close.difference(n).inDays,
          daysUntilDue: daysUntilDue,
          closed: true,
        ),
      );
    }

    // The open (unbilled) cycle: from the day after the last close.
    final openStart = DateTime(lastEnd.year, lastEnd.month, lastEnd.day + 1);
    final openClose = nextStatementDate(openStart, card.statementDay);
    var unbilled = 0.0;
    for (final t in charges) {
      if (_inWindow(t.date, openStart, openClose)) unbilled -= t.amount;
    }
    final openCycle = CardCycleInfo(
      start: openStart,
      end: openClose,
      dueDate: dueDateFor(openClose, card.dueDay),
      charged: _round2(unbilled),
      paid: 0,
      remaining: _round2(unbilled),
      status: StatementStatus.nil,
      daysUntilClose: openClose.difference(n).inDays,
      daysUntilDue: dueDateFor(openClose, card.dueDay).difference(n).inDays,
      closed: false,
    );

    // Balance.
    final totalCharges = charges.fold<double>(0, (s, t) => s - t.amount);
    final paid = totalPaid(card);
    final rawBalance = _round2(card.openingOutstanding + totalCharges - paid);
    final balance = math.max(0.0, rawBalance);
    final credit = math.max(0.0, -rawBalance);

    final statements = [
      for (final cycle in cycles)
        if (cycle.charged > 0) cycle,
    ];
    final totalDue = _round2(
      statements.fold<double>(0, (s, c) => s + c.remaining),
    );
    final overdueDue = _round2(
      statements
          .where((c) => c.status == StatementStatus.overdue)
          .fold<double>(0, (s, c) => s + c.remaining),
    );
    final minimumDue = totalDue <= 0
        ? 0.0
        : math.max(
            _kMinPaymentFloor,
            (_round2(totalDue * _kMinPaymentRate) / 10).ceil() * 10.0,
          ).toDouble();
    // Most urgent: overdue first, then earliest due date.
    final unpaid = statements.where((c) => c.remaining > 0.5).toList()
      ..sort((a, b) {
        final ao = a.status == StatementStatus.overdue ? 0 : 1;
        final bo = b.status == StatementStatus.overdue ? 0 : 1;
        if (ao != bo) return ao.compareTo(bo);
        return a.dueDate.compareTo(b.dueDate);
      });

    // Spends in the open cycle and this calendar month.
    final monthStart = DateTime(n.year, n.month);
    var monthSpend = 0.0;
    for (final t in charges) {
      final d = _dateOnly(t.date);
      if (!d.isBefore(monthStart) && d.month == n.month && d.year == n.year) {
        monthSpend -= t.amount;
      }
    }

    final rewardSpend = charges.fold<double>(0, (s, t) => s - t.amount);
    final rewards = (rewardSpend / 1000 * card.rewardRate).floor();

    final payments = _sortedPayments(card);

    return CardState(
      card: card,
      now: n,
      balance: balance,
      credit: credit,
      utilisation: card.limit <= 0
          ? 0
          : (balance / card.limit * 100).clamp(0, 100),
      openCycle: openCycle,
      statements: statements,
      totalDue: totalDue,
      overdueDue: overdueDue,
      minimumDue: minimumDue,
      nextPayment: unpaid.isEmpty ? null : unpaid.first,
      spendThisCycle: openCycle.charged,
      spendThisMonth: _round2(monthSpend),
      rewardsPoints: math.max(0, rewards),
      lastPayment: payments.isEmpty ? null : payments.last,
    );
  }

  // ---------------------------------------------------------------- apply ---

  /// Which statements an amount would settle, oldest unpaid first. Mirrors
  /// what [CardState] computes after the payment is recorded, but without
  /// touching the card.
  static List<({DateTime end, double amount})> planPayment(
    CreditCard card,
    Iterable<Transaction> transactions,
    double amount, {
    DateTime? now,
    DateTime? toward,
  }) {
    final state = CardEngine.state(card, transactions, now: now);
    var rest = math.max(0.0, _round2(amount));
    final plan = <({DateTime end, double amount})>[];
    final targets = toward != null
        ? state.statements
              .where(
                (c) =>
                    _dateOnly(c.end).isAtSameMomentAs(_dateOnly(toward)) &&
                    c.remaining > 0,
              )
              .toList()
        : (state.statements
              .where((c) => c.remaining > 0)
              .toList()
            ..sort((a, b) => a.end.compareTo(b.end)));
    for (final cycle in targets) {
      if (rest <= 0) break;
      final applied = math.min(rest, cycle.remaining);
      plan.add((end: cycle.end, amount: _round2(applied)));
      rest -= applied;
    }
    // Anything left becomes an unallocated payment (reduces the balance).
    if (rest > 0) plan.add((end: DateTime(1970), amount: _round2(rest)));
    return plan;
  }

  /// Recompute the card's legacy fields (`outstanding`, `due`, `minimumDue`,
  /// `statements`, `openCycle`, `rewardPoints`) from the engine.
  static void applyTo(CreditCard card, Iterable<Transaction> transactions, {DateTime? now}) {
    final s = state(card, transactions, now: now);
    card.outstanding = s.balance;
    card.minimumDue = s.minimumDue;
    card.rewardPoints = s.rewardsPoints;
    card.statements = [
      for (var i = 0; i < s.statements.length; i++)
        s.statements[i].toStatement(i),
    ];    card.openCycle = CardCycle(
      start: s.openCycle.start,
      end: s.openCycle.end,
      amount: s.openCycle.charged,
      daysLeft: math.max(0, s.openCycle.daysUntilClose),
    );
    final next = s.nextPayment;
    if (next == null) {
      card.due = null;
      card.dueLabel = '—';
    } else {
      final due = next.dueDate;
      card.due = CardDue(
        amount: s.totalDue,
        days: next.daysUntilDue,
        status: next.status,
        dueDate: due,
      );
      card.dueLabel = '${_weekday(due)} ${due.day} ${_month(due)}';
    }
    card.cycleLeftDays = math.max(0, s.openCycle.daysUntilClose);
  }

  /// Point-in-time balance before a given day, used for refunds/edits.
  static double balanceThrough(CreditCard card, Iterable<Transaction> transactions, DateTime day) {
    var total = card.openingOutstanding;
    for (final t in transactions) {
      if (t.cardId != card.id) continue;
      if (_dateOnly(t.date).isAfter(_dateOnly(day))) continue;
      total -= t.amount;
    }
    for (final p in card.payments) {
      if (_dateOnly(p.date).isAfter(_dateOnly(day))) continue;
      total -= p.amount;
    }
    return _round2(math.max(0, total));
  }

  static String _weekday(DateTime d) => const [
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
  ][d.weekday - 1];

  static String _month(DateTime d) => const [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ][d.month - 1];
}
