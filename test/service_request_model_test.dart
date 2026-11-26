import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/models/solicitacao_servico.dart';

void main() {
  test('reads Firestore timestamps and storage attachment paths', () {
    final createdAt = DateTime.utc(2026, 11, 22, 12);
    final request = SolicitacaoServico.fromJson({
      'id': 'request-1',
      'idServico': 'transferencia_veiculo',
      'nomeServico': 'Transferência',
      'criadoEm': Timestamp.fromDate(createdAt),
      'campos': {'plate': 'ABC1234'},
      'anexos': [
        {
          'tipoDocumento': 'CNH do Comprador',
          'nomeArquivo': 'cnh.pdf',
          'caminhoLocal': 'storage://solicitacoes/request-1/uid/cnh.pdf',
        },
      ],
    });

    expect(request.createdAt.isAtSameMomentAs(createdAt), isTrue);
    expect(request.fields, {'plate': 'ABC1234'});
    expect(request.attachments, hasLength(1));
    expect(
      request.attachments.single.localPath,
      'storage://solicitacoes/request-1/uid/cnh.pdf',
    );
  });

  test('reads legacy attachment aliases and timestamp maps', () {
    final request = SolicitacaoServico.fromJson({
      'id': 'legacy-request',
      'createdAt': {'_seconds': 1795348800, '_nanoseconds': 0},
      'fields': {'phone': 123456789},
      'attachments': [
        {
          'documentType': 'Nota fiscal',
          'fileName': 'nota.pdf',
          'localPath': 'storage://solicitacoes/legacy/uid/nota.pdf',
        },
      ],
    });

    expect(
      request.createdAt,
      DateTime.fromMillisecondsSinceEpoch(1795348800000),
    );
    expect(request.customerPhone, '123456789');
    expect(request.attachments.single.documentType, 'Nota fiscal');
  });
}
