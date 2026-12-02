import 'package:flutter/material.dart';
import 'servico_base.dart';

class EmplacamentoPjService extends ServicoBase {
  const EmplacamentoPjService()
      : super(
          id: '1_emplacamento_pj',
          titulo: '1º Emplacamento Carro (Pessoa Jurídica - CNPJ)',
          subtitulo: 'Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          valorHonorarios: 1.00,
          orientacoes:
              '1. Nota Fiscal emitida em nome da empresa (CNPJ).\n'
              '2. Cartão CNPJ atualizado e Contrato Social consolidado.\n'
              '3. Já incluso Taxa do Detran + Taxa de Vistoria + placa e levamos o veículo na vistoria.',
          documentosExigidos: const [
            'Nota Fiscal do Veículo (DANFE)',
            'Contrato Social / Estatuto',
            'Documento do Sócio Administrador',
          ],
          icone: Icons.business,
          isCnpj: true,
        );
}
