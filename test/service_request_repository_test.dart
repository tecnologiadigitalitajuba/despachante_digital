import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aprendizado_flutter/models/solicitacao_servico.dart';
import 'package:aprendizado_flutter/services/service_request_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('requests are saved and restored from local preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = ServiceRequestRepository();
    final request = SolicitacaoServico(
      id: 'request-1',
      idServico: 'ipva',
      nomeServico: 'Guia de IPVA',
      nomeCliente: 'Cliente de teste',
      telefoneCliente: '31999998888',
      criadoEm: DateTime(2026, 11, 10),
      campos: const {'plate': 'BRA2E19', 'renavam': '00918237461'},
      anexos: const [
        AnexoSolicitacaoServico(
          tipoDocumento: 'CRLV',
          nomeArquivo: 'crlv.jpg',
          caminhoLocal: '/private/crlv.jpg',
        ),
      ],
    );

    await repository.save(request);
    final saved = await repository.loadAll();

    expect(saved, hasLength(1));
    expect(saved.single.toJson(), request.toJson());
  });
}
