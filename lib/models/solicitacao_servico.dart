import 'package:cloud_firestore/cloud_firestore.dart';

class AnexoSolicitacaoServico {
  const AnexoSolicitacaoServico({
    required this.tipoDocumento,
    required this.nomeArquivo,
    required this.caminhoLocal,
  });

  final String tipoDocumento;
  final String nomeArquivo;
  final String caminhoLocal;

  // Getters de compatibilidade
  String get documentType => tipoDocumento;
  String get fileName => nomeArquivo;
  String get localPath => caminhoLocal;

  Map<String, Object?> toJson() => {
    'tipoDocumento': tipoDocumento,
    'nomeArquivo': nomeArquivo,
    'caminhoLocal': caminhoLocal,
    'documentType': tipoDocumento,
    'fileName': nomeArquivo,
    'localPath': caminhoLocal,
  };

  factory AnexoSolicitacaoServico.fromJson(Map<String, Object?> json) {
    return AnexoSolicitacaoServico(
      tipoDocumento:
          (json['tipoDocumento'] ?? json['documentType'] ?? 'Documento')
              .toString(),
      nomeArquivo: (json['nomeArquivo'] ?? json['fileName'] ?? 'arquivo')
          .toString(),
      caminhoLocal:
          (json['caminhoLocal'] ?? json['localPath'] ?? json['path'] ?? '')
              .toString(),
    );
  }
}

typedef ServiceRequestAttachment = AnexoSolicitacaoServico;

class SolicitacaoServico {
  const SolicitacaoServico({
    required this.id,
    required this.idServico,
    required this.nomeServico,
    required this.nomeCliente,
    required this.telefoneCliente,
    required this.criadoEm,
    required this.campos,
    required this.anexos,
    this.status = 'Aguardando Análise dos Documentos',
    this.vistoriaAgendada,
    this.placaAgendada,
  });

  final String id;
  final String idServico;
  final String nomeServico;
  final String nomeCliente;
  final String telefoneCliente;
  final DateTime criadoEm;
  final Map<String, String> campos;
  final List<AnexoSolicitacaoServico> anexos;
  final String status;
  final String? vistoriaAgendada;
  final String? placaAgendada;

  // Getters de compatibilidade
  String get serviceId => idServico;
  String get serviceName => nomeServico;
  String get customerName => nomeCliente;
  String get customerPhone => telefoneCliente;
  DateTime get createdAt => criadoEm;
  Map<String, String> get fields => campos;
  List<AnexoSolicitacaoServico> get attachments => anexos;

  Map<String, Object?> toJson() => {
    'id': id,
    'idServico': idServico,
    'nomeServico': nomeServico,
    'nomeCliente': nomeCliente,
    'telefoneCliente': telefoneCliente,
    'criadoEm': criadoEm.toIso8601String(),
    'status': status,
    if (vistoriaAgendada != null) 'vistoriaAgendada': vistoriaAgendada,
    if (placaAgendada != null) 'placaAgendada': placaAgendada,
    'campos': campos,
    'anexos': anexos.map((anexo) => anexo.toJson()).toList(),
    'serviceId': idServico,
    'serviceName': nomeServico,
    'customerName': nomeCliente,
    'customerPhone': telefoneCliente,
    'createdAt': criadoEm.toIso8601String(),
    'fields': campos,
    'attachments': anexos.map((anexo) => anexo.toJson()).toList(),
  };

  factory SolicitacaoServico.fromJson(Map<String, Object?> json) {
    final rawFields = json['campos'] ?? json['fields'];
    final fields = rawFields is Map
        ? rawFields.map<String, String>(
            (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
          )
        : <String, String>{};
    final rawAttachments = json['anexos'] ?? json['attachments'];
    final attachmentItems = rawAttachments is List
        ? rawAttachments
        : rawAttachments is Map
        ? rawAttachments.values.toList()
        : const <Object?>[];

    final nomeCliente =
        (json['nomeCliente'] ??
                json['clienteNome'] ??
                json['customerName'] ??
                fields['client'] ??
                fields['nome'] ??
                fields['nomeCliente'] ??
                'Cliente')
            .toString();

    final telefoneCliente =
        (json['telefoneCliente'] ??
                json['telefone'] ??
                json['customerPhone'] ??
                fields['phone'] ??
                fields['telefone'] ??
                fields['telefoneCliente'] ??
                '')
            .toString();

    return SolicitacaoServico(
      id: (json['id'] ?? 'REQ-${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      idServico: (json['idServico'] ?? json['serviceId'] ?? 'other').toString(),
      nomeServico: (json['nomeServico'] ?? json['serviceName'] ?? 'Serviço')
          .toString(),
      nomeCliente: nomeCliente,
      telefoneCliente: telefoneCliente,
      criadoEm: _parseDate(json['criadoEm'] ?? json['createdAt']),
      status: (json['status'] ?? 'Aguardando Análise dos Documentos')
          .toString(),
      vistoriaAgendada: json['vistoriaAgendada']?.toString(),
      placaAgendada: json['placaAgendada']?.toString(),
      campos: fields,
      anexos: attachmentItems
          .map(
            (item) => item is Map
                ? AnexoSolicitacaoServico.fromJson(
                    Map<String, Object?>.from(
                      item.map((key, value) => MapEntry(key.toString(), value)),
                    ),
                  )
                : null,
          )
          .whereType<AnexoSolicitacaoServico>()
          .toList(),
    );
  }

  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      return DateTime.tryParse(value) ?? DateTime.now();
    }
    if (value is Map) {
      final seconds = value['seconds'] ?? value['_seconds'];
      if (seconds is num) {
        final nanoseconds = value['nanoseconds'] ?? value['_nanoseconds'];
        return DateTime.fromMillisecondsSinceEpoch(
          seconds.toInt() * 1000 +
              (nanoseconds is num ? nanoseconds.toInt() ~/ 1000000 : 0),
        );
      }
    }
    return DateTime.now();
  }
}

typedef ServiceRequest = SolicitacaoServico;
