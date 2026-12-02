import '../models/loan.dart';

/// A request to record a payment. The split (interest vs principal) is
/// computed by the loan engine inside the repository, so every backend stores
/// exactly the same numbers and the balance can never drift.
class LoanPaymentRequest {
  const LoanPaymentRequest({
    required this.loanId,
    required this.amount,
    required this.date,
    this.kind = LoanPaymentKind.emi,
    required this.accountId,
    this.interestOverride,
    this.catchUpCount = 1,
  });

  final String loanId;
  final double amount;
  final DateTime date;
  final LoanPaymentKind kind;
  final String accountId;

  /// Explicit interest portion. Null lets the engine compute it (one month at
  /// the loan's rate, capped at the amount and the balance).
  final double? interestOverride;

  /// When > 1, the amount is split into that many EMIs, each recorded on its
  /// own due date (catch-up).
  final int catchUpCount;
}

/// The loan feature's persistence contract. Both the Firestore store and the
/// in-memory mock implement it with the same engine semantics.
abstract interface class ILoanRepository {
  /// Persists a fully constructed loan. Repositories assign the id when it is
  /// empty; the returned loan carries the stored id.
  Future<Loan> addLoan(Loan loan);

  /// Saves contract and details. Payments, balance and anchor are honoured
  /// exactly as supplied (callers use [LoanEngine.normalized]).
  Future<void> updateLoan(Loan loan);

  /// Deletes a loan. Its ledger payments are left to the caller.
  Future<void> removeLoan(String loanId);

  /// Records a payment and its ledger transaction, re-deriving the balance
  /// from the anchor. The returned loan reflects the new balance.
  Future<Loan> recordLoanPayment(LoanPaymentRequest request);

  /// Edits the payment at [index] (oldest first) and its ledger transaction.
  /// Changing the amount or date re-splits interest/principal.
  Future<Loan> editLoanPayment({
    required String loanId,
    required int index,
    required double amount,
    required DateTime date,
    required LoanPaymentKind kind,
    double? interestOverride,
    String? accountId,
  });

  /// Deletes the payment at [index] and its own ledger transaction, restoring
  /// exactly the principal it carried. Imported payments have no transaction.
  Future<Loan> deleteLoanPayment(String loanId, int index);

  /// Records the lender's balance as of [date] as the new anchor.
  Future<Loan> reconcileLoan({
    required String loanId,
    required double balance,
    required DateTime date,
  });

  /// Closes (paid off / settled) or re-opens a loan.
  Future<Loan> setLoanCompleted({
    required String loanId,
    required bool completed,
    DateTime? on,
  });
}
