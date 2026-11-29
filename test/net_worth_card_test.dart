import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastadoor/core/supabase/supabase_providers.dart';
import 'package:gastadoor/core/theme/app_theme.dart';
import 'package:gastadoor/features/accounts/data/accounts_provider.dart';
import 'package:gastadoor/features/accounts/domain/account.dart';
import 'package:gastadoor/features/home/data/net_worth_shown_provider.dart';
import 'package:gastadoor/features/home/presentation/net_worth_card.dart';
import 'package:gastadoor/features/loans/data/loans_provider.dart';
import 'package:gastadoor/features/loans/domain/loan.dart';
import 'package:gastadoor/features/loans/domain/loan_summary.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

const gotyme = Account(
  id: 'gotyme',
  userId: 'u',
  name: 'GoTyme',
  type: AccountType.bank,
);
const cash = Account(
  id: 'cash',
  userId: 'u',
  name: 'Cash',
  type: AccountType.cash,
);

class _Accounts extends AccountsNotifier {
  _Accounts(this.start);

  final List<Account> start;

  @override
  Future<List<Account>> build() async => start;
}

class _Loans extends LoansNotifier {
  _Loans(this.start);

  final List<LoanWithPayments> start;

  @override
  Future<List<LoanWithPayments>> build() async => start;
}

LoanWithPayments owed(
  String id,
  String person,
  int cents, {
  int paid = 0,
  DateTime? dueOn,
  LoanDirection direction = LoanDirection.lent,
}) => LoanWithPayments(
  Loan(
    id: id,
    userId: 'u',
    direction: direction,
    person: person,
    amountCents: cents,
    lentOn: DateTime(2026, 10, 1),
    dueOn: dueOn,
  ),
  [
    if (paid > 0)
      LoanPayment(
        id: 'p$id',
        userId: 'u',
        loanId: id,
        amountCents: paid,
        paidOn: DateTime(2026, 10, 10),
      ),
  ],
);

/// A loan YOU have to pay back.
LoanWithPayments borrowed(
  String id,
  String person,
  int cents, {
  int paid = 0,
  DateTime? dueOn,
}) => owed(
  id,
  person,
  cents,
  paid: paid,
  dueOn: dueOn,
  direction: LoanDirection.borrowed,
);

/// The green card at the top of Home: accounts, plus money owed to you, minus
/// money you owe.
void main() {
  // GoTyme ₱5,000.00 + Cash ₱100.00 = ₱5,100.00 in accounts.
  const balances = {'gotyme': 500000, 'cash': 10000};

  /// Shows the card. Amounts start hidden, so unless [reveal] is false the eye
  /// is tapped to show them.
  Future<void> pumpCard(
    WidgetTester tester, {
    List<LoanWithPayments> loans = const [],
    Map<String, int> accountBalances = balances,
    List<Account> accounts = const [gotyme, cash],
    double width = 390,
    bool reveal = true,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(child: NetWorthCard()),
          ),
        ),
        GoRoute(path: '/loans', builder: (_, _) => const Text('Loans page')),
        GoRoute(
          path: '/accounts',
          builder: (_, _) => const Text('Accounts page'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountsProvider.overrideWith(() => _Accounts(accounts)),
          accountBalancesProvider.overrideWith((ref) async => accountBalances),
          loansProvider.overrideWith(() => _Loans(loans)),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (reveal) {
      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();
    }
  }

  group('nobody owes you', () {
    testWidgets('looks like before: the total and how many accounts', (
      tester,
    ) async {
      await pumpCard(tester);
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('₱5,100.00'), findsOneWidget);
      expect(find.text('Across 2 accounts'), findsOneWidget);
      expect(find.text('Owed to you'), findsNothing);
      expect(find.text('Accounts'), findsNothing);
    });

    testWidgets('loans that are all paid back count as nothing owed', (
      tester,
    ) async {
      await pumpCard(tester, loans: [owed('a', 'Mark', 100000, paid: 100000)]);
      expect(find.text('₱5,100.00'), findsOneWidget);
      expect(find.text('Across 2 accounts'), findsOneWidget);
      expect(find.text('Owed to you'), findsNothing);
    });
  });

  group('someone owes you', () {
    testWidgets('net worth adds what you are owed, with both parts shown', (
      tester,
    ) async {
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Mark', 100000, paid: 25000), // ₱750.00 still owed
          owed('b', 'Ana', 50000), // ₱500.00
        ],
      );
      // ₱5,100.00 in accounts + ₱1,250.00 owed.
      expect(find.text('₱6,350.00'), findsOneWidget);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('₱5,100.00'), findsOneWidget);
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('₱1,250.00'), findsOneWidget);
      // The strip replaces the "Across 2 accounts" line.
      expect(find.text('Across 2 accounts'), findsNothing);
    });

    testWidgets('lending money does not make net worth drop', (tester) async {
      // Before: ₱6,000.00 in the accounts, nobody owes you.
      await pumpCard(
        tester,
        accountBalances: {'gotyme': 590000, 'cash': 10000},
      );
      expect(find.text('₱6,000.00'), findsOneWidget);

      // After lending ₱1,000.00 from GoTyme: the account is lower, but the
      // ₱1,000.00 owed to you is counted, so the total is the same.
      await tester.pumpWidget(const SizedBox());
      await pumpCard(
        tester,
        accountBalances: {'gotyme': 490000, 'cash': 10000},
        loans: [owed('a', 'Mark', 100000)],
      );
      expect(find.text('₱6,000.00'), findsOneWidget);
      expect(find.text('₱5,000.00'), findsOneWidget); // now in accounts
      expect(find.text('₱1,000.00'), findsOneWidget); // owed
    });

    testWidgets('a repayment moves money from "owed" to "in accounts"', (
      tester,
    ) async {
      // ₱400.00 of the ₱1,000.00 came back into Cash.
      await pumpCard(
        tester,
        accountBalances: {'gotyme': 490000, 'cash': 50000},
        loans: [owed('a', 'Mark', 100000, paid: 40000)],
      );
      expect(find.text('₱6,000.00'), findsOneWidget); // unchanged
      expect(find.text('₱5,400.00'), findsOneWidget);
      expect(find.text('₱600.00'), findsOneWidget);
    });

    testWidgets('with nobody owing you, one account says "Across 1 account"', (
      tester,
    ) async {
      await pumpCard(
        tester,
        accounts: const [gotyme],
        accountBalances: {'gotyme': 100000},
      );
      expect(find.text('Across 1 account'), findsOneWidget);
    });

    testWidgets('tapping "Owed to you" opens the Loans list', (tester) async {
      await pumpCard(tester, loans: [owed('a', 'Mark', 100000)]);
      await tester.tap(find.text('Owed to you'));
      await tester.pumpAndSettle();
      expect(find.text('Loans page'), findsOneWidget);
    });

    testWidgets('fits on a narrow phone, even with huge amounts', (
      tester,
    ) async {
      await pumpCard(
        tester,
        width: 320,
        accountBalances: {'gotyme': 987654321, 'cash': 123456789},
        loans: [
          owed(
            'a',
            'Mark',
            555555555,
            dueOn: DateTime(2020, 1, 1), // overdue, so the note shows too
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('1 overdue'), findsOneWidget);
    });
  });

  group('you owe someone', () {
    /// Which side the Loans page would open on.
    LoanDirection sideShown(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.text('Loans page')))
            .read(loanSideProvider);

    testWidgets('what you owe is taken off net worth', (tester) async {
      await pumpCard(
        tester,
        loans: [borrowed('a', 'Mark', 100000, paid: 25000)], // ₱750.00 left
      );
      // ₱5,100.00 in accounts - ₱750.00 you owe.
      expect(find.text('₱4,350.00'), findsOneWidget);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('₱5,100.00'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      expect(find.text('₱750.00'), findsOneWidget);
      expect(find.text('Owed to you'), findsNothing);
    });

    testWidgets('borrowing money does not make net worth go up', (
      tester,
    ) async {
      // ₱1,000.00 borrowed into GoTyme, on top of ₱6,000.00.
      await pumpCard(
        tester,
        accountBalances: {'gotyme': 690000, 'cash': 10000},
        loans: [borrowed('a', 'Mark', 100000)],
      );
      expect(find.text('₱6,000.00'), findsOneWidget); // net worth
      expect(find.text('₱7,000.00'), findsOneWidget); // in accounts
      expect(find.text('₱1,000.00'), findsOneWidget); // you owe
    });

    testWidgets('paying it back does not make net worth drop', (tester) async {
      // ₱400.00 of it paid back from GoTyme.
      await pumpCard(
        tester,
        accountBalances: {'gotyme': 650000, 'cash': 10000},
        loans: [borrowed('a', 'Mark', 100000, paid: 40000)],
      );
      expect(find.text('₱6,000.00'), findsOneWidget); // unchanged
      expect(find.text('₱6,600.00'), findsOneWidget);
      expect(find.text('₱600.00'), findsOneWidget);
    });

    testWidgets('net worth can go below zero', (tester) async {
      await pumpCard(
        tester,
        accounts: const [gotyme],
        accountBalances: {'gotyme': 100000},
        loans: [borrowed('a', 'Bank', 500000)],
      );
      expect(find.text('-₱4,000.00'), findsOneWidget);
    });

    testWidgets('with both sides, the three parts sit side by side', (
      tester,
    ) async {
      await pumpCard(
        tester,
        loans: [owed('a', 'Ana', 100000), borrowed('b', 'Mark', 30000)],
      );
      // ₱5,100.00 + ₱1,000.00 - ₱300.00.
      expect(find.text('₱5,800.00'), findsOneWidget);
      expect(find.text('₱1,000.00'), findsOneWidget);
      expect(find.text('₱300.00'), findsOneWidget);

      Offset at(String text) => tester.getTopLeft(find.text(text));
      // One row...
      expect(at('Owed to you').dy, closeTo(at('Accounts').dy, 0.5));
      expect(at('You owe').dy, closeTo(at('Accounts').dy, 0.5));
      // ...in this order, left to right.
      expect(at('Accounts').dx, lessThan(at('Owed to you').dx));
      expect(at('Owed to you').dx, lessThan(at('You owe').dx));
    });

    testWidgets('even with everything showing, the card stays short', (
      tester,
    ) async {
      final past = DateTime(2020, 1, 1);
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Ana', 100000, dueOn: past),
          borrowed('b', 'Mark', 30000, dueOn: past),
        ],
      );
      // With the boxes stacked, it was well over this.
      expect(tester.getSize(find.byType(NetWorthCard)).height, lessThan(210));
    });

    testWidgets('a side that is all paid back has no column', (tester) async {
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Ana', 100000, paid: 100000),
          borrowed('b', 'Mark', 30000),
        ],
      );
      expect(find.text('You owe'), findsOneWidget);
      expect(find.text('Owed to you'), findsNothing);
    });

    testWidgets('each column counts only its own overdue loans', (
      tester,
    ) async {
      final past = DateTime(2020, 1, 1);
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Ana', 100000, dueOn: past),
          owed('b', 'Leo', 100000, dueOn: past),
          borrowed('c', 'Mark', 30000, dueOn: past),
        ],
      );
      expect(find.text('2 overdue'), findsOneWidget);
      expect(find.text('1 overdue'), findsOneWidget);
    });

    testWidgets('tapping "You owe" opens Loans on that side', (tester) async {
      await pumpCard(tester, loans: [borrowed('a', 'Mark', 100000)]);
      await tester.tap(find.text('You owe'));
      await tester.pumpAndSettle();
      expect(sideShown(tester), LoanDirection.borrowed);
    });

    testWidgets('tapping "Owed to you" switches back to that side', (
      tester,
    ) async {
      await pumpCard(
        tester,
        loans: [owed('a', 'Ana', 100000), borrowed('b', 'Mark', 30000)],
      );
      // As if "You owe" was the last side looked at.
      ProviderScope.containerOf(tester.element(find.text('Net worth')))
          .read(loanSideProvider.notifier)
          .show(LoanDirection.borrowed);

      await tester.tap(find.text('Owed to you'));
      await tester.pumpAndSettle();
      expect(sideShown(tester), LoanDirection.lent);
    });

    for (final reveal in [false, true]) {
      testWidgets('three columns fit a 320px phone with text twice as big, '
          '${reveal ? 'shown' : 'hidden'}', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final past = DateTime(2020, 1, 1);
        await pumpCard(
          tester,
          width: 320,
          reveal: reveal,
          accountBalances: {'gotyme': 987654321, 'cash': 123456789},
          loans: [
            owed('a', 'Ana', 555555555, dueOn: past),
            borrowed('b', 'Mark', 999999999, dueOn: past),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('You owe'), findsOneWidget);
      });
    }
  });

  group('opening the Accounts page', () {
    Future<void> tapAndExpectAccounts(WidgetTester tester, String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      expect(find.text('Accounts page'), findsOneWidget);
    }

    testWidgets('from the "Accounts" column', (tester) async {
      await pumpCard(tester, loans: [owed('a', 'Mark', 100000)]);
      await tapAndExpectAccounts(tester, 'Accounts');
    });

    testWidgets('from the column while amounts are hidden', (tester) async {
      await pumpCard(
        tester,
        loans: [borrowed('a', 'Mark', 100000)],
        reveal: false,
      );
      await tapAndExpectAccounts(tester, 'Accounts');
    });

    testWidgets('from "Across 2 accounts" when nothing is owed', (
      tester,
    ) async {
      await pumpCard(tester, reveal: false);
      await tapAndExpectAccounts(tester, 'Across 2 accounts');
    });

    testWidgets('that line is tall enough to tap, and the card stays short', (
      tester,
    ) async {
      await pumpCard(tester);

      final tapArea = find.ancestor(
        of: find.text('Across 2 accounts'),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(tapArea).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(find.byType(NetWorthCard)).height, lessThan(160));
    });

    testWidgets('that line fits a 320px phone with text twice as big', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpCard(tester, width: 320);
      expect(tester.takeException(), isNull);
    });
  });

  group('hiding the amounts', () {
    /// A peso sign followed by a digit: a real amount. The mask has dots.
    final anyAmount = find.textContaining(RegExp(r'₱\d'));
    final bothSides = [
      owed('a', 'Ana', 100000, dueOn: DateTime(2020, 1, 1)),
      borrowed('b', 'Mark', 30000),
    ];

    testWidgets('they start hidden, with the eye crossed out', (tester) async {
      await pumpCard(tester, loans: bothSides, reveal: false);

      expect(anyAmount, findsNothing);
      expect(find.text('₱ ••••••'), findsOneWidget); // net worth
      expect(find.text('₱ ••••'), findsNWidgets(3)); // the three columns
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      // Everything that isn't an amount stays.
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      expect(find.text('1 overdue'), findsOneWidget);
    });

    testWidgets('they start hidden with no loans too', (tester) async {
      await pumpCard(tester, reveal: false);

      expect(anyAmount, findsNothing);
      expect(find.text('₱ ••••••'), findsOneWidget);
      expect(find.text('Across 2 accounts'), findsOneWidget);
    });

    testWidgets('one tap on the eye shows them, another hides them', (
      tester,
    ) async {
      await pumpCard(tester, loans: bothSides, reveal: false);

      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();
      expect(anyAmount, findsNWidgets(4));
      expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);

      await tester.tap(find.byTooltip('Hide amounts'));
      await tester.pumpAndSettle();
      expect(anyAmount, findsNothing);
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
    });

    testWidgets('the mask hides the minus sign and the size', (tester) async {
      await pumpCard(
        tester,
        reveal: false,
        loans: [borrowed('a', 'Bank', 999999999)], // far below zero
      );

      // The very same dots as for a small amount.
      expect(find.text('₱ ••••••'), findsOneWidget);
      expect(find.textContaining('-'), findsNothing);
    });

    testWidgets('a screen reader is told the amount is hidden', (tester) async {
      await pumpCard(tester, reveal: false);

      final total = tester.widget<Text>(find.text('₱ ••••••'));
      expect(total.semanticsLabel, 'Amount hidden');
    });

    testWidgets('the card is the same height hidden or shown', (tester) async {
      await pumpCard(tester, loans: bothSides, reveal: false);
      double height() => tester.getSize(find.byType(NetWorthCard)).height;
      final hidden = height();

      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();

      expect(height(), closeTo(hidden, 0.5));
    });

    testWidgets('the eye is big enough to tap', (tester) async {
      await pumpCard(tester, reveal: false);

      final size = tester.getSize(find.byType(IconButton));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    });

    testWidgets('a hidden loan column still opens Loans', (tester) async {
      await pumpCard(tester, loans: bothSides, reveal: false);

      await tester.tap(find.text('You owe'));
      await tester.pumpAndSettle();

      expect(find.text('Loans page'), findsOneWidget);
    });

    testWidgets('shown stays shown after leaving the card and coming back', (
      tester,
    ) async {
      await pumpCard(tester, loans: bothSides);

      // Going to Loans removes the card; coming back builds a new one.
      await tester.tap(find.text('You owe'));
      await tester.pumpAndSettle();
      expect(find.byType(NetWorthCard), findsNothing);
      GoRouter.of(tester.element(find.text('Loans page'))).go('/');
      await tester.pumpAndSettle();

      expect(find.byTooltip('Hide amounts'), findsOneWidget);
      expect(anyAmount, findsNWidgets(4));
    });

    test('signing out or switching user hides them again', () async {
      User user(String id) => User(
        id: id,
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-01-01',
      );
      final users = StreamController<User?>();
      addTearDown(users.close);
      final container = ProviderContainer.test(
        overrides: [currentUserProvider.overrideWith((ref) => users.stream)],
      );
      // Like a screen that is watching.
      container.listen(netWorthShownProvider, (_, _) {});
      bool shown() => container.read(netWorthShownProvider);
      Future<void> signIn(User? who) async {
        users.add(who);
        await pumpEventQueue();
      }

      await signIn(user('first'));
      expect(shown(), isFalse);
      container.read(netWorthShownProvider.notifier).toggle();

      // The same person again (a refreshed sign-in) changes nothing.
      await signIn(user('first'));
      expect(shown(), isTrue);

      await signIn(null);
      expect(shown(), isFalse);

      await signIn(user('first'));
      container.read(netWorthShownProvider.notifier).toggle();
      await signIn(user('second'));
      expect(shown(), isFalse);
    });
  });

  group('overdue loans', () {
    testWidgets('the column says how many are overdue', (tester) async {
      final past = DateTime(2020, 1, 1);
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Mark', 100000, dueOn: past),
          owed('b', 'Ana', 50000, dueOn: past),
          owed('c', 'Leo', 20000, dueOn: DateTime(2999, 1, 1)), // not due yet
        ],
      );
      expect(find.text('2 overdue'), findsOneWidget);
    });

    testWidgets('no note when nothing is overdue', (tester) async {
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Mark', 100000, dueOn: DateTime(2999, 1, 1)),
          owed('b', 'Ana', 50000),
        ],
      );
      expect(find.textContaining('overdue'), findsNothing);
    });

    testWidgets('a paid-back loan is not counted as overdue', (tester) async {
      await pumpCard(
        tester,
        loans: [
          owed('a', 'Mark', 100000, paid: 100000, dueOn: DateTime(2020, 1, 1)),
          owed('b', 'Ana', 50000),
        ],
      );
      expect(find.textContaining('overdue'), findsNothing);
    });
  });
}
