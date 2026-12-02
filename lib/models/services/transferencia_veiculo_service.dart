import 'package:flutter/material.dart';
import 'servico_base.dart';

class TransferenciaVeiculoService extends ServicoBase {
  const TransferenciaVeiculoService()
      : super(
          id: 'transferencia_veiculo',
          titulo: 'Transferência de Propriedade',
          subtitulo: 'Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          valorHonorarios: 1.00,
          orientacoes:
              '1. CRV / ATPV-e assinado pelo vendedor e comprador com firma reconhecida.\n'
              '2. Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.\n'
              '3. CNH do novo proprietário.',
          documentosExigidos: const [
            'ATPV-e / CRV Assinado',
            'CNH do Comprador',
          ],
          icone: Icons.swap_horiz,
          isCnpj: false,
        );
}
