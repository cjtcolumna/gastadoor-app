import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/screen_padding.dart';
import '../../../core/widgets/skeleton.dart';
import '../../accounts/data/accounts_provider.dart';
import '../../accounts/domain/account.dart';
import '../data/loans_provider.dart';
import '../domain/loan.dart';
import '../domain/loan_summary.dart';
import 'loan_form_sheet.dart';
import 'loan_payment_sheet.dart';
import 'loan_status_pill.dart';
import 'loan_words.dart';

/// One loan: how much is left, every repayment, and buttons to record a new
/// one, edit, or delete.
class LoanDetailScreen extends ConsumerWidget {
  const LoanDetailScreen({super.key, required this.loanId});

  final String loanId;

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return sure == true;
  }

  void _showError(BuildContext context, Object e) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }

  Future<void> _deleteLoan(
    BuildContext context,
    WidgetRef ref,
    LoanDirection direction,
  ) async {
    final sure = await _confirm(
      context,
      title: 'Delete this loan?',
      message: direction.deleteLoanMessage,
      action: 'Delete',
    );
    if (!sure || !context.mounted) return;
    try {
      await ref.read(loansProvider.notifier).remove(loanId);
      // Back to the list, in whichever tab it was opened from.
      if (context.mounted) {
        context.canPop() ? context.pop() : context.go('/loans');
      }
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  Future<void> _deletePayment(
    BuildContext context,
    WidgetRef ref,
    LoanDirection direction,
    LoanPayment payment,
  ) async {
    final sure = await _confirm(
      context,
      title: direction.deletePaymentTitle,
      message: direction.deletePaymentMessage(payment.amountCents),
      action: 'Delete',
    );
    if (!sure || !context.mounted) return;
    try {
      await ref.read(loansProvider.notifier).removePayment(payment.id);
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(loanByIdProvider(loanId));
    final loan = async.value;

    if (async.hasError && loan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan')),
        body: ErrorView(
          error: async.error!,
          title: "Couldn't load this loan",
          onRetry: () => ref.invalidate(loansProvider),
        ),
      );
    }
    if (!async.hasValue) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan')),
        body: const SkeletonPage(cards: 2),
      );
    }
    if (loan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan')),
        body: const Center(child: Text('This loan is gone.')),
      );
    }

    final accounts = ref.watch(accountsProvider).value ?? const [];
    final direction = loan.loan.direction;

    return Scaffold(
      appBar: AppBar(
        title: Text(loan.loan.person),
        actions: [
          IconButton(
            tooltip: 'Edit loan',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => showLoanFormSheet(context, existing: loan.loan),
          ),
          IconButton(
            tooltip: 'Delete loan',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _deleteLoan(context, ref, direction),
          ),
        ],
      ),
      body: ListView(
        padding: screenPadding(context),
        children: [
          _SummaryCard(loan: loan, accounts: accounts),
          if (!loan.isPaid) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => showLoanPaymentSheet(context, loan: loan),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(direction.paymentTitle),
            ),
          ],
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              direction.paymentsHeading,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (loan.payments.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    direction.noPayments,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final p in loan.payments.reversed)
                    _PaymentTile(
                      direction: direction,
                      payment: p,
                      accounts: accounts,
                      onDelete: () =>
                          _deletePayment(context, ref, direction, p),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Still owed" with a progress bar, then the loan's details.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.loan, required this.accounts});

  final LoanWithPayments loan;
  final List<Account> accounts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final direction = loan.loan.direction;
    final total = loan.loan.amountCents;
    final status = loan.statusOn(DateTime.now());
    // For the bar only, so a double is fine here (it is not money).
    final share = total == 0 ? 0.0 : loan.paidCents / total;
    final note = dueNote(loan);
    final loanNote = loan.loan.note;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              loan.isPaid ? direction.paidTitle : direction.stillOwedTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(loan.isPaid ? total : loan.remainingCents),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: loan.isPaid ? colors.income : null,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: share.clamp(0.0, 1.0),
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              direction.progress(loan.paidCents, total),
              style: theme.textTheme.bodyMedium,
            ),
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
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: status == LoanStatus.overdue
                          ? colors.expense
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const Divider(height: 28),
            Text(
              '${direction.pastVerb} ${fullDate(loan.loan.lentOn)}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              _accountText(
                loan.loan.accountId,
                accounts,
                withAccount: direction.loanAccountPrefix,
                noAccount: 'No account was changed',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (loanNote != null) ...[
              const SizedBox(height: 8),
              Text(loanNote, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

/// One payment: amount, date, the account it changed, and a delete button.
class _PaymentTile extends StatelessWidget {
  const _PaymentTile({
    required this.direction,
    required this.payment,
    required this.accounts,
    required this.onDelete,
  });

  final LoanDirection direction;
  final LoanPayment payment;
  final List<Account> accounts;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final note = payment.note;

    return ListTile(
      title: Text(
        Money.format(payment.amountCents),
        style: theme.textTheme.titleMedium?.copyWith(
          color: direction.color(context.appColors),
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '${friendlyDate(payment.paidOn)} · '
        '${_accountText(payment.accountId, accounts, withAccount: direction.paymentAccountPrefix, noAccount: 'No account changed')}'
        '${note == null ? '' : '\n$note'}',
      ),
      isThreeLine: note != null,
      trailing: IconButton(
        tooltip: direction.deletePaymentTooltip,
        icon: const Icon(Icons.delete_outline_rounded),
        onPressed: onDelete,
      ),
    );
  }
}

/// "Taken from GoTyme", "Added to Cash", or [noAccount] when no account was
/// touched. An account that is archived (not in [accounts]) shows as such.
String _accountText(
  String? accountId,
  List<Account> accounts, {
  required String withAccount,
  required String noAccount,
}) {
  if (accountId == null) return noAccount;
  final name = accounts.where((a) => a.id == accountId).firstOrNull?.name;
  return '$withAccount ${name ?? 'an archived account'}';
}
