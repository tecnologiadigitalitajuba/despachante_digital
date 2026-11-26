import 'package:flutter/material.dart';

class ModeloProcesso {
  final String numeroOs;
  final String titulo;
  final String textoStatus;
  final Color corStatus;
  final String veiculo;
  final String placa;
  final double progresso;
  final List<String> etapas;
  final int indiceEtapaAtual;
  final String dataPrevisao;
  final double? valorPendente;

  ModeloProcesso({
    required this.numeroOs,
    required this.titulo,
    required this.textoStatus,
    required this.corStatus,
    required this.veiculo,
    required this.placa,
    required this.progresso,
    required this.etapas,
    required this.indiceEtapaAtual,
    required this.dataPrevisao,
    this.valorPendente,
  });

  // Getters de compatibilidade
  String get osNumber => numeroOs;
  String get title => titulo;
  String get statusText => textoStatus;
  Color get statusColor => corStatus;
  String get vehicle => veiculo;
  String get plate => placa;
  double get progress => progresso;
  List<String> get steps => etapas;
  int get currentStepIndex => indiceEtapaAtual;
  String get forecastDate => dataPrevisao;
  double? get pendingAmount => valorPendente;
}
