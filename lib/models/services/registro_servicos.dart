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

  static double obterValorHonorarios({
    String? id,
    String? titulo,
    double? valorOriginal,
  }) {
    if (valorOriginal != null && valorOriginal > 0) return valorOriginal;
    if (id != null && id.isNotEmpty) {
      try {
        final match = todosServicos.firstWhere((s) => s.id == id);
        if (match.valorHonorarios > 0) return match.valorHonorarios;
      } catch (_) {}
    }
    if (titulo != null && titulo.isNotEmpty) {
      final titleLower = titulo.toLowerCase();
      try {
        final match = todosServicos.firstWhere(
          (s) =>
              s.titulo.toLowerCase().contains(titleLower) ||
              titleLower.contains(s.titulo.toLowerCase()),
        );
        if (match.valorHonorarios > 0) return match.valorHonorarios;
      } catch (_) {}
    }
    return 1.00;
  }
}

typedef ServiceRegistry = RegistroServicos;
