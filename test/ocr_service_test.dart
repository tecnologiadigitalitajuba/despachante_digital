import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/services/ocr_service.dart';

void main() {
  test(
    'OCR returns only fields explicitly allowed for the selected service',
    () {
      const text = '''
PLACA: BRA2E19
RENAVAM: 00918237461
CHASSI: 9BWZZZ377VT004251
VENDEDOR: JOAO DA SILVA
CPF DO VENDEDOR: 123.456.789-09
COMPRADOR: MARIA DE SOUZA
CPF DO COMPRADOR: 987.654.321-00
DATA DA VENDA: 10/11/2026
''';

      final result = OcrService.extractAllowedFields(text, {
        'plate',
        'renavam',
      });

      expect(result, {'plate': 'BRA2E19', 'renavam': '00918237461'});
    },
  );

  test('transfer OCR extracts only receipt-related data when authorized', () {
    const text = '''
PLACA: BRA2E19
RENAVAM: 00918237461
VENDEDOR: JOAO DA SILVA
CPF DO VENDEDOR: 123.456.789-09
COMPRADOR: MARIA DE SOUZA
CPF DO COMPRADOR: 987.654.321-00
DATA DA VENDA: 10/11/2026
''';

    final result = OcrService.extractAllowedFields(text, {
      'plate',
      'sellerName',
      'sellerCpf',
      'buyerName',
      'buyerCpf',
      'saleDate',
    });

    expect(result, {
      'plate': 'BRA2E19',
      'sellerCpf': '123.456.789-09',
      'buyerCpf': '987.654.321-00',
      'sellerName': 'JOAO DA SILVA',
      'buyerName': 'MARIA DE SOUZA',
      'saleDate': '10/11/2026',
    });
    expect(result.values, isNot(contains('00918237461')));
  });
}
