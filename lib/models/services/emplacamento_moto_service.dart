import 'package:flutter/material.dart';
import 'servico_base.dart';

class EmplacamentoMotoService extends ServicoBase {
  const EmplacamentoMotoService()
      : super(
          id: '1_emplacamento_moto',
          titulo: '1º Emplacamento Moto',
          subtitulo: 'Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          valorHonorarios: 1.00,
          orientacoes:
              '1. Moto 0km com Nota Fiscal emitida há menos de 30 dias.\n'
              '2. Envie foto nítida da Nota Fiscal (DANFE) e CNH do proprietário.\n'
              '3. Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          documentosExigidos: const [
            'Nota Fiscal da Moto (DANFE)',
            'CNH do Proprietário (CPF)',
          ],
          icone: Icons.two_wheeler,
          isCnpj: false,
        );
}
