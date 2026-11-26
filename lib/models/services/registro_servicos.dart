import 'servico_base.dart';
import 'emplacamento_pf_service.dart';
import 'emplacamento_pj_service.dart';
import 'emplacamento_moto_service.dart';
import 'licenciamento_service.dart';
import 'transferencia_veiculo_service.dart';

/// Registro de todos os serviços do aplicativo.
class RegistroServicos {
  static final List<ServicoBase> todosServicos = [
    EmplacamentoPfService(),
    EmplacamentoPjService(),
    EmplacamentoMotoService(),
    TransferenciaVeiculoService(),
    LicenciamentoService(),
  ];

  static ServicoBase obterPorId(String id) {
    return todosServicos.firstWhere(
      (s) => s.id == id,
      orElse: () => todosServicos.first,
    );
  }
}

typedef ServiceRegistry = RegistroServicos;
