import 'package:flutter/services.dart';

class BrazilianPhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final limited = digits.length > 11 ? digits.substring(0, 11) : digits;

    final formatted = StringBuffer();
    for (var i = 0; i < limited.length; i++) {
      if (i == 0) formatted.write('(');
      if (i == 2) formatted.write(') ');
      if (limited.length == 11 && i == 7) formatted.write('-');
      if (limited.length <= 10 && i == 6) formatted.write('-');
      formatted.write(limited[i]);
    }

    return TextEditingValue(
      text: formatted.toString(),
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class EmailFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final email = newValue.text.replaceAll(RegExp(r'\s'), '').toLowerCase();
    return TextEditingValue(
      text: email,
      selection: TextSelection.collapsed(offset: email.length),
    );
  }
}

class BrazilianPlateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final characters = newValue.text.toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    final plate = characters.length > 7
        ? characters.substring(0, 7)
        : characters;
    final isMercosul = plate.length > 4 && RegExp(r'[A-Z]').hasMatch(plate[4]);
    final formatted = !isMercosul && plate.length > 3
        ? '${plate.substring(0, 3)}-${plate.substring(3)}'
        : plate;

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
