import 'package:flutter/material.dart';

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

enum LoanPaymentType { emi, prepayment }

@immutable
class LoanPayment {
  const LoanPayment({
    required this.date,
    required this.amount,
    required this.type,
    required this.interest,
    required this.principal,
    this.imported = false,
    this.ledgerTxId,
  });

  final DateTime date;
  final double amount;
  final LoanPaymentType type;
  final double interest;
  final double principal;

  /// True for payment history restored from a one-time import. These entries
  /// have no matching ledger transaction to delete.
  final bool imported;

  /// Id of the ledger transaction created for this payment, so deleting a
  /// payment removes exactly its own transaction (no amount/date guessing).
  final String? ledgerTxId;

  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'amount': amount,
    'type': type.name,
    'interest': interest,
    'principal': principal,
    'imported': imported,
    if (ledgerTxId != null) 'ledgerTxId': ledgerTxId,
  };

  factory LoanPayment.fromJson(Map<String, dynamic> j) => LoanPayment(
    date: DateTime.parse(j['date'] as String),
    amount: (j['amount'] as num? ?? 0).toDouble(),
    type: LoanPaymentType.values.firstWhere(
      (e) => e.name == j['type'],
      orElse: () => LoanPaymentType.emi,
    ),
    interest: (j['interest'] as num? ?? 0).toDouble(),
    principal: (j['principal'] as num? ?? 0).toDouble(),
    imported: j['imported'] as bool? ?? false,
    ledgerTxId: j['ledgerTxId'] as String?,
  );
}

@immutable
class LoanDue {
  const LoanDue({
    required this.date,
    required this.days,
    required this.overdue,
    this.missedEmis = 0,
  });

  final DateTime date;
  final int days;
  final bool overdue;

  /// Scheduled EMIs before today with no recorded payment. Zero when the loan
  /// is on track.
  final int missedEmis;
}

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
  });

  final String id;
  final String name;
  final String lender;
  final LoanType type;

  /// Balance still owed. Mutated when payments are recorded; the edit sheet
  /// keeps it in sync with the payment history.
  double outstanding;

  /// Principal at disbursal. Editable so loans tracked from mid-tenure can
  /// set the true original amount (progress ring needs it).
  double original;

  /// Interest rate, % per annum (reducing balance). 0 for interest-free debts.
  double rate;

  /// Monthly EMI. Auto-computed from terms unless [customEmi] is set.
  double emi;

  /// Day of month the EMI is due (1–31; months without that day use their
  /// last day).
  int emiDay;

  /// True when the EMI was typed by the user rather than derived from
  /// principal/rate/tenure. Lets the edit sheet offer "reset to computed EMI".
  bool customEmi;

  int? tenureMonths;

  /// Disbursal / tracking start date. Schedules and due dates are anchored
  /// here, so editing it re-anchors the payoff plan.
  DateTime startDate;
  List<LoanPayment> payments;

  double get repaidRatio =>
      original <= 0 ? 0 : (1 - outstanding / original).clamp(0, 1);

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
  );
}

@immutable
class AmortizationEntry {
  const AmortizationEntry({
    required this.month,
    required this.date,
    required this.interest,
    required this.principal,
    required this.balance,
  });

  final int month;
  final DateTime date;
  final double interest;
  final double principal;
  final double balance;
}

@immutable
class AmortizationResult {
  const AmortizationResult({
    required this.months,
    required this.interest,
    required this.entries,
    this.sustainable = true,
  });

  final int months;
  final double interest;
  final List<AmortizationEntry> entries;

  /// False when the EMI does not even cover the monthly interest, i.e. the
  /// balance would grow instead of shrinking. The UI surfaces this as a
  /// warning instead of showing a fake payoff date.
  final bool sustainable;

  int get years => months ~/ 12;

  double get totalPaid =>
      entries.fold(0, (sum, e) => sum + e.interest + e.principal);
}
