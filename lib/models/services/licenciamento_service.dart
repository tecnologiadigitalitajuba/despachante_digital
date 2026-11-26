import 'package:flutter/material.dart';
import 'servico_base.dart';

class LicenciamentoService extends ServicoBase {
  const LicenciamentoService()
      : super(
          id: 'licenciamento_anual',
          titulo: 'Licenciamento Anual (CRLV-e)',
          subtitulo: 'Renovação do documento do veículo',
          valorHonorarios: 1.00,
          orientacoes:
              '1. Emissão do CRLV-e atualizado do exercício corrente.\n'
              '2. Não pode haver débitos impeditivos no DETRAN (IPVA ou multas pendentes).\n'
              '3. Envie cópia do CRLV anterior ou documento do proprietário.',
          documentosExigidos: const [
            'CRLV Anterior ou Documento do Veículo',
            'CNH do Proprietário',
          ],
          icone: Icons.verified,
          isCnpj: false,
        );
}
