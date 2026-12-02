import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/models/catalogo_servicos.dart';
import 'package:aprendizado_flutter/models/services/emplacamento_moto_service.dart';
import 'package:aprendizado_flutter/models/services/emplacamento_pf_service.dart';
import 'package:aprendizado_flutter/models/services/transferencia_veiculo_service.dart';

void main() {
  test('service catalog includes requested Minas Gerais services', () {
    expect(
      catalogoServicos.map((service) => service.id),
      containsAll([
        'transfer',
        'first_registration',
        '1_emplacamento_moto',
        'crlv',
        'crv_copy',
        'ipva',
        'licensing',
        'fines',
        'other',
      ]),
    );
  });

  test('OCR fields are limited by service and selected document', () {
    final transfer = servicoPorId('transfer');
    final receiptFields = transfer.ocrFieldsFor(
      'ATPV-e / recibo de compra e venda',
    );
    final crlvFields = transfer.ocrFieldsFor('CRLV');

    expect(
      receiptFields,
      containsAll(['buyerCpf', 'sellerCpf', 'plate', 'renavam']),
    );
    expect(crlvFields, containsAll(['plate', 'renavam', 'chassis']));
    expect(crlvFields, isNot(contains('buyerCpf')));
    expect(servicoPorId('ipva').ocrFieldsFor('CRLV'), {'plate', 'renavam'});
    expect(servicoPorId('other').ocrFieldsFor('CRLV'), isEmpty);
  });

  test('catalog requires invoice and CNH for first registration', () {
    final service = servicoPorId('first_registration');
    expect(service.missingRequiredDocumentTypes({'Nota fiscal do veículo'}), [
      'CNH do Proprietário (CPF)',
    ]);
    expect(
      service.missingRequiredDocumentTypes(service.requiredDocumentTypes),
      isEmpty,
    );
  });

  test('catalog requires ATPV-e and CNH for transfer', () {
    final service = servicoPorId('transfer');
    expect(service.missingRequiredDocumentTypes({'CNH do Comprador'}), [
      'ATPV-e / recibo de compra e venda',
    ]);
  });

  test('required uploads include invoice and CNH for new vehicles', () {
    final service = EmplacamentoPfService();
    expect(service.documentosPendentes({service.documentosExigidos.first}), [
      'CNH do Proprietário (CPF)',
    ]);
    expect(
      service.documentosPendentes(service.documentosExigidos.toSet()),
      isEmpty,
    );
  });

  test('transfer requires both ATPV-e and buyer CNH', () {
    final service = TransferenciaVeiculoService();
    expect(service.documentosExigidos, [
      'ATPV-e / CRV Assinado',
      'CNH do Comprador',
    ]);
    expect(service.documentosPendentes({'CNH do Comprador'}), [
      'ATPV-e / CRV Assinado',
    ]);
  });

  test('Emplacamento moto requires moto invoice and CNH', () {
    final service = const EmplacamentoMotoService();
    expect(service.id, '1_emplacamento_moto');
    expect(service.documentosExigidos, [
      'Nota Fiscal da Moto (DANFE)',
      'CNH do Proprietário (CPF)',
    ]);
    expect(
      service.documentosPendentes({service.documentosExigidos.first}),
      ['CNH do Proprietário (CPF)'],
    );
  });
}
