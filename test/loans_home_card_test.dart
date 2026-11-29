import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastadoor/core/theme/app_theme.dart';
import 'package:gastadoor/features/accounts/data/accounts_provider.dart';
import 'package:gastadoor/features/accounts/domain/account.dart';
import 'package:gastadoor/features/loans/data/loans_provider.dart';
import 'package:gastadoor/features/loans/domain/loan.dart';
import 'package:gastadoor/features/loans/domain/loan_summary.dart';
import 'package:gastadoor/features/loans/presentation/loans_home_card.dart';
import 'package:go_router/go_router.dart';

class _Loans extends LoansNotifier {
  _Loans(this.start);

  final List<LoanWithPayments> start;

  @override
  Future<List<LoanWithPayments>> build() async => start;
}

class _Accounts extends AccountsNotifier {
  @override
  Future<List<Account>> build() async => const [
    Account(id: 'cash', userId: 'u', name: 'Cash', type: AccountType.cash),
  ];
}

LoanWithPayments loan(
  String id,
  String person,
  int cents, {
  LoanDirection direction = LoanDirection.lent,
}) => LoanWithPayments(
  Loan(
    id: id,
    userId: 'u',
    direction: direction,
    person: person,
    amountCents: cents,
    lentOn: DateTime(2026, 10, 1),
  ),
  const [],
);

/// The Loans section on Home.
void main() {
  final anaOwesYou = loan('a', 'Ana', 200000);
  final youOweMark = loan(
    'm',
    'Mark',
    750000,
    direction: LoanDirection.borrowed,
  );

  Future<void> pumpSection(
    WidgetTester tester, {
    List<LoanWithPayments> loans = const [],
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: LoansHomeSection(),
            ),
          ),
        ),
        GoRoute(path: '/loans', builder: (_, _) => const Text('Loans page')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loansProvider.overrideWith(() => _Loans(loans)),
          accountsProvider.overrideWith(_Accounts.new),
          accountBalancesProvider.overrideWith((ref) async => {'cash': 10000}),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Which side the Loans page would open on.
  LoanDirection sideShown(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.text('Loans page')))
          .read(loanSideProvider);

  testWidgets('shows a row for each side', (tester) async {
    await pumpSection(tester, loans: [anaOwesYou, youOweMark]);

    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.text('From 1 person'), findsOneWidget);
    expect(find.text('₱2,000.00'), findsOneWidget);
    expect(find.text('You owe'), findsOneWidget);
    expect(find.text('To 1 person'), findsOneWidget);
    expect(find.text('₱7,500.00'), findsOneWidget);
  });

  testWidgets('with only lending, there is no "You owe" row', (tester) async {
    await pumpSection(tester, loans: [anaOwesYou]);

    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.text('You owe'), findsNothing);
  });

  testWidgets('with only borrowing, there is no "Owed to you" row', (
    tester,
  ) async {
    await pumpSection(tester, loans: [youOweMark]);

    expect(find.text('You owe'), findsOneWidget);
    expect(find.text('Owed to you'), findsNothing);
  });

  testWidgets('tapping a row opens Loans on its side', (tester) async {
    await pumpSection(tester, loans: [anaOwesYou, youOweMark]);

    await tester.tap(find.text('You owe'));
    await tester.pumpAndSettle();

    expect(sideShown(tester), LoanDirection.borrowed);
  });

  testWidgets('with no loans, you can start with lending', (tester) async {
    await pumpSection(tester);
    expect(find.textContaining('Lent or borrowed money?'), findsOneWidget);

    await tester.tap(find.text('Lend money'));
    await tester.pumpAndSettle();

    expect(find.text('Who borrowed it?'), findsOneWidget);
  });

  testWidgets('with no loans, you can start with borrowing', (tester) async {
    await pumpSection(tester);

    await tester.tap(find.text('I borrowed money'));
    await tester.pumpAndSettle();

    expect(find.text('Who did you borrow from?'), findsOneWidget);
  });

  group('fits a 320x568 phone with text twice as big', () {
    Future<void> pumpSmall(
      WidgetTester tester, {
      List<LoanWithPayments> loans = const [],
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpSection(tester, loans: loans, size: const Size(320, 568));
    }

    testWidgets('with both rows and huge amounts', (tester) async {
      await pumpSmall(
        tester,
        loans: [
          loan('a', 'Ana', 987654321),
          loan('m', 'Mark', 987654321, direction: LoanDirection.borrowed),
        ],
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no loans yet', (tester) async {
      await pumpSmall(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
