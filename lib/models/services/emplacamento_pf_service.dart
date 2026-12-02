import 'package:flutter/material.dart';
import 'servico_base.dart';

class EmplacamentoPfService extends ServicoBase {
  const EmplacamentoPfService()
      : super(
          id: '1_emplacamento_pf',
          titulo: '1º Emplacamento Carro (Pessoa Física)',
          subtitulo: 'Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          valorHonorarios: 1.00,
          orientacoes:
              '1. Veículo 0km com Nota Fiscal emitida há menos de 30 dias.\n'
              '2. Envie foto nítida da Nota Fiscal (DANFE) e CNH do proprietário.\n'
              '3. Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          documentosExigidos: const [
            'Nota Fiscal do Veículo (DANFE)',
            'CNH do Proprietário (CPF)',
          ],
          icone: Icons.directions_car,
          isCnpj: false,
        );
}
