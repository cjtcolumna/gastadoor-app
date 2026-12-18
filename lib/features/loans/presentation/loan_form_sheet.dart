import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/amount_hero_field.dart';
import '../../accounts/data/accounts_provider.dart';
import '../data/loans_provider.dart';
import '../domain/loan.dart';
import '../domain/loan_summary.dart';
import 'loan_fields.dart';
import 'loan_words.dart';

/// Opens the form for a new loan going [direction] (lend or borrow), or to
/// edit [existing] (who, due date, note). For a new loan, [person] fills in
/// the name box.
Future<void> showLoanFormSheet(
  BuildContext context, {
  Loan? existing,
  LoanDirection direction = LoanDirection.lent,
  String? person,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true, // above the floating tab bar
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        LoanFormSheet(existing: existing, direction: direction, person: person),
  );
}

class LoanFormSheet extends ConsumerStatefulWidget {
  const LoanFormSheet({
    super.key,
    this.existing,
    this.direction = LoanDirection.lent,
    this.person,
  });

  /// A name to start with, for a new loan. Ignored when editing.
  final String? person;

  /// The loan being edited, or null for a new one.
  final Loan? existing;

  /// For a new loan: lending or borrowing. When editing, the loan's own
  /// direction is used, because it can't be changed.
  final LoanDirection direction;

  @override
  ConsumerState<LoanFormSheet> createState() => _LoanFormSheetState();
}

class _LoanFormSheetState extends ConsumerState<LoanFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _personController = TextEditingController(
    text: widget.existing?.person ?? widget.person,
  );
  late final _amountController = TextEditingController();
  late final _noteController = TextEditingController(
    text: widget.existing?.note,
  );
  late DateTime _lentOn = widget.existing?.lentOn ?? dateOnly(DateTime.now());
  late DateTime? _dueOn = widget.existing?.dueOn;

  // Does this loan change an account? Yes, unless you turn it off (for
  // example for a loan made before you started tracking).
  bool _useAccount = true;
  String? _accountId;

  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.existing != null;

  LoanDirection get _direction =>
      widget.existing?.direction ?? widget.direction;

  @override
  void dispose() {
    _personController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  /// The account that is picked, or the first one until you pick another.
  String? get _effectiveAccountId =>
      _accountId ?? ref.read(accountsProvider).value?.firstOrNull?.id;

  Future<void> _pickLentOn() async {
    final picked = await pickLoanDate(context, initial: _lentOn);
    if (picked == null) return;
    setState(() {
      _lentOn = picked;
      // A due date can't be before the day the money changed hands.
      final due = _dueOn;
      if (due != null && due.isBefore(picked)) _dueOn = null;
    });
  }

  Future<void> _pickDueOn() async {
    final picked = await pickLoanDate(
      context,
      initial: _dueOn ?? _lentOn,
      firstDate: _lentOn,
    );
    if (picked != null) setState(() => _dueOn = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final person = _personController.text.trim();
    final note = _noteController.text;
    final due = _dueOn;

    if (due != null && due.isBefore(_lentOn)) {
      setState(() => _error = _direction.dueTooEarly);
      return;
    }
    final accountId = _useAccount ? _effectiveAccountId : null;
    if (!_isEditing && _useAccount && accountId == null) {
      setState(
        () => _error =
            'Pick an account, or turn the switch off to leave accounts alone.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final loans = ref.read(loansProvider.notifier);
      final existing = widget.existing;
      if (existing == null) {
        await loans.add(
          direction: _direction,
          person: person,
          amountCents: Money.parseToCents(_amountController.text)!,
          lentOn: _lentOn,
          dueOn: due,
          note: note,
          accountId: accountId,
        );
      } else {
        await loans.saveDetails(
          existing.copyWith(
            person: person,
            dueOn: due,
            note: note.trim().isEmpty ? null : note.trim(),
          ),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  /// "Save" when editing. Otherwise "Lend" or "Borrow", filled in as you type.
  String get _buttonLabel => _isEditing
      ? 'Save'
      : _direction.loanButton(
          Money.parseToCents(_amountController.text),
          _personController.text.trim(),
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final existing = widget.existing;
    final direction = _direction;
    final recent = [
      for (final group in groupByPerson(
        ref.watch(loansProvider).value ?? [],
        direction,
      ))
        group.person,
    ].take(6).toList();

    // The fields scroll; the big button stays pinned below them.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isEditing ? 'Edit loan' : 'New loan',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  if (existing == null)
                    AmountHeroField(
                      controller: _amountController,
                      color: theme.colorScheme.onSurface,
                      autofocus: true,
                      enabled: !_saving,
                    ),
                  LoanSectionLabel(direction.whoLabel),
                  if (existing == null)
                    RecentPeople(
                      names: recent,
                      onPick: _saving
                          ? null
                          : (name) =>
                                setState(() => _personController.text = name),
                    ),
                  TextFormField(
                    key: const Key('loan-person'),
                    controller: _personController,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Mark',
                      // Hide the "0/80" counter; the limit still applies.
                      counterText: '',
                    ),
                    textCapitalization: TextCapitalization.words,
                    maxLength: 80,
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                  ),
                  if (existing == null) ...[
                    const SizedBox(height: 16),
                    // Rebuilds as you type, so the balance preview is live.
                    ListenableBuilder(
                      listenable: _amountController,
                      builder: (context, _) => AccountChoice(
                        title: direction.loanAccountTitle,
                        onHelp: direction.loanAccountOnHelp,
                        offHelp: direction.loanAccountOffHelp,
                        useAccount: _useAccount,
                        accountId: _effectiveAccountId,
                        amountCents: Money.parseToCents(_amountController.text),
                        moneyLeaves: direction.loanTakesMoney,
                        overdrawnHint:
                            'If you lent it before you started tracking, turn '
                            'the switch off.',
                        enabled: !_saving,
                        onUseAccountChanged: (v) =>
                            setState(() => _useAccount = v),
                        onAccountPicked: (id) =>
                            setState(() => _accountId = id),
                      ),
                    ),
                  ],
                  if (existing != null) ...[
                    // The amount can't be changed once the loan exists.
                    LoanSectionLabel(direction.amountLabel),
                    Text(
                      Money.format(existing.amountCents),
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'To change the amount, delete the loan and add it '
                      'again.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ] else ...[
                    LoanSectionLabel(direction.dateLabel),
                    LoanDateButton(
                      key: const Key('date-lent'),
                      date: _lentOn,
                      onTap: _saving ? null : _pickLentOn,
                    ),
                  ],
                  // The due date, with its shortcuts right under it.
                  const LoanSectionLabel('Due date'),
                  LoanDateButton(
                    key: const Key('date-due'),
                    date: _dueOn,
                    emptyText: 'No due date',
                    clearTooltip: 'Clear due date',
                    onTap: _saving ? null : _pickDueOn,
                    onClear: _saving
                        ? null
                        : () => setState(() => _dueOn = null),
                  ),
                  const SizedBox(height: 8),
                  DueShortcuts(
                    lentOn: _lentOn,
                    dueOn: _dueOn,
                    onChanged: _saving
                        ? null
                        : (date) => setState(() => _dueOn = date),
                  ),
                  const LoanSectionLabel('Notes'),
                  TextFormField(
                    key: const Key('loan-note'),
                    controller: _noteController,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      hintText: 'What was this for?',
                      // Hide the "0/500" counter; the limit still applies.
                      counterText: '',
                    ),
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, 8, 24, 16 + keyboard),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: 12),
              ],
              ListenableBuilder(
                listenable: Listenable.merge([
                  _amountController,
                  _personController,
                ]),
                builder: (context, _) => FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _saving
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Text(
                          _buttonLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
