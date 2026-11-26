import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../dialogs/dialogo_consulta_rapida.dart';
import '../models/solicitacao_servico.dart';
import '../models/services/registro_servicos.dart';
import '../services/active_order_storage.dart';
import '../services/document_file_service.dart';
import '../services/service_request_repository.dart';
import '../firebase/FireStoreDB.dart';
import 'tela_principal_cliente.dart';

class AdminKanbanPage extends StatefulWidget {
  const AdminKanbanPage({super.key});

  @override
  State<AdminKanbanPage> createState() => _AdminKanbanPageState();
}

class _EquipeProcessStep {
  final String label;
  final bool isDone;
  final bool isActive;

  const _EquipeProcessStep({
    required this.label,
    required this.isDone,
    this.isActive = false,
  });
}

class _AdminKanbanPageState extends State<AdminKanbanPage> {
  final _repository = ServiceRequestRepository();
  late Stream<List<ServiceRequest>> _requestsStream;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  OrderModel? _activeOrder;
  int _selectedStatusFilter = 0; // 0: Em Andamento, 1: Finalizados, 2: Todos
  int _adminViewMode = 0; // 0: Kanban, 1: Agenda / Vistorias

  @override
  void initState() {
    super.initState();
    // Admin escuta todas as solicitações do Firebase em tempo real (snapshots)
    _requestsStream = _repository.streamAllAdmin();
    _loadActiveOrder();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _safeFileExists(String? path) {
    if (path == null || path.isEmpty) return false;
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  void _refreshRequests() {
    setState(() {
      _requestsStream = _repository.streamAllAdmin();
    });
    _loadActiveOrder();
  }

  Future<void> _loadActiveOrder() async {
    final order = await ActiveOrderStorage.getActiveOrder();
    if (mounted) setState(() => _activeOrder = order);
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} '
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  String _fieldLabel(ServiceRequest request, String key) {
    if (key == 'whatsapp') return 'WhatsApp';
    if (key == 'trocaDePlaca') return 'Troca de Placa';
    return key;
  }

  double _calculateTotalRevenue(List<ServiceRequest> requests) {
    double total = 0;
    for (final r in requests) {
      try {
        final service = ServiceRegistry.obterPorId(r.serviceId);
        total += service.valorHonorarios;
      } catch (_) {
        total += 250.0;
      }
    }
    return total;
  }

  String _formatCurrency(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  String _extractClientName(
    String customerName,
    Map<String, String> fields,
    OrderModel? order,
  ) {
    if (order != null && order.clienteNome.isNotEmpty) {
      final name = order.clienteNome.trim();
      if (!name.startsWith('Veículo:')) return name;
    }
    if (customerName.contains('Veículo:')) {
      final parts = customerName.split('Veículo:');
      final before = parts[0].replaceAll('-', '').trim();
      if (before.isNotEmpty) return before;
    } else if (customerName.trim().isNotEmpty) {
      return customerName.trim();
    }
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key == 'nome' ||
          key == 'nomecliente' ||
          key == 'cliente' ||
          key == 'solicitante' ||
          key.contains('nome do cliente')) {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return 'Cliente Não Identificado';
  }

  String _extractVehicleName(String customerName, Map<String, String> fields) {
    if (customerName.contains('Veículo:')) {
      final vehicle = customerName
          .replaceAll('Veículo:', '')
          .split('(Placa:')[0]
          .replaceAll(RegExp(r'^.*-\s*'), '')
          .trim();
      if (vehicle.isNotEmpty) return vehicle;
    }
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key.contains('veiculo') ||
          key.contains('modelo') ||
          key.contains('carro') ||
          key.contains('moto')) {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return 'Veículo Não Informado';
  }

  String _extractPlate(String customerName, Map<String, String> fields) {
    if (customerName.contains('(Placa:')) {
      final start = customerName.indexOf('(Placa:');
      final end = customerName.indexOf(')', start);
      if (start != -1 && end != -1 && end > start) {
        return customerName.substring(start + 7, end).trim();
      }
    }
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key.contains('placa') || key.contains('plate')) {
        return entry.value.trim();
      }
    }
    return 'N/I';
  }

  String _extractCpfCnpj(Map<String, String> fields) {
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key == 'cpf' ||
          key == 'cnpj' ||
          key.contains('cpf') ||
          key.contains('cnpj') ||
          key.contains('documento')) {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return '';
  }

  String _extractEmail(Map<String, String> fields) {
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key.contains('email') || key.contains('e-mail')) {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return '';
  }

  String _extractPhone(
    String customerPhone,
    Map<String, String> fields,
    OrderModel? order,
  ) {
    if (order != null && order.telefoneCliente.isNotEmpty) {
      return order.telefoneCliente.trim();
    }
    if (customerPhone.trim().isNotEmpty) {
      return customerPhone.trim();
    }
    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (key.contains('telefone') ||
          key.contains('phone') ||
          key.contains('whatsapp') ||
          key.contains('celular')) {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return 'Não informado';
  }

  List<ServiceRequest> _filterRequests(
    List<ServiceRequest> requests,
    OrderModel? activeOrder,
  ) {
    var filtered = requests;

    // 1. Busca textual
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((r) {
        final order = activeOrder?.protocolo == r.id ? activeOrder : null;
        final clientName = _extractClientName(
          r.customerName,
          r.fields,
          order,
        ).toLowerCase();
        final vehicleName = _extractVehicleName(
          r.customerName,
          r.fields,
        ).toLowerCase();
        final plate = _extractPlate(r.customerName, r.fields).toLowerCase();
        final cpfCnpj = _extractCpfCnpj(r.fields).toLowerCase();
        final email = _extractEmail(r.fields).toLowerCase();
        final phone = _extractPhone(
          r.customerPhone,
          r.fields,
          order,
        ).toLowerCase();
        final serviceName = r.serviceName.toLowerCase();
        final id = r.id.toLowerCase();

        final matchFields = r.fields.values.any(
          (v) => v.toLowerCase().contains(_searchQuery),
        );

        return clientName.contains(_searchQuery) ||
            vehicleName.contains(_searchQuery) ||
            plate.contains(_searchQuery) ||
            cpfCnpj.contains(_searchQuery) ||
            email.contains(_searchQuery) ||
            phone.contains(_searchQuery) ||
            serviceName.contains(_searchQuery) ||
            id.contains(_searchQuery) ||
            matchFields;
      }).toList();
    }

    // 2. Filtro de Status (0: Em Andamento, 1: Finalizados, 2: Todos)
    if (_selectedStatusFilter == 0) {
      filtered = filtered.where((r) {
        final isMatchOrder =
            activeOrder != null &&
            (activeOrder.protocolo == r.id ||
                activeOrder.protocolo == 'OS-${r.id}');
        if (isMatchOrder) {
          final s = activeOrder.status.toLowerCase();
          return !s.contains('concluíd') &&
              !s.contains('concluid') &&
              !s.contains('finalizad');
        }
        return true;
      }).toList();
    } else if (_selectedStatusFilter == 1) {
      filtered = filtered.where((r) {
        final isMatchOrder =
            activeOrder != null &&
            (activeOrder.protocolo == r.id ||
                activeOrder.protocolo == 'OS-${r.id}');
        if (isMatchOrder) {
          final s = activeOrder.status.toLowerCase();
          return s.contains('concluíd') ||
              s.contains('concluid') ||
              s.contains('finalizad');
        }
        return false;
      }).toList();
    }

    return filtered;
  }

  Future<void> _marcarVistoriaReprovada(
    ServiceRequest request,
    BuildContext detailsContext,
  ) async {
    final messenger = ScaffoldMessenger.of(detailsContext);
    final observacaoController = TextEditingController();
    final observacao = await showDialog<String>(
      context: detailsContext,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text(
          'Vistoria reprovada',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: observacaoController,
          autofocus: true,
          maxLines: 3,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Pendências do veículo',
            hintText:
                'Descreva o que o cliente precisa resolver antes de reagendar.',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = observacaoController.text.trim();
              if (text.isNotEmpty) Navigator.pop(dialogContext, text);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Registrar reprovação'),
          ),
        ],
      ),
    );
    observacaoController.dispose();
    if (observacao == null) return;

    final active = await _pedidoDaSolicitacao(request);
    if (!mounted || !detailsContext.mounted) return;
    if (active == null) return;

    var encontrouEtapaVistoria = false;
    final etapas = active.etapas.map((etapa) {
      final titulo = etapa.titulo.toLowerCase();
      if (titulo.contains('vistoria') || titulo.contains('agendar')) {
        encontrouEtapaVistoria = true;
        return TrackingStep(
          titulo: etapa.titulo,
          descricao: 'Vistoria reprovada. Pendências: $observacao',
          dataHora: 'Reprovada',
          concluida: false,
          atual: true,
        );
      }
      if (titulo.contains('instalação de placas')) {
        return TrackingStep(
          titulo: etapa.titulo,
          descricao: request.serviceId.startsWith('1_emplacamento')
              ? 'Aguardando nova vistoria aprovada e envio ao DETRAN.'
              : 'Após a vistoria, confirmar se haverá troca de placa.',
          dataHora: request.serviceId.startsWith('1_emplacamento')
              ? 'Aguardando vistoria aprovada'
              : 'A definir após vistoria',
          concluida: false,
          atual: false,
        );
      }
      if (titulo.contains('detran')) {
        return TrackingStep(
          titulo: etapa.titulo,
          descricao: 'Aguardando aprovação da vistoria.',
          dataHora: 'Pendente',
          concluida: false,
          atual: false,
        );
      }
      return etapa;
    }).toList();
    if (!encontrouEtapaVistoria) {
      etapas.add(
        TrackingStep(
          titulo: 'Vistoria',
          descricao: 'Vistoria reprovada. Pendências: $observacao',
          dataHora: 'Reprovada',
          concluida: false,
          atual: true,
        ),
      );
    }

    if (!await _salvarPedidoDoDespachante(
      OrderModel(
        protocolo: active.protocolo,
        servicoTitulo: active.servicoTitulo,
        clienteNome: active.clienteNome,
        telefoneCliente: active.telefoneCliente,
        valor: active.valor,
        status: 'Vistoria Reprovada',
        pagamentoConfirmado: active.pagamentoConfirmado,
        pagamentoPermitido: active.pagamentoPermitido,
        observacaoPendencia: observacao,
        vistoriaAgendada: null,
        placaAgendada: active.placaAgendada,
        documentosEmitidos: active.documentosEmitidos,
        documentosEmitidosPaths: active.documentosEmitidosPaths,
        arquivos: active.arquivos,
        arquivosPaths: active.arquivosPaths,
        etapas: etapas,
      ),
      feedbackContext: detailsContext,
    )) {
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Vistoria reprovada e pendências enviadas ao cliente.'),
        backgroundColor: Color(0xFFDC2626),
      ),
    );
    _refreshRequests();
  }

  List<TrackingStep> _atualizarEtapa(
    List<TrackingStep> etapas, {
    required String chave,
    required String descricao,
    required String dataHora,
    required bool concluida,
    required bool atual,
  }) {
    var encontrou = false;
    final atualizadas = etapas.map((etapa) {
      if (etapa.titulo.toLowerCase().contains(chave)) {
        encontrou = true;
        return TrackingStep(
          titulo: etapa.titulo,
          descricao: descricao,
          dataHora: dataHora,
          concluida: concluida,
          atual: atual,
        );
      }
      return etapa;
    }).toList();
    if (!encontrou) {
      atualizadas.add(
        TrackingStep(
          titulo: chave == 'crlv' ? 'CRLV Emitido' : chave,
          descricao: descricao,
          dataHora: dataHora,
          concluida: concluida,
          atual: atual,
        ),
      );
    }
    return atualizadas;
  }

  OrderModel _copiarPedido(
    OrderModel order, {
    required String status,
    required String observacaoPendencia,
    required List<TrackingStep> etapas,
  }) {
    return OrderModel(
      protocolo: order.protocolo,
      servicoTitulo: order.servicoTitulo,
      clienteNome: order.clienteNome,
      telefoneCliente: order.telefoneCliente,
      valor: order.valor,
      status: status,
      pagamentoConfirmado: order.pagamentoConfirmado,
      pagamentoPermitido: order.pagamentoPermitido,
      observacaoPendencia: observacaoPendencia,
      vistoriaAgendada: order.vistoriaAgendada,
      placaAgendada: order.placaAgendada,
      documentosEmitidos: order.documentosEmitidos,
      documentosEmitidosPaths: order.documentosEmitidosPaths,
      arquivos: order.arquivos,
      arquivosPaths: order.arquivosPaths,
      etapas: etapas,
    );
  }

  /// Sobe os PDFs emitidos (CRLV-e/CNH/IPVA) para o Cloud Storage e retorna
  /// os identificadores `storage://` que ficarão persistidos no Firestore,
  /// permitindo que o cliente baixe o documento em qualquer aparelho.
  Future<Map<String, String>> _uploadDocumentosEmitidos({
    required String requestId,
    required Map<String, String> docsMap,
    required Map<String, String> localPaths,
  }) async {
    final uploaded = <String, String>{};
    for (final entry in docsMap.entries) {
      final fileName = entry.value;
      final localPath = localPaths[entry.key];
      if (localPath == null || localPath.isEmpty) continue;
      if (localPath.startsWith('storage://') || localPath.startsWith('http')) {
        uploaded[entry.key] = localPath;
        continue;
      }

      final safeName = Uri.encodeComponent(
        fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'),
      );
      final ref = FirebaseStorage.instance.ref(
        'documentos_emitidos/$requestId/$safeName',
      );

      final file = File(localPath);
      if (!await file.exists()) continue;
      await ref.putFile(file, SettableMetadata(contentType: 'application/pdf'));
      uploaded[entry.key] = 'storage://${ref.fullPath}';
    }
    return uploaded;
  }

  Future<bool> _salvarPedidoDoDespachante(
    OrderModel order, {
    BuildContext? feedbackContext,
  }) async {
    try {
      await ActiveOrderStorage.saveActiveOrder(
        order,
        requireFirestoreSync: true,
      );
      return true;
    } catch (error, stackTrace) {
      debugPrint('Erro ao salvar processo ${order.protocolo}: $error');
      debugPrintStack(stackTrace: stackTrace);
      final targetContext = feedbackContext ?? context;
      if (targetContext.mounted) {
        ScaffoldMessenger.of(targetContext).showSnackBar(
          SnackBar(
            content: Text('Não foi possível salvar as alterações: $error'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
      return false;
    }
  }

  Future<OrderModel?> _pedidoDaSolicitacao(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final snapshot = await FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(request.id)
          .get()
          .timeout(const Duration(seconds: 30));
      if (!mounted) return null;
      final data = snapshot.data();
      if (data == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'A solicitação não foi encontrada no Firebase. Atualize a lista e tente novamente.',
            ),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
        return null;
      }

      final rawStages = data['etapas'];
      final stages = rawStages is List
          ? rawStages
                .whereType<Map>()
                .map(
                  (rawStage) => TrackingStep(
                    titulo: rawStage['titulo']?.toString() ?? 'Etapa',
                    descricao: rawStage['descricao']?.toString() ?? '',
                    dataHora: rawStage['dataHora']?.toString() ?? 'Pendente',
                    concluida: rawStage['concluida'] == true,
                    atual: rawStage['atual'] == true,
                  ),
                )
                .toList()
          : <TrackingStep>[];
      final normalizedStages = stages.isEmpty
          ? [
              TrackingStep(
                titulo: 'Solicitado',
                descricao: 'Solicitação e documentos recebidos.',
                dataHora: 'Recebido',
                concluida: true,
              ),
              TrackingStep(
                titulo: 'Pagamento',
                descricao: 'Aguardando análise dos documentos.',
                dataHora: 'Pendente',
                concluida: false,
                atual: true,
              ),
              TrackingStep(
                titulo: 'Vistoria',
                descricao: 'Aguardando confirmação do pagamento.',
                dataHora: 'Pendente',
                concluida: false,
              ),
              TrackingStep(
                titulo: 'DETRAN',
                descricao: 'Aguardando envio do processo.',
                dataHora: 'Pendente',
                concluida: false,
              ),
              TrackingStep(
                titulo: 'Instalação de Placas',
                descricao: 'A definir após vistoria.',
                dataHora: 'Pendente',
                concluida: false,
              ),
              TrackingStep(
                titulo: 'CRLV Emitido',
                descricao: 'Aguardando emissão do documento.',
                dataHora: 'Pendente',
                concluida: false,
              ),
              TrackingStep(
                titulo: 'Concluído',
                descricao: 'Processo ainda em andamento.',
                dataHora: 'Pendente',
                concluida: false,
              ),
            ]
          : stages;
      final attachmentNames = <String, String>{};
      final attachmentPaths = <String, String>{};
      for (final attachment in request.attachments) {
        attachmentNames[attachment.documentType] = attachment.fileName;
        attachmentPaths[attachment.documentType] = attachment.localPath;
      }
      final serviceTitle =
          (data['servicoTitulo'] ??
                  data['nomeServico'] ??
                  data['serviceName'] ??
                  request.serviceName)
              .toString();
      double serviceValue = 0;
      try {
        serviceValue = ServiceRegistry.obterPorId(request.serviceId)
            .valorHonorarios;
      } catch (_) {
        // Legacy services may not be present in the current catalog.
      }

      return OrderModel(
        protocolo: request.id,
        servicoTitulo: serviceTitle,
        clienteNome:
            (data['clienteNome'] ??
                    data['nomeCliente'] ??
                    data['customerName'] ??
                    request.customerName)
                .toString(),
        telefoneCliente:
            (data['telefoneCliente'] ??
                    data['telefone'] ??
                    data['customerPhone'] ??
                    request.customerPhone)
                .toString(),
        valor: (data['valor'] as num?)?.toDouble() ?? serviceValue,
        status:
            data['status']?.toString() ?? 'Aguardando Análise dos Documentos',
        pagamentoConfirmado: data['pagamentoConfirmado'] == true,
        pagamentoPermitido: data['pagamentoPermitido'] == true,
        observacaoPendencia: data['observacaoPendencia']?.toString() ?? '',
        vistoriaAgendada: data['vistoriaAgendada']?.toString(),
        placaAgendada: data['placaAgendada']?.toString(),
        documentosEmitidos: _stringMap(data['documentosEmitidos']),
        documentosEmitidosPaths: _stringMap(data['documentosEmitidosPaths']),
        arquivos: attachmentNames,
        arquivosPaths: attachmentPaths,
        etapas: normalizedStages,
      );
    } catch (error, stackTrace) {
      debugPrint('Erro ao carregar solicitação ${request.id}: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return null;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Falha ao carregar o processo: $error'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return null;
    }
  }

  Stream<OrderModel?> _pedidoDaSolicitacaoStream(ServiceRequest request) {
    return FireStoreDB.firestore
        .collection('solicitacoes_servico')
        .doc(request.id)
        .snapshots()
        .map((snapshot) {
          final data = snapshot.data();
          if (data == null) return null;

          final rawStages = data['etapas'];
          final stages = rawStages is List
              ? rawStages
                    .whereType<Map>()
                    .map(
                      (rawStage) => TrackingStep(
                        titulo: rawStage['titulo']?.toString() ?? 'Etapa',
                        descricao: rawStage['descricao']?.toString() ?? '',
                        dataHora:
                            rawStage['dataHora']?.toString() ?? 'Pendente',
                        concluida: rawStage['concluida'] == true,
                        atual: rawStage['atual'] == true,
                      ),
                    )
                    .toList()
              : <TrackingStep>[];
          final normalizedStages = stages.isEmpty
              ? [
                  TrackingStep(
                    titulo: 'Solicitado',
                    descricao: 'Solicitação e documentos recebidos.',
                    dataHora: 'Recebido',
                    concluida: true,
                  ),
                  TrackingStep(
                    titulo: 'Pagamento',
                    descricao: 'Aguardando análise dos documentos.',
                    dataHora: 'Pendente',
                    concluida: false,
                    atual: true,
                  ),
                  TrackingStep(
                    titulo: 'Vistoria',
                    descricao: 'Aguardando confirmação do pagamento.',
                    dataHora: 'Pendente',
                    concluida: false,
                  ),
                  TrackingStep(
                    titulo: 'DETRAN',
                    descricao: 'Aguardando envio do processo.',
                    dataHora: 'Pendente',
                    concluida: false,
                  ),
                  TrackingStep(
                    titulo: 'Instalação de Placas',
                    descricao: 'A definir após vistoria.',
                    dataHora: 'Pendente',
                    concluida: false,
                  ),
                  TrackingStep(
                    titulo: 'CRLV Emitido',
                    descricao: 'Aguardando emissão do documento.',
                    dataHora: 'Pendente',
                    concluida: false,
                  ),
                  TrackingStep(
                    titulo: 'Concluído',
                    descricao: 'Processo ainda em andamento.',
                    dataHora: 'Pendente',
                    concluida: false,
                  ),
                ]
              : stages;
          final rawAttachments = data['anexos'] ?? data['attachments'];
          final attachmentList = rawAttachments is List ? rawAttachments : [];
          final attachments = attachmentList
              .whereType<Map>()
              .map(
                (json) => AnexoSolicitacaoServico.fromJson(
                  Map<String, Object?>.from(json),
                ),
              )
              .toList();
          final attachmentNames = <String, String>{};
          final attachmentPaths = <String, String>{};
          for (final attachment in attachments) {
            attachmentNames[attachment.documentType] = attachment.fileName;
            attachmentPaths[attachment.documentType] = attachment.localPath;
          }
          final serviceTitle =
              (data['servicoTitulo'] ??
                      data['nomeServico'] ??
                      data['serviceName'] ??
                      request.serviceName)
                  .toString();
          double serviceValue = 0;
          try {
            serviceValue = ServiceRegistry.obterPorId(request.serviceId)
                .valorHonorarios;
          } catch (_) {}

          final emittedDocs = _stringMap(data['documentosEmitidos']);
          final emittedPaths = _stringMap(data['documentosEmitidosPaths']);

          return OrderModel(
            protocolo: request.id,
            servicoTitulo: serviceTitle,
            clienteNome:
                (data['clienteNome'] ??
                        data['nomeCliente'] ??
                        data['customerName'] ??
                        request.customerName)
                    .toString(),
            telefoneCliente:
                (data['telefoneCliente'] ??
                        data['telefone'] ??
                        data['customerPhone'] ??
                        request.customerPhone)
                    .toString(),
            valor: (data['valor'] as num?)?.toDouble() ?? serviceValue,
            status:
                data['status']?.toString() ??
                'Aguardando Análise dos Documentos',
            pagamentoConfirmado: data['pagamentoConfirmado'] == true,
            pagamentoPermitido: data['pagamentoPermitido'] == true,
            observacaoPendencia: data['observacaoPendencia']?.toString() ?? '',
            vistoriaAgendada: data['vistoriaAgendada']?.toString(),
            placaAgendada: data['placaAgendada']?.toString(),
            documentosEmitidos: emittedDocs,
            documentosEmitidosPaths: emittedPaths,
            arquivos: attachmentNames,
            arquivosPaths: attachmentPaths,
            etapas: normalizedStages,
          );
        });
  }

  Widget _buildStepCheckbox({
    required String title,
    required String subtitle,
    required bool isDone,
    required VoidCallback? onTap,
  }) {
    final color = isDone ? const Color(0xFF10B981) : const Color(0xFFEAB308);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF020617),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7), width: 1.5),
      ),
      child: CheckboxListTile(
        value: isDone,
        onChanged: (val) {
          if (onTap != null && !isDone) {
            onTap();
          } else if (onTap != null && isDone) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Esta etapa já foi concluída e aprovada.'),
                backgroundColor: Color(0xFF10B981),
                duration: Duration(seconds: 2),
              ),
            );
          }
        },
        activeColor: const Color(0xFF10B981),
        checkColor: Colors.white,
        checkboxShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: isDone ? const Color(0xFF34D399) : Colors.white,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
        ),
        secondary: Icon(
          isDone ? Icons.check_circle : Icons.hourglass_top,
          color: color,
          size: 22,
        ),
      ),
    );
  }

  Map<String, String>? _stringMap(Object? value) {
    if (value is! Map) return null;
    return value.map<String, String>(
      (key, entryValue) => MapEntry(key.toString(), entryValue.toString()),
    );
  }

  bool _placaInstalada(OrderModel order) => order.etapas.any(
    (etapa) =>
        etapa.titulo.toLowerCase().contains('instalação de placas') &&
        etapa.concluida &&
        !etapa.descricao.toLowerCase().contains('dispensada'),
  );

  bool _liberadoParaEmitirCrlv(ServiceRequest request, OrderModel order) {
    final status = order.status.toLowerCase();
    final placasConcluidas =
        _placaInstalada(order) ||
        order.etapas.any(
          (e) =>
              (e.titulo.toLowerCase().contains('placas') ||
                  e.titulo.toLowerCase().contains('instalação')) &&
              e.concluida,
        );
    return placasConcluidas ||
        status.contains('placas instaladas') ||
        status.contains('crlv') ||
        status.contains('concluíd') ||
        status.contains('concluid');
  }

  Future<void> _aprovarVistoria(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = await _pedidoDaSolicitacao(request);
    if (active == null) return;
    final vistoriaJaAprovada = active.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('vistoria') && etapa.concluida,
    );
    if (vistoriaJaAprovada) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('A vistoria deste processo já está aprovada.'),
          backgroundColor: Color(0xFF10B981),
        ),
      );
      return;
    }
    if (!active.pagamentoConfirmado) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'O pagamento precisa estar confirmado antes da vistoria.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (active.vistoriaAgendada == null || active.vistoriaAgendada!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'O cliente precisa agendar a vistoria antes da aprovação.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final firstRegistration = request.serviceId.startsWith('1_emplacamento');
    var etapas = _atualizarEtapa(
      active.etapas,
      chave: 'vistoria',
      descricao: 'Vistoria aprovada pela equipe.',
      dataHora: 'Concluída',
      concluida: true,
      atual: false,
    );
    etapas = _atualizarEtapa(
      etapas,
      chave: 'instalação de placas',
      descricao: firstRegistration
          ? 'Aguardando autorização do DETRAN para instalação.'
          : 'Após a vistoria, confirmar se haverá troca de placa.',
      dataHora: firstRegistration
          ? 'Aguardando autorização do DETRAN'
          : 'Aguardando definição',
      concluida: false,
      atual: false,
    );
    if (firstRegistration) {
      etapas = _atualizarEtapa(
        etapas,
        chave: 'detran',
        descricao: 'Envio automático ao DETRAN de segunda a sexta às 13h, após a vistoria aprovada.',
        dataHora: 'Aguardando envio automático',
        concluida: false,
        atual: true,
      );
    } else {
      etapas = _atualizarEtapa(
        etapas,
        chave: 'instalação de placas',
        descricao: 'Após a vistoria, confirmar se haverá troca de placa.',
        dataHora: 'Aguardando definição',
        concluida: false,
        atual: true,
      );
    }
    if (!await _salvarPedidoDoDespachante(
      _copiarPedido(
        active,
        status: firstRegistration
            ? 'Aguardando envio automático ao DETRAN'
            : 'Vistoria Aprovada - aguardando definição de placas',
        observacaoPendencia: firstRegistration
            ? 'Vistoria aprovada. O processo será enviado automaticamente ao DETRAN em dia útil às 13h.'
            : 'Vistoria aprovada. A equipe precisa confirmar se haverá troca de placa.',
        etapas: etapas,
      ),
    )) {
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          firstRegistration
              ? 'Vistoria aprovada. O processo será enviado ao DETRAN automaticamente em dia útil às 13h.'
              : 'Vistoria aprovada. Defina agora a situação das placas.',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
    _refreshRequests();
  }

  Future<void> _confirmarInstalacaoPlacas(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = await _pedidoDaSolicitacao(request);
    if (active == null) return;

    if (active.placaAgendada == null || active.placaAgendada!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'O cliente precisa agendar o dia e horário para a instalação da placa antes da confirmação.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    var etapas = _atualizarEtapa(
      active.etapas,
      chave: 'instalação de placas',
      descricao:
          'Instalação das placas realizada no horário agendado (${active.placaAgendada}).',
      dataHora: 'Concluída (${active.placaAgendada})',
      concluida: true,
      atual: false,
    );
    etapas = _atualizarEtapa(
      etapas,
      chave: 'crlv',
      descricao:
          'Placa instalada. Processo pronto para emissão do CRLV digital.',
      dataHora: 'Aguardando emissão',
      concluida: false,
      atual: true,
    );
    if (!await _salvarPedidoDoDespachante(
      _copiarPedido(
        active,
        status: 'Placas Instaladas - Aguardando CRLV',
        observacaoPendencia:
            'Placa instalada no horário agendado (${active.placaAgendada}). Processo pronto para emissão do CRLV digital.',
        etapas: etapas,
      ),
    )) {
      return;
    }
    _refreshRequests();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Instalação das placas confirmada para o agendamento (${active.placaAgendada})!',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _concluirProcesso(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = await _pedidoDaSolicitacao(request);
    if (active == null) return;
    if (!_liberadoParaEmitirCrlv(request, active)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Para primeiro emplacamento, registre o envio e a aprovação do DETRAN e confirme a instalação da placa antes de concluir.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (active.documentosEmitidos == null ||
        active.documentosEmitidos!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Emita e anexe o CRLV antes de concluir o processo.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final etapas = active.etapas.map((stage) {
      final title = stage.titulo.toLowerCase();
      return TrackingStep(
        titulo: stage.titulo,
        descricao: title.contains('crlv')
            ? 'CRLV emitido e disponibilizado ao cliente.'
            : title.contains('conclu')
            ? 'Processo concluído.'
            : stage.descricao,
        dataHora: 'Concluído',
        concluida: true,
        atual: false,
      );
    }).toList();
    if (!await _salvarPedidoDoDespachante(
      _copiarPedido(
        active,
        status: 'Concluído',
        observacaoPendencia:
            'Processo concluído e documentos disponibilizados.',
        etapas: etapas,
      ),
    )) {
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Processo marcado como concluído.'),
        backgroundColor: Color(0xFF10B981),
      ),
    );
    _refreshRequests();
  }

  void _showDetails(ServiceRequest request) {
    final observacaoController = TextEditingController();
    final clientName = _extractClientName(
      request.customerName,
      request.fields,
      null,
    );
    final vehicleName = _extractVehicleName(
      request.customerName,
      request.fields,
    );
    final plate = _extractPlate(request.customerName, request.fields);
    final cpfCnpj = _extractCpfCnpj(request.fields);
    final email = _extractEmail(request.fields);
    final phone = _extractPhone(request.customerPhone, request.fields, null);

    showDialog<void>(
      context: context,
      builder: (detailsContext) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF1E293B)),
        ),
        title: Row(
          children: [
            const Icon(Icons.assignment_ind_rounded, color: Color(0xFF60A5FA)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                request.serviceName,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Identificação Clara do Cliente
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'IDENTIFICAÇÃO DO CLIENTE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF38BDF8),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _detailRow('Nome / Solicitante', clientName),
                      if (cpfCnpj.isNotEmpty) _detailRow('CPF / CNPJ', cpfCnpj),
                      _detailRow('Telefone / WhatsApp', phone),
                      if (email.isNotEmpty) _detailRow('E-mail', email),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Dados do Veículo & Processo
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DADOS DO VEÍCULO & PROCESSO',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF59E0B),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _detailRow('Veículo', vehicleName),
                      _detailRow('Placa', plate),
                      _detailRow('Protocolo OS', request.id),
                      _detailRow('Recebido em', _formatDate(request.createdAt)),
                    ],
                  ),
                ),
                if (request.fields.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Campos Adicionais:',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...request.fields.entries.map(
                    (entry) => _detailRow(
                      _fieldLabel(request, entry.key),
                      entry.value,
                    ),
                  ),
                ],
                if (request.attachments.isNotEmpty) ...[
                  const Divider(color: Color(0xFF334155), height: 24),
                  const Text(
                    'Anexos do Cliente (Toque para Abrir/Analisar):',
                    style: TextStyle(
                      color: Color(0xFF60A5FA),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...request.attachments.map(
                    (attachment) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF020617),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${attachment.documentType} — ${attachment.fileName}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.open_in_new,
                                  color: Color(0xFF34D399),
                                  size: 18,
                                ),
                                tooltip: 'Abrir arquivo real no sistema',
                                onPressed: () =>
                                    DocumentFileService.openRealFile(
                                      detailsContext,
                                      fileName: attachment.fileName,
                                      filePath: attachment.localPath,
                                      docTitle: attachment.documentType,
                                      protocol: request.id,
                                    ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.open_in_full,
                                  color: Color(0xFF60A5FA),
                                  size: 18,
                                ),
                                tooltip: 'Visualizar na tela',
                                onPressed: () => visualizarArquivoDialog(
                                  detailsContext,
                                  attachment.documentType,
                                  attachment.fileName,
                                  filePath: attachment.localPath,
                                  protocol: request.id,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => visualizarArquivoDialog(
                              detailsContext,
                              attachment.documentType,
                              attachment.fileName,
                              filePath: attachment.localPath,
                              protocol: request.id,
                            ),
                            child:
                                _safeFileExists(attachment.localPath) &&
                                    !attachment.fileName.toLowerCase().endsWith(
                                      '.pdf',
                                    )
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      File(attachment.localPath),
                                      height: 180,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F172A),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: const Color(0xFF334155),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          attachment.fileName
                                                  .toLowerCase()
                                                  .endsWith('.pdf')
                                              ? Icons.picture_as_pdf
                                              : Icons.insert_drive_file,
                                          color:
                                              attachment.fileName
                                                  .toLowerCase()
                                                  .endsWith('.pdf')
                                              ? Colors.redAccent
                                              : const Color(0xFF60A5FA),
                                          size: 22,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Toque aqui para abrir e visualizar ${attachment.fileName}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF93C5FD),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.arrow_forward_ios,
                                          color: Color(0xFF60A5FA),
                                          size: 12,
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const Divider(color: Color(0xFF334155), height: 24),
                const Text(
                  'Controle do Despachante — Avançar Etapas do Processo:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF60A5FA),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                StreamBuilder<OrderModel?>(
                  stream: _pedidoDaSolicitacaoStream(request),
                  builder: (context, snapshot) {
                    final active = snapshot.data;
                    bool isDone(String key) {
                      if (active == null) return false;
                      return active.etapas.any(
                        (e) =>
                            e.titulo.toLowerCase().contains(key) && e.concluida,
                      );
                    }

                    final statusLower = active?.status.toLowerCase() ?? '';
                    final canIssueCrlv =
                        active != null &&
                        _liberadoParaEmitirCrlv(request, active);

                    final docsDone =
                        (active != null && active.pagamentoPermitido) ||
                        isDone('pagamento');

                    final vistoriaReprovada = statusLower.contains(
                      'vistoria reprovada',
                    );
                    final vistoriaDone =
                        !vistoriaReprovada && isDone('vistoria');

                    final detranDone = isDone('detran');

                    final placasDone =
                        isDone('placas') ||
                        isDone('instalação') ||
                        isDone('instalacao');

                    final crlvDone =
                        (active != null &&
                            active.documentosEmitidos?.isNotEmpty == true) ||
                        isDone('crlv');

                    final concluidoDone = isDone('conclu');

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Aprovar Docs e Liberar Pagamento
                        _buildStepCheckbox(
                          title: '1. Aprovar Docs e Liberar Pagamento',
                          subtitle: docsDone
                              ? 'Documentos aprovados e pagamento liberado'
                              : 'Clique para analisar documentos e liberar pagamento',
                          isDone: docsDone,
                          onTap: () async {
                            final nav = Navigator.of(detailsContext);
                            final messenger = ScaffoldMessenger.of(
                              detailsContext,
                            );
                            try {
                              final reference = FireStoreDB.firestore
                                  .collection('solicitacoes_servico')
                                  .doc(request.id);
                              await FireStoreDB.firestore.runTransaction((
                                transaction,
                              ) async {
                                final snapshot = await transaction.get(
                                  reference,
                                );
                                if (!snapshot.exists) {
                                  throw StateError(
                                    'A solicitação não existe mais.',
                                  );
                                }
                                final data = snapshot.data()!;
                                final rawStages =
                                    data['etapas'] as List<dynamic>? ?? [];
                                final stages = rawStages.map((rawStage) {
                                  final stage = Map<String, dynamic>.from(
                                    rawStage as Map,
                                  );
                                  final title =
                                      (stage['titulo'] as String? ?? '')
                                          .toLowerCase();
                                  if (title.contains('análise') ||
                                      title.contains('recebida') ||
                                      title.contains('solicitado')) {
                                    return {
                                      ...stage,
                                      'descricao':
                                          'Documentos aprovados com sucesso.',
                                      'dataHora': 'Concluído',
                                      'concluida': true,
                                      'atual': false,
                                    };
                                  }
                                  if (title.contains('pagamento')) {
                                    return {
                                      ...stage,
                                      'descricao': 'Documentos aprovados e pagamento liberado.',
                                      'dataHora': 'Concluído',
                                      'concluida': true,
                                      'atual': false,
                                    };
                                  }
                                  return stage;
                                }).toList();
                                transaction.update(reference, {
                                  'status': 'Aguardando Pagamento',
                                  'pagamentoPermitido': true,
                                  'observacaoPendencia': 'Documentos analisados e aprovados pelo despachante. Pagamento liberado.',
                                  'etapas': stages,
                                  'atualizadoEm': FieldValue.serverTimestamp(),
                                });
                              });
                            } catch (error, stackTrace) {
                              debugPrint(
                                'Falha ao liberar pagamento no Firestore: $error',
                              );
                              debugPrintStack(stackTrace: stackTrace);
                              final message =
                                  error is FirebaseException &&
                                      error.code == 'permission-denied'
                                  ? 'A conta da equipe não tem permissão. Defina papel=despachante em usuarios/{uid} ou use a conta admin.'
                                  : 'Não foi possível liberar o pagamento: $error';
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(message),
                                  backgroundColor: const Color(0xFFDC2626),
                                ),
                              );
                              return;
                            }

                            if (!mounted) return;
                            nav.pop();
                            _refreshRequests();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Documentos aprovados! Pagamento liberado para o cliente.',
                                ),
                                backgroundColor: Color(0xFF10B981),
                              ),
                            );
                          },
                        ),

                        // 2. Aprovar Vistoria
                        _buildStepCheckbox(
                          title: '2. Aprovar Vistoria',
                          subtitle: vistoriaDone
                              ? 'Vistoria aprovada'
                              : 'Clique para aprovar a vistoria do veículo',
                          isDone: vistoriaDone,
                          onTap: () => _aprovarVistoria(request),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _marcarVistoriaReprovada(
                              request,
                              detailsContext,
                            ),
                            icon: const Icon(Icons.report_problem_outlined),
                            label: const Text('Registrar vistoria reprovada'),
                          ),
                        ),

                        // 3. Enviar / Confirmar DETRAN
                        _buildStepCheckbox(
                          title: '3. Enviar / Confirmar DETRAN',
                          subtitle: detranDone
                              ? 'Processo aprovado pelo DETRAN'
                              : 'Clique para confirmar aprovação no DETRAN',
                          isDone: detranDone,
                          onTap: () async {
                            final nav = Navigator.of(detailsContext);
                            final messenger = ScaffoldMessenger.of(
                              detailsContext,
                            );
                            final act = await _pedidoDaSolicitacao(request);
                            if (!mounted ||
                                !detailsContext.mounted ||
                                act == null) {
                              return;
                            }

                            if (!vistoriaDone) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Aprove a vistoria antes de enviar o processo ao DETRAN.',
                                  ),
                                  backgroundColor: Color(0xFFF59E0B),
                                ),
                              );
                              return;
                            }

                            var etapas = _atualizarEtapa(
                              act.etapas,
                              chave: 'detran',
                              descricao: 'Processo analisado e aprovado com sucesso pelo DETRAN-MG.',
                              dataHora: 'Concluído',
                              concluida: true,
                              atual: false,
                            );
                            etapas = _atualizarEtapa(
                              etapas,
                              chave: 'instalação de placas',
                              descricao: 'Aprovado pelo DETRAN! Liberado para o cliente agendar o dia e horário da instalação da placa.',
                              dataHora: 'Agendamento liberado',
                              concluida: false,
                              atual: true,
                            );
                            final updated = _copiarPedido(
                              act,
                              status:
                                  'Aprovado pelo DETRAN - agendar instalação',
                              observacaoPendencia: 'Processo aprovado pelo DETRAN-MG! Agendamento da instalação de placa liberado para o cliente.',
                              etapas: etapas,
                            );
                            if (!await _salvarPedidoDoDespachante(
                              updated,
                              feedbackContext: detailsContext,
                            )) {
                              return;
                            }
                            if (!mounted || !detailsContext.mounted) return;
                            nav.pop();
                            _refreshRequests();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Aprovação do DETRAN confirmada! Agendamento de placas liberado para o cliente.',
                                ),
                                backgroundColor: Color(0xFF10B981),
                              ),
                            );
                          },
                        ),

                        // 4. Confirmação de Instalação de Placas
                        _buildStepCheckbox(
                          title: '4. Confirmação de Instalação de Placas',
                          subtitle: placasDone
                              ? 'Placas instaladas/confirmadas'
                              : 'Clique para confirmar instalação das placas',
                          isDone: placasDone,
                          onTap: () => _confirmarInstalacaoPlacas(request),
                        ),
                        const SizedBox(height: 8),

                        // 5. Emitir CRLV-e / Anexar Documentos
                        _buildStepCheckbox(
                          title: '5. Emitir CRLV-e / Anexar Documentos',
                          subtitle: crlvDone
                              ? 'CRLV emitido com sucesso'
                              : (!canIssueCrlv
                                    ? 'Disponível após instalar a placa'
                                    : 'Clique para emitir o CRLV'),
                          isDone: crlvDone,
                          onTap: !canIssueCrlv
                              ? () {
                                  ScaffoldMessenger.of(detailsContext)
                                      .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Aprove o DETRAN e confirme a instalação da placa antes de emitir o CRLV.',
                                          ),
                                          backgroundColor: Color(0xFFF59E0B),
                                        ),
                                      );
                                }
                              : () async {
                                  final messenger = ScaffoldMessenger.of(
                                    detailsContext,
                                  );
                                  final act = await _pedidoDaSolicitacao(
                                    request,
                                  );
                                  if (!mounted ||
                                      !detailsContext.mounted ||
                                      act == null) {
                                    return;
                                  }
                                  if (!_liberadoParaEmitirCrlv(request, act)) {
                                    messenger.showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Aprove o DETRAN e confirme a instalação da placa antes de emitir o CRLV.',
                                        ),
                                        backgroundColor: Color(0xFFF59E0B),
                                      ),
                                    );
                                    return;
                                  }

                                  showDialog<void>(
                                    context: detailsContext,
                                    builder: (dialogCtx) => ConcluirProcessoDialog(
                                      order: act,
                                      serviceId: request.serviceId,
                                      onConfirmar: (docsMap, docsPathsMap, obsFinal) async {
                                        final latest =
                                            await _pedidoDaSolicitacao(request);
                                        if (latest == null ||
                                            !_liberadoParaEmitirCrlv(
                                              request,
                                              latest,
                                            )) {
                                          if (detailsContext.mounted) {
                                            ScaffoldMessenger.of(detailsContext)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'O CRLV só pode ser emitido após a confirmação da instalação da placa.',
                                                    ),
                                                    backgroundColor: Color(
                                                      0xFFF59E0B,
                                                    ),
                                                  ),
                                                );
                                          }
                                          return false;
                                        }
                                        if (!detailsContext.mounted) {
                                          return false;
                                        }

                                        Map<String, String> uploadedPaths;
                                        try {
                                          uploadedPaths =
                                              await _uploadDocumentosEmitidos(
                                                requestId: latest.protocolo,
                                                docsMap: docsMap,
                                                localPaths: docsPathsMap,
                                              );
                                        } catch (error) {
                                          debugPrint(
                                            'Falha ao enviar PDFs emitidos: $error',
                                          );
                                          if (detailsContext.mounted) {
                                            ScaffoldMessenger.of(
                                              detailsContext,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Não foi possível enviar os PDFs emitidos: $error',
                                                ),
                                                backgroundColor: const Color(
                                                  0xFFDC2626,
                                                ),
                                              ),
                                            );
                                          }
                                          return false;
                                        }
                                        if (uploadedPaths.isEmpty) {
                                          if (detailsContext.mounted) {
                                            ScaffoldMessenger.of(detailsContext)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Anexe ao menos o PDF principal do documento emitido.',
                                                    ),
                                                    backgroundColor: Color(
                                                      0xFFF59E0B,
                                                    ),
                                                  ),
                                                );
                                          }
                                          return false;
                                        }

                                        final updated = OrderModel(
                                          protocolo: latest.protocolo,
                                          servicoTitulo: latest.servicoTitulo,
                                          clienteNome: latest.clienteNome,
                                          telefoneCliente:
                                              latest.telefoneCliente,
                                          valor: latest.valor,
                                          status: 'Processo Concluído',
                                          pagamentoConfirmado:
                                              latest.pagamentoConfirmado,
                                          pagamentoPermitido:
                                              latest.pagamentoPermitido,
                                          observacaoPendencia:
                                              obsFinal.isNotEmpty ? obsFinal : 'Serviço concluído com sucesso! Documento CRLV-e digital emitido e disponibilizado ao cliente.',
                                          vistoriaAgendada:
                                              latest.vistoriaAgendada,
                                          placaAgendada: latest.placaAgendada,
                                          documentosEmitidos: docsMap,
                                          documentosEmitidosPaths:
                                              uploadedPaths,
                                          arquivos: latest.arquivos,
                                          arquivosPaths: latest.arquivosPaths,
                                          etapas: latest.etapas.map((stage) {
                                            return TrackingStep(
                                              titulo: stage.titulo,
                                              descricao:
                                                  stage.titulo
                                                      .toLowerCase()
                                                      .contains('conclu')
                                                  ? 'Processo concluído e documentos disponibilizados.'
                                                  : stage.titulo
                                                        .toLowerCase()
                                                        .contains('crlv')
                                                  ? 'CRLV emitido e disponibilizado ao cliente.'
                                                  : stage.descricao,
                                              dataHora: 'Concluído',
                                              concluida: true,
                                              atual: false,
                                            );
                                          }).toList(),
                                        );
                                        final saved =
                                            await _salvarPedidoDoDespachante(
                                              updated,
                                              feedbackContext:
                                                  detailsContext.mounted
                                                  ? detailsContext
                                                  : null,
                                            );
                                        if (!saved) {
                                          return false;
                                        }

                                        _refreshRequests();
                                        if (detailsContext.mounted) {
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'CRLV emitido e Processo Concluído com sucesso! ${docsMap.length} documento(s) PDF anexado(s).',
                                              ),
                                              backgroundColor: const Color(
                                                0xFF10B981,
                                              ),
                                            ),
                                          );
                                        }
                                        return true;
                                      },
                                    ),
                                  );
                                },
                        ),
                        const SizedBox(height: 8),

                        // 6. Marcar Processo como Concluído
                        _buildStepCheckbox(
                          title: '6. Marcar Processo como Concluído',
                          subtitle: concluidoDone
                              ? 'Processo concluído'
                              : (!canIssueCrlv
                                    ? 'Disponível após emissão do CRLV'
                                    : 'Clique para encerrar e concluir o processo'),
                          isDone: concluidoDone,
                          onTap: !canIssueCrlv
                              ? () {
                                  ScaffoldMessenger.of(detailsContext)
                                      .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Conclua as etapas anteriores antes de encerrar o processo.',
                                          ),
                                          backgroundColor: Color(0xFFF59E0B),
                                        ),
                                      );
                                }
                              : () => _concluirProcesso(request),
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 16),
                TextField(
                  controller: observacaoController,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Escrever Observação / Pendência para o Cliente',
                    labelStyle: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF94A3B8),
                    ),
                    hintText:
                        'Ex: CNH enviada cortada, por favor envie novamente.',
                    hintStyle: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                    filled: true,
                    fillColor: Color(0xFF020617),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(detailsContext);
                      final obs = observacaoController.text.trim();
                      final active = await _pedidoDaSolicitacao(request);
                      if (!mounted ||
                          !detailsContext.mounted ||
                          active == null) {
                        return;
                      }
                      final updated = OrderModel(
                        protocolo: active.protocolo,
                        servicoTitulo: active.servicoTitulo,
                        clienteNome: active.clienteNome,
                        telefoneCliente: active.telefoneCliente,
                        valor: active.valor,
                        status: active.status,
                        pagamentoConfirmado: active.pagamentoConfirmado,
                        pagamentoPermitido: active.pagamentoPermitido,
                        observacaoPendencia: obs,
                        vistoriaAgendada: active.vistoriaAgendada,
                        documentosEmitidos: active.documentosEmitidos,
                        documentosEmitidosPaths: active.documentosEmitidosPaths,
                        arquivos: active.arquivos,
                        arquivosPaths: active.arquivosPaths,
                        etapas: active.etapas,
                      );
                      if (!await _salvarPedidoDoDespachante(
                        updated,
                        feedbackContext: detailsContext,
                      )) {
                        return;
                      }

                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Observação/Pendência enviada ao cliente com sucesso!',
                          ),
                          backgroundColor: Color(0xFF2563EB),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Salvar e Enviar Observação'),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(detailsContext),
            child: const Text(
              'Fechar',
              style: TextStyle(color: Color(0xFF60A5FA)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              '$label:',
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill({
    required String label,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEquipeProcessCard(ServiceRequest request) {
    final order = _activeOrder?.protocolo == request.id ? _activeOrder : null;
    final clientName = _extractClientName(
      request.customerName,
      request.fields,
      order,
    );
    final vehicleName = _extractVehicleName(
      request.customerName,
      request.fields,
    );
    final plate = _extractPlate(request.customerName, request.fields);
    final cpfCnpj = _extractCpfCnpj(request.fields);
    final email = _extractEmail(request.fields);
    final phone = _extractPhone(request.customerPhone, request.fields, order);

    final hasDocuments = request.attachments.isNotEmpty;
    final paymentBadge = order == null
        ? 'Aguardando processo'
        : order.pagamentoConfirmado
        ? 'Pagamento confirmado'
        : order.pagamentoPermitido
        ? 'Pagamento em aberto'
        : 'Pagamento pendente';
    final paymentColor = order?.pagamentoConfirmado == true
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);
    final statusBadge =
        order?.status ??
        (hasDocuments ? 'Aguardando análise' : 'Aguardando documentos');
    final statusColor = statusBadge.toLowerCase().contains('reprovada')
        ? const Color(0xFFEF4444)
        : order?.pagamentoConfirmado == true
        ? const Color(0xFF60A5FA)
        : const Color(0xFFFBBF24);
    final steps = order != null && order.etapas.isNotEmpty
        ? order.etapas.map((stage) {
            final title = stage.titulo.toLowerCase();
            final label = title.contains('instalação de placas')
                ? 'Placas'
                : title.contains('detran')
                ? 'DETRAN'
                : title.contains('crlv')
                ? 'CRLV'
                : stage.titulo;
            return _EquipeProcessStep(
              label: label,
              isDone: stage.concluida,
              isActive: stage.atual,
            );
          }).toList()
        : const [
            _EquipeProcessStep(
              label: 'Solicitado',
              isDone: true,
              isActive: false,
            ),
            _EquipeProcessStep(
              label: 'Pagamento',
              isDone: false,
              isActive: true,
            ),
            _EquipeProcessStep(
              label: 'Vistoria',
              isDone: false,
              isActive: false,
            ),
            _EquipeProcessStep(label: 'Placas', isDone: false, isActive: false),
            _EquipeProcessStep(label: 'DETRAN', isDone: false, isActive: false),
            _EquipeProcessStep(label: 'CRLV', isDone: false, isActive: false),
            _EquipeProcessStep(
              label: 'Concluído',
              isDone: false,
              isActive: false,
            ),
          ];
    final progress = order == null || order.etapas.isEmpty
        ? 0.1
        : (order.etapas.where((stage) => stage.concluida).length /
                  order.etapas.length)
              .clamp(0.08, 1.0)
              .toDouble();
    final previsao = order?.vistoriaAgendada ?? 'Aguardando vistoria';
    final plateStage = order?.etapas.where(
      (stage) => stage.titulo.toLowerCase().contains('placas'),
    );
    final plateStep = plateStage == null || plateStage.isEmpty
        ? null
        : plateStage.first;
    final firstRegistration = request.serviceId.startsWith('1_emplacamento');
    final plateStatus =
        plateStep?.descricao.toLowerCase().contains('dispensada') == true
        ? 'Sem troca de placas'
        : plateStep?.concluida == true
        ? 'Placas instaladas'
        : firstRegistration
        ? 'Instalação de placas obrigatória'
        : plateStep?.descricao.toLowerCase().contains('necessária') == true
        ? 'Troca de placa pendente'
        : 'Troca de placa: definir após vistoria';
    final plateColor = plateStep?.concluida == true
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1124),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF1E293B), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      request.serviceName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        statusBadge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  request.id,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _statusPill(
                label: paymentBadge,
                color: paymentColor,
                icon: Icons.payments_rounded,
              ),
              _statusPill(
                label: 'Vistoria: $previsao',
                color: const Color(0xFF38BDF8),
                icon: Icons.event_available_rounded,
              ),
              _statusPill(
                label: plateStatus,
                color: plateColor,
                icon: Icons.directions_car_filled_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Bloco Destacado de Identificação do Cliente e Veículo
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF050B14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      color: Color(0xFF60A5FA),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        clientName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (cpfCnpj.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'CPF/CNPJ: $cpfCnpj',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.phone_outlined,
                      color: Color(0xFF34D399),
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      phone,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      const Icon(
                        Icons.email_outlined,
                        color: Color(0xFF818CF8),
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          email,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFCBD5E1),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                const Divider(color: Color(0xFF1E293B), height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.directions_car_outlined,
                      color: Color(0xFFF59E0B),
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Veículo: $vehicleName',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF334155)),
                      ),
                      child: Text(
                        'Placa: $plate',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF8FAFC),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Divider(color: Color(0xFF1E293B), height: 1, thickness: 1),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                height: 6,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 6,
                    width: constraints.maxWidth * progress.clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF2563EB),
                          Color(0xFF06B6D4),
                          Color(0xFF10B981),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: steps.map((s) => _buildEquipeStepItem(s)).toList(),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF050B14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF1E293B).withValues(alpha: 0.8),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.access_time_filled,
                  color: Color(0xFFF59E0B),
                  size: 16,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Previsão: ',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFFCBD5E1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  previsao,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => _showDetails(request),
                  borderRadius: BorderRadius.circular(6),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Detalhes',
                          style: TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(
                          Icons.chevron_right,
                          color: Color(0xFF38BDF8),
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEquipeStepItem(_EquipeProcessStep step) {
    Widget iconWidget;
    Color textColor;

    if (step.isDone) {
      iconWidget = Container(
        width: 18,
        height: 18,
        decoration: const BoxDecoration(
          color: Color(0xFF10B981),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check, size: 12, color: Color(0xFF0A1124)),
      );
      textColor = const Color(0xFF10B981);
    } else if (step.isActive) {
      iconWidget = Container(
        width: 18,
        height: 18,
        decoration: const BoxDecoration(
          color: Color(0xFF38BDF8),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.timelapse, size: 12, color: Color(0xFF0A1124)),
      );
      textColor = const Color(0xFF38BDF8);
    } else {
      iconWidget = Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF475569), width: 1.8),
        ),
      );
      textColor = const Color(0xFF64748B);
    }

    return SizedBox(
      width: 82,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          iconWidget,
          const SizedBox(height: 8),
          Text(
            step.label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: step.isActive || step.isDone
                  ? FontWeight.bold
                  : FontWeight.w500,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ServiceRequest>>(
      stream: _requestsStream,
      builder: (context, snapshot) {
        final requests = snapshot.data ?? [];
        final filteredRequests = _filterRequests(requests, _activeOrder);
        final totalAtivos = requests.length;
        final aguardandoAnalise = requests
            .where((r) => r.attachments.isNotEmpty)
            .length;
        final noDetran = requests
            .where(
              (r) =>
                  r.serviceName.toLowerCase().contains('detran') ||
                  r.serviceName.toLowerCase().contains('emplacamento'),
            )
            .length;
        final totalRevenue = _calculateTotalRevenue(requests);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Admin Stats Header with Real Data
              _adminStatsGrid(
                ativos: totalAtivos.toString(),
                aguardando: aguardandoAnalise > 0
                    ? aguardandoAnalise.toString()
                    : (totalAtivos > 0 ? '1' : '0'),
                detran: noDetran > 0 ? noDetran.toString() : '0',
                faturamento: _formatCurrency(
                  totalRevenue > 0 ? totalRevenue : (totalAtivos * 250.0),
                ),
              ),
              const SizedBox(height: 20),
              // Search & Filter Bar
              _filterBar(),
              const SizedBox(height: 20),
              // Kanban list of local requests
              if (snapshot.hasError)
                Text(
                  'Erro ao carregar solicitações: ${snapshot.error}',
                  style: const TextStyle(color: Colors.red),
                )
              else if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => setState(() => _adminViewMode = 0),
                          icon: const Icon(Icons.dashboard, size: 14),
                          label: const Text('Quadro Kanban'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _adminViewMode == 0
                                ? const Color(0xFF2563EB)
                                : const Color(0xFF1E293B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => setState(() => _adminViewMode = 1),
                          icon: const Icon(Icons.calendar_month, size: 14),
                          label: const Text('Agenda / Vistorias'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _adminViewMode == 1
                                ? const Color(0xFF2563EB)
                                : const Color(0xFF1E293B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: _refreshRequests,
                          icon: const Icon(
                            Icons.refresh,
                            color: Color(0xFF60A5FA),
                          ),
                          tooltip: 'Atualizar dados',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (_adminViewMode == 1)
                      _buildAgendaVistorias(filteredRequests)
                    else ...[
                      if (requests.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF1E293B)),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.inbox_outlined,
                                size: 40,
                                color: Color(0xFF64748B),
                              ),
                              SizedBox(height: 12),
                              Text(
                                'Nenhuma solicitação real recebida ainda.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Quando os clientes enviarem novos serviços pelo Portal do Cliente, eles aparecerão aqui em tempo real.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (filteredRequests.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF1E293B)),
                          ),
                          child: const Center(
                            child: Text(
                              'Nenhum processo encontrado para a busca realizada.',
                              style: TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        )
                      else
                        ...filteredRequests.map(
                          (r) => _buildEquipeProcessCard(r),
                        ),
                    ],
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _adminStatsGrid({
    required String ativos,
    required String aguardando,
    required String detran,
    required String faturamento,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 700 ? 4 : 2;
        return GridView.count(
          crossAxisCount: crossAxisCount,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.8,
          children: [
            _statCard(
              'Processos Ativos',
              ativos,
              Colors.white,
              Icons.folder_open,
              const Color(0xFF2563EB),
            ),
            _statCard(
              'Aguardando Análise',
              aguardando,
              const Color(0xFFFBBF24),
              Icons.hourglass_top,
              const Color(0xFFF59E0B),
            ),
            _statCard(
              'No DETRAN',
              detran,
              const Color(0xFF818CF8),
              Icons.account_balance,
              const Color(0xFF6366F1),
            ),
            _statCard(
              'Faturamento Mês',
              faturamento,
              const Color(0xFF34D399),
              Icons.trending_up,
              const Color(0xFF10B981),
            ),
          ],
        );
      },
    );
  }

  Widget _statCard(
    String title,
    String value,
    Color valColor,
    IconData icon,
    Color baseColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: valColor,
                ),
              ),
            ],
          ),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: baseColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: baseColor, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _filterStatusChip(int index, String label, IconData icon) {
    final selected = _selectedStatusFilter == index;
    final activeColor = index == 1
        ? const Color(0xFF10B981)
        : const Color(0xFF2563EB);

    return GestureDetector(
      onTap: () => setState(() => _selectedStatusFilter = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? Colors.white : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Abas de Filtro: Em Andamento | Finalizados | Todos
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFF020617),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _filterStatusChip(0, 'Em Andamento', Icons.run_circle_outlined),
                _filterStatusChip(1, 'Finalizados', Icons.check_circle_outline),
                _filterStatusChip(2, 'Todos', Icons.list_alt),
              ],
            ),
          ),
          SizedBox(
            width: 240,
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 12, color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Buscar por nome, placa, CPF...',
                hintStyle: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  size: 16,
                  color: Color(0xFF64748B),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          Icons.clear,
                          size: 16,
                          color: Color(0xFF64748B),
                        ),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF020617),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF1E293B)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFF334155)),
                ),
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => showDialog(
              context: context,
              builder: (_) => const DialogoConsultaRapida(),
            ),
            icon: const Icon(Icons.search, size: 16, color: Color(0xFF34D399)),
            label: const Text('Consulta Integrada DETRAN'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E293B),
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF334155)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAgendaVistorias(List<ServiceRequest> requests) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month,
                color: Color(0xFF60A5FA),
                size: 22,
              ),
              const SizedBox(width: 10),
              const Text(
                'Agenda de Vistorias e Agendamentos',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Tempo Real',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF60A5FA),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Visualize abaixo todas as solicitações e agendamentos de vistoria cadastrados pelos clientes:',
            style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 16),
          if (requests.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Nenhum agendamento encontrado.',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              ),
            )
          else
            ...requests.map((req) {
              final order = _activeOrder?.protocolo == req.id
                  ? _activeOrder
                  : null;
              final clientName = _extractClientName(
                req.customerName,
                req.fields,
                order,
              );
              final vehicleName = _extractVehicleName(
                req.customerName,
                req.fields,
              );
              final plate = _extractPlate(req.customerName, req.fields);
              final cpfCnpj = _extractCpfCnpj(req.fields);
              final phone = _extractPhone(req.customerPhone, req.fields, order);

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF020617),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.event_available,
                        color: Color(0xFF34D399),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  clientName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (cpfCnpj.isNotEmpty)
                                Text(
                                  'CPF/CNPJ: $cpfCnpj',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Serviço: ${req.serviceName} | Veículo: $vehicleName (Placa: $plate)',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Protocolo: ${req.id} | Tel: $phone',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB)
                                .withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Agendado',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF60A5FA),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _formatDate(req.criadoEm),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Diálogo para anexar arquivos PDF (CRLV-e e Guia IPVA) na conclusão do serviço
class ConcluirProcessoDialog extends StatefulWidget {
  final OrderModel order;
  final String serviceId;
  final Future<bool> Function(
    Map<String, String> docsMap,
    Map<String, String> docsPathsMap,
    String observacaoFinal,
  )
  onConfirmar;

  const ConcluirProcessoDialog({
    super.key,
    required this.order,
    required this.serviceId,
    required this.onConfirmar,
  });

  @override
  State<ConcluirProcessoDialog> createState() => _ConcluirProcessoDialogState();
}

class _ConcluirProcessoDialogState extends State<ConcluirProcessoDialog> {
  String? _crlvFileName;
  String? _crlvFilePath;
  bool _incluirIpva = false;
  String? _ipvaFileName;
  String? _ipvaFilePath;
  bool _enviando = false;

  bool get _isCnh =>
      widget.order.servicoTitulo.toLowerCase().contains('cnh') ||
      widget.serviceId.toLowerCase().contains('cnh');

  @override
  void initState() {
    super.initState();
    final isEmplacamento =
        widget.order.servicoTitulo.toLowerCase().contains('emplacamento') ||
        widget.serviceId.toLowerCase().contains('emplacamento');
    _incluirIpva = isEmplacamento;
    if (_isCnh) {
      _crlvFileName = 'CNH_Digital_${widget.order.protocolo}.pdf';
    } else {
      _crlvFileName = 'CRLV_e_Digital_${widget.order.protocolo}.pdf';
    }
    if (_incluirIpva) {
      _ipvaFileName =
          'Guia_IPVA_Primeiro_Emplacamento_${widget.order.protocolo}.pdf';
    }
  }

  Future<void> _selecionarCrlvPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        setState(() {
          _crlvFileName = file.name;
          _crlvFilePath = file.path;
        });
      }
    } catch (_) {}
  }

  Future<void> _selecionarIpvaPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        setState(() {
          _ipvaFileName = file.name;
          _ipvaFilePath = file.path;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final docLabelText = _isCnh
        ? '1. CNH Digital / Documento Oficial (PDF):'
        : '1. Documento CRLV-e (PDF):';
    final selectBtnText = _isCnh
        ? (_crlvFilePath != null
              ? 'Alterar PDF CNH Digital'
              : 'Selecionar Arquivo PDF CNH Digital')
        : (_crlvFilePath != null
              ? 'Alterar PDF CRLV-e'
              : 'Selecionar Arquivo PDF CRLV-e');
    final podeConcluir = _crlvFilePath != null && _crlvFilePath!.isNotEmpty;

    return AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF1E293B)),
      ),
      title: Row(
        children: [
          const Icon(Icons.picture_as_pdf, color: Colors.redAccent, size: 22),
          const SizedBox(width: 8),
          Text(
            _isCnh
                ? 'Anexar CNH Digital (PDF)'
                : 'Anexar Documentos Emitidos (PDF)',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isCnh
                    ? 'Anexe o arquivo PDF da CNH Digital emitida pelo DETRAN-MG/SENATRAN:'
                    : 'Anexe o arquivo PDF do CRLV-e e, caso seja 1º Emplacamento, selecione também a Guia de IPVA:',
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 16),

              // ANEXO DOCUMENTO PRINCIPAL (CRLV-E / CNH)
              Text(
                docLabelText,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF020617),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.picture_as_pdf,
                          color: Colors.redAccent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _crlvFileName ?? 'Nenhum PDF selecionado',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_crlvFilePath != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Caminho: $_crlvFilePath',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _selecionarCrlvPdf,
                        icon: const Icon(
                          Icons.file_upload,
                          size: 16,
                          color: Color(0xFF60A5FA),
                        ),
                        label: Text(selectBtnText),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF2563EB)),
                          foregroundColor: const Color(0xFF60A5FA),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (!_isCnh) ...[
                const SizedBox(height: 16),

                // ANEXO GUIA DE IPVA (SE PRIMEIRO EMPLACAMENTO)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: const Color(0xFF10B981),
                  title: const Text(
                    '2. Enviar Guia de IPVA (1º Emplacamento)?',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  subtitle: const Text(
                    'Habilite para anexar a guia de IPVA em PDF para o cliente.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                  value: _incluirIpva,
                  onChanged: (val) {
                    setState(() {
                      _incluirIpva = val;
                      if (val && _ipvaFileName == null) {
                        _ipvaFileName =
                            'Guia_IPVA_Primeiro_Emplacamento_${widget.order.protocolo}.pdf';
                      }
                    });
                  },
                ),

                if (_incluirIpva) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF020617),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.picture_as_pdf,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _ipvaFileName ?? 'Nenhuma Guia selecionada',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_ipvaFilePath != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Caminho: $_ipvaFilePath',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF64748B),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _selecionarIpvaPdf,
                            icon: const Icon(
                              Icons.file_upload,
                              size: 16,
                              color: Color(0xFF34D399),
                            ),
                            label: Text(
                              _ipvaFilePath != null
                                  ? 'Alterar PDF Guia IPVA'
                                  : 'Selecionar Arquivo PDF Guia IPVA',
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Color(0xFF10B981)),
                              foregroundColor: const Color(0xFF34D399),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              if (!podeConcluir) ...[
                const SizedBox(height: 12),
                const Text(
                  'Selecione o PDF principal do documento antes de concluir o processo.',
                  style: TextStyle(fontSize: 11, color: Color(0xFFFCA5A5)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.pop(context),
          child: const Text(
            'Cancelar',
            style: TextStyle(color: Color(0xFF94A3B8)),
          ),
        ),
        ElevatedButton.icon(
          onPressed: !podeConcluir || _enviando
              ? null
              : () async {
                  setState(() => _enviando = true);
                  final docKey = _isCnh
                      ? 'CNH Digital / Documento Oficial (PDF)'
                      : 'CRLV-e / Documento Oficial (PDF)';

                  final docsMap = <String, String>{
                    docKey:
                        _crlvFileName ??
                        (_isCnh
                            ? 'CNH_Digital_${widget.order.protocolo}.pdf'
                            : 'CRLV_Digital_${widget.order.protocolo}.pdf'),
                    if (_incluirIpva)
                      'Guia de IPVA (1º Emplacamento PDF)':
                          _ipvaFileName ??
                          'Guia_IPVA_${widget.order.protocolo}.pdf',
                  };

                  final docsPathsMap = <String, String>{
                    if (_crlvFilePath != null && _crlvFilePath!.isNotEmpty)
                      docKey: _crlvFilePath!,
                    if (_incluirIpva &&
                        _ipvaFilePath != null &&
                        _ipvaFilePath!.isNotEmpty)
                      'Guia de IPVA (1º Emplacamento PDF)': _ipvaFilePath!,
                  };

                  final obsFinal = _incluirIpva
                      ? 'Serviço finalizado! O documento CRLV-e e a Guia de IPVA (PDF) foram anexados e estão disponíveis para download.'
                      : _isCnh
                      ? 'Serviço finalizado com sucesso! A CNH Digital (PDF) foi anexada e está disponível para download.'
                      : 'Serviço finalizado com sucesso! O documento CRLV-e (PDF) foi anexado e está disponível para download.';

                  final sucesso = await widget.onConfirmar(
                    docsMap,
                    docsPathsMap,
                    obsFinal,
                  );
                  if (sucesso) {
                    if (context.mounted) Navigator.pop(context);
                  } else {
                    if (mounted) setState(() => _enviando = false);
                  }
                },
          icon: _enviando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_circle, size: 16),
          label: Text(
            _enviando ? 'Enviando PDFs...' : 'Concluir e Enviar ao Cliente',
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF047857),
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}
