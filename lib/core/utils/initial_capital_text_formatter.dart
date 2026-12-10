import 'package:flutter/services.dart';

/// Capitalizes the first letter while preserving the rest of the user's text.
class InitialCapitalTextFormatter extends TextInputFormatter {
  const InitialCapitalTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final match = RegExp(r'\p{L}', unicode: true).firstMatch(newValue.text);
    if (match == null) return newValue;
    final letter = match.group(0)!;
    final upper = letter.toUpperCase();
    if (letter == upper) return newValue;
    final delta = upper.length - letter.length;
    int offset(int value) => value < match.end ? value : value + delta;
    return newValue.copyWith(
      text: newValue.text.replaceRange(match.start, match.end, upper),
      selection: TextSelection(
        baseOffset: offset(newValue.selection.baseOffset),
        extentOffset: offset(newValue.selection.extentOffset),
        affinity: newValue.selection.affinity,
        isDirectional: newValue.selection.isDirectional,
      ),
    );
  }
}
