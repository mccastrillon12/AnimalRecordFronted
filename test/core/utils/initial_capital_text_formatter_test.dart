import 'package:animal_record/core/utils/initial_capital_text_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = InitialCapitalTextFormatter();

  test('capitalizes typed and pasted text without changing other letters', () {
    for (final entry in {
      'luna': 'Luna',
      'álamo del Río': 'Álamo del Río',
      '  12 ñandú': '  12 Ñandú',
      'LUNA': 'LUNA',
      '123': '123',
      '': '',
    }.entries) {
      final value = TextEditingValue(
        text: entry.key,
        selection: TextSelection.collapsed(offset: entry.key.length),
      );
      final result = formatter.formatEditUpdate(TextEditingValue.empty, value);
      expect(result.text, entry.value);
      expect(result.selection, value.selection);
    }
  });

  test('does not interrupt active keyboard composition', () {
    const value = TextEditingValue(
      text: 'á',
      composing: TextRange(start: 0, end: 1),
    );
    expect(formatter.formatEditUpdate(TextEditingValue.empty, value), value);
  });
}
