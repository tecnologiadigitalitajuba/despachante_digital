import 'package:flutter/material.dart';

/// Classe base abstrata para todos os serviços do despachante.
abstract class ServicoBase {
  final String id;
  final String titulo;
  final String subtitulo;
  final double valorHonorarios;
  final String orientacoes;
  final List<String> documentosExigidos;
  final IconData icone;
  final bool isCnpj;
  final bool ativo;

  const ServicoBase({
    required this.id,
    required this.titulo,
    required this.subtitulo,
    required this.valorHonorarios,
    required this.orientacoes,
    required this.documentosExigidos,
    required this.icone,
    this.isCnpj = false,
    this.ativo = true,
  });

  List<String> documentosPendentes(Set<String> anexados) => documentosExigidos
      .where((documento) => !anexados.contains(documento))
      .toList(growable: false);
}

typedef BaseService = ServicoBase;
