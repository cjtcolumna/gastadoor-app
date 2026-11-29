import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/loan.dart';
import 'loan_words.dart';

/// The Owed to you | You owe toggle at the top of the Loans page. The chosen
/// side is tinted green or red, like the Expense | Income switch.
class LoanSideSwitch extends StatelessWidget {
  const LoanSideSwitch({
    super.key,
    required this.side,
    required this.onChanged,
  });

  final LoanDirection side;
  final ValueChanged<LoanDirection> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return SegmentedButton<LoanDirection>(
      segments: [
        for (final direction in LoanDirection.values)
          ButtonSegment(
            value: direction,
            label: Text(direction.label, textAlign: TextAlign.center),
            icon: Icon(direction.arrow),
          ),
      ],
      selected: {side},
      // Keep each side's own icon when selected (no check mark swap).
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: side.softColor(colors),
        selectedForegroundColor: side.color(colors),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}
