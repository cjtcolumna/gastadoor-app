import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastadoor/app.dart';
import 'package:gastadoor/features/accounts/data/accounts_provider.dart';
import 'package:gastadoor/features/accounts/domain/account.dart';
import 'package:gastadoor/features/accounts/presentation/account_balance_tile.dart';
import 'package:gastadoor/features/accounts/presentation/account_detail_screen.dart';
import 'package:gastadoor/features/budgets/presentation/budget_screen.dart';
import 'package:go_router/go_router.dart';

/// GoTyme (with a Travel sub-account inside it) and a cash account.
class _Accounts extends AccountsNotifier {
  @override
  Future<List<Account>> build() async => const [
    Account(id: 'gotyme', userId: 'u', name: 'GoTyme', type: AccountType.bank),
    Account(
      id: 'travel',
      userId: 'u',
      name: 'Travel',
      type: AccountType.bank,
      parentId: 'gotyme',
    ),
    // Not named "Cash": the row's second line already says that.
    Account(id: 'cash', userId: 'u', name: 'Wallet', type: AccountType.cash),
  ];
}

void main() {
  testWidgets('tapping an account on Home opens that account', (tester) async {
    // Tall enough that the Accounts section is on screen.
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountsProvider.overrideWith(_Accounts.new),
          accountBalancesProvider.overrideWith(
            (ref) async => {'gotyme': 500000, 'travel': 20000, 'cash': 10000},
          ),
        ],
        child: const GastaDoorApp(),
      ),
    );
    await tester.pumpAndSettle();

    for (final (name, id) in [('GoTyme', 'gotyme'), ('Wallet', 'cash')]) {
      await tester.tap(find.widgetWithText(AccountBalanceTile, name));
      await tester.pumpAndSettle();

      final page = tester.widget<AccountDetailScreen>(
        find.byType(AccountDetailScreen),
      );
      expect(page.accountId, id);

      // Back to Home, using the tab bar.
      await tester.tap(find.bySemanticsLabel('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountDetailScreen), findsNothing);
    }
  });

  testWidgets(
    'home dashboard shows net worth and setup hint without Supabase',
    (tester) async {
      await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
      await tester.pumpAndSettle();

      expect(find.text('GastaDoor'), findsOneWidget);
      expect(find.text('Net worth'), findsOneWidget);
      // Net worth starts hidden behind dots.
      expect(find.text('₱ ••••••'), findsOneWidget);
      expect(find.byTooltip('Show amounts'), findsOneWidget);
      // Income and spent this month, and the spending chart's total are all
      // zero.
      expect(find.text('₱0.00'), findsNWidgets(3));
      expect(find.textContaining('Income ·'), findsOneWidget);
      expect(find.textContaining('Spent ·'), findsOneWidget);
      // No limits yet, so Home invites you to set one. It sits below
      // the spending chart, so scroll down to it.
      await tester.scrollUntilVisible(find.text('Set a limit'), 300);
      expect(find.text('Set a limit'), findsOneWidget);
      // The setup note is at the bottom, so scroll down to it.
      await tester.scrollUntilVisible(
        find.text('Supabase is not configured'),
        300,
      );
      expect(find.text('Supabase is not configured'), findsOneWidget);
    },
  );

  testWidgets('add-account form is not covered by the floating tab bar', (
    tester,
  ) async {
    // An iPhone-sized screen.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add account'));
    await tester.pumpAndSettle();

    // A tap in the middle of the save button must land on the button,
    // not on the tab bar drawn over it.
    final button = find.widgetWithText(FilledButton, 'Add account');
    final hits = tester.hitTestOnBinding(tester.getCenter(button));
    final buttonBox = tester.renderObject(button);
    expect(hits.path.any((entry) => entry.target == buttonBox), isTrue);
  });

  testWidgets('the + button opens the new expense form', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add expense'));
    await tester.pumpAndSettle();
    expect(find.text('New expense'), findsOneWidget);
  });

  testWidgets('floating tab bar switches between Home, Accounts, History', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No expenses yet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Accounts'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No accounts yet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Net worth'), findsOneWidget);
  });

  testWidgets('spending comes before budgets on Home', (tester) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
    await tester.pumpAndSettle();

    final spending = tester.getTopLeft(find.text('Where your money went'));
    final budgets = tester.getTopLeft(find.text('Set a limit'));
    expect(spending.dy, lessThan(budgets.dy));
  });

  testWidgets('"Set a limit" and "Manage" open the Budget page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: GastaDoorApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Set a limit'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsOneWidget);
    expect(find.textContaining('No limits yet'), findsOneWidget);

    // Back to Home, then the "Manage" link next to "Budget".
    GoRouter.of(tester.element(find.byType(BudgetScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: find.text('Budget'), matching: find.byType(Row)),
        matching: find.text('Manage'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BudgetScreen), findsOneWidget);
  });
}
