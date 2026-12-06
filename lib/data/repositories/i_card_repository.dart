import 'package:flutter/material.dart';

import '../models/credit_card.dart';

/// A request to record a payment to a card. The engine decides how much of it
/// settles which statement, and the repository writes both the card payment
/// and its funding transaction, so the two can never disagree.
class CardPaymentRequest {
  const CardPaymentRequest({
    required this.cardId,
    required this.amount,
    required this.accountId,
    this.date,
    this.toward,
  });

  final String cardId;
  final double amount;

  /// The bank account the money left from.
  final String accountId;

  /// Defaults to now.
  final DateTime? date;

  /// When set, this statement (by its end date) is paid first; any remainder
  /// spills over to older statements as usual.
  final DateTime? toward;
}

abstract interface class ICardRepository {
  Future<CreditCard> addCard({
    required String name,
    required double limit,
    required String last4,
    required int statementDay,
    required int dueDay,
    String cardHolder = '',
    double openingOutstanding = 0,
    int rewardRate = 0,
    List<Color>? gradient,
    CardNetwork network = CardNetwork.visa,
    CardEmblem emblem = CardEmblem.chip,
    String expiry = '09/29',
    String cvv = '•••',
    String art = '',
    bool monochromeText = false,
    String? backgroundImagePath,
  });

  Future<void> updateCard(CreditCard card);

  /// Removes the card. When [keepTransactions] is false its charges are
  /// deleted too; otherwise they are detached (no card) and kept.
  Future<void> removeCard(String cardId, {bool keepTransactions = true});

  /// Records a payment and its funding transaction. Returns the updated card.
  Future<CreditCard> payCardBill(CardPaymentRequest request);

  /// Edits a payment (by index, oldest first) and its funding transaction.
  Future<CreditCard> editCardPayment({
    required String cardId,
    required int index,
    required double amount,
    required DateTime date,
    required String accountId,
  });

  /// Deletes a payment and its funding transaction.
  Future<CreditCard> deleteCardPayment(String cardId, int index);
}
