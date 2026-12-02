import 'package:flutter/material.dart';

/// The kind of loan. A loan can also be *interest-free* (a hand loan, a
/// zero-cost EMI) — that is expressed with `rate = 0`, not a separate type.
enum LoanType {
  home('Home loan', Color(0xFF4DABF7)),
  car('Car loan', Color(0xFFFF9F43)),
  personal('Personal loan', Color(0xFFFF6B9D)),
  education('Education loan', Color(0xFFC084FC)),
  other('Other', Color(0xFF8B8883));

  const LoanType(this.label, this.color);
  final String label;
  final Color color;

  static LoanType fromLabel(String label) => LoanType.values.firstWhere(
    (t) => t.label.toLowerCase() == label.toLowerCase(),
    orElse: () => LoanType.other,
  );
}

/// What a payment represented.
///
/// [emi] is a regular EMI (or a catch-up of several), [partial] is any payment
/// that is not the full EMI (an underpayment, an ad-hoc transfer), and
/// [prepayment] pays principal ahead of schedule. The kind only describes the
/// payment's intent — the interest/principal split is always recorded
/// explicitly on the payment, so history stays exact whatever the kind.
enum LoanPaymentKind {
  emi('EMI'),
  partial('Part payment'),
  prepayment('Prepayment');

  const LoanPaymentKind(this.label);
  final String label;

  static LoanPaymentKind fromName(String? name) => LoanPaymentKind.values
      .firstWhere((k) => k.name == name, orElse: () => LoanPaymentKind.emi);
}

/// A single money movement against a loan. Immutable: editing or correcting a
/// payment replaces it with a new instance whose numbers are computed by the
/// engine, so the recorded split and the balance never disagree.
@immutable
class LoanPayment {
  const LoanPayment({
    required this.date,
    required this.amount,
    required this.interest,
    required this.principal,
    this.kind = LoanPaymentKind.emi,
    this.imported = false,
    this.ledgerTxId,
  });

  /// The day the money left the account. Comparisons use the calendar day.
  final DateTime date;

  /// Amount paid (always positive).
  final double amount;

  /// The interest portion of [amount].
  final double interest;

  /// The principal portion of [amount]; [amount] − [interest]. This is the
  /// only number that moves the balance.
  final double principal;

  final LoanPaymentKind kind;

  /// Number of payments restored from an import (no ledger entry to delete).
  final bool imported;

  /// Id of the ledger transaction created for this payment, so deleting a
  /// payment removes exactly its own transaction (no amount/date guessing).
  /// Null for seeded/imported payments.
  final String? ledgerTxId;

  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'amount': amount,
    'interest': interest,
    'principal': principal,
    'kind': kind.name,
    if (imported) 'imported': true,
    if (ledgerTxId != null) 'ledgerTxId': ledgerTxId,
  };

  /// A copy that points at [ledgerTxId] in the ledger.
  LoanPayment copyWithLedger(String ledgerTxId) => LoanPayment(
    date: date,
    amount: amount,
    interest: interest,
    principal: principal,
    kind: kind,
    imported: imported,
    ledgerTxId: ledgerTxId,
  );

  factory LoanPayment.fromJson(Map<String, dynamic> j) {
    final amount = (j['amount'] as num? ?? 0).toDouble();
    final interest = (j['interest'] as num? ?? 0).toDouble();
    final principal = (j['principal'] as num?)?.toDouble() ?? (amount - interest);
    return LoanPayment(
      date: DateTime.parse(j['date'] as String),
      amount: amount,
      interest: interest,
      principal: principal,
      kind: LoanPaymentKind.fromName(j['kind'] as String?),
      imported: j['imported'] as bool? ?? false,
      ledgerTxId: j['ledgerTxId'] as String?,
    );
  }
}

/// A loan, tracked from an **anchor**: the balance the user knows is true on
/// a given date (`balance` as of `balanceDate`). Everything on screen derives
/// from that anchor and the payments recorded against it:
///
///     current balance = anchor − Σ principal of payments dated after the anchor
///
/// `balance` itself is kept equal to that expression by the engine every time
/// a payment changes, so the number the rest of the app reads (`outstanding`)
/// is always the live, reconciled one.
class Loan {
  Loan({
    required this.id,
    required this.name,
    required this.lender,
    required this.type,
    required this.outstanding,
    required this.original,
    required this.rate,
    required this.emi,
    required this.emiDay,
    required this.tenureMonths,
    required this.startDate,
    this.payments = const <LoanPayment>[],
    this.customEmi = false,
    this.firstEmiDate,
    this.balanceDate,
    this.anchor,
    this.nextDueOverride,
    this.completed = false,
    this.completedOn,
  });

  final String id;
  final String name;
  final String lender;
  final LoanType type;

  /// Live balance owed. Always equals the anchor minus the principal paid
  /// since the anchor (see the class docs). The engine recomputes it whenever
  /// a payment changes; consumers treat it as the current outstanding.
  double outstanding;

  /// The balance on the anchor date that the user knows is true (as quoted by
  /// the lender, or the balance at tracking start). Null means "not set":
  /// the engine then treats the anchor as today's balance, so no payments are
  /// double-counted and the loan behaves like a plain balance with a log.
  final double? anchor;

  /// Principal at disbursal (used for the progress bar). May be greater than
  /// [outstanding]; for a loan added mid-tenure it is the original sanctioned
  /// amount, or at minimum the tracked balance.
  final double original;

  /// Nominal interest rate in % per annum, reducing balance; `0` means the
  /// loan is interest-free.
  final double rate;

  /// Contracted monthly EMI. Never below zero.
  final double emi;

  /// Day of month the EMI is due (1–31; months without that day use their
  /// last day).
  final int emiDay;

  /// Contracted tenure in months. Informational — the real payoff date comes
  /// from the schedule computed off the current balance.
  final int? tenureMonths;

  /// When the loan started (disbursal). Used to know which EMI months are in
  /// the past; can be left as the anchor date when unknown.
  final DateTime startDate;

  /// The first EMI due date. When known, it *is* the rhythm of the loan (the
  /// EMI day is taken from it). When null, the rhythm is the start month and
  /// [emiDay], exactly like a bank's monthly billing date.
  final DateTime? firstEmiDate;

  /// The date [outstanding] was last reconciled to the lender's figure.
  /// Payments after this date reduce the balance; the schedule projects from
  /// this balance and this date. Null for loans that were never anchored
  /// explicitly — the engine falls back to the start of this month.
  final DateTime? balanceDate;

  /// When set, this is the next EMI the app expects — overriding any
  /// inference from history. Lets the user say "my next EMI is 5 Mar" after a
  /// moratorium without the app ever inventing "missed" EMIs.
  final DateTime? nextDueOverride;

  /// Closed by the user (paid off, settled, foreclosed). Closed loans show no
  /// dues and are grouped separately.
  final bool completed;
  final DateTime? completedOn;

  /// True when the EMI was typed by the user rather than derived from
  /// principal/rate/tenure. Lets the edit sheet offer "reset to computed EMI".
  final bool customEmi;

  /// Payment history, **oldest first**, as recorded in the ledger. This is the
  /// source of truth for the balance since the anchor.
  List<LoanPayment> payments;

  /// True when everything is cleared: closed or the balance has reached zero.
  bool get isSettled =>
      completed || outstanding <= 0.5;

  /// How much principal has been repaid, 0..1, against [original].
  double get repaidRatio =>
      original <= 0 ? 0 : (1 - outstanding / original).clamp(0, 1);

  /// The effective anchor date: the reconciled date, else the start of the
  /// month the loan was tracked (a sane, inspectable default).
  DateTime get anchorDate {
    final explicit = balanceDate;
    if (explicit != null) return DateTime(explicit.year, explicit.month, explicit.day);
    final s = startDate;
    return DateTime(s.year, s.month, 1);
  }

  /// Payments dated on or after the anchor are *after* it (a payment on the
  /// anchor day is applied after it — the bank quote is the morning balance).
  Iterable<LoanPayment> get paymentsSinceAnchor => payments.where(
    (p) => !DateTime(p.date.year, p.date.month, p.date.day)
        .isBefore(anchorDate),
  );

  /// The anchor balance: the stored figure when present, otherwise the
  /// current balance (no payments are applied against an anchor that was
  /// never set — the first payment or reconciliation establishes one).
  double get anchorBalance => anchor ?? outstanding;

  /// The live balance implied by the anchor and the payment log.
  double get liveBalance {
    final since = paymentsSinceAnchor.fold<double>(
      0,
      (sum, p) => sum + p.principal,
    );
    final value = anchorBalance - since;
    return value < 0 ? 0 : value;
  }

  /// Total paid across every logged payment (all history).
  double get totalLogged =>
      payments.fold<double>(0, (sum, p) => sum + p.amount);

  /// Total amount paid since the anchor.
  double get paidSinceAnchor =>
      paymentsSinceAnchor.fold<double>(0, (sum, p) => sum + p.amount);

  Loan copyWith({
    String? name,
    String? lender,
    LoanType? type,
    double? outstanding,
    double? original,
    double? rate,
    double? emi,
    int? emiDay,
    int? tenureMonths,
    DateTime? startDate,
    bool? customEmi,
    List<LoanPayment>? payments,
    DateTime? firstEmiDate,
    DateTime? balanceDate,
    double? anchor,
    DateTime? nextDueOverride,
    bool clearNextDueOverride = false,
    bool? completed,
    DateTime? completedOn,
    bool clearCompletedOn = false,
  }) {
    return Loan(
      id: id,
      name: name ?? this.name,
      lender: lender ?? this.lender,
      type: type ?? this.type,
      outstanding: outstanding ?? this.outstanding,
      original: original ?? this.original,
      rate: rate ?? this.rate,
      emi: emi ?? this.emi,
      emiDay: emiDay ?? this.emiDay,
      tenureMonths: tenureMonths ?? this.tenureMonths,
      startDate: startDate ?? this.startDate,
      customEmi: customEmi ?? this.customEmi,
      payments: payments ?? this.payments,
      firstEmiDate: firstEmiDate ?? this.firstEmiDate,
      balanceDate: balanceDate ?? this.balanceDate,
      anchor: anchor ?? this.anchor,
      nextDueOverride: clearNextDueOverride
          ? null
          : (nextDueOverride ?? this.nextDueOverride),
      completed: completed ?? this.completed,
      completedOn: clearCompletedOn
          ? null
          : (completedOn ?? this.completedOn),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'lender': lender,
    'type': type.label,
    'outstanding': outstanding,
    'original': original,
    'rate': rate,
    'emi': emi,
    'emiDay': emiDay,
    'tenureMonths': tenureMonths,
    'startDate': startDate.toIso8601String(),
    'customEmi': customEmi,
    'payments': payments.map((p) => p.toJson()).toList(),
    if (firstEmiDate != null) 'firstEmiDate': firstEmiDate!.toIso8601String(),
    if (balanceDate != null) 'balanceDate': balanceDate!.toIso8601String(),
    if (anchor != null) 'anchor': anchor,
    if (nextDueOverride != null)
      'nextDueOverride': nextDueOverride!.toIso8601String(),
    'completed': completed,
    if (completedOn != null) 'completedOn': completedOn!.toIso8601String(),
  };

  factory Loan.fromJson(Map<String, dynamic> j) => Loan(
    id: j['id'] as String,
    name: j['name'] as String,
    lender: j['lender'] as String? ?? '',
    type: LoanType.fromLabel(j['type'] as String? ?? 'Other'),
    outstanding: (j['outstanding'] as num? ?? 0).toDouble(),
    original: (j['original'] as num? ?? 0).toDouble(),
    rate: (j['rate'] as num? ?? 0).toDouble(),
    emi: (j['emi'] as num? ?? 0).toDouble(),
    emiDay: (j['emiDay'] as num? ?? 1).toInt(),
    tenureMonths: (j['tenureMonths'] as num?)?.toInt(),
    startDate: DateTime.parse(j['startDate'] as String),
    customEmi: j['customEmi'] as bool? ?? false,
    payments: ((j['payments'] as List?) ?? [])
        .map((e) => LoanPayment.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    firstEmiDate: _parse(j['firstEmiDate']),
    balanceDate: _parse(j['balanceDate']),
    anchor: (j['anchor'] as num?)?.toDouble(),
    nextDueOverride: _parse(j['nextDueOverride']),
    completed: j['completed'] as bool? ?? false,
    completedOn: _parse(j['completedOn']),
  );

  static DateTime? _parse(Object? value) {
    if (value is! String || value.isEmpty) return null;
    final parsed = DateTime.tryParse(value);
    return parsed == null
        ? null
        : DateTime(parsed.year, parsed.month, parsed.day);
  }
}
