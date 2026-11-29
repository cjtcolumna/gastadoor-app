import 'package:freezed_annotation/freezed_annotation.dart';

part 'loan.freezed.dart';
part 'loan.g.dart';

/// Which way a loan goes. These names are saved in the database as they are
/// ('lent' and 'borrowed'), so renaming one needs a migration.
enum LoanDirection {
  /// You lent the money, so they owe you.
  lent,

  /// You borrowed the money, so you owe them.
  borrowed,
}

/// Money that has to be paid back: you lent it to someone, or you borrowed it
/// from them. Either way it is not spending or income.
@freezed
abstract class Loan with _$Loan {
  const factory Loan({
    required String id,
    required String userId,
    @Default(LoanDirection.lent) LoanDirection direction,

    /// The other person: who borrowed from you, or who you borrowed from.
    required String person,

    /// How much was lent or borrowed, in cents.
    required int amountCents,

    /// The day the money changed hands: the day you lent it, or borrowed it.
    required DateTime lentOn,

    /// When it should be paid back. Null = no due date.
    DateTime? dueOn,
    String? note,

    /// The account the money left (lent) or went into (borrowed). Null = no
    /// account was changed, for example for a loan made before you started
    /// tracking.
    String? accountId,
    DateTime? createdAt,
  }) = _Loan;

  factory Loan.fromJson(Map<String, dynamic> json) => _$LoanFromJson(json);
}

/// Money paid back toward a [Loan]: to you if you lent, by you if you
/// borrowed.
@freezed
abstract class LoanPayment with _$LoanPayment {
  const factory LoanPayment({
    required String id,
    required String userId,
    required String loanId,
    required int amountCents,
    required DateTime paidOn,
    String? note,

    /// The account the money went into (they paid you) or came from (you
    /// paid them). Null = no account was changed.
    String? accountId,
    DateTime? createdAt,
  }) = _LoanPayment;

  factory LoanPayment.fromJson(Map<String, dynamic> json) =>
      _$LoanPaymentFromJson(json);
}
