import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// How the card face looks. Tapping a face flips it to the back.
enum CardLook {
  midnight('Midnight'),
  graphite('Graphite'),
  emerald('Emerald'),
  sunset('Sunset'),
  royal('Royal'),
  rose('Rose'),
  ocean('Ocean'),
  sand('Sand');

  const CardLook(this.label);
  final String label;

  List<Color> get gradient => switch (this) {
    CardLook.midnight => const [Color(0xFF161B3D), Color(0xFF05060F)],
    CardLook.graphite => const [Color(0xFF2A2A2E), Color(0xFF08080A)],
    CardLook.emerald => const [Color(0xFF0F3D3A), Color(0xFF05100F)],
    CardLook.sunset => const [Color(0xFF7A3B12), Color(0xFF1A0D05)],
    CardLook.royal => const [Color(0xFF3A1E6E), Color(0xFF0D0620)],
    CardLook.rose => const [Color(0xFF5B1D4A), Color(0xFF14060F)],
    CardLook.ocean => const [Color(0xFF123B5E), Color(0xFF040F1A)],
    CardLook.sand => const [Color(0xFF5A4A32), Color(0xFF1A140C)],
  };

  /// Light cards need dark text.
  bool get light => this == CardLook.sand;
}

/// Card network, shown on the front.
enum CardNetwork {
  visa('Visa', 'VISA'),
  mastercard('Mastercard', 'mastercard'),
  amex('Amex', 'AMEX'),
  rupay('RuPay', 'RuPay'),
  diners('Diners', 'DINERS'),
  other('Other', '');

  const CardNetwork(this.label, this.mark);
  final String label;
  final String mark;
}

/// What the little chip / emblem in the middle-left looks like.
enum CardEmblem {
  chip('Chip'),
  contactless('Contactless'),
  bank('Bank logo'),
  none('Minimal');

  const CardEmblem(this.label);
  final String label;
}

/// A saved gradient preset for the card face.
@immutable
class CardGradientPreset {
  const CardGradientPreset(this.name, this.top, this.bottom);
  final String name;
  final Color top;
  final Color bottom;

  bool matches(List<Color> gradient) =>
      gradient.length == 2 &&
      gradient[0].toARGB32() == top.toARGB32() &&
      gradient[1].toARGB32() == bottom.toARGB32();
}

const cardGradientPresets = <CardGradientPreset>[
  CardGradientPreset('Forest', Color(0xFF0F3D3A), Color(0xFF05100F)),
  CardGradientPreset('Ink', Color(0xFF1B1B2F), Color(0xFF0A0A12)),
  CardGradientPreset('Maroon', Color(0xFF7A1F35), Color(0xFF22000A)),
  CardGradientPreset('Copper', Color(0xFF8A5A2B), Color(0xFF1F120A)),
  CardGradientPreset('Violet', Color(0xFF4B2A8A), Color(0xFF12061F)),
  CardGradientPreset('Ocean', Color(0xFF1560A6), Color(0xFF03141F)),
  CardGradientPreset('Graphite', Color(0xFF3A3A3F), Color(0xFF111113)),
  CardGradientPreset('Mint', Color(0xFF1E6B52), Color(0xFF04261B)),
];

enum StatementStatus {
  paid('Paid'),
  due('Due'),
  overdue('Overdue'),
  nil('No spends');

  const StatementStatus(this.label);
  final String label;

  Color color(SpendColors c) => switch (this) {
    StatementStatus.paid => c.ac,
    StatementStatus.due => const Color(0xFFFFD23F),
    StatementStatus.overdue => c.co,
    StatementStatus.nil => c.mu,
  };
}

@immutable
class CardStatement {
  const CardStatement({
    required this.index,
    required this.start,
    required this.end,
    required this.dueDate,
    required this.amount,
    required this.paid,
    required this.remaining,
    required this.status,
  });

  final int index;
  final DateTime start;
  final DateTime end;
  final DateTime dueDate;
  final double amount;
  final double paid;
  final double remaining;
  final StatementStatus status;

  double get paidRatio => amount <= 0 ? 0 : (paid / amount).clamp(0, 1);

  Map<String, dynamic> toJson() => {
    'index': index,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'dueDate': dueDate.toIso8601String(),
    'amount': amount,
    'paid': paid,
    'remaining': remaining,
    'status': status.name,
  };

  factory CardStatement.fromJson(Map<String, dynamic> j) => CardStatement(
    index: (j['index'] as num? ?? 0).toInt(),
    start: DateTime.parse(j['start'] as String),
    end: DateTime.parse(j['end'] as String),
    dueDate: DateTime.parse(j['dueDate'] as String),
    amount: (j['amount'] as num? ?? 0).toDouble(),
    paid: (j['paid'] as num? ?? 0).toDouble(),
    remaining: (j['remaining'] as num? ?? 0).toDouble(),
    status: StatementStatus.values.firstWhere(
      (e) => e.name == j['status'],
      orElse: () => StatementStatus.nil,
    ),
  );
}

@immutable
class CardCycle {
  const CardCycle({
    required this.start,
    required this.end,
    required this.amount,
    required this.daysLeft,
  });

  final DateTime start;
  final DateTime end;
  final double amount;
  final int daysLeft;

  Map<String, dynamic> toJson() => {
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'amount': amount,
    'daysLeft': daysLeft,
  };

  factory CardCycle.fromJson(Map<String, dynamic> j) => CardCycle(
    start: DateTime.parse(j['start'] as String),
    end: DateTime.parse(j['end'] as String),
    amount: (j['amount'] as num? ?? 0).toDouble(),
    daysLeft: (j['daysLeft'] as num? ?? 0).toInt(),
  );
}

@immutable
class CardPayment {
  const CardPayment({
    required this.date,
    required this.amount,
    required this.accountId,
    this.statementEnd,
  });

  final DateTime date;
  final double amount;
  final String accountId;
  final DateTime? statementEnd;

  Map<String, dynamic> toJson() => {
    'date': date.toIso8601String(),
    'amount': amount,
    'accountId': accountId,
    'statementEnd': statementEnd?.toIso8601String(),
  };

  factory CardPayment.fromJson(Map<String, dynamic> j) => CardPayment(
    date: DateTime.parse(j['date'] as String),
    amount: (j['amount'] as num? ?? 0).toDouble(),
    accountId: j['accountId'] as String? ?? '',
    statementEnd: j['statementEnd'] == null
        ? null
        : DateTime.parse(j['statementEnd'] as String),
  );
}

@immutable
class CardDue {
  const CardDue({
    required this.amount,
    required this.days,
    required this.status,
    required this.dueDate,
  });

  final double amount;
  final int days;
  final StatementStatus status;
  final DateTime dueDate;

  Map<String, dynamic> toJson() => {
    'amount': amount,
    'days': days,
    'status': status.name,
    'dueDate': dueDate.toIso8601String(),
  };

  factory CardDue.fromJson(Map<String, dynamic> j) => CardDue(
    amount: (j['amount'] as num? ?? 0).toDouble(),
    days: (j['days'] as num? ?? 0).toInt(),
    status: StatementStatus.values.firstWhere(
      (e) => e.name == j['status'],
      orElse: () => StatementStatus.due,
    ),
    dueDate: DateTime.parse(j['dueDate'] as String),
  );
}

class CreditCard {
  CreditCard({
    required this.id,
    required this.name,
    this.cardHolder = '',
    required this.gradient,
    required this.last4,
    required this.limit,
    required this.statementDay,
    required this.dueDay,
    this.outstanding = 0,
    this.minimumDue = 0,
    this.rewardPoints = 0,
    this.onlinePayments = true,
    this.international = false,
    this.tapToPay = true,
    this.frozen = false,
    this.payments = const <CardPayment>[],
    this.statements = const <CardStatement>[],
    this.openCycle,
    this.due,
    this.dueLabel = '—',
    this.cycleLeftDays = 0,
    this.openingOutstanding = 0,
    this.rewardRate = 0,
    this.openingDate,
    this.network = CardNetwork.visa,
    this.emblem = CardEmblem.chip,
    this.expiry = '09/29',
    this.cvv = '•••',
    this.art = '',
    this.artOpacity = 0.28,
    this.monochromeText = false,
    this.backgroundImagePath,
  });

  final String id;
  final String name;
  final String cardHolder;
  final List<Color> gradient;
  final String last4;
  final double limit;
  final int statementDay;
  final int dueDay;

  double outstanding;
  double minimumDue;
  int rewardPoints;
  bool onlinePayments;
  bool international;
  bool tapToPay;
  bool frozen;
  List<CardPayment> payments;
  List<CardStatement> statements;
  CardCycle? openCycle;
  CardDue? due;
  String dueLabel;
  int cycleLeftDays;

  /// Balance carried over when the card started being tracked (the anchor).
  /// The live balance is this plus charges minus payments.
  final double openingOutstanding;

  /// Reward points earned per ₹1,000 spent. 0 hides the reward line.
  final int rewardRate;

  /// When tracking started (charges before this are not counted towards the
  /// balance, because [openingOutstanding] already includes them).
  final DateTime? openingDate;

  /// How the card face is drawn.
  final CardNetwork network;
  final CardEmblem emblem;

  /// "MM/YY" shown on the front. Free text so users can match the real card.
  final String expiry;

  /// Three digits shown on the back when flipped. Hidden behind dots when the
  /// app's balance-hiding setting is on.
  final String cvv;

  /// A decorative symbol on the face (e.g. ✈, 🐯, 🏦). Empty for none.
  final String art;
  final double artOpacity;

  /// Render the card name/labels in a single neutral tone instead of white.
  final bool monochromeText;

  /// Optional photo used as the card's background (stored locally).
  final String? backgroundImagePath;

  double get available => (limit - outstanding).clamp(0, limit);
  double get utilisation =>
      limit <= 0 ? 0 : (outstanding / limit * 100).clamp(0, 100);
  bool get hasDue => due != null && due!.amount > 0;

  String get firstName => name.split(' ').first;

  CreditCard copyWith({
    String? name,
    String? cardHolder,
    String? last4,
    double? limit,
    int? statementDay,
    int? dueDay,
    double? outstanding,
    double? minimumDue,
    int? rewardPoints,
    bool? onlinePayments,
    bool? international,
    bool? tapToPay,
    bool? frozen,
    List<CardPayment>? payments,
    List<CardStatement>? statements,
    CardCycle? openCycle,
    CardDue? due,
    String? dueLabel,
    int? cycleLeftDays,
    double? openingOutstanding,
    int? rewardRate,
    DateTime? openingDate,
    List<Color>? gradient,
    CardNetwork? network,
    CardEmblem? emblem,
    String? expiry,
    String? cvv,
    String? art,
    double? artOpacity,
    bool? monochromeText,
    bool clearBackgroundImage = false,
    String? backgroundImagePath,
  }) {
    return CreditCard(
      id: id,
      name: name ?? this.name,
      cardHolder: cardHolder ?? this.cardHolder,
      gradient: gradient ?? this.gradient,
      last4: last4 ?? this.last4,
      limit: limit ?? this.limit,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      outstanding: outstanding ?? this.outstanding,
      minimumDue: minimumDue ?? this.minimumDue,
      rewardPoints: rewardPoints ?? this.rewardPoints,
      onlinePayments: onlinePayments ?? this.onlinePayments,
      international: international ?? this.international,
      tapToPay: tapToPay ?? this.tapToPay,
      frozen: frozen ?? this.frozen,
      payments: payments ?? this.payments,
      statements: statements ?? this.statements,
      openCycle: openCycle ?? this.openCycle,
      due: due ?? this.due,
      dueLabel: dueLabel ?? this.dueLabel,
      cycleLeftDays: cycleLeftDays ?? this.cycleLeftDays,
      openingOutstanding: openingOutstanding ?? this.openingOutstanding,
      rewardRate: rewardRate ?? this.rewardRate,
      openingDate: openingDate ?? this.openingDate,
      network: network ?? this.network,
      emblem: emblem ?? this.emblem,
      expiry: expiry ?? this.expiry,
      cvv: cvv ?? this.cvv,
      art: art ?? this.art,
      artOpacity: artOpacity ?? this.artOpacity,
      monochromeText: monochromeText ?? this.monochromeText,
      backgroundImagePath: clearBackgroundImage
          ? null
          : (backgroundImagePath ?? this.backgroundImagePath),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'cardHolder': cardHolder,
    'gradient': gradient.map((c) => c.toARGB32()).toList(),
    'last4': last4,
    'limit': limit,
    'statementDay': statementDay,
    'dueDay': dueDay,
    'outstanding': outstanding,
    'minimumDue': minimumDue,
    'rewardPoints': rewardPoints,
    'onlinePayments': onlinePayments,
    'international': international,
    'tapToPay': tapToPay,
    'frozen': frozen,
    'payments': payments.map((e) => e.toJson()).toList(),
    'statements': statements.map((e) => e.toJson()).toList(),
    'openCycle': openCycle?.toJson(),
    'due': due?.toJson(),
    'dueLabel': dueLabel,
    'cycleLeftDays': cycleLeftDays,
    'openingOutstanding': openingOutstanding,
    'rewardRate': rewardRate,
    'openingDate': openingDate?.toIso8601String(),
    'network': network.name,
    'emblem': emblem.name,
    'expiry': expiry,
    'cvv': cvv,
    'art': art,
    'artOpacity': artOpacity,
    'monochromeText': monochromeText,
    'backgroundImagePath': backgroundImagePath,
  };

  factory CreditCard.fromJson(Map<String, dynamic> j) {
    final card = CreditCard(
      id: j['id'] as String,
      name: j['name'] as String,
      cardHolder: j['cardHolder'] as String? ?? '',
      gradient: ((j['gradient'] as List?) ?? [])
          .map((e) => Color((e as num).toInt()))
          .toList(),
      last4: j['last4'] as String? ?? '',
      limit: (j['limit'] as num? ?? 0).toDouble(),
      statementDay: (j['statementDay'] as num? ?? 1).toInt(),
      dueDay: (j['dueDay'] as num? ?? 1).toInt(),
      outstanding: (j['outstanding'] as num? ?? 0).toDouble(),
      minimumDue: (j['minimumDue'] as num? ?? 0).toDouble(),
      rewardPoints: (j['rewardPoints'] as num? ?? 0).toInt(),
      onlinePayments: j['onlinePayments'] as bool? ?? true,
      international: j['international'] as bool? ?? false,
      tapToPay: j['tapToPay'] as bool? ?? true,
      frozen: j['frozen'] as bool? ?? false,
      payments: ((j['payments'] as List?) ?? [])
          .map((e) => CardPayment.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      statements: ((j['statements'] as List?) ?? [])
          .map(
            (e) => CardStatement.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      openCycle: j['openCycle'] == null
          ? null
          : CardCycle.fromJson(
              Map<String, dynamic>.from(j['openCycle'] as Map),
            ),
      due: j['due'] == null
          ? null
          : CardDue.fromJson(Map<String, dynamic>.from(j['due'] as Map)),
      dueLabel: j['dueLabel'] as String? ?? '—',
      cycleLeftDays: (j['cycleLeftDays'] as num? ?? 0).toInt(),
      openingOutstanding: (j['openingOutstanding'] as num? ?? 0).toDouble(),
      rewardRate: (j['rewardRate'] as num? ?? 0).toInt(),
      openingDate: j['openingDate'] == null
          ? null
          : DateTime.tryParse('${j['openingDate']}'),
      network: CardNetwork.values.firstWhere(
        (e) => e.name == j['network'],
        orElse: () => CardNetwork.visa,
      ),
      emblem: CardEmblem.values.firstWhere(
        (e) => e.name == j['emblem'],
        orElse: () => CardEmblem.chip,
      ),
      expiry: j['expiry'] as String? ?? '09/29',
      cvv: j['cvv'] as String? ?? '•••',
      art: j['art'] as String? ?? '',
      artOpacity: (j['artOpacity'] as num? ?? 0.28).toDouble(),
      monochromeText: j['monochromeText'] as bool? ?? false,
      backgroundImagePath: j['backgroundImagePath'] as String?,
    );
    return card;
  }

  static const iciciGradient = [Color(0xFF7A3B12), Color(0xFF1A0D05)];
  static const axisGradient = [Color(0xFF5B1D4A), Color(0xFF14060F)];
  static const newCardGradient = [Color(0xFF0F3D3A), Color(0xFF05100F)];

  static CreditCard seededIcici() => CreditCard(
    id: 'card-icici',
    name: 'ICICI Amazon Pay',
    gradient: iciciGradient,
    last4: '7702',
    limit: 80000,
    statementDay: 22,
    dueDay: 12,
  );

  static CreditCard seededAxis() => CreditCard(
    id: 'card-axis',
    name: 'Axis Neo',
    gradient: axisGradient,
    last4: '1190',
    limit: 40000,
    statementDay: 5,
    dueDay: 23,
    international: true,
  );
}
