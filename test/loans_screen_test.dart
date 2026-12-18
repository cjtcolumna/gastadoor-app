import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastadoor/core/router/app_router.dart';
import 'package:gastadoor/core/theme/app_theme.dart';
import 'package:gastadoor/core/utils/dates.dart';
import 'package:gastadoor/core/widgets/amount_hero_field.dart';
import 'package:gastadoor/features/accounts/data/accounts_provider.dart';
import 'package:gastadoor/features/accounts/domain/account.dart';
import 'package:gastadoor/features/loans/data/loans_provider.dart';
import 'package:gastadoor/features/loans/domain/loan.dart';
import 'package:gastadoor/features/loans/domain/loan_summary.dart';
import 'package:gastadoor/features/loans/presentation/loan_detail_screen.dart';
import 'package:gastadoor/features/loans/presentation/loan_fields.dart';
import 'package:gastadoor/features/loans/presentation/loan_payment_sheet.dart';
import 'package:gastadoor/features/loans/presentation/loan_side_switch.dart';
import 'package:gastadoor/features/loans/presentation/loan_status_pill.dart';
import 'package:gastadoor/features/loans/presentation/loans_screen.dart';
import 'package:gastadoor/features/loans/presentation/person_loans_screen.dart';
import 'package:go_router/go_router.dart';

/// A new loan the screens asked to save: person, cents, account id (null =
/// none).
typedef Lent = (String, int, String?);

/// What the screens asked to record: loan id, cents, account id.
typedef Repaid = (String, int, String?);

/// Keeps loans in memory instead of Supabase.
class FakeLoansNotifier extends LoansNotifier {
  FakeLoansNotifier(this.start);

  final List<LoanWithPayments> start;
  final lent = <Lent>[];
  final repaid = <Repaid>[];

  /// The direction of each loan in [lent], in the same order.
  final directions = <LoanDirection>[];

  @override
  Future<List<LoanWithPayments>> build() async => start;

  @override
  Future<void> add({
    required LoanDirection direction,
    required String person,
    required int amountCents,
    required DateTime lentOn,
    DateTime? dueOn,
    String? note,
    String? accountId,
  }) async {
    directions.add(direction);
    lent.add((person, amountCents, accountId));
  }

  @override
  Future<void> addPayment({
    required String loanId,
    required int amountCents,
    required DateTime paidOn,
    String? note,
    String? accountId,
  }) async => repaid.add((loanId, amountCents, accountId));
}

class FakeAccounts extends AccountsNotifier {
  @override
  Future<List<Account>> build() async => const [
    Account(id: 'gotyme', userId: 'u', name: 'GoTyme', type: AccountType.bank),
    Account(id: 'cash', userId: 'u', name: 'Cash', type: AccountType.cash),
  ];
}

Loan loan(
  String id,
  String person,
  int cents, {
  String? accountId,
  LoanDirection direction = LoanDirection.lent,
}) => Loan(
  id: id,
  userId: 'u',
  direction: direction,
  person: person,
  amountCents: cents,
  lentOn: DateTime(2026, 10, 1),
  accountId: accountId,
);

LoanPayment payment(String loanId, int cents, {String? accountId}) =>
    LoanPayment(
      id: 'p$loanId$cents',
      userId: 'u',
      loanId: loanId,
      amountCents: cents,
      paidOn: DateTime(2026, 10, 10),
      accountId: accountId,
    );

void main() {
  late FakeLoansNotifier fake;

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<LoanWithPayments> loans = const [],
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    fake = FakeLoansNotifier(loans);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          loansProvider.overrideWith(() => fake),
          accountsProvider.overrideWith(FakeAccounts.new),
          accountBalancesProvider.overrideWith(
            (ref) async => {'gotyme': 500000, 'cash': 10000},
          ),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  // The big amount box, and the name box of the Lend form.
  final amountField = find.descendant(
    of: find.byType(AmountHeroField),
    matching: find.byType(TextFormField),
  );
  final personField = find.byKey(const Key('loan-person'));

  /// Opens the Lend form from the Loans screen.
  Future<void> openLendForm(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Lend money'));
    await tester.pumpAndSettle();
  }

  /// Opens the account pills (they stay hidden behind one box until then).
  Future<void> openAccountRow(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('account-row')));
    await tester.pumpAndSettle();
  }

  /// Finds [text] inside the closed account box.
  Finder inAccountBox(String text) => find.descendant(
    of: find.byKey(const Key('account-row')),
    matching: find.text(text),
  );

  /// The form's big button. (The last one is the one on top.)
  Finder saveButton() => find.byType(FilledButton).last;

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
  }

  group('Loans screen', () {
    testWidgets('shows the total owed and groups loans by person', (
      tester,
    ) async {
      await pump(
        tester,
        const LoansScreen(),
        loans: [
          LoanWithPayments(loan('a', 'Mark', 1000000), [payment('a', 400000)]),
          LoanWithPayments(loan('b', 'Ana', 200000), [payment('b', 200000)]),
        ],
      );

      // Once on the switch, once on the total card.
      expect(find.text('Owed to you'), findsNWidgets(2));
      expect(find.text('From 1 person'), findsOneWidget);
      expect(find.text('Mark'), findsOneWidget);
      expect(find.text('₱6,000.00 owed'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('All paid back'), findsOneWidget);
    });

    testWidgets('each person is one slim row: letter, loan count, overdue', (
      tester,
    ) async {
      await pump(
        tester,
        const LoansScreen(),
        loans: [
          LoanWithPayments(loan('a', 'Mark', 1000000), [payment('a', 400000)]),
          LoanWithPayments(loan('b', 'Ana', 200000), [payment('b', 200000)]),
          LoanWithPayments(loan('c', 'Zed', 50000), const []),
          LoanWithPayments(
            loan('d', 'Kim', 70000).copyWith(dueOn: DateTime(2020, 1, 1)),
            const [],
          ),
        ],
      );

      // The loans themselves are on each person's page, not in this list.
      expect(find.byType(LoanTile), findsNothing);
      expect(find.byType(LoanStatusPill), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('1 loan'), findsNWidgets(3));
      expect(find.text('1 loan · 1 overdue'), findsOneWidget);
      // A letter circle for each person.
      expect(find.text('M'), findsOneWidget);
      expect(find.text('K'), findsOneWidget);
    });

    testWidgets('a person with many loans is still just one row', (
      tester,
    ) async {
      await pump(
        tester,
        const LoansScreen(),
        loans: [
          for (var i = 0; i < 12; i++)
            LoanWithPayments(loan('m$i', 'Mark', 100000), const []),
          LoanWithPayments(loan('a', 'Ana', 50000), const []),
        ],
      );

      // Mark has the most to pay, so he is first, and Ana is right under him
      // without any scrolling.
      expect(find.text('12 loans'), findsOneWidget);
      expect(find.text('₱12,000.00 owed'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.byType(LoanTile), findsNothing);
    });

    testWidgets('with no loans it invites you to lend money', (tester) async {
      await pump(tester, const LoansScreen());
      expect(find.textContaining('Lent money to a friend?'), findsOneWidget);
      expect(find.text('Nobody owes you right now'), findsOneWidget);
    });

    testWidgets('lending takes the money from the account you pick', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tester.enterText(personField, 'Mark');
      await tester.enterText(amountField, '10,000');
      // The first account is picked until you pick another.
      await tapSave(tester);

      expect(fake.lent, [('Mark', 1000000, 'gotyme')]);
      expect(fake.directions, [LoanDirection.lent]);
    });

    testWidgets('the account is one box; its pills open when you tap it', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      // Closed: the account that will be used, and its balance.
      expect(find.widgetWithText(ChoiceChip, 'Cash'), findsNothing);
      expect(inAccountBox('GoTyme'), findsOneWidget);
      expect(inAccountBox('₱5,000.00'), findsOneWidget);

      await openAccountRow(tester);
      expect(find.widgetWithText(ChoiceChip, 'Cash'), findsOneWidget);
      // Tapping the box again closes them.
      await openAccountRow(tester);
      expect(find.widgetWithText(ChoiceChip, 'Cash'), findsNothing);
    });

    testWidgets('you can pick a different account', (tester) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tester.enterText(personField, 'Mark');
      await tester.enterText(amountField, '500');
      await openAccountRow(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Cash'));
      await tester.pumpAndSettle();

      // Picking closes the pills and the box shows the new account.
      expect(find.widgetWithText(ChoiceChip, 'Cash'), findsNothing);
      expect(inAccountBox('Cash'), findsOneWidget);
      await tapSave(tester);

      expect(fake.lent, [('Mark', 50000, 'cash')]);
    });

    testWidgets('turning the switch off leaves every account alone', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tester.enterText(personField, 'Mark');
      await tester.enterText(amountField, '10000');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // The account box is hidden, and the reason is shown.
      expect(find.byKey(const Key('account-row')), findsNothing);
      expect(
        find.textContaining('before you started tracking'),
        findsOneWidget,
      );

      await tapSave(tester);
      expect(fake.lent, [('Mark', 1000000, null)]);
    });

    testWidgets('a name and an amount are required', (tester) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tapSave(tester);

      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Enter an amount'), findsOneWidget);
      expect(fake.lent, isEmpty);
    });

    testWidgets('the button says what it will do', (tester) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);
      expect(find.widgetWithText(FilledButton, 'Lend'), findsOneWidget);

      await tester.enterText(amountField, '500');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Lend ₱500.00'), findsOneWidget);

      await tester.enterText(personField, 'Mark');
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilledButton, 'Lend ₱500.00 to Mark'),
        findsOneWidget,
      );
    });

    testWidgets('shows what the account balance will become', (tester) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tester.enterText(amountField, '1,000');
      await tester.pumpAndSettle();
      expect(find.text('GoTyme: ₱5,000.00 → ₱4,000.00'), findsOneWidget);
    });

    testWidgets('warns when you lend more than the account has', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);

      await tester.enterText(amountField, '10,000');
      await tester.pumpAndSettle();
      expect(
        find.textContaining("more than GoTyme has (₱5,000.00)"),
        findsOneWidget,
      );
      expect(find.textContaining('turn the switch off'), findsOneWidget);
    });

    testWidgets('people you lent to before are one tap away', (tester) async {
      await pump(
        tester,
        const LoansScreen(),
        loans: [
          LoanWithPayments(loan('a', 'Mark', 1000000), const []),
          LoanWithPayments(loan('b', 'Ana', 200000), const []),
        ],
      );
      await openLendForm(tester);

      await tester.tap(find.widgetWithText(ActionChip, 'Ana'));
      await tester.pumpAndSettle();

      expect(tester.widget<TextFormField>(personField).controller!.text, 'Ana');
    });

    testWidgets('due date shortcuts set the date, and tapping again clears', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);
      expect(find.text('No due date'), findsOneWidget);

      final today = DateTime.now();
      final inAWeek = DateTime(today.year, today.month, today.day + 7);

      await tester.tap(find.widgetWithText(ChoiceChip, '1 week'));
      await tester.pumpAndSettle();
      expect(find.text(fullDate(inAWeek)), findsOneWidget);
      expect(find.text('No due date'), findsNothing);

      // The X next to the date clears it too.
      await tester.tap(find.byTooltip('Clear due date'));
      await tester.pumpAndSettle();
      expect(find.text('No due date'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '1 week'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '1 week'));
      await tester.pumpAndSettle();
      expect(find.text('No due date'), findsOneWidget);
    });

    testWidgets('fits on a narrow 320px phone, with a due date set', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      tester.view.physicalSize = const Size(320, 700);
      await openLendForm(tester);

      await tester.enterText(amountField, '10,000');
      await tester.enterText(personField, 'Alexandra Montgomery');
      final endOfMonth = find.widgetWithText(ChoiceChip, 'End of month');
      await tester.ensureVisible(endOfMonth);
      await tester.pumpAndSettle();
      await tester.tap(endOfMonth);
      await tester.pumpAndSettle();
      expect(find.text('No due date'), findsNothing);

      // Flutter fails a test on any overflow, so this must be empty.
      expect(tester.takeException(), isNull);
    });

    testWidgets('dates open the same calendar as Add transaction', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openLendForm(tester);
      expect(find.text('No due date'), findsOneWidget);

      await tester.tap(find.byKey(const Key('date-due')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);

      // It starts on the day lent (today). Confirm it: the due date is today.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('No due date'), findsNothing);
      // Date lent and due date now both show today.
      expect(find.text(fullDate(DateTime.now())), findsNWidgets(2));
    });
  });

  group('LoanStatusPill', () {
    /// The pill's fill and text colors.
    Future<(Color?, Color?)> colorsOf(
      WidgetTester tester,
      LoanStatus status,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(body: LoanStatusPill(status)),
        ),
      );
      final fill =
          (tester
                      .widget<DecoratedBox>(find.byType(DecoratedBox).first)
                      .decoration
                  as BoxDecoration)
              .color;
      final text = tester.widget<Text>(find.byType(Text)).style?.color;
      return (fill, text);
    }

    testWidgets('uses the money colors: green, blue and red', (tester) async {
      const colors = AppColors.light;
      expect(await colorsOf(tester, LoanStatus.paid), (
        colors.incomeSoft,
        colors.income,
      ));
      expect(await colorsOf(tester, LoanStatus.partlyPaid), (
        colors.transferSoft,
        colors.transfer,
      ));
      expect(await colorsOf(tester, LoanStatus.overdue), (
        colors.expenseSoft,
        colors.expense,
      ));
    });

    testWidgets('waiting is amber', (tester) async {
      final (fill, _) = await colorsOf(tester, LoanStatus.outstanding);
      expect(fill, AppColors.light.warning.withValues(alpha: 0.18));
    });
  });

  group('dueShortcuts', () {
    test('1 week, 2 weeks and the end of the month', () {
      expect(dueShortcuts(DateTime(2026, 10, 15)), [
        ('1 week', DateTime(2026, 10, 22)),
        ('2 weeks', DateTime(2026, 10, 29)),
        ('End of month', DateTime(2026, 10, 31)),
      ]);
    });

    test('roll over into the next month and year', () {
      expect(dueShortcuts(DateTime(2026, 12, 20)), [
        ('1 week', DateTime(2026, 12, 27)),
        ('2 weeks', DateTime(2027, 1, 3)),
        ('End of month', DateTime(2026, 12, 31)),
      ]);
    });

    test('lent on the last day: the end of month means next month', () {
      expect(dueShortcuts(DateTime(2026, 10, 31)).last, (
        'End of month',
        DateTime(2026, 11, 30),
      ));
    });
  });

  group('Repayment form', () {
    final owed = LoanWithPayments(loan('a', 'Mark', 1000000), [
      payment('a', 400000),
    ]);

    testWidgets('records money paid back into the first account', (
      tester,
    ) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: owed)));

      await tester.enterText(amountField, '1,000');
      await tapSave(tester);

      expect(fake.repaid, [('a', 100000, 'gotyme')]);
    });

    testWidgets('the button and the balance preview follow the amount', (
      tester,
    ) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: owed)));
      expect(
        find.widgetWithText(FilledButton, 'Save repayment'),
        findsOneWidget,
      );

      await tester.enterText(amountField, '1,000');
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilledButton, 'Record ₱1,000.00 from Mark'),
        findsOneWidget,
      );
      // Money coming in adds to the balance.
      expect(find.text('GoTyme: ₱5,000.00 → ₱6,000.00'), findsOneWidget);
    });

    testWidgets('starts on the account the money was lent from', (
      tester,
    ) async {
      final fromCash = LoanWithPayments(
        loan('a', 'Mark', 1000000, accountId: 'cash'),
        const [],
      );
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: fromCash)));

      await tester.enterText(amountField, '100');
      await tapSave(tester);

      expect(fake.repaid, [('a', 10000, 'cash')]);
    });

    testWidgets('falls back to the first account if that one is gone', (
      tester,
    ) async {
      final fromArchived = LoanWithPayments(
        loan('a', 'Mark', 1000000, accountId: 'old-archived'),
        const [],
      );
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: fromArchived)));

      await tester.enterText(amountField, '100');
      await tapSave(tester);

      expect(fake.repaid, [('a', 10000, 'gotyme')]);
    });

    testWidgets('"Paid in full" fills in what is left', (tester) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: owed)));

      await tester.tap(find.text('Paid in full'));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(fake.repaid, [('a', 600000, 'gotyme')]);
    });

    testWidgets('you cannot pay back more than what is owed', (tester) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: owed)));

      await tester.enterText(amountField, '6,000.01');
      await tapSave(tester);

      expect(
        find.textContaining('more than what is still owed (₱6,000.00)'),
        findsOneWidget,
      );
      expect(fake.repaid, isEmpty);
    });

    testWidgets('can be recorded without touching an account', (tester) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: owed)));

      await tester.enterText(amountField, '250');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tapSave(tester);

      expect(fake.repaid, [('a', 25000, null)]);
    });
  });

  group('Loan detail', () {
    testWidgets('shows what is left, the repayments, and the account', (
      tester,
    ) async {
      await pump(
        tester,
        const LoanDetailScreen(loanId: 'a'),
        loans: [
          LoanWithPayments(loan('a', 'Mark', 1000000, accountId: 'gotyme'), [
            payment('a', 400000, accountId: 'cash'),
          ]),
        ],
      );

      expect(find.text('Still owed'), findsOneWidget);
      expect(find.text('₱6,000.00'), findsOneWidget);
      expect(find.text('₱4,000.00 paid back of ₱10,000.00'), findsOneWidget);
      expect(find.text('Taken from GoTyme'), findsOneWidget);
      expect(find.textContaining('Added to Cash'), findsOneWidget);
      expect(find.text('Record repayment'), findsOneWidget);
    });

    testWidgets('a loan with no account says so', (tester) async {
      await pump(
        tester,
        const LoanDetailScreen(loanId: 'a'),
        loans: [LoanWithPayments(loan('a', 'Mark', 1000000), const [])],
      );

      expect(find.text('No account was changed'), findsOneWidget);
      expect(find.text('Nothing paid back yet.'), findsOneWidget);
    });

    testWidgets('a settled loan has no repayment button', (tester) async {
      await pump(
        tester,
        const LoanDetailScreen(loanId: 'a'),
        loans: [
          LoanWithPayments(loan('a', 'Mark', 500000), [payment('a', 500000)]),
        ],
      );

      expect(find.text('Paid back in full'), findsOneWidget);
      expect(find.text('Record repayment'), findsNothing);
    });
  });

  /// Taps the "You owe" half of the switch.
  Future<void> showYouOwe(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(LoanSideSwitch),
        matching: find.text('You owe'),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A loan of ₱10,000.00 that you borrowed from Mark.
  Loan borrowed({String? accountId}) => loan(
    'm',
    'Mark',
    1000000,
    direction: LoanDirection.borrowed,
    accountId: accountId,
  );

  group('The "You owe" side', () {
    final anaOwesYou = LoanWithPayments(loan('a', 'Ana', 200000), const []);
    final youOweMark = LoanWithPayments(borrowed(), [payment('m', 400000)]);

    Future<void> openBorrowForm(WidgetTester tester) async {
      await showYouOwe(tester);
      await tester.tap(find.byTooltip('Add borrowed money'));
      await tester.pumpAndSettle();
    }

    testWidgets('the switch shows one side at a time', (tester) async {
      await pump(tester, const LoansScreen(), loans: [anaOwesYou, youOweMark]);

      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Mark'), findsNothing);
      expect(find.text('₱2,000.00 owed'), findsOneWidget);

      await showYouOwe(tester);

      expect(find.text('Ana'), findsNothing);
      expect(find.text('Mark'), findsOneWidget);
      expect(find.text('₱6,000.00 to pay'), findsOneWidget);
      expect(find.text('To 1 person'), findsOneWidget);
      expect(find.text('1 loan'), findsOneWidget);
    });

    testWidgets('with nothing borrowed it invites you to add it', (
      tester,
    ) async {
      await pump(tester, const LoansScreen(), loans: [anaOwesYou]);
      await showYouOwe(tester);

      expect(find.textContaining('Borrowed money?'), findsOneWidget);
      expect(find.text("You don't owe anyone right now"), findsOneWidget);

      await tester.tap(find.text('I borrowed money'));
      await tester.pumpAndSettle();
      expect(find.text('Who did you borrow from?'), findsOneWidget);
    });

    testWidgets('borrowing puts the money into the account you pick', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openBorrowForm(tester);

      expect(find.text('Who did you borrow from?'), findsOneWidget);
      expect(find.text('Put it in an account'), findsOneWidget);
      expect(find.text('Date borrowed'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Borrow'), findsOneWidget);

      await tester.enterText(personField, 'Mark');
      await tester.enterText(amountField, '1,000');
      await tester.pumpAndSettle();
      // The money comes in, so the balance goes up.
      expect(find.text('GoTyme: ₱5,000.00 → ₱6,000.00'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Borrow ₱1,000.00 from Mark'),
        findsOneWidget,
      );
      await tapSave(tester);

      expect(fake.lent, [('Mark', 100000, 'gotyme')]);
      expect(fake.directions, [LoanDirection.borrowed]);
    });

    testWidgets('borrowing can leave every account alone', (tester) async {
      await pump(tester, const LoansScreen());
      await openBorrowForm(tester);

      await tester.enterText(personField, 'Mark');
      await tester.enterText(amountField, '1000');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('you still owe it'), findsOneWidget);
      await tapSave(tester);

      expect(fake.lent, [('Mark', 100000, null)]);
      expect(fake.directions, [LoanDirection.borrowed]);
    });

    testWidgets('borrowing more than an account has is not a warning', (
      tester,
    ) async {
      await pump(tester, const LoansScreen());
      await openBorrowForm(tester);

      await tester.enterText(amountField, '10,000');
      await tester.pumpAndSettle();

      expect(find.textContaining('more than GoTyme has'), findsNothing);
      expect(find.text('GoTyme: ₱5,000.00 → ₱15,000.00'), findsOneWidget);
    });

    testWidgets('name chips only show people from this side', (tester) async {
      await pump(tester, const LoansScreen(), loans: [anaOwesYou, youOweMark]);
      await openBorrowForm(tester);

      expect(find.widgetWithText(ActionChip, 'Mark'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Ana'), findsNothing);
    });
  });

  group('Paying what you borrowed', () {
    LoanWithPayments youOwe({String? accountId}) => LoanWithPayments(
      borrowed(accountId: accountId),
      [payment('m', 400000)],
    );

    testWidgets('the form says you are paying, and the balance goes down', (
      tester,
    ) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: youOwe())));

      expect(find.text('Record payment'), findsOneWidget);
      expect(find.text('You still owe Mark ₱6,000.00'), findsOneWidget);
      expect(find.text('Pay from an account'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save payment'), findsOneWidget);

      await tester.enterText(amountField, '1,000');
      await tester.pumpAndSettle();
      expect(find.text('GoTyme: ₱5,000.00 → ₱4,000.00'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Pay ₱1,000.00 to Mark'),
        findsOneWidget,
      );
      await tapSave(tester);

      expect(fake.repaid, [('m', 100000, 'gotyme')]);
    });

    testWidgets('warns when the payment is more than the account has', (
      tester,
    ) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: youOwe())));

      await tester.enterText(amountField, '5,500');
      await tester.pumpAndSettle();

      expect(
        find.textContaining('more than GoTyme has (₱5,000.00)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('If you paid it before you started tracking'),
        findsOneWidget,
      );
    });

    testWidgets('you cannot pay more than you owe', (tester) async {
      await pump(tester, Scaffold(body: LoanPaymentSheet(loan: youOwe())));

      await tester.enterText(amountField, '6,000.01');
      await tapSave(tester);

      expect(
        find.textContaining('more than what is still owed (₱6,000.00)'),
        findsOneWidget,
      );
      expect(fake.repaid, isEmpty);
    });

    testWidgets('starts on the account the borrowed money went into', (
      tester,
    ) async {
      await pump(
        tester,
        Scaffold(
          body: LoanPaymentSheet(loan: youOwe(accountId: 'cash')),
        ),
      );

      await tester.enterText(amountField, '50');
      await tapSave(tester);

      expect(fake.repaid, [('m', 5000, 'cash')]);
    });
  });

  group("A borrowed loan's page", () {
    Future<void> pumpPage(WidgetTester tester, LoanWithPayments loan) =>
        pump(tester, const LoanDetailScreen(loanId: 'm'), loans: [loan]);

    testWidgets('talks about what you owe and where the money went', (
      tester,
    ) async {
      await pumpPage(
        tester,
        LoanWithPayments(borrowed(accountId: 'gotyme'), [
          payment('m', 400000, accountId: 'cash'),
        ]),
      );

      expect(find.text('You still owe'), findsOneWidget);
      expect(find.text('₱4,000.00 paid of ₱10,000.00'), findsOneWidget);
      expect(find.textContaining('Borrowed '), findsOneWidget);
      expect(find.text('Added to GoTyme'), findsOneWidget);
      expect(find.textContaining('Paid from Cash'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget);
      expect(find.text('Record payment'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete payment'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this payment?'), findsOneWidget);
      expect(
        find.textContaining('You will owe ₱4,000.00 again.'),
        findsOneWidget,
      );
    });

    testWidgets('says so when nothing is paid yet', (tester) async {
      await pumpPage(tester, LoanWithPayments(borrowed(), const []));
      expect(find.text("You haven't paid anything yet."), findsOneWidget);
    });

    testWidgets('once settled it says paid off', (tester) async {
      await pumpPage(
        tester,
        LoanWithPayments(borrowed(), [payment('m', 1000000)]),
      );

      expect(find.text('Paid off'), findsOneWidget);
      expect(find.text('Record payment'), findsNothing);
    });

    testWidgets('editing it keeps the borrowing words', (tester) async {
      await pumpPage(tester, LoanWithPayments(borrowed(), const []));

      await tester.tap(find.byTooltip('Edit loan'));
      await tester.pumpAndSettle();

      expect(find.text('Who did you borrow from?'), findsOneWidget);
      expect(find.text('Amount borrowed'), findsOneWidget);
    });
  });

  group('Borrowing on a 320x568 phone with text twice as big', () {
    final big = LoanWithPayments(
      loan(
        'm',
        'Alexandra Montgomery',
        987654321,
        direction: LoanDirection.borrowed,
        accountId: 'gotyme',
      ),
      [payment('m', 12345678, accountId: 'cash')],
    );

    /// Flutter fails a test on any overflow, so these only have to open.
    Future<void> pumpSmall(WidgetTester tester, Widget home) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, home, loans: [big]);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
    }

    testWidgets('the switch, the list and the form fit', (tester) async {
      await pumpSmall(tester, const LoansScreen());
      await showYouOwe(tester);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Add borrowed money'));
      await tester.pumpAndSettle();
      await tester.enterText(amountField, '10,000');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets("the loan's page fits", (tester) async {
      await pumpSmall(tester, const LoanDetailScreen(loanId: 'm'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the payment form fits', (tester) async {
      await pumpSmall(tester, Scaffold(body: LoanPaymentSheet(loan: big)));
      await tester.enterText(amountField, '5,500');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group("A person's page", () {
    // Mark has four loans (one typed as "mark " with a space: still Mark),
    // and Ana has one.
    final loans = [
      LoanWithPayments(loan('a', 'Mark', 1000000), [payment('a', 400000)]),
      LoanWithPayments(loan('b', 'Mark', 200000), [payment('b', 200000)]),
      LoanWithPayments(
        loan('c', 'Mark', 70000).copyWith(dueOn: DateTime(2020, 1, 1)),
        const [],
      ),
      LoanWithPayments(loan('d', 'mark ', 50000), const []),
      LoanWithPayments(loan('z', 'Ana', 10000), const []),
    ];

    Future<void> pumpPerson(
      WidgetTester tester, {
      LoanDirection side = LoanDirection.lent,
      String key = 'mark',
      List<LoanWithPayments>? all,
    }) => pump(
      tester,
      PersonLoansScreen(side: side, personKey: key),
      loans: all ?? loans,
    );

    testWidgets('has only that person, unpaid first, paid back tucked away', (
      tester,
    ) async {
      await pumpPerson(tester);

      expect(find.text('Mark'), findsOneWidget);
      expect(find.text('Ana'), findsNothing);
      // 6,000 + 700 + 500 is still to be paid, over four loans.
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('₱7,200.00'), findsOneWidget);
      expect(find.text('4 loans · 1 overdue'), findsOneWidget);

      expect(find.text('Unpaid (3)'), findsOneWidget);
      expect(find.text('Paid back (1)'), findsOneWidget);
      expect(find.byType(LoanTile), findsNWidgets(3));
      expect(find.text('Partly paid'), findsOneWidget);
      expect(find.text('Not paid yet'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.textContaining('was due'), findsOneWidget);
      // Only the partly paid loan shows how much has come back.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // The paid back loan is hidden until you open its heading.
      expect(find.text('Paid back'), findsNothing);

      await tester.tap(find.text('Paid back (1)'));
      await tester.pumpAndSettle();

      expect(find.byType(LoanTile), findsNWidgets(4));
      expect(find.text('Paid back'), findsOneWidget);
    });

    testWidgets('when everything is paid, the paid back loans start open', (
      tester,
    ) async {
      await pumpPerson(
        tester,
        all: [
          LoanWithPayments(loan('a', 'Mark', 500000), [payment('a', 500000)]),
        ],
      );

      expect(find.textContaining('Unpaid'), findsNothing);
      expect(find.text('Paid back (1)'), findsOneWidget);
      expect(find.byType(LoanTile), findsOneWidget);
      expect(find.text('All paid back'), findsOneWidget);
    });

    testWidgets('the "You owe" side only shows what you borrowed', (
      tester,
    ) async {
      await pumpPerson(
        tester,
        side: LoanDirection.borrowed,
        all: [
          LoanWithPayments(borrowed(), [payment('m', 400000)]),
          // Money you lent the same person is on the other side.
          LoanWithPayments(loan('x', 'Mark', 5000), const []),
        ],
      );

      expect(find.text('You owe'), findsOneWidget);
      expect(find.byType(LoanTile), findsOneWidget);
      expect(find.textContaining('Borrowed '), findsOneWidget);
      expect(find.byTooltip('Add borrowed money'), findsOneWidget);
    });

    testWidgets('someone with no loans here says so', (tester) async {
      await pumpPerson(tester, key: 'nobody');

      expect(find.text('No loans with this person here.'), findsOneWidget);
      expect(find.text('Back to Loans'), findsOneWidget);
    });

    testWidgets('the plus button starts a loan with their name filled in', (
      tester,
    ) async {
      await pumpPerson(tester);

      await tester.tap(find.byTooltip('Lend money'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextFormField>(personField).controller!.text,
        'Mark',
      );
    });
  });

  group('Opening a person', () {
    final loans = [
      LoanWithPayments(loan('a', 'Mark', 1000000), const []),
      LoanWithPayments(loan('b', 'Mark', 200000), const []),
      LoanWithPayments(loan('z', 'Ana', 10000), const []),
      LoanWithPayments(loan('s', 'Mark / Ana', 30000), const []),
      LoanWithPayments(borrowed(), const []),
    ];

    /// The real Loans routes, placed under [parent] the way the app places
    /// them under Home ('/') and More ('/more').
    GoRouter routerAt(
      String start, {
      String parent = '/',
      String prefix = '',
    }) => GoRouter(
      initialLocation: start,
      routes: [
        GoRoute(
          path: parent,
          builder: (context, state) => const SizedBox.shrink(),
          routes: [loansRoute(namePrefix: prefix)],
        ),
      ],
    );

    String where(GoRouter router) =>
        router.routerDelegate.currentConfiguration.uri.path;

    Future<void> pumpRouter(WidgetTester tester, GoRouter router) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      fake = FakeLoansNotifier(loans);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            loansProvider.overrideWith(() => fake),
            accountsProvider.overrideWith(FakeAccounts.new),
            accountBalancesProvider.overrideWith((ref) async => {}),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a person opens their page, a loan opens from there, and Back '
        'goes back one step at a time', (tester) async {
      final router = routerAt('/loans');
      await pumpRouter(tester, router);

      await tester.tap(find.text('Mark'));
      await tester.pumpAndSettle();
      expect(where(router), '/loans/person/lent/mark');
      expect(find.text('Unpaid (2)'), findsOneWidget);

      await tester.tap(find.byType(LoanTile).first);
      await tester.pumpAndSettle();
      expect(where(router), startsWith('/loans/person/lent/mark/'));
      expect(find.text('Still owed'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(where(router), '/loans/person/lent/mark');
      expect(find.text('Unpaid (2)'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(where(router), '/loans');
      expect(find.byType(LoanSideSwitch), findsOneWidget);
    });

    testWidgets('under More it stays under More', (tester) async {
      final router = routerAt('/more/loans', parent: '/more', prefix: 'more-');
      await pumpRouter(tester, router);

      await tester.tap(find.text('Mark'));
      await tester.pumpAndSettle();

      expect(where(router), '/more/loans/person/lent/mark');
      expect(find.text('Unpaid (2)'), findsOneWidget);
    });

    testWidgets('a name with spaces and a slash still opens', (tester) async {
      final router = routerAt('/loans');
      await pumpRouter(tester, router);

      await tester.tap(find.text('Mark / Ana'));
      await tester.pumpAndSettle();

      expect(where(router), startsWith('/loans/person/lent/'));
      expect(find.text('Mark / Ana'), findsOneWidget);
      expect(find.byType(LoanTile), findsOneWidget);
    });

    testWidgets('the side is in the address, so a refresh keeps it', (
      tester,
    ) async {
      await pumpRouter(tester, routerAt('/loans/person/borrowed/mark'));

      expect(find.text('You owe'), findsOneWidget);
      expect(find.byType(LoanTile), findsOneWidget);
      expect(find.textContaining('Borrowed '), findsOneWidget);
    });

    testWidgets('a wrong side in the address falls back to owed to you', (
      tester,
    ) async {
      await pumpRouter(tester, routerAt('/loans/person/oops/mark'));

      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.byType(LoanTile), findsNWidgets(2));
    });
  });

  group("A person's page on a 320x568 phone with text twice as big", () {
    const name = 'Alexandra Montgomery';
    final loans = [
      for (var i = 0; i < 6; i++)
        LoanWithPayments(
          loan(
            'l$i',
            name,
            987654321,
            direction: LoanDirection.borrowed,
            accountId: 'gotyme',
          ),
          [if (i.isEven) payment('l$i', 12345678)],
        ),
      LoanWithPayments(
        loan('p', name, 100000, direction: LoanDirection.borrowed),
        [payment('p', 100000)],
      ),
      LoanWithPayments(
        loan(
          'o',
          name,
          5000000,
          direction: LoanDirection.borrowed,
        ).copyWith(dueOn: DateTime(2020, 1, 1)),
        const [],
      ),
    ];

    /// Flutter fails a test on any overflow, so these only have to open.
    Future<void> pumpSmall(WidgetTester tester, Widget home) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, home, loans: loans);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
    }

    testWidgets('the list row fits, with a long name and a big total', (
      tester,
    ) async {
      await pumpSmall(tester, const LoansScreen());
      await showYouOwe(tester);

      expect(find.text('8 loans · 1 overdue'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the page fits, and so do its paid back loans', (tester) async {
      await pumpSmall(
        tester,
        const PersonLoansScreen(
          side: LoanDirection.borrowed,
          personKey: 'alexandra montgomery',
        ),
      );
      expect(tester.takeException(), isNull);

      final paidBack = find.textContaining('Paid back (');
      await tester.scrollUntilVisible(paidBack, 300);
      await tester.tap(paidBack);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
