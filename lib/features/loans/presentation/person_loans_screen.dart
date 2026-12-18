import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/screen_padding.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/loans_provider.dart';
import '../domain/loan.dart';
import '../domain/loan_summary.dart';
import 'loan_form_sheet.dart';
import 'loan_words.dart';
import 'loans_screen.dart';

/// All the loans with one person going one way: what is still unpaid first,
/// and the loans that are paid back tucked away under their own heading.
class PersonLoansScreen extends ConsumerWidget {
  const PersonLoansScreen({
    super.key,
    required this.side,
    required this.personKey,
  });

  /// Money you lent them, or money you borrowed from them.
  final LoanDirection side;

  /// Which person, as made by the `personKey` function: "mark" for "Mark".
  final String personKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(personLoansProvider((side: side, key: personKey)));
    final group = async.value;

    if (async.hasError && group == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loans')),
        body: ErrorView(
          error: async.error!,
          title: "Couldn't load these loans",
          onRetry: () => ref.invalidate(loansProvider),
        ),
      );
    }
    if (!async.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loans')),
        body: const SkeletonPage(cards: 2),
      );
    }
    if (group == null) return const _NoLoansHere();

    final unpaid = group.unpaid;
    final paid = group.paid;

    return Scaffold(
      appBar: AppBar(
        title: Text(group.person),
        actions: [
          IconButton(
            tooltip: side.addTooltip,
            icon: const Icon(Icons.add_circle_outline_rounded),
            // The name is filled in, so a new loan is for the same person.
            onPressed: () => showLoanFormSheet(
              context,
              direction: side,
              person: group.person,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: screenPadding(context),
        children: [
          _PersonTotalCard(group: group, direction: side),
          if (unpaid.isNotEmpty) ...[
            const SizedBox(height: 20),
            _Heading('Unpaid (${unpaid.length})'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: _LoanList(loans: unpaid),
            ),
          ],
          if (paid.isNotEmpty) ...[
            const SizedBox(height: 20),
            // Closed, unless there is nothing unpaid to look at instead.
            _PaidBackCard(loans: paid, startOpen: unpaid.isEmpty),
          ],
        ],
      ),
    );
  }
}

/// The big number for this person, in the same style as the total on the
/// Loans screen.
class _PersonTotalCard extends StatelessWidget {
  const _PersonTotalCard({required this.group, required this.direction});

  final PersonLoans group;
  final LoanDirection direction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final color = direction.color(colors);

    return Card(
      color: direction.softColor(colors),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            PersonAvatar(
              name: group.person,
              direction: direction,
              radius: 26,
              backgroundColor: theme.colorScheme.surface,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    direction.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      group.settled
                          ? 'All paid back'
                          : Money.format(group.owedCents),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    loanCountLine(group.loans.length, group.overdueCount()),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small title above a card.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

/// A loan tile for each loan, with a line between them.
class _LoanList extends StatelessWidget {
  const _LoanList({required this.loans});

  final List<LoanWithPayments> loans;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, loan) in loans.indexed) ...[
          if (i > 0) const Divider(height: 1),
          LoanTile(loan: loan),
        ],
      ],
    );
  }
}

/// "Paid back (8)": closed until you tap it, so old loans don't crowd out the
/// ones you still have to chase.
class _PaidBackCard extends StatelessWidget {
  const _PaidBackCard({required this.loans, required this.startOpen});

  final List<LoanWithPayments> loans;
  final bool startOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(
          Icons.check_circle_rounded,
          color: context.appColors.income,
        ),
        title: Text('Paid back (${loans.length})'),
        initiallyExpanded: startOpen,
        // No lines above and below the tile when it opens.
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          const Divider(height: 1),
          _LoanList(loans: loans),
        ],
      ),
    );
  }
}

/// Shown when this person has no loans on this side, for example right after
/// their last loan was deleted.
class _NoLoansHere extends StatelessWidget {
  const _NoLoansHere();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Loans')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'No loans with this person here.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                // Back to the list, in whichever tab it was opened from.
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/loans'),
                child: const Text('Back to Loans'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
