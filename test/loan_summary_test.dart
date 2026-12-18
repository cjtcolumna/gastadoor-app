import 'package:flutter_test/flutter_test.dart';
import 'package:gastadoor/features/loans/domain/loan.dart';
import 'package:gastadoor/features/loans/domain/loan_summary.dart';

Loan loan(
  String id,
  String person,
  int cents, {
  DateTime? lentOn,
  DateTime? dueOn,
  LoanDirection direction = LoanDirection.lent,
}) => Loan(
  id: id,
  userId: 'u',
  direction: direction,
  person: person,
  amountCents: cents,
  lentOn: lentOn ?? DateTime(2026, 10, 1),
  dueOn: dueOn,
);

LoanPayment pay(String loanId, int cents) => LoanPayment(
  id: 'p$loanId$cents',
  userId: 'u',
  loanId: loanId,
  amountCents: cents,
  paidOn: DateTime(2026, 10, 10),
);

void main() {
  final today = DateTime(2026, 11, 1);

  group('remaining and paid', () {
    test('nothing paid: everything is still owed', () {
      final l = LoanWithPayments(loan('a', 'Mark', 1000000), const []);
      expect(l.paidCents, 0);
      expect(l.remainingCents, 1000000);
      expect(l.isPaid, isFalse);
    });

    test('repayments add up and lower what is owed', () {
      final l = LoanWithPayments(loan('a', 'Mark', 1000000), [
        pay('a', 250000),
        pay('a', 150000),
      ]);
      expect(l.paidCents, 400000);
      expect(l.remainingCents, 600000);
    });

    test('paying it all back settles it', () {
      final l = LoanWithPayments(loan('a', 'Mark', 500000), [pay('a', 500000)]);
      expect(l.remainingCents, 0);
      expect(l.isPaid, isTrue);
    });
  });

  group('status', () {
    test('not paid yet', () {
      final l = LoanWithPayments(loan('a', 'Mark', 1000), const []);
      expect(l.statusOn(today), LoanStatus.outstanding);
    });

    test('partly paid', () {
      final l = LoanWithPayments(loan('a', 'Mark', 1000), [pay('a', 100)]);
      expect(l.statusOn(today), LoanStatus.partlyPaid);
    });

    test('paid wins even when the due date has passed', () {
      final l = LoanWithPayments(
        loan('a', 'Mark', 1000, dueOn: DateTime(2026, 10, 5)),
        [pay('a', 1000)],
      );
      expect(l.statusOn(today), LoanStatus.paid);
    });

    test('overdue once the due day has passed, but not on the due day', () {
      final l = LoanWithPayments(
        loan('a', 'Mark', 1000, dueOn: DateTime(2026, 11, 1)),
        const [],
      );
      expect(l.statusOn(DateTime(2026, 11, 1)), LoanStatus.outstanding);
      expect(l.statusOn(DateTime(2026, 11, 2)), LoanStatus.overdue);
    });

    test('a partly paid loan can still be overdue', () {
      final l = LoanWithPayments(
        loan('a', 'Mark', 1000, dueOn: DateTime(2026, 10, 20)),
        [pay('a', 100)],
      );
      expect(l.statusOn(today), LoanStatus.overdue);
    });
  });

  group('overdue count', () {
    test('counts only loans past their due date and not paid back', () {
      final loans = [
        LoanWithPayments(
          loan('a', 'Mark', 1000, dueOn: DateTime(2026, 10, 5)),
          const [],
        ), // overdue
        LoanWithPayments(loan('b', 'Ana', 1000, dueOn: DateTime(2026, 10, 5)), [
          pay('b', 1000),
        ]), // paid back, so not overdue
        LoanWithPayments(
          loan('c', 'Leo', 1000, dueOn: DateTime(2026, 11, 20)),
          const [],
        ), // not due yet
        LoanWithPayments(loan('d', 'Zed', 1000), const []), // no due date
        LoanWithPayments(
          loan('e', 'Kim', 1000, dueOn: DateTime(2026, 10, 20)),
          [pay('e', 100)],
        ), // partly paid but still overdue
      ];
      expect(overdueCount(loans, LoanDirection.lent, today: today), 2);
    });

    test('is 0 for no loans', () {
      expect(overdueCount(const [], LoanDirection.lent, today: today), 0);
    });
  });

  group('status words', () {
    LoanWithPayments make(DateTime? due, [List<LoanPayment> p = const []]) =>
        LoanWithPayments(loan('a', 'Mark', 1000, dueOn: due), p);

    test('each status has a label for its pill', () {
      expect(statusLabel(make(null).statusOn(today)), 'Not paid yet');
      expect(
        statusLabel(make(null, [pay('a', 100)]).statusOn(today)),
        'Partly paid',
      );
      expect(
        statusLabel(make(DateTime(2026, 10, 5)).statusOn(today)),
        'Overdue',
      );
      expect(
        statusLabel(make(null, [pay('a', 1000)]).statusOn(today)),
        'Paid back',
      );
    });

    test('the due date note: upcoming, passed, none, or paid', () {
      expect(dueNote(make(null), today: today), isNull);
      expect(
        dueNote(make(DateTime(2026, 11, 20)), today: today),
        'Due Nov 20, 2026',
      );
      expect(
        dueNote(make(DateTime(2026, 11, 20), [pay('a', 100)]), today: today),
        'Due Nov 20, 2026',
      );
      expect(
        dueNote(make(DateTime(2026, 10, 5)), today: today),
        'was due Oct 5, 2026',
      );
      // Once it is paid back, the due date no longer matters.
      expect(
        dueNote(make(DateTime(2026, 10, 5), [pay('a', 1000)]), today: today),
        isNull,
      );
    });
  });

  group('totals and grouping', () {
    final mark1 = LoanWithPayments(loan('a', 'Mark', 1000000), [
      pay('a', 400000),
    ]);
    final mark2 = LoanWithPayments(
      loan('b', ' mark ', 200000, lentOn: DateTime(2026, 10, 20)),
      const [],
    );
    final ana = LoanWithPayments(loan('c', 'Ana', 300000), [pay('c', 300000)]);
    final joy = LoanWithPayments(loan('d', 'Joy', 900000), const []);

    test('the total owed adds up what is left on every loan', () {
      expect(
        totalRemainingCents([mark1, mark2, ana, joy], LoanDirection.lent),
        600000 + 200000 + 900000,
      );
      expect(totalRemainingCents(const [], LoanDirection.lent), 0);
    });

    test('the same person is grouped, ignoring case and spaces', () {
      final groups = groupByPerson([mark1, mark2], LoanDirection.lent);
      expect(groups, hasLength(1));
      expect(groups.single.person, 'Mark');
      expect(groups.single.owedCents, 800000);
    });

    test('newest loan first inside a person', () {
      final loans = groupByPerson([
        mark1,
        mark2,
      ], LoanDirection.lent).single.loans;
      expect(loans.map((l) => l.loan.id), ['b', 'a']);
    });

    test('who owes most comes first, and settled people go last', () {
      final groups = groupByPerson([
        ana,
        mark1,
        mark2,
        joy,
      ], LoanDirection.lent);
      expect(groups.map((g) => g.person), ['Joy', 'Mark', 'Ana']);
      expect(groups.last.settled, isTrue);
    });
  });

  group("one person's loans", () {
    final partly = LoanWithPayments(loan('a', 'Mark', 1000000), [
      pay('a', 400000),
    ]);
    final paidBack = LoanWithPayments(
      loan('b', 'mark ', 200000, lentOn: DateTime(2026, 10, 5)),
      [pay('b', 200000)],
    );
    final pastDue = LoanWithPayments(
      loan(
        'c',
        'MARK',
        50000,
        lentOn: DateTime(2026, 10, 20),
        dueOn: DateTime(2026, 10, 25),
      ),
      const [],
    );
    final mark = groupByPerson([
      partly,
      paidBack,
      pastDue,
    ], LoanDirection.lent).single;

    test('personKey ignores case and spaces', () {
      expect(personKey(' Mark '), 'mark');
      expect(personKey('MARK'), personKey('mark'));
      expect(personKey('Mark Lee'), isNot(personKey('Mark')));
    });

    test('a group has one key, however the name was typed', () {
      expect(mark.loans, hasLength(3));
      expect(mark.key, 'mark');
    });

    test('unpaid and paid back are split, newest first', () {
      expect(mark.unpaid.map((l) => l.loan.id), ['c', 'a']);
      expect(mark.paid.map((l) => l.loan.id), ['b']);
    });

    test('overdue loans are counted, but not on the due day', () {
      expect(mark.overdueCount(today: today), 1);
      expect(mark.overdueCount(today: DateTime(2026, 10, 25)), 0);
    });

    test('a loan paid back after its due date is not overdue', () {
      final settled = PersonLoans('Mark', [
        LoanWithPayments(
          loan('d', 'Mark', 100000, dueOn: DateTime(2026, 10, 5)),
          [pay('d', 100000)],
        ),
      ]);
      expect(settled.overdueCount(today: today), 0);
      expect(settled.unpaid, isEmpty);
    });

    test('the count line says how many loans, and how many are late', () {
      expect(loanCountLine(1, 0), '1 loan');
      expect(loanCountLine(12, 0), '12 loans');
      expect(loanCountLine(1, 1), '1 loan · 1 overdue');
      expect(loanCountLine(12, 2), '12 loans · 2 overdue');
    });
  });

  group('lent and borrowed never mix', () {
    final past = DateTime(2026, 10, 5);
    // Mark owes you ₱10.00, and you owe Mark ₱3.00 (₱4.00 minus ₱1.00 paid).
    final markOwesYou = LoanWithPayments(
      loan('a', 'Mark', 1000, dueOn: past),
      const [],
    );
    final youOweMark = LoanWithPayments(
      loan('b', 'mark', 400, dueOn: past, direction: LoanDirection.borrowed),
      [pay('b', 100)],
    );
    final youOweBank = LoanWithPayments(
      loan('c', 'Bank', 5000, direction: LoanDirection.borrowed),
      const [],
    );
    final all = [markOwesYou, youOweMark, youOweBank];

    test('loansIn keeps only one direction', () {
      expect(loansIn(all, LoanDirection.lent).map((l) => l.loan.id), ['a']);
      expect(loansIn(all, LoanDirection.borrowed).map((l) => l.loan.id), [
        'b',
        'c',
      ]);
    });

    test('each direction has its own total', () {
      expect(totalRemainingCents(all, LoanDirection.lent), 1000);
      expect(totalRemainingCents(all, LoanDirection.borrowed), 300 + 5000);
    });

    test('each direction counts its own overdue loans', () {
      expect(overdueCount(all, LoanDirection.lent, today: today), 1);
      expect(overdueCount(all, LoanDirection.borrowed, today: today), 1);
    });

    test('the same name on both sides is not netted off', () {
      final theirs = groupByPerson(all, LoanDirection.lent);
      expect(theirs.map((g) => (g.person, g.owedCents)), [('Mark', 1000)]);

      final yours = groupByPerson(all, LoanDirection.borrowed);
      expect(yours.map((g) => (g.person, g.owedCents)), [
        ('Bank', 5000),
        ('mark', 300),
      ]);
    });
  });

  group('reading a loan from the database', () {
    Map<String, dynamic> row([String? direction]) => {
      'id': 'a',
      'user_id': 'u',
      'direction': ?direction,
      'person': 'Mark',
      'amount_cents': 1000,
      'lent_on': '2026-10-01',
    };

    test('reads both directions', () {
      expect(Loan.fromJson(row('lent')).direction, LoanDirection.lent);
      expect(Loan.fromJson(row('borrowed')).direction, LoanDirection.borrowed);
    });

    test('a row with no direction counts as lent', () {
      expect(Loan.fromJson(row()).direction, LoanDirection.lent);
    });
  });
}
