import '../models/subscription.dart';

abstract interface class ISubscriptionRepository {
  /// [price] is the amount for one [frequency] period (monthly by default),
  /// and [renewalDate] is the actual next charge date. [renewsInDays] is
  /// ignored when [renewalDate] is given.
  Future<void> addSubscription({
    required String name,
    required double price,
    required int renewsInDays,
    String category = 'Entertainment',
    String? note,
    String? accountId,
    RecurringFrequency frequency = RecurringFrequency.monthly,
    DateTime? renewalDate,
  });

  /// Saves name, price, category, note, renewal date, frequency and
  /// active/paused state in one go. The backing recurring rule follows.
  Future<void> updateSubscription(Subscription subscription);

  /// Pauses or resumes both the subscription and its recurring rule.
  Future<void> toggleSubscription(String subscriptionId);

  Future<void> removeSubscription(String subscriptionId);

  Future<void> addRecurring({
    required String name,
    required double amount,
    required RecurringFrequency frequency,
    required bool isIncome,
    String category = 'Bills',
    DateTime? startDate,
    String? accountId,
    String? note,
  });

  Future<void> updateRecurring(RecurringTransaction recurring);

  Future<void> removeRecurring(String recurringId);
}
