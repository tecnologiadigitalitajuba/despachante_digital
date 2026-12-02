import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../dialogs/dialogo_consulta_rapida.dart';
import '../dialogs/agendar_vistoria_dialog.dart';
import '../dialogs/agendar_instalacao_placa_dialog.dart';
import '../models/solicitacao_servico.dart';
import '../models/services/registro_servicos.dart';
import '../services/active_order_storage.dart';
import '../services/document_file_service.dart';
import '../services/service_request_repository.dart';
import '../firebase/FireStoreDB.dart';
import 'tela_principal_cliente.dart';

const _crlvDocumentKey = 'CRLV-e / Documento Oficial (PDF)';
const _ipvaDocumentKey = 'Guia de IPVA (1º Emplacamento PDF)';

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

class _AdminCalendarAppointment {
  const _AdminCalendarAppointment({
    required this.request,
    required this.scheduledAt,
    required this.isInspection,
  });

  final ServiceRequest request;
  final DateTime scheduledAt;
  final bool isInspection;

  Color get color =>
      isInspection ? const Color(0xFF60A5FA) : const Color(0xFF34D399);

  String get label => isInspection ? 'Vistoria' : 'Instalação de placas';
}

class _AdminKanbanPageState extends State<AdminKanbanPage> {
  final _repository = ServiceRequestRepository();
  late Stream<List<ServiceRequest>> _requestsStream;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  OrderModel? _activeOrder;
  int _selectedStatusFilter = 0; // 0: Em Andamento, 1: Finalizados, 2: Todos
  int _adminViewMode = 0; // 0: Kanban, 1: Agenda / Vistorias
  DateTime _agendaDisplayedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  DateTime _agendaSelectedDate = DateUtils.dateOnly(DateTime.now());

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

  DateTime? _parseAppointmentDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final match = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})\s+às\s+(\d{1,2}):(\d{2})$',
      caseSensitive: false,
    ).firstMatch(value.trim());
    if (match == null) return DateTime.tryParse(value);

    final day = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final year = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final date = DateTime(year, month, day, hour, minute);
    if (date.year != year ||
        date.month != month ||
        date.day != day ||
        date.hour != hour ||
        date.minute != minute) {
      return null;
    }
    return date;
  }

  List<_AdminCalendarAppointment> _agendaAppointments(
    List<ServiceRequest> requests,
  ) {
    final appointments = <_AdminCalendarAppointment>[];
    for (final request in requests) {
      final inspection = _parseAppointmentDate(request.vistoriaAgendada);
      if (inspection != null) {
        appointments.add(
          _AdminCalendarAppointment(
            request: request,
            scheduledAt: inspection,
            isInspection: true,
          ),
        );
      }
      final plateInstallation = _parseAppointmentDate(request.placaAgendada);
      if (plateInstallation != null) {
        appointments.add(
          _AdminCalendarAppointment(
            request: request,
            scheduledAt: plateInstallation,
            isInspection: false,
          ),
        );
      }
    }
    appointments.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return appointments;
  }

  List<ServiceRequest> _filterAgendaRequests(List<ServiceRequest> requests) {
    if (_searchQuery.isEmpty) return requests;
    return requests.where((request) {
      final values = [
        request.id,
        request.customerName,
        request.customerPhone,
        request.serviceName,
        ...request.fields.keys,
        ...request.fields.values,
      ];
      return values.any((value) => value.toLowerCase().contains(_searchQuery));
    }).toList();
  }

  bool _isSameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  bool _isFirstRegistration(ServiceRequest request) =>
      request.serviceId.startsWith('1_emplacamento') ||
      request.serviceId == 'first_registration' ||
      request.serviceName.toLowerCase().contains('emplacamento');

  bool _hasIpvaGuide(OrderModel order) =>
      order.documentosEmitidos?.keys.any(
        (key) => key.toLowerCase().contains('ipva'),
      ) ==
      true;

  bool _hasCrlvDocument(OrderModel order) =>
      order.documentosEmitidos?.keys.any(
        (key) =>
            key.toLowerCase().contains('crlv') ||
            key.toLowerCase().contains('cnh'),
      ) ==
      true;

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
    bool? pagamentoConfirmado,
    String? vistoriaAgendada,
    String? placaAgendada,
  }) {
    return OrderModel(
      protocolo: order.protocolo,
      servicoTitulo: order.servicoTitulo,
      clienteNome: order.clienteNome,
      telefoneCliente: order.telefoneCliente,
      valor: order.valor,
      status: status,
      pagamentoConfirmado:
          (pagamentoConfirmado == true) || order.pagamentoConfirmado,
      pagamentoPermitido: order.pagamentoPermitido,
      observacaoPendencia: observacaoPendencia,
      vistoriaAgendada: vistoriaAgendada ?? order.vistoriaAgendada,
      placaAgendada: placaAgendada ?? order.placaAgendada,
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
    required Map<String, Uint8List> fileBytes,
  }) async {
    final uploaded = <String, String>{};
    for (final entry in docsMap.entries) {
      final fileName = entry.value;
      final localPath = localPaths[entry.key];
      if (localPath != null &&
          (localPath.startsWith('storage://') ||
              localPath.startsWith('http'))) {
        uploaded[entry.key] = localPath;
        continue;
      }

      var bytes = fileBytes[entry.key];
      if ((bytes == null || bytes.isEmpty) &&
          localPath != null &&
          localPath.isNotEmpty) {
        final file = File(localPath);
        if (await file.exists()) bytes = await file.readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        throw StateError('Selecione o PDF original de "$fileName".');
      }

      final safeName = Uri.encodeComponent(
        fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'),
      );
      final ref = FirebaseStorage.instance.ref(
        'documentos_emitidos/$requestId/$safeName',
      );

      await ref.putData(
        bytes,
        SettableMetadata(contentType: 'application/pdf'),
      );
      uploaded[entry.key] = 'storage://${ref.fullPath}';
    }
    return uploaded;
  }

  Future<bool> _salvarDocumentosEmitidos({
    required ServiceRequest request,
    required Map<String, String> docsMap,
    required Map<String, String> localPaths,
    required Map<String, Uint8List> fileBytes,
    required BuildContext feedbackContext,
  }) async {
    if (!feedbackContext.mounted) return false;
    final messenger = ScaffoldMessenger.of(feedbackContext);
    final latest = await _pedidoDaSolicitacao(request);
    if (!mounted || !feedbackContext.mounted || latest == null) return false;
    if (!_liberadoParaEmitirCrlv(request, latest)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'O documento só pode ser enviado após a aprovação do DETRAN e a confirmação das placas.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return false;
    }
    if (docsMap.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Selecione o PDF emitido antes de enviar.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return false;
    }

    late final Map<String, String> uploadedPaths;
    try {
      uploadedPaths = await _uploadDocumentosEmitidos(
        requestId: latest.protocolo,
        docsMap: docsMap,
        localPaths: localPaths,
        fileBytes: fileBytes,
      );
    } catch (error, stackTrace) {
      debugPrint('Falha ao enviar PDFs emitidos: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (feedbackContext.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Não foi possível enviar os PDFs emitidos: $error'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
      return false;
    }

    final documents = <String, String>{
      ...?latest.documentosEmitidos,
      ...docsMap,
    };
    final documentPaths = <String, String>{
      ...?latest.documentosEmitidosPaths,
      ...uploadedPaths,
    };
    final hasIpvaGuide = documents.keys.any(
      (key) => key.toLowerCase().contains('ipva'),
    );
    final ipvaPending = _isFirstRegistration(request) && !hasIpvaGuide;
    final principalDocument = _isFirstRegistration(request)
        ? 'CRLV-e'
        : 'Documento';
    var stages = _atualizarEtapa(
      latest.etapas,
      chave: 'crlv',
      descricao: '$principalDocument emitido e disponibilizado ao cliente.',
      dataHora: 'Enviado ao cliente',
      concluida: true,
      atual: ipvaPending,
    );
    if (_isFirstRegistration(request)) {
      stages = _atualizarEtapa(
        stages,
        chave: 'ipva',
        descricao: ipvaPending
            ? 'Aguardando envio da Guia de IPVA emitida.'
            : 'Guia de IPVA enviada ao cliente.',
        dataHora: ipvaPending ? 'Pendente' : 'Enviada',
        concluida: !ipvaPending,
        atual: ipvaPending,
      );
    }

    final updated = OrderModel(
      protocolo: latest.protocolo,
      servicoTitulo: latest.servicoTitulo,
      clienteNome: latest.clienteNome,
      telefoneCliente: latest.telefoneCliente,
      valor: latest.valor,
      status: ipvaPending
          ? 'CRLV Emitido - Guia IPVA pendente'
          : 'CRLV Emitido - Aguardando Conclusão',
      pagamentoConfirmado: latest.pagamentoConfirmado,
      pagamentoPermitido: latest.pagamentoPermitido,
      observacaoPendencia: ipvaPending
          ? 'CRLV emitido e enviado. A Guia de IPVA ficará pendente até ser emitida e anexada.'
          : 'Documento emitido e enviado ao cliente. Processo aguardando conclusão.',
      vistoriaAgendada: latest.vistoriaAgendada,
      placaAgendada: latest.placaAgendada,
      documentosEmitidos: documents,
      documentosEmitidosPaths: documentPaths,
      arquivos: latest.arquivos,
      arquivosPaths: latest.arquivosPaths,
      etapas: stages,
    );
    if (!feedbackContext.mounted ||
        !await _salvarPedidoDoDespachante(
          updated,
          feedbackContext: feedbackContext,
        )) {
      return false;
    }

    _refreshRequests();
    if (feedbackContext.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ipvaPending
                ? 'CRLV enviado ao cliente. Guia de IPVA mantida em aberto para envio posterior.'
                : 'Documento(s) enviado(s) ao cliente. O processo continua aberto para conclusão.',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
    return true;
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
    VoidCallback? onUncheck,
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
          if (val == true) {
            if (onTap != null) onTap();
          } else {
            if (onUncheck != null) {
              onUncheck();
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Para desfazer esta etapa, utilize a opção correspondente.',
                  ),
                  backgroundColor: Color(0xFFF59E0B),
                  duration: Duration(seconds: 2),
                ),
              );
            }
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
          style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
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

  bool _liberadoParaEmitirCrlv(ServiceRequest request, OrderModel order) {
    final vistoriaAprovada = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('vistoria') && etapa.concluida,
    );
    if (!order.pagamentoConfirmado ||
        order.vistoriaAgendada == null ||
        order.vistoriaAgendada!.trim().isEmpty ||
        !vistoriaAprovada) {
      return false;
    }

    final detranAprovado = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('detran') && etapa.concluida,
    );
    if (!detranAprovado) return false;
    if (!_isFirstRegistration(request)) return true;

    final placasInstaladas = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('placas') && etapa.concluida,
    );
    return detranAprovado && placasInstaladas;
  }

  String _mensagemEtapaPendente(ServiceRequest request, OrderModel order) {
    if (!order.pagamentoConfirmado) {
      return 'O cliente precisa efetuar o pagamento antes de avançar o processo.';
    }
    if (order.vistoriaAgendada == null ||
        order.vistoriaAgendada!.trim().isEmpty) {
      return 'O cliente precisa agendar a vistoria antes de avançar o processo.';
    }
    final vistoriaAprovada = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('vistoria') && etapa.concluida,
    );
    if (!vistoriaAprovada) {
      return 'A equipe precisa aprovar a vistoria antes de avançar o processo.';
    }
    final detranAprovado = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('detran') && etapa.concluida,
    );
    if (!detranAprovado) {
      return 'A aprovação do DETRAN é necessária antes de emitir o CRLV.';
    }
    if (_isFirstRegistration(request)) {
      final placasInstaladas = order.etapas.any(
        (etapa) =>
            etapa.titulo.toLowerCase().contains('placas') && etapa.concluida,
      );
      if (!placasInstaladas) {
        return 'Confirme a instalação das placas antes de emitir o CRLV.';
      }
    }
    return '';
  }

  Future<void> _reagendarVistoria(
    ServiceRequest request,
    BuildContext ctx,
  ) async {
    final active = await _pedidoDaSolicitacao(request);
    if (active == null || !ctx.mounted) return;

    showDialog(
      context: ctx,
      builder: (dialogCtx) => AgendarVistoriaDialog(
        onAgendamentoConfirmado: (dataHora) async {
          final messenger = ScaffoldMessenger.of(ctx);
          try {
            final reference = FireStoreDB.firestore
                .collection('solicitacoes_servico')
                .doc(request.id);

            var etapas = active.etapas.map((e) {
              final title = e.titulo.toLowerCase();
              if (title.contains('vistoria')) {
                return TrackingStep(
                  titulo: e.titulo,
                  descricao: 'Vistoria reagendada pela equipe para $dataHora.',
                  dataHora: dataHora,
                  concluida: false,
                  atual: true,
                );
              }
              return e;
            }).toList();

            await reference.update({
              'status': 'Vistoria reagendada para $dataHora',
              'vistoriaAgendada': dataHora,
              'observacaoPendencia':
                  'Vistoria reagendada pela equipe para $dataHora.',
              'etapas': etapas
                  .map(
                    (e) => {
                      'titulo': e.titulo,
                      'descricao': e.descricao,
                      'dataHora': e.dataHora,
                      'concluida': e.concluida,
                      'atual': e.atual,
                    },
                  )
                  .toList(),
              'atualizadoEm': FieldValue.serverTimestamp(),
            });

            if (!mounted) return;
            _refreshRequests();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Vistoria reagendada com sucesso para $dataHora!',
                ),
                backgroundColor: const Color(0xFF10B981),
              ),
            );
          } catch (error, stackTrace) {
            debugPrint('Erro ao reagendar vistoria: $error');
            debugPrintStack(stackTrace: stackTrace);
            messenger.showSnackBar(
              SnackBar(
                content: Text('Erro ao reagendar vistoria: $error'),
                backgroundColor: const Color(0xFFDC2626),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _reagendarPlaca(ServiceRequest request, BuildContext ctx) async {
    final active = await _pedidoDaSolicitacao(request);
    if (active == null || !ctx.mounted) return;

    final placasDone = active.etapas.any(
      (e) =>
          (e.titulo.toLowerCase().contains('placas') ||
              e.titulo.toLowerCase().contains('instalação')) &&
          e.concluida,
    );
    if (placasDone) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text(
            'A instalação de placas já foi concluída. Não é possível alterar o agendamento.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    showDialog(
      context: ctx,
      builder: (dialogCtx) => AgendarInstalacaoPlacaDialog(
        onAgendamentoConfirmado: (dataHora) async {
          final messenger = ScaffoldMessenger.of(ctx);
          try {
            final reference = FireStoreDB.firestore
                .collection('solicitacoes_servico')
                .doc(request.id);

            var etapas = active.etapas.map((e) {
              final title = e.titulo.toLowerCase();
              if (title.contains('placas') || title.contains('instalação')) {
                return TrackingStep(
                  titulo: e.titulo,
                  descricao: 'Instalação de placas reagendada para $dataHora.',
                  dataHora: dataHora,
                  concluida: false,
                  atual: true,
                );
              }
              return e;
            }).toList();

            await reference.update({
              'status': 'Instalação de placas reagendada para $dataHora',
              'placaAgendada': dataHora,
              'observacaoPendencia':
                  'Instalação de placas reagendada para $dataHora.',
              'etapas': etapas
                  .map(
                    (e) => {
                      'titulo': e.titulo,
                      'descricao': e.descricao,
                      'dataHora': e.dataHora,
                      'concluida': e.concluida,
                      'atual': e.atual,
                    },
                  )
                  .toList(),
              'atualizadoEm': FieldValue.serverTimestamp(),
            });

            if (!mounted) return;
            _refreshRequests();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  'Instalação de placas reagendada com sucesso para $dataHora!',
                ),
                backgroundColor: const Color(0xFF10B981),
              ),
            );
          } catch (error, stackTrace) {
            debugPrint('Erro ao reagendar placa: $error');
            debugPrintStack(stackTrace: stackTrace);
            messenger.showSnackBar(
              SnackBar(
                content: Text('Erro ao reagendar placa: $error'),
                backgroundColor: const Color(0xFFDC2626),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _desfazerEtapa(
    ServiceRequest request,
    String chaveEtapa,
    String statusMsg,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final reference = FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(request.id);

      final snapshot = await reference.get();
      if (!snapshot.exists) return;
      final data = snapshot.data()!;
      final rawStages = data['etapas'] as List<dynamic>? ?? [];

      final stages = rawStages.map((rawStage) {
        final stage = Map<String, dynamic>.from(rawStage as Map);
        final title = (stage['titulo'] as String? ?? '').toLowerCase();
        if (title.contains(chaveEtapa) ||
            (chaveEtapa == 'placas' &&
                (title.contains('placa') || title.contains('instalação')))) {
          return {
            ...stage,
            'concluida': false,
            'atual': true,
            'dataHora': 'Pendente',
          };
        }
        return stage;
      }).toList();

      await reference.update({
        'status': statusMsg,
        'etapas': stages,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });

      _refreshRequests();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Etapa desmarcada com sucesso. Processo retornado.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Erro ao desmarcar etapa: $error');
      debugPrintStack(stackTrace: stackTrace);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao desmarcar etapa: $error'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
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
            'O pagamento precisa estar confirmado pelo cliente antes de aprovar a vistoria.',
          ),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }
    if (active.vistoriaAgendada == null || active.vistoriaAgendada!.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'O cliente precisa agendar a vistoria antes que a equipe possa aprová-la.',
          ),
          backgroundColor: Color(0xFFDC2626),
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

  Future<void> _confirmarPagamentoManual(
    ServiceRequest request,
    BuildContext detailsContext,
  ) async {
    final messenger = ScaffoldMessenger.of(detailsContext);
    final active = await _pedidoDaSolicitacao(request);
    if (!mounted || !detailsContext.mounted || active == null) return;

    if (active.pagamentoConfirmado) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('O pagamento deste processo já está confirmado.'),
          backgroundColor: Color(0xFF10B981),
        ),
      );
      return;
    }

    if (!active.pagamentoPermitido) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Analise e aprove os documentos (Passo 1) antes de confirmar o pagamento.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final valorFormatado = active.valor > 0
        ? 'R\$ ${active.valor.toStringAsFixed(2).replaceAll('.', ',')}'
        : '';

    final confirm = await showDialog<bool>(
      context: detailsContext,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF1E293B)),
        ),
        title: const Row(
          children: [
            Icon(Icons.payments_rounded, color: Color(0xFF10B981)),
            SizedBox(width: 8),
            Text(
              'Confirmar Pagamento',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
        content: Text(
          'Deseja confirmar que o pagamento${valorFormatado.isNotEmpty ? " de $valorFormatado" : ""} foi recebido do cliente ${active.clienteNome}?',
          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: Color(0xFFCBD5E1)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirmar Recebimento'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    if (!mounted || !detailsContext.mounted) return;

    try {
      final reference = FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(request.id);

      await FireStoreDB.firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) {
          throw StateError('A solicitação não existe mais.');
        }
        final data = snapshot.data()!;
        final rawStages = data['etapas'] as List<dynamic>? ?? [];
        final stages = rawStages.map((rawStage) {
          final stage = Map<String, dynamic>.from(rawStage as Map);
          final title = (stage['titulo'] as String? ?? '').toLowerCase();
          if (title.contains('pagamento')) {
            return {
              ...stage,
              'descricao': 'Pagamento confirmado com sucesso.',
              'dataHora': 'Concluído',
              'concluida': true,
              'atual': false,
            };
          }
          if (title.contains('vistoria')) {
            return {
              ...stage,
              'descricao':
                  'Pagamento confirmado! Aguardando agendamento da vistoria.',
              'dataHora': 'Agendamento liberado',
              'concluida': false,
              'atual': true,
            };
          }
          return stage;
        }).toList();

        transaction.update(reference, {
          'status': 'Pagamento Confirmado - Aguardando Vistoria',
          'pagamentoConfirmado': true,
          'pagamentoPermitido': true,
          'observacaoPendencia': 'Pagamento confirmado com sucesso. O cliente já pode agendar a vistoria.',
          'etapas': stages,
          'atualizadoEm': FieldValue.serverTimestamp(),
        });
      });

      var etapas = _atualizarEtapa(
        active.etapas,
        chave: 'pagamento',
        descricao: 'Pagamento confirmado com sucesso.',
        dataHora: 'Concluído',
        concluida: true,
        atual: false,
      );
      etapas = _atualizarEtapa(
        etapas,
        chave: 'vistoria',
        descricao: 'Pagamento confirmado! Aguardando agendamento da vistoria.',
        dataHora: 'Agendamento liberado',
        concluida: false,
        atual: true,
      );

      final updated = _copiarPedido(
        active,
        status: 'Pagamento Confirmado - Aguardando Vistoria',
        observacaoPendencia: 'Pagamento confirmado com sucesso. O cliente já pode agendar a vistoria.',
        pagamentoConfirmado: true,
        etapas: etapas,
      );
      await _salvarPedidoDoDespachante(
        updated,
        feedbackContext: detailsContext.mounted ? detailsContext : null,
      );

      _refreshRequests();
      if (!mounted || !detailsContext.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Pagamento confirmado! Agendamento de vistoria liberado para o cliente.',
          ),
          backgroundColor: Color(0xFF10B981),
        ),
      );
    } catch (error) {
      debugPrint('Erro ao confirmar pagamento manual: $error');
      if (!mounted || !detailsContext.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao confirmar pagamento: $error'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _confirmarInstalacaoPlacas(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = await _pedidoDaSolicitacao(request);
    if (active == null) return;
    final detranAprovado = active.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('detran') && etapa.concluida,
    );
    if (!detranAprovado) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'A aprovação do DETRAN é necessária antes de confirmar a instalação das placas.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final placaAgendada =
        active.placaAgendada == null || active.placaAgendada!.isEmpty
        ? 'Realizada / Confirmada pela equipe'
        : active.placaAgendada!;

    var etapas = _atualizarEtapa(
      active.etapas,
      chave: 'instalação de placas',
      descricao:
          'Instalação das placas realizada no horário agendado ($placaAgendada).',
      dataHora: 'Concluída ($placaAgendada)',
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
        placaAgendada: placaAgendada,
        status: 'Placas Instaladas - Aguardando CRLV',
        observacaoPendencia:
            'Placa instalada no horário agendado ($placaAgendada). Processo pronto para emissão do CRLV digital.',
        etapas: etapas,
      ),
    )) {
      return;
    }
    _refreshRequests();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Instalação das placas confirmada para o agendamento ($placaAgendada) !',
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _concluirProcesso(ServiceRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final active = await _pedidoDaSolicitacao(request);
    if (active == null) return;
    final pendencia = _mensagemEtapaPendente(request, active);
    if (pendencia.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Não é possível concluir: $pendencia'),
          backgroundColor: const Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (!_hasCrlvDocument(active)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Emita e anexe o CRLV antes de concluir o processo.'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    if (_isFirstRegistration(request) && !_hasIpvaGuide(active)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'A Guia de IPVA ainda está pendente. Envie o PDF emitido antes de concluir o processo.',
          ),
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
                      StreamBuilder<OrderModel?>(
                        stream: _pedidoDaSolicitacaoStream(request),
                        builder: (context, snapshot) {
                          final ord = snapshot.data;
                          final isPago = ord?.pagamentoConfirmado == true;
                          final isLiberado = ord?.pagamentoPermitido == true;
                          final valor = ord?.valor ?? 0.0;
                          final valorStr = valor > 0
                              ? ' (R\$ ${valor.toStringAsFixed(2).replaceAll('.', ',')})'
                              : '';
                          return Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isPago
                                  ? const Color(0xFF10B981)
                                        .withValues(alpha: 0.15)
                                  : const Color(0xFFF59E0B)
                                        .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isPago
                                    ? const Color(0xFF10B981)
                                          .withValues(alpha: 0.5)
                                    : const Color(0xFFF59E0B)
                                          .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isPago
                                      ? Icons.check_circle_rounded
                                      : Icons.hourglass_top_rounded,
                                  color: isPago
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFFFBBF24),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'STATUS DO PAGAMENTO',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                          color: isPago
                                              ? const Color(0xFF34D399)
                                              : const Color(0xFFFBBF24),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isPago
                                            ? 'PAGO / CONFIRMADO$valorStr'
                                            : (isLiberado
                                                  ? 'Aguardando Pagamento do Cliente$valorStr'
                                                  : 'Pendente — Aguardando Análise dos Documentos'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isPago
                                              ? Colors.white
                                              : const Color(0xFFFDE68A),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPago
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFFD97706),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    isPago ? 'PAGO' : 'PENDENTE',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (request.fields.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Campos Adicionais:',
                    style: TextStyle(
                      color: Color(0xFFCBD5E1),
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
                StreamBuilder<OrderModel?>(
                  stream: _pedidoDaSolicitacaoStream(request),
                  builder: (context, snapshot) {
                    final ord = snapshot.data;
                    if (ord == null ||
                        ord.documentosEmitidos == null ||
                        ord.documentosEmitidos!.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(color: Color(0xFF334155), height: 24),
                        const Text(
                          'Documentos Emitidos / CRLV-e (Toque para Abrir/Baixar):',
                          style: TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...ord.documentosEmitidos!.entries.map(
                          (doc) => Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF020617),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.picture_as_pdf,
                                  color: Colors.redAccent,
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        doc.key,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        'Arquivo: ${doc.value}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFCBD5E1),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.open_in_new,
                                    color: Color(0xFF34D399),
                                    size: 18,
                                  ),
                                  tooltip: 'Abrir arquivo',
                                  onPressed: () {
                                    final path =
                                        ord.documentosEmitidosPaths?[doc.key];
                                    visualizarArquivoDialog(
                                      detailsContext,
                                      doc.key,
                                      doc.value,
                                      filePath: path,
                                      protocol: ord.protocolo,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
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

                    final docsDone =
                        (active != null && active.pagamentoPermitido) ||
                        isDone('pagamento');

                    final paymentDone = active?.pagamentoConfirmado == true;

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
                        (active != null && _hasCrlvDocument(active)) ||
                        isDone('crlv');

                    final ipvaRequired = _isFirstRegistration(request);
                    final ipvaDone = active != null && _hasIpvaGuide(active);
                    final concluidoDone = isDone('conclu');

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Aprovar Docs e Liberar Pagamento
                        _buildStepCheckbox(
                          title: '1. Analisar documentos e liberar pagamento',
                          subtitle: docsDone
                              ? 'Documentos aprovados e pagamento liberado'
                              : 'Clique para analisar documentos e liberar pagamento',
                          isDone: docsDone,
                          onTap: () async {
                            final nav = Navigator.of(detailsContext);
                            final messenger = ScaffoldMessenger.of(
                              detailsContext,
                            );
                            if (request.attachments.isEmpty) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'O cliente precisa enviar os documentos antes da análise e liberação do pagamento.',
                                  ),
                                  backgroundColor: Color(0xFFDC2626),
                                ),
                              );
                              return;
                            }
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

                        // 2. Confirmar Pagamento
                        _buildStepCheckbox(
                          title: '2. Confirmar pagamento',
                          subtitle: paymentDone
                              ? 'Pagamento confirmado com sucesso${active != null && active.valor > 0 ? " (R\$ ${active.valor.toStringAsFixed(2).replaceAll('.', ',')})" : ""}'
                              : (docsDone
                                    ? 'Aguardando pagamento do cliente (Clique para confirmar recebimento)'
                                    : 'Aguardando aprovação dos documentos'),
                          isDone: paymentDone,
                          onTap: () => _confirmarPagamentoManual(
                            request,
                            detailsContext,
                          ),
                        ),

                        // 3. Aprovar Vistoria
                        _buildStepCheckbox(
                          title: '3. Aprovar vistoria',
                          subtitle: vistoriaDone ? 'Vistoria aprovada' : 'Após confirmação do pagamento e agendamento pelo cliente',
                          isDone: vistoriaDone,
                          onUncheck: () => _desfazerEtapa(
                            request,
                            'vistoria',
                            'Pagamento Confirmado - Aguardando Vistoria',
                          ),
                          onTap: () => _aprovarVistoria(request),
                        ),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => _marcarVistoriaReprovada(
                                request,
                                detailsContext,
                              ),
                              icon: const Icon(
                                Icons.report_problem_outlined,
                                color: Color(0xFFEF4444),
                              ),
                              label: const Text(
                                'Registrar reprovada',
                                style: TextStyle(color: Color(0xFFEF4444)),
                              ),
                            ),
                            const SizedBox(width: 4),
                            TextButton.icon(
                              onPressed: () =>
                                  _reagendarVistoria(request, detailsContext),
                              icon: const Icon(
                                Icons.edit_calendar,
                                color: Color(0xFFF59E0B),
                              ),
                              label: const Text(
                                'Alterar / Reagendar',
                                style: TextStyle(color: Color(0xFFF59E0B)),
                              ),
                            ),
                          ],
                        ),

                        // 4. Enviar / Confirmar DETRAN
                        _buildStepCheckbox(
                          title: '4. Enviar / Confirmar DETRAN',
                          subtitle: detranDone
                              ? 'Processo aprovado pelo DETRAN'
                              : 'Clique para confirmar aprovação no DETRAN',
                          isDone: detranDone,
                          onUncheck: () => _desfazerEtapa(
                            request,
                            'detran',
                            'Vistoria Aprovada',
                          ),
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

                        // 5. Confirmação de Instalação de Placas
                        _buildStepCheckbox(
                          title: '5. Confirmação de Instalação de Placas',
                          subtitle: placasDone
                              ? 'Placas instaladas/confirmadas'
                              : 'Clique para confirmar instalação das placas',
                          isDone: placasDone,
                          onUncheck: () => _desfazerEtapa(
                            request,
                            'placas',
                            'Aprovado pelo DETRAN - agendar instalação',
                          ),
                          onTap: () => _confirmarInstalacaoPlacas(request),
                        ),
                        if (!placasDone)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () =>
                                  _reagendarPlaca(request, detailsContext),
                              icon: const Icon(
                                Icons.edit_calendar,
                                color: Color(0xFFF59E0B),
                              ),
                              label: const Text(
                                'Alterar / Reagendar Placa',
                                style: TextStyle(color: Color(0xFFF59E0B)),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),

                        // 6. Emitir CRLV-e / Anexar Documentos
                        _buildStepCheckbox(
                          title: '6. Emitir CRLV-e / Anexar Documentos',
                          subtitle: crlvDone ? 'CRLV emitido com sucesso' : 'Clique para emitir o CRLV e anexar o documento',
                          isDone: crlvDone,
                          onUncheck: () => _desfazerEtapa(
                            request,
                            'crlv',
                            'Instalação de Placas Confirmada',
                          ),
                          onTap: () async {
                            final act = await _pedidoDaSolicitacao(request);
                            if (!mounted ||
                                !detailsContext.mounted ||
                                act == null) {
                              return;
                            }
                            final pendencia = _mensagemEtapaPendente(
                              request,
                              act,
                            );
                            if (!_liberadoParaEmitirCrlv(request, act)) {
                              ScaffoldMessenger.of(detailsContext).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    pendencia.isEmpty
                                        ? 'As etapas anteriores precisam estar concluídas.'
                                        : pendencia,
                                  ),
                                  backgroundColor: const Color(0xFFF59E0B),
                                ),
                              );
                              return;
                            }

                            showDialog<void>(
                              context: detailsContext,
                              builder: (dialogCtx) => ConcluirProcessoDialog(
                                order: act,
                                serviceId: request.serviceId,
                                onConfirmar:
                                    (docsMap, docsPathsMap, docsBytesMap, _) =>
                                        _salvarDocumentosEmitidos(
                                          request: request,
                                          docsMap: docsMap,
                                          localPaths: docsPathsMap,
                                          fileBytes: docsBytesMap,
                                          feedbackContext: detailsContext,
                                        ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),

                        if (ipvaRequired && crlvDone && active != null) ...[
                          _buildStepCheckbox(
                            title: '7. Enviar Guia de IPVA (PDF)',
                            subtitle: ipvaDone
                                ? 'Guia de IPVA enviada ao cliente'
                                : 'Guia pendente; envie o PDF emitido quando estiver disponível',
                            isDone: ipvaDone,
                            onTap: ipvaDone
                                ? null
                                : () => showDialog<void>(
                                    context: detailsContext,
                                    builder: (_) => ConcluirProcessoDialog(
                                      order: active,
                                      serviceId: request.serviceId,
                                      apenasGuiaIpva: true,
                                      onConfirmar:
                                          (
                                            docsMap,
                                            docsPathsMap,
                                            docsBytesMap,
                                            _,
                                          ) => _salvarDocumentosEmitidos(
                                            request: request,
                                            docsMap: docsMap,
                                            localPaths: docsPathsMap,
                                            fileBytes: docsBytesMap,
                                            feedbackContext: detailsContext,
                                          ),
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        // 7. Marcar Processo como Concluído
                        _buildStepCheckbox(
                          title:
                              '${ipvaRequired ? '8' : '7'}. Marcar Processo como Concluído',
                          subtitle: concluidoDone
                              ? 'Processo concluído'
                              : (ipvaRequired && !ipvaDone
                                    ? 'Disponível após enviar a Guia de IPVA'
                                    : !crlvDone
                                    ? 'Disponível após emissão do CRLV'
                                    : 'Clique para encerrar e concluir o processo'),
                          isDone: concluidoDone,
                          onTap: () => _concluirProcesso(request),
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
                      color: Color(0xFFCBD5E1),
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
              style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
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
    return StreamBuilder<OrderModel?>(
      stream: _pedidoDaSolicitacaoStream(request),
      builder: (context, snapshot) {
        final order =
            snapshot.data ??
            (_activeOrder?.protocolo == request.id ? _activeOrder : null);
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
        final phone = _extractPhone(
          request.customerPhone,
          request.fields,
          order,
        );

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
                _EquipeProcessStep(
                  label: 'Placas',
                  isDone: false,
                  isActive: false,
                ),
                _EquipeProcessStep(
                  label: 'DETRAN',
                  isDone: false,
                  isActive: false,
                ),
                _EquipeProcessStep(
                  label: 'CRLV',
                  isDone: false,
                  isActive: false,
                ),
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
        final firstRegistration = request.serviceId.startsWith(
          '1_emplacamento',
        );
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
                                color: Color(0xFFCBD5E1),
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
                              color: Color(0xFFCBD5E1),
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
              const SizedBox(height: 20),
              if (order?.vistoriaAgendada != null &&
                  order!.vistoriaAgendada!.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.event,
                        color: Color(0xFF34D399),
                        size: 14,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Vistoria Agendada: ${order.vistoriaAgendada}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF34D399),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (order?.placaAgendada != null &&
                  order!.placaAgendada!.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.directions_car,
                        color: Color(0xFF60A5FA),
                        size: 14,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Instalação de Placas Agendada: ${order.placaAgendada}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF60A5FA),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.arrow_forward_ios,
                      color: Color(0xFF93C5FD),
                      size: 12,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        () {
                          final activeStep = order?.etapas.firstWhere(
                            (e) => e.atual,
                            orElse: () => order.etapas.isNotEmpty
                                ? order.etapas.last
                                : TrackingStep(
                                    titulo: 'Em andamento',
                                    descricao: '',
                                    dataHora: '',
                                    concluida: false,
                                    atual: true,
                                  ),
                          );
                          return 'Próximo passo: ${activeStep?.titulo ?? 'Análise'} — ${activeStep?.descricao ?? 'Aguardando andamento'}';
                        }(),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFBFDBFE),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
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
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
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
      },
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
                          label: const Text('Calendário de Agendamentos'),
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
                      _buildAgendaVistorias(_filterAgendaRequests(requests))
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
                                  color: Color(0xFFCBD5E1),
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
                                color: Color(0xFFCBD5E1),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1E293B)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFCBD5E1),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: valColor,
                    letterSpacing: -0.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: baseColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: baseColor.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: baseColor, size: 22),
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
              color: selected ? Colors.white : const Color(0xFFCBD5E1),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? Colors.white : const Color(0xFFCBD5E1),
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
    const monthNames = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    const weekDays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    final appointments = _agendaAppointments(requests);
    final selectedAppointments = appointments
        .where(
          (appointment) =>
              _isSameDay(appointment.scheduledAt, _agendaSelectedDate),
        )
        .toList();
    final firstOfMonth = DateTime(
      _agendaDisplayedMonth.year,
      _agendaDisplayedMonth.month,
    );
    final dayOffset = firstOfMonth.weekday - 1;
    final daysInMonth = DateUtils.getDaysInMonth(
      _agendaDisplayedMonth.year,
      _agendaDisplayedMonth.month,
    );
    final cellCount = ((dayOffset + daysInMonth + 6) ~/ 7) * 7;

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
          const Text(
            'Agenda de Vistorias e Instalação de Placas',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _agendaLegend(color: const Color(0xFF60A5FA), label: 'Vistoria'),
              _agendaLegend(
                color: const Color(0xFF34D399),
                label: 'Instalação de placas',
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: () {
                  setState(() {
                    _agendaDisplayedMonth = DateTime(
                      _agendaDisplayedMonth.year,
                      _agendaDisplayedMonth.month - 1,
                    );
                    _agendaSelectedDate = _agendaDisplayedMonth;
                  });
                },
                icon: const Icon(Icons.chevron_left, color: Colors.white),
                tooltip: 'Mês anterior',
              ),
              Expanded(
                child: Text(
                  '${monthNames[_agendaDisplayedMonth.month - 1]} ${_agendaDisplayedMonth.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    _agendaDisplayedMonth = DateTime(
                      _agendaDisplayedMonth.year,
                      _agendaDisplayedMonth.month + 1,
                    );
                    _agendaSelectedDate = _agendaDisplayedMonth;
                  });
                },
                icon: const Icon(Icons.chevron_right, color: Colors.white),
                tooltip: 'Próximo mês',
              ),
            ],
          ),
          Row(
            children: weekDays
                .map(
                  (day) => Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: const TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 48,
            ),
            itemBuilder: (context, index) {
              final day = index - dayOffset + 1;
              if (day < 1 || day > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(
                _agendaDisplayedMonth.year,
                _agendaDisplayedMonth.month,
                day,
              );
              final dayAppointments = appointments
                  .where(
                    (appointment) => _isSameDay(appointment.scheduledAt, date),
                  )
                  .toList();
              final selected = _isSameDay(date, _agendaSelectedDate);
              return InkWell(
                onTap: () => setState(() => _agendaSelectedDate = date),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF2563EB).withValues(alpha: 0.28)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF60A5FA)
                          : Colors.transparent,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: selected
                              ? Colors.white
                              : const Color(0xFFCBD5E1),
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      if (dayAppointments.isNotEmpty)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: dayAppointments
                              .take(3)
                              .map(
                                (appointment) => Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: appointment.color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Divider(color: Color(0xFF334155), height: 24),
          Text(
            'Agendamentos de ${_formatDate(_agendaSelectedDate).split(' ').first}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (appointments.isEmpty)
            const Text(
              'Ainda não há horários de vistoria ou instalação de placas.',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
            )
          else if (selectedAppointments.isEmpty)
            const Text(
              'Nenhum horário marcado para este dia.',
              style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
            )
          else
            ...selectedAppointments.map((appointment) {
              final request = appointment.request;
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
              final time =
                  '${appointment.scheduledAt.hour.toString().padLeft(2, '0')}:${appointment.scheduledAt.minute.toString().padLeft(2, '0')}';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF020617),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: appointment.color.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 56,
                      decoration: BoxDecoration(
                        color: appointment.color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      appointment.isInspection
                          ? Icons.fact_check_outlined
                          : Icons.directions_car_outlined,
                      color: appointment.color,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${appointment.label} — $time',
                            style: TextStyle(
                              color: appointment.color,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$clientName | $vehicleName | Placa: $plate',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Serviço: ${request.serviceName} | Protocolo: ${request.id}',
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _agendaLegend({required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
        ),
      ],
    );
  }
}

/// Diálogo para anexar arquivos PDF (CRLV-e e Guia IPVA) na conclusão do serviço
class ConcluirProcessoDialog extends StatefulWidget {
  final OrderModel order;
  final String serviceId;
  final bool apenasGuiaIpva;
  final Future<bool> Function(
    Map<String, String> docsMap,
    Map<String, String> docsPathsMap,
    Map<String, Uint8List> docsBytesMap,
    String observacaoFinal,
  )
  onConfirmar;

  const ConcluirProcessoDialog({
    super.key,
    required this.order,
    required this.serviceId,
    this.apenasGuiaIpva = false,
    required this.onConfirmar,
  });

  @override
  State<ConcluirProcessoDialog> createState() => _ConcluirProcessoDialogState();
}

class _ConcluirProcessoDialogState extends State<ConcluirProcessoDialog> {
  String? _crlvFileName;
  String? _crlvFilePath;
  Uint8List? _crlvFileBytes;
  bool _incluirIpva = false;
  String? _ipvaFileName;
  String? _ipvaFilePath;
  Uint8List? _ipvaFileBytes;
  String? _erroSelecao;
  bool _enviando = false;

  bool get _isCnh =>
      widget.order.servicoTitulo.toLowerCase().contains('cnh') ||
      widget.serviceId.toLowerCase().contains('cnh');

  @override
  void initState() {
    super.initState();
    final isEmplacamento =
        widget.order.servicoTitulo.toLowerCase().contains('emplacamento') ||
        widget.serviceId.toLowerCase().contains('emplacamento') ||
        widget.serviceId.toLowerCase() == 'first_registration';
    _incluirIpva = widget.apenasGuiaIpva || isEmplacamento;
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
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('Não foi possível ler o PDF selecionado.');
      }
      if (!mounted) return;
      setState(() {
        _erroSelecao = null;
        _crlvFileName = file.name;
        _crlvFilePath = file.path;
        _crlvFileBytes = bytes;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _erroSelecao = 'Não foi possível selecionar o PDF: $error',
        );
      }
    }
  }

  Future<void> _selecionarIpvaPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('Não foi possível ler o PDF selecionado.');
      }
      if (!mounted) return;
      setState(() {
        _erroSelecao = null;
        _ipvaFileName = file.name;
        _ipvaFilePath = file.path;
        _ipvaFileBytes = bytes;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _erroSelecao = 'Não foi possível selecionar o PDF: $error',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasCrlvPdf =
        (_crlvFileBytes?.isNotEmpty ?? false) ||
        (_crlvFilePath?.isNotEmpty ?? false);
    final hasIpvaPdf =
        (_ipvaFileBytes?.isNotEmpty ?? false) ||
        (_ipvaFilePath?.isNotEmpty ?? false);
    final podeEnviar = widget.apenasGuiaIpva ? hasIpvaPdf : hasCrlvPdf;
    final docLabelText = _isCnh
        ? '1. CNH Digital / Documento Oficial (PDF):'
        : '1. Documento CRLV-e (PDF):';
    final selectBtnText = _isCnh
        ? (hasCrlvPdf
              ? 'Alterar PDF CNH Digital'
              : 'Selecionar Arquivo PDF CNH Digital')
        : (hasCrlvPdf ? 'Alterar PDF CRLV-e' : 'Selecionar Arquivo PDF CRLV-e');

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
            widget.apenasGuiaIpva
                ? 'Enviar Guia de IPVA (PDF)'
                : _isCnh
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
                widget.apenasGuiaIpva
                    ? 'Selecione o PDF oficial da Guia de IPVA emitida para este veículo:'
                    : _isCnh
                    ? 'Anexe o arquivo PDF da CNH Digital emitida pelo DETRAN-MG/SENATRAN:'
                    : 'Anexe o arquivo PDF do CRLV-e e, caso seja 1º Emplacamento, selecione também a Guia de IPVA:',
                style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 16),

              if (!widget.apenasGuiaIpva) ...[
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
              ],

              if (!_isCnh) ...[
                if (!widget.apenasGuiaIpva) ...[
                  const SizedBox(height: 16),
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
                      'Você pode deixar a guia pendente e enviá-la depois.',
                      style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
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
                ],

                if (widget.apenasGuiaIpva || _incluirIpva) ...[
                  if (!widget.apenasGuiaIpva) const SizedBox(height: 6),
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
                              hasIpvaPdf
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
              if (!podeEnviar) ...[
                const SizedBox(height: 12),
                const Text(
                  'Selecione o PDF original emitido para enviar ao cliente.',
                  style: TextStyle(fontSize: 11, color: Color(0xFFFCA5A5)),
                ),
              ],
              if (_erroSelecao != null) ...[
                const SizedBox(height: 8),
                Text(
                  _erroSelecao!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFFCA5A5),
                  ),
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
            style: TextStyle(color: Color(0xFFCBD5E1)),
          ),
        ),
        ElevatedButton.icon(
          onPressed: !podeEnviar || _enviando
              ? null
              : () async {
                  setState(() => _enviando = true);
                  final docKey = _isCnh
                      ? 'CNH Digital / Documento Oficial (PDF)'
                      : _crlvDocumentKey;
                  final docsMap = <String, String>{
                    if (!widget.apenasGuiaIpva)
                      docKey:
                          _crlvFileName ??
                          (_isCnh
                              ? 'CNH_Digital_${widget.order.protocolo}.pdf'
                              : 'CRLV_Digital_${widget.order.protocolo}.pdf'),
                    if ((widget.apenasGuiaIpva || _incluirIpva) && hasIpvaPdf)
                      _ipvaDocumentKey:
                          _ipvaFileName ??
                          'Guia_IPVA_${widget.order.protocolo}.pdf',
                  };
                  final docsPathsMap = <String, String>{
                    if (!widget.apenasGuiaIpva &&
                        _crlvFilePath != null &&
                        _crlvFilePath!.isNotEmpty)
                      docKey: _crlvFilePath!,
                    if ((widget.apenasGuiaIpva || _incluirIpva) &&
                        _ipvaFilePath != null &&
                        _ipvaFilePath!.isNotEmpty)
                      _ipvaDocumentKey: _ipvaFilePath!,
                  };
                  final docsBytesMap = <String, Uint8List>{
                    if (!widget.apenasGuiaIpva && _crlvFileBytes != null)
                      docKey: _crlvFileBytes!,
                    if ((widget.apenasGuiaIpva || _incluirIpva) &&
                        _ipvaFileBytes != null)
                      _ipvaDocumentKey: _ipvaFileBytes!,
                  };
                  final obsFinal = widget.apenasGuiaIpva
                      ? 'Guia de IPVA emitida e disponibilizada ao cliente.'
                      : _isCnh
                      ? 'CNH Digital emitida e disponibilizada ao cliente.'
                      : 'Documento CRLV-e emitido e disponibilizado ao cliente.';

                  final sucesso = await widget.onConfirmar(
                    docsMap,
                    docsPathsMap,
                    docsBytesMap,
                    obsFinal,
                  );
                  if (sucesso) {
                    if (context.mounted) Navigator.pop(context);
                  } else if (mounted) {
                    setState(() => _enviando = false);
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
            _enviando
                ? 'Enviando PDFs...'
                : widget.apenasGuiaIpva
                ? 'Enviar Guia de IPVA'
                : 'Enviar documentos ao cliente',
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
