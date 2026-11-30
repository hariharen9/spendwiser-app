import '../models/loan.dart';

abstract interface class ILoanRepository {
  /// Persists a fully constructed loan. Repositories assign the id when it is
  /// empty; the returned Loan carries the stored id ('' for Firestore, where
  /// the id arrives via the snapshot listener).
  Future<Loan> addLoan(Loan loan);

  Future<void> updateLoan(Loan loan);

  Future<void> removeLoan(String loanId);

  Future<void> recordLoanPayment({
    required String loanId,
    required double amount,
    required LoanPaymentType type,
    required DateTime date,
    required String accountId,

    /// Explicit interest portion. Null → computed as
    /// min(amount, outstanding × rate / 12) for EMIs and 0 for prepayments.
    double? interestOverride,
  });

  Future<void> deleteLoanPayment(String loanId, int paymentIndex);
}
