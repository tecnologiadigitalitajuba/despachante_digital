import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/utils/input_formatters.dart';

void main() {
  test('formats old Brazilian plates with a hyphen', () {
    const oldValue = TextEditingValue.empty;
    const newValue = TextEditingValue(text: 'abc1234');

    final result = BrazilianPlateFormatter().formatEditUpdate(
      oldValue,
      newValue,
    );

    expect(result.text, 'ABC-1234');
  });

  test('keeps Mercosul plates without a hyphen', () {
    const oldValue = TextEditingValue.empty;
    const newValue = TextEditingValue(text: 'bra2e19');

    final result = BrazilianPlateFormatter().formatEditUpdate(
      oldValue,
      newValue,
    );

    expect(result.text, 'BRA2E19');
  });
}
