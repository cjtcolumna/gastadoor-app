import '../../../core/utils/dates.dart';
import 'loan.dart';

enum LoanStatus { outstanding, partlyPaid, paid, overdue }

/// A [Loan] together with its repayments, and the numbers worked out from
/// them. Nothing here is stored: it is all calculated, so it can't drift out
/// of sync with the payments.
class LoanWithPayments {
  const LoanWithPayments(this.loan, this.payments);

  final Loan loan;
  final List<LoanPayment> payments;

  int get paidCents => payments.fold(0, (sum, p) => sum + p.amountCents);

  /// What is still to be paid back. Never below zero.
  int get remainingCents {
    final left = loan.amountCents - paidCents;
    return left < 0 ? 0 : left;
  }

  bool get isPaid => remainingCents == 0;

  /// [today] can be passed in so tests don't depend on the real clock.
  LoanStatus statusOn(DateTime today) {
    if (isPaid) return LoanStatus.paid;
    final due = loan.dueOn;
    if (due != null && dateOnly(due).isBefore(dateOnly(today))) {
      return LoanStatus.overdue;
    }
    return paidCents > 0 ? LoanStatus.partlyPaid : LoanStatus.outstanding;
  }
}

/// What makes two names the same person: "Mark" and "mark " match. Used to
/// group loans, and in the address of a person's page.
String personKey(String name) => name.trim().toLowerCase();

/// All the loans going one way between you and one person.
class PersonLoans {
  const PersonLoans(this.person, this.loans);

  /// The name as first typed.
  final String person;
  final List<LoanWithPayments> loans;

  /// The same for "Mark" and "mark ". See [personKey].
  String get key => personKey(person);

  int get owedCents => loans.fold(0, (sum, l) => sum + l.remainingCents);

  /// True when every one of these loans is paid back.
  bool get settled => owedCents == 0;

  /// The loans that still have money to be paid, in the same order as [loans].
  List<LoanWithPayments> get unpaid => [
    for (final l in loans)
      if (!l.isPaid) l,
  ];

  /// The loans that are paid back, in the same order as [loans].
  List<LoanWithPayments> get paid => [
    for (final l in loans)
      if (l.isPaid) l,
  ];

  /// How many of these loans are overdue.
  /// [today] can be passed in so tests don't depend on the real clock.
  int overdueCount({DateTime? today}) {
    final now = today ?? DateTime.now();
    return loans.where((l) => l.statusOn(now) == LoanStatus.overdue).length;
  }
}

// Money owed to you and money you owe must never be added together, so each
// function below that works on a list asks which direction you mean.

/// Only the loans that go one way.
List<LoanWithPayments> loansIn(
  List<LoanWithPayments> loans,
  LoanDirection direction,
) => loans.where((l) => l.loan.direction == direction).toList();

/// What is still to be paid back, in cents: owed to you (lent), or by you
/// (borrowed).
int totalRemainingCents(
  List<LoanWithPayments> loans,
  LoanDirection direction,
) => loansIn(loans, direction).fold(0, (sum, l) => sum + l.remainingCents);

/// How many loans are overdue: past their due date and not paid back yet.
/// [today] can be passed in so tests don't depend on the real clock.
int overdueCount(
  List<LoanWithPayments> loans,
  LoanDirection direction, {
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  return loansIn(
    loans,
    direction,
  ).where((l) => l.statusOn(now) == LoanStatus.overdue).length;
}

/// Groups loans by the other person ("Mark" and "mark " are the same one).
/// People with money still to be paid come first, the largest amount on top;
/// those who are all paid up come last.
List<PersonLoans> groupByPerson(
  List<LoanWithPayments> loans,
  LoanDirection direction,
) {
  final byKey = <String, List<LoanWithPayments>>{};
  for (final l in loansIn(loans, direction)) {
    byKey.putIfAbsent(personKey(l.loan.person), () => []).add(l);
  }
  final groups = [
    for (final list in byKey.values)
      PersonLoans(
        list.first.loan.person.trim(),
        // Newest loan first.
        [...list]..sort((a, b) => b.loan.lentOn.compareTo(a.loan.lentOn)),
      ),
  ];
  groups.sort((a, b) {
    if (a.settled != b.settled) return a.settled ? 1 : -1;
    final byOwed = b.owedCents.compareTo(a.owedCents);
    return byOwed != 0
        ? byOwed
        : a.person.toLowerCase().compareTo(b.person.toLowerCase());
  });
  return groups;
}

/// How many loans, for under a person's name: "1 loan", "12 loans", or
/// "12 loans · 2 overdue".
String loanCountLine(int count, int overdue) {
  final loans = '$count ${count == 1 ? 'loan' : 'loans'}';
  return overdue == 0 ? loans : '$loans · $overdue overdue';
}

/// The few words shown in a loan's colored pill.
String statusLabel(LoanStatus status) => switch (status) {
  LoanStatus.outstanding => 'Not paid yet',
  LoanStatus.partlyPaid => 'Partly paid',
  LoanStatus.paid => 'Paid back',
  LoanStatus.overdue => 'Overdue',
};

/// The due date in words, shown next to the pill: "Due Nov 5, 2026" or, once
/// it has passed, "was due Oct 5, 2026". Null when there is nothing to say
/// (no due date, or the loan is paid back).
/// [today] can be passed in so tests don't depend on the real clock.
String? dueNote(LoanWithPayments loan, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final due = loan.loan.dueOn;
  if (due == null) return null;
  return switch (loan.statusOn(now)) {
    LoanStatus.paid => null,
    LoanStatus.overdue => 'was due ${friendlyDate(due, today: now)}',
    _ => 'Due ${friendlyDate(due, today: now)}',
  };
}
