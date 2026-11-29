import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/loans_provider.dart';
import '../domain/loan.dart';
import '../domain/loan_summary.dart';
import 'loan_form_sheet.dart';
import 'loan_words.dart';

/// The "Loans" section on Home: a Manage link, then how much is owed to you
/// and how much you owe.
class LoansHomeSection extends ConsumerWidget {
  const LoansHomeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final loans = ref.watch(loansProvider);
    final items = loans.value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text('Loans', style: theme.textTheme.titleMedium),
              ),
            ),
            TextButton(
              onPressed: () => context.go('/loans'),
              child: const Text('Manage'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (!loans.hasValue && loans.hasError)
          ErrorView.inline(
            error: loans.error!,
            title: "Couldn't load your loans",
            onRetry: () => ref.invalidate(loansProvider),
          )
        else if (!loans.hasValue)
          const SkeletonListCard(rows: 1)
        else if (items.isEmpty)
          const _FirstLoanCard()
        else
          _LoanTotalsCard(items: items),
      ],
    );
  }
}

/// One card with a row for each side that has loans.
class _LoanTotalsCard extends StatelessWidget {
  const _LoanTotalsCard({required this.items});

  final List<LoanWithPayments> items;

  @override
  Widget build(BuildContext context) {
    final sides = [
      for (final side in LoanDirection.values)
        if (loansIn(items, side).isNotEmpty) side,
    ];

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, side) in sides.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _TotalRow(items: items, direction: side),
          ],
        ],
      ),
    );
  }
}

/// A tappable row with one side's total. It opens the Loans page on that side.
class _TotalRow extends ConsumerWidget {
  const _TotalRow({required this.items, required this.direction});

  final List<LoanWithPayments> items;
  final LoanDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final people = groupByPerson(
      items,
      direction,
    ).where((g) => !g.settled).length;

    return LayoutBuilder(
      builder: (context, row) => ListTile(
        onTap: () {
          ref.read(loanSideProvider.notifier).show(direction);
          context.go('/loans');
        },
        // Soft green for money owed to you, soft red for money you owe.
        leading: CircleAvatar(
          backgroundColor: direction.softColor(colors),
          foregroundColor: direction.color(colors),
          child: const Icon(Icons.handshake_rounded),
        ),
        title: Text(direction.label),
        subtitle: Text(direction.peopleLine(people)),
        // A big total shrinks, so the words always keep some room.
        trailing: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: row.maxWidth * 0.4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Money.format(totalRemainingCents(items, direction)),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: direction.color(colors),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown on Home before there are any loans: add one going either way.
class _FirstLoanCard extends StatelessWidget {
  const _FirstLoanCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.handshake_rounded,
              size: 36,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 8),
            const Text(
              'Lent or borrowed money? Add it here to keep track of what '
              'still has to be paid.',
              textAlign: TextAlign.center,
            ),
            for (final side in LoanDirection.values) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => showLoanFormSheet(context, direction: side),
                child: Text(side.addButton, textAlign: TextAlign.center),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
