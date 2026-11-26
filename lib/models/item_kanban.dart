class ItemKanban {
  final String numeroOs;
  final String tipo;
  final String nomeCliente;
  final String placaOuInfo;
  final String tempoDecorrido;
  final String? textoBotaoAcao;

  ItemKanban({
    required this.numeroOs,
    required this.tipo,
    required this.nomeCliente,
    required this.placaOuInfo,
    required this.tempoDecorrido,
    this.textoBotaoAcao,
  });

  // Getters de compatibilidade
  String get osNumber => numeroOs;
  String get type => tipo;
  String get clientName => nomeCliente;
  String get plateOrInfo => placaOuInfo;
  String get timeAgo => tempoDecorrido;
  String? get actionButtonText => textoBotaoAcao;
}
