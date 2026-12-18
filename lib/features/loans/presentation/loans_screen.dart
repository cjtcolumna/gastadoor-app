import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/screen_padding.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/loans_provider.dart';
import '../domain/loan.dart';
import '../domain/loan_summary.dart';
import 'loan_form_sheet.dart';
import 'loan_side_switch.dart';
import 'loan_status_pill.dart';
import 'loan_words.dart';

/// Money owed to you and money you owe, one side at a time: each person, each
/// loan, and what is still to be paid.
class LoansScreen extends ConsumerWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loans = ref.watch(loansProvider);
    final side = ref.watch(loanSideProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loans'),
        actions: [
          IconButton(
            tooltip: side.addTooltip,
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: () => showLoanFormSheet(context, direction: side),
          ),
        ],
      ),
      body: loans.when(
        data: (items) {
          final groups = groupByPerson(items, side);
          return ListView(
            padding: screenPadding(context),
            children: [
              LoanSideSwitch(
                side: side,
                onChanged: ref.read(loanSideProvider.notifier).show,
              ),
              const SizedBox(height: 12),
              _TotalCard(items: items, direction: side),
              const SizedBox(height: 20),
              if (groups.isEmpty)
                NoLoansCard(direction: side)
              else
                _PeopleCard(groups: groups, direction: side),
            ],
          );
        },
        loading: () => const SkeletonPage(cards: 2),
        error: (e, _) => ErrorView(
          error: e,
          title: "Couldn't load your loans",
          onRetry: () => ref.invalidate(loansProvider),
        ),
      ),
    );
  }
}

/// The big total for one side. Money owed to you is an asset, so that card is
/// soft green. Money you owe is soft red.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.items, required this.direction});

  final List<LoanWithPayments> items;
  final LoanDirection direction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final color = direction.color(colors);
    final people = groupByPerson(
      items,
      direction,
    ).where((g) => !g.settled).length;

    return Card(
      color: direction.softColor(colors),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: theme.colorScheme.surface,
              foregroundColor: color,
              child: const Icon(Icons.handshake_rounded, size: 28),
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
                      Money.format(totalRemainingCents(items, direction)),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    direction.peopleLine(people),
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

/// Everyone on this side, one slim row each. A person with many loans takes
/// no more room than one with a single loan: their loans are on their own
/// page, one tap away.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.groups, required this.direction});

  final List<PersonLoans> groups;
  final LoanDirection direction;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, group) in groups.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _PersonRow(group: group, direction: direction),
          ],
        ],
      ),
    );
  }
}

/// One person: a letter circle, their name, how many loans (and how many are
/// overdue), and what is left. Tapping it opens their loans.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.group, required this.direction});

  final PersonLoans group;
  final LoanDirection direction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final grey = theme.colorScheme.onSurfaceVariant;
    final overdue = group.overdueCount();

    return InkWell(
      // This screen can be opened from Home (/loans) or More (/more/loans), so
      // add the person to whichever address it is on, like LoanTile does. The
      // side is part of the address, so a refresh in the browser keeps it.
      onTap: () => context.go(
        '${GoRouterState.of(context).uri.path}'
        '/person/${direction.name}/${Uri.encodeComponent(group.key)}',
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        // LayoutBuilder tells us how wide the row is, so the total can be
        // limited to a part of it.
        child: LayoutBuilder(
          builder: (context, row) => Row(
            children: [
              PersonAvatar(name: group.person, direction: direction),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.person,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      loanCountLine(group.loans.length, overdue),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: overdue > 0 ? colors.expense : grey,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // A big total shrinks instead of pushing off the screen.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: row.maxWidth * 0.5),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    group.settled
                        ? 'All paid back'
                        : direction.personTotal(group.owedCents),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: group.settled ? grey : direction.accent(context),
                    ),
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: grey),
            ],
          ),
        ),
      ),
    );
  }
}

/// A circle with the first letter of a person's name, like the profile in
/// Settings.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.direction,
    this.radius = 16,
    this.backgroundColor,
  });

  final String name;
  final LoanDirection direction;
  final double radius;

  /// The circle's fill. Defaults to the pale green or red of [direction].
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty
        ? '?'
        : String.fromCharCode(name.runes.first).toUpperCase();

    return CircleAvatar(
      radius: radius,
      backgroundColor:
          backgroundColor ?? direction.softColor(context.appColors),
      foregroundColor: direction.accent(context),
      child: Text(
        initial,
        style: TextStyle(fontSize: radius * 0.875, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// One loan: what is left, the original amount, how much has come back, and
/// a colored pill with its status.
class LoanTile extends StatelessWidget {
  const LoanTile({super.key, required this.loan});

  final LoanWithPayments loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final grey = theme.colorScheme.onSurfaceVariant;
    final status = loan.statusOn(DateTime.now());
    final total = loan.loan.amountCents;
    final note = dueNote(loan);
    // For the bar only, so a double is fine here (it is not money).
    final share = total == 0 ? 0.0 : loan.paidCents / total;

    return InkWell(
      // Loans can be opened from Home (/loans) or More (/more/loans), so add
      // the loan's id to whichever address this screen is on.
      onTap: () =>
          context.go('${GoRouterState.of(context).uri.path}/${loan.loan.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    Money.format(loan.isPaid ? total : loan.remainingCents),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      // Paid-back loans fade, so the ones to chase stand out.
                      color: loan.isPaid ? grey : null,
                    ),
                  ),
                ),
                Icon(
                  loan.isPaid
                      ? Icons.check_circle_rounded
                      : Icons.chevron_right_rounded,
                  color: loan.isPaid ? colors.income : grey,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${loan.loan.direction.pastVerb} '
              '${friendlyDate(loan.loan.lentOn)} · '
              'of ${Money.format(total)}',
              style: theme.textTheme.bodySmall?.copyWith(color: grey),
            ),
            if (loan.paidCents > 0 && !loan.isPaid) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: share.clamp(0.0, 1.0),
                  minHeight: 6,
                ),
              ),
            ],
            const SizedBox(height: 10),
            // A Wrap moves the due date to the next line when it won't fit.
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LoanStatusPill(status),
                if (note != null)
                  Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status == LoanStatus.overdue
                          ? colors.expense
                          : grey,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when one side has no loans yet, with a button to add the first one.
class NoLoansCard extends StatelessWidget {
  const NoLoansCard({super.key, required this.direction});

  final LoanDirection direction;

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
            Text(direction.emptyMessage, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => showLoanFormSheet(context, direction: direction),
              child: Text(direction.addButton),
            ),
          ],
        ),
      ),
    );
  }
}
