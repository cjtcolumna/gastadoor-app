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

/// The green card at the top of Home.
///
/// Net worth is what is in your accounts, plus what people still owe you,
/// minus what you still owe. So lending money doesn't look like losing it, and
/// borrowing doesn't look like gaining it. While money is owed either way, a
/// slim strip shows the parts. Otherwise the card is just the total and how
/// many accounts it is across.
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
    const onCard = Colors.white;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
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
          Text(
            'Net worth',
            style: theme.textTheme.titleSmall?.copyWith(
              color: onCard.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 4),
          _FitToWidth(
            child: Text(
              Money.format(inAccounts + owedToYou - youOwe),
              maxLines: 1,
              style: theme.textTheme.displaySmall?.copyWith(
                color: onCard,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
              ),
            ),
          ),
          if (owedToYou == 0 && youOwe == 0) ...[
            const SizedBox(height: 4),
            Text(
              'Across ${accounts.length} '
              '${accounts.length == 1 ? 'account' : 'accounts'}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: onCard.withValues(alpha: 0.8),
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            _Breakdown(inAccounts: inAccounts, loans: loans),
          ],
        ],
      ),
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

/// The parts of net worth in one slim, see-through strip: what is in the
/// accounts, then a column for each side (owed to you, you owe) that still has
/// money to be paid.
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
      _StripColumn(label: 'Accounts', cents: inAccounts),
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

/// One part of the strip: a label and an amount. With [onTap] it also shows an
/// arrow and can be pressed.
class _StripColumn extends StatelessWidget {
  const _StripColumn({
    required this.label,
    required this.cents,
    this.overdue = 0,
    this.onTap,
  });

  final String label;
  final int cents;

  /// How many loans are overdue, shown as an amber note (0 = no note).
  final int overdue;
  final VoidCallback? onTap;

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
                  if (onTap != null)
                    Icon(Icons.chevron_right_rounded, size: 14, color: soft),
                ],
              ),
            ),
            const SizedBox(height: 2),
            _FitToWidth(
              child: Text(
                Money.format(cents),
                maxLines: 1,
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
