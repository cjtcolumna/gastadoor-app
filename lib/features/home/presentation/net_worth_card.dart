import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../accounts/data/accounts_provider.dart';
import '../../accounts/domain/balances.dart';
import '../../loans/data/loans_provider.dart';
import '../../loans/domain/loan.dart';
import '../../loans/domain/loan_summary.dart';
import '../../loans/presentation/loan_words.dart';
import '../data/net_worth_shown_provider.dart';

/// What is shown in place of an amount while the card is hidden. Always the
/// same length, so it gives no hint of how big the amount is.
const _totalMask = '₱ ••••••';
const _partMask = '₱ ••••';

/// The green card at the top of Home.
///
/// Net worth is what is in your accounts, plus what people still owe you,
/// minus what you still owe. So lending money doesn't look like losing it, and
/// borrowing doesn't look like gaining it. While money is owed either way, a
/// slim strip shows the parts. Otherwise the card is just the total and how
/// many accounts it is across. Each part, and that line, opens its page.
///
/// The amounts start hidden. The eye at the top right shows and hides them.
class NetWorthCard extends ConsumerWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final balances = ref.watch(accountBalancesProvider).value ?? const {};
    // If loans can't be loaded, the card still works: just accounts.
    final loans = ref.watch(loansProvider).value ?? const [];

    final inAccounts = netWorthCents(accounts, balances);
    final owedToYou = totalRemainingCents(loans, LoanDirection.lent);
    final youOwe = totalRemainingCents(loans, LoanDirection.borrowed);
    final nothingOwed = owedToYou == 0 && youOwe == 0;
    const onCard = Colors.white;

    return Container(
      // Less room at the top and right: the eye button brings its own. So
      // does the tall "Across N accounts" line at the bottom.
      padding: EdgeInsets.fromLTRB(20, 8, 8, nothingOwed ? 8 : 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF256B4D), Color(0xFF3A9B6F)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Header(),
          Padding(
            // Everything under the header lines up 20 from both edges.
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FitToWidth(
                  child: _CardAmount(
                    cents: inAccounts + owedToYou - youOwe,
                    mask: _totalMask,
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: onCard,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                    ),
                  ),
                ),
                if (nothingOwed)
                  _AcrossAccounts(count: accounts.length)
                else ...[
                  const SizedBox(height: 12),
                  _Breakdown(inAccounts: inAccounts, loans: loans),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Net worth", with the eye that shows or hides the card's amounts.
class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(netWorthShownProvider);
    const onCard = Colors.white;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Net worth',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: onCard.withValues(alpha: 0.8)),
          ),
        ),
        IconButton(
          tooltip: shown ? 'Hide amounts' : 'Show amounts',
          // The icon shows how things are now: crossed out while hidden.
          icon: Icon(
            shown ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            size: 20,
          ),
          color: onCard.withValues(alpha: 0.9),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => ref.read(netWorthShownProvider.notifier).toggle(),
        ),
      ],
    );
  }
}

/// One amount on the green card, or its mask while hidden. Every amount on
/// the card goes through here, so hiding can't miss one.
class _CardAmount extends ConsumerWidget {
  const _CardAmount({required this.cents, required this.mask, this.style});

  final int cents;
  final String mask;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(netWorthShownProvider);

    return Text(
      shown ? Money.format(cents) : mask,
      // What a screen reader says, instead of reading out the dots.
      semanticsLabel: shown ? null : 'Amount hidden',
      maxLines: 1,
      softWrap: false,
      style: style,
    );
  }
}

/// Shrinks [child] when it is wider than the space it has, so a long amount
/// or label is never cut off.
class _FitToWidth extends StatelessWidget {
  const _FitToWidth({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: child,
    );
  }
}

/// "Across 2 accounts", shown when nothing is owed either way. Tapping it
/// opens the Accounts page.
class _AcrossAccounts extends StatelessWidget {
  const _AcrossAccounts({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final soft = Colors.white.withValues(alpha: 0.8);

    // A see-through Material, so the tap ripple is drawn on top of the card's
    // green instead of being hidden under it.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => context.go('/accounts'),
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          // Tall enough to tap comfortably.
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  'Across $count ${count == 1 ? 'account' : 'accounts'}',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: soft),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: soft),
            ],
          ),
        ),
      ),
    );
  }
}

/// The parts of net worth in one slim, see-through strip: what is in the
/// accounts, then a column for each side (owed to you, you owe) that still has
/// money to be paid. Tapping a column opens its page.
class _Breakdown extends ConsumerWidget {
  const _Breakdown({required this.inAccounts, required this.loans});

  final int inAccounts;
  final List<LoanWithPayments> loans;

  /// Opens the Loans page on the side that was tapped.
  void _openLoans(BuildContext context, WidgetRef ref, LoanDirection side) {
    ref.read(loanSideProvider.notifier).show(side);
    context.go('/loans');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final columns = [
      _StripColumn(
        label: 'Accounts',
        cents: inAccounts,
        onTap: () => context.go('/accounts'),
      ),
      for (final side in LoanDirection.values)
        if (totalRemainingCents(loans, side) > 0)
          _StripColumn(
            label: side.label,
            cents: totalRemainingCents(loans, side),
            overdue: overdueCount(loans, side),
            onTap: () => _openLoans(context, ref, side),
          ),
    ];

    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      // The lines and tap areas are as tall as the tallest column.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, column) in columns.indexed) ...[
              if (i > 0)
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  indent: 10,
                  endIndent: 10,
                  color: Colors.white.withValues(alpha: 0.28),
                ),
              Expanded(child: column),
            ],
          ],
        ),
      ),
    );
  }
}

/// One part of the strip: a label with an arrow, and an amount. The whole
/// column can be pressed.
class _StripColumn extends StatelessWidget {
  const _StripColumn({
    required this.label,
    required this.cents,
    required this.onTap,
    this.overdue = 0,
  });

  final String label;
  final int cents;

  /// How many loans are overdue, shown as an amber note (0 = no note).
  final int overdue;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onCard = Colors.white;
    final soft = onCard.withValues(alpha: 0.85);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _FitToWidth(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelMedium?.copyWith(color: soft),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 14, color: soft),
                ],
              ),
            ),
            const SizedBox(height: 2),
            _FitToWidth(
              child: _CardAmount(
                cents: cents,
                mask: _partMask,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: onCard,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (overdue > 0) ...[
              const SizedBox(height: 2),
              _FitToWidth(
                child: Text(
                  '$overdue overdue',
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    // A light amber, readable on the dark green.
                    color: Color.lerp(
                      context.appColors.warning,
                      Colors.white,
                      0.5,
                    ),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
