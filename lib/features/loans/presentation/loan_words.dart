import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../domain/loan.dart';

/// Everything the loan screens say or color differently for money you lent and
/// money you borrowed, in one place. Use it like `loan.direction.label`.
extension LoanWords on LoanDirection {
  String _pick(String ifLent, String ifBorrowed) => switch (this) {
    LoanDirection.lent => ifLent,
    LoanDirection.borrowed => ifBorrowed,
  };

  // ---- Which way the money moves, when an account is named --------------

  /// Lending takes money out of the account. Borrowing puts it in.
  bool get loanTakesMoney => this == LoanDirection.lent;

  /// Paying what you borrowed takes money out. Their repayment puts it in.
  bool get paymentTakesMoney => this == LoanDirection.borrowed;

  // ---- Colors and icons --------------------------------------------------

  /// Green for money owed to you, red for money you owe.
  Color color(AppColors colors) => switch (this) {
    LoanDirection.lent => colors.income,
    LoanDirection.borrowed => colors.expense,
  };

  /// The app's green for money owed to you, red for money you owe. Used for a
  /// person's name circle and total.
  Color accent(BuildContext context) => switch (this) {
    LoanDirection.lent => Theme.of(context).colorScheme.primary,
    LoanDirection.borrowed => context.appColors.expense,
  };

  /// The pale version of [color], for fills.
  Color softColor(AppColors colors) => switch (this) {
    LoanDirection.lent => colors.incomeSoft,
    LoanDirection.borrowed => colors.expenseSoft,
  };

  /// The same arrows as History: in for owed to you, out for what you owe.
  IconData get arrow => switch (this) {
    LoanDirection.lent => Icons.south_west_rounded,
    LoanDirection.borrowed => Icons.north_east_rounded,
  };

  // ---- The list and totals ----------------------------------------------

  String get label => _pick('Owed to you', 'You owe');

  String get addTooltip => _pick('Lend money', 'Add borrowed money');

  String get addButton => _pick('Lend money', 'I borrowed money');

  String get emptyMessage => _pick(
    'Lent money to a friend? Add it here to see who still owes you, and '
        'record each time they pay you back.',
    'Borrowed money? Add it here to see what you still owe, and record each '
        'payment.',
  );

  /// The line under a total. [people] still have money to be paid.
  String peopleLine(int people) {
    if (people == 0) {
      return _pick(
        'Nobody owes you right now',
        "You don't owe anyone right now",
      );
    }
    final count = '$people ${people == 1 ? 'person' : 'people'}';
    return _pick('From $count', 'To $count');
  }

  /// Next to a person's name.
  String personTotal(int cents) =>
      '${Money.format(cents)} ${_pick('owed', 'to pay')}';

  /// "Lent" or "Borrowed", written before a date.
  String get pastVerb => _pick('Lent', 'Borrowed');

  // ---- The new / edit loan form -----------------------------------------

  String get whoLabel => _pick('Who borrowed it?', 'Who did you borrow from?');

  String get amountLabel => _pick('Amount lent', 'Amount borrowed');

  String get dateLabel => _pick('Date lent', 'Date borrowed');

  String get dueTooEarly => _pick(
    "The due date can't be before the day you lent.",
    "The due date can't be before the day you borrowed.",
  );

  String get loanAccountTitle =>
      _pick('Take it from an account', 'Put it in an account');

  String get loanAccountOnHelp => _pick(
    'This amount leaves the account you pick.',
    'This amount is added to the account you pick.',
  );

  String get loanAccountOffHelp => _pick(
    'No account changes. Use this for money you lent before you started '
        'tracking, when your balance already left it out.',
    "No account changes, but you still owe it. Use this if your balance "
        "already counts the money, or it didn't go into your accounts.",
  );

  /// The big button: "Lend", then "Lend ₱500.00 to Mark" (or "Borrow
  /// ₱500.00 from Mark") once there is an amount and a name.
  String loanButton(int? cents, String name) {
    final verb = _pick('Lend', 'Borrow');
    if (cents == null || cents <= 0) return verb;
    final amount = Money.format(cents);
    if (name.isEmpty) return '$verb $amount';
    return '$verb $amount ${_pick('to', 'from')} $name';
  }

  // ---- The payment form --------------------------------------------------

  /// The form's title, and the button that opens it.
  String get paymentTitle => _pick('Record repayment', 'Record payment');

  String stillOwes(String person, int cents) => _pick(
    '$person still owes ${Money.format(cents)}',
    'You still owe $person ${Money.format(cents)}',
  );

  String get paymentAccountTitle =>
      _pick('Put it in an account', 'Pay from an account');

  String get paymentAccountOnHelp => _pick(
    'This amount is added to the account you pick.',
    'This amount leaves the account you pick.',
  );

  String get paymentAccountOffHelp => _pick(
    'No account changes. Use this if the money was already counted, or it '
        'did not go into any of your accounts.',
    'No account changes. Use this if the money was already counted, or it '
        'did not come out of any of your accounts.',
  );

  /// The big button: what will be recorded, once there is an amount.
  String paymentButton(int? cents, String person) {
    if (cents == null || cents <= 0) {
      return _pick('Save repayment', 'Save payment');
    }
    final amount = Money.format(cents);
    return _pick('Record $amount from $person', 'Pay $amount to $person');
  }

  // ---- One loan's page ---------------------------------------------------

  String get stillOwedTitle => _pick('Still owed', 'You still owe');

  String get paidTitle => _pick('Paid back in full', 'Paid off');

  String progress(int paidCents, int totalCents) =>
      '${Money.format(paidCents)} ${_pick('paid back', 'paid')} of '
      '${Money.format(totalCents)}';

  /// Written before the account name of the loan itself.
  String get loanAccountPrefix => _pick('Taken from', 'Added to');

  /// Written before the account name of a payment.
  String get paymentAccountPrefix => _pick('Added to', 'Paid from');

  String get paymentsHeading => _pick('Repayments', 'Payments');

  String get noPayments =>
      _pick('Nothing paid back yet.', "You haven't paid anything yet.");

  String get deleteLoanMessage =>
      'This removes the loan and all its ${_pick('repayments', 'payments')}. '
      'Money it took from or added to your accounts is undone.';

  String get deletePaymentTooltip =>
      _pick('Delete repayment', 'Delete payment');

  String get deletePaymentTitle =>
      _pick('Delete this repayment?', 'Delete this payment?');

  String deletePaymentMessage(int cents) => _pick(
    '${Money.format(cents)} will be owed again. If it was added to an '
        'account, it is taken back out.',
    'You will owe ${Money.format(cents)} again. If it came from an account, '
        'the money is put back.',
  );
}
