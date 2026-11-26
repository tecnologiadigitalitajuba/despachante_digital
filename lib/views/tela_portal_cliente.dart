import 'dart:math' as math;
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../models/services/servico_base.dart';
import '../models/services/registro_servicos.dart';
import '../services/active_order_storage.dart';
import '../services/client_notification_service.dart';
import '../services/service_catalog_repository.dart';
import 'service_upload_screen.dart';
import 'tela_acompanhamento_processo.dart';
import 'tela_principal_cliente.dart';

class TelaPortalCliente extends StatefulWidget {
  const TelaPortalCliente({super.key});

  @override
  State<TelaPortalCliente> createState() => _TelaPortalClienteState();
}

typedef ClientPortalPage = TelaPortalCliente;

class _TelaPortalClienteState extends State<TelaPortalCliente>
    with WidgetsBindingObserver {
  OrderModel? _activeOrder;
  final _serviceCatalogRepository = ServiceCatalogRepository();
  List<ServicoBase> _services = RegistroServicos.todosServicos;
  StreamSubscription<List<ServicoBase>>? _serviceSubscription;
  StreamSubscription<User?>? _authSubscription;
  Object? _serviceCatalogError;
  int _activeOrderLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadActiveOrder();
    if (Firebase.apps.isNotEmpty) {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
        (_) => _loadActiveOrder(),
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Falha ao acompanhar a autenticação no portal: $error');
          debugPrintStack(stackTrace: stackTrace);
        },
      );
    }
    _serviceSubscription = _serviceCatalogRepository.streamActive().listen(
      (services) {
        if (!mounted) return;
        setState(() {
          _services = services;
          _serviceCatalogError = null;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Falha ao carregar o catálogo de serviços: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) setState(() => _serviceCatalogError = error);
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _serviceSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadActiveOrder();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadActiveOrder();
    }
  }

  Future<void> _loadActiveOrder() async {
    final generation = ++_activeOrderLoadGeneration;
    final active = await ActiveOrderStorage.getActiveOrder();
    if (!mounted || generation != _activeOrderLoadGeneration) return;

    setState(() {
      _activeOrder = active;
    });

    if (active != null) {
      try {
        await ClientNotificationService.instance.registerForOrder(
          active.protocolo,
        );
      } catch (error, stackTrace) {
        debugPrint('Falha ao registrar notificações do processo: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }

  void _selecionarServicoModal() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Icon(Icons.directions_car, color: Color(0xFF60A5FA)),
                  SizedBox(width: 8),
                  Text(
                    'Selecione o Serviço Desejado',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Escolha uma das opções abaixo para enviar os documentos e dar entrada no seu processo:',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              if (_serviceCatalogError != null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Não foi possível atualizar o catálogo. Os serviços disponíveis anteriormente continuam aparecendo.',
                  style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: _services.length,
                  itemBuilder: (context, index) {
                    final service = _services[index];
                    final value = service.valorHonorarios
                        .toStringAsFixed(2)
                        .replaceAll('.', ',');

                    return Card(
                      color: const Color(0xFF020617),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFF1E293B)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            service.icone,
                            color: const Color(0xFF60A5FA),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                service.titulo,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (service.isCnpj)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2563EB)
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'CNPJ',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: Color(0xFF60A5FA),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              service.subtitulo,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Honorários: R\$ $value',
                              style: const TextStyle(
                                color: Color(0xFF34D399),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios,
                          size: 14,
                          color: Color(0xFF60A5FA),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _abrirServicoUpload(service);
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _abrirServicoUpload(ServicoBase service) async {
    final pedidoRetornado = await Navigator.of(context).push<OrderModel>(
      MaterialPageRoute(builder: (_) => ServiceUploadScreen(servico: service)),
    );
    if (!mounted) return;
    if (pedidoRetornado != null) {
      setState(() => _activeOrder = pedidoRetornado);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeroBanner(),
          const SizedBox(height: 24),
          _buildActiveProcessesSection(),
          const SizedBox(height: 24),
          const Text(
            'Escolha um serviço',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          _buildFastActionsGrid(),
        ],
      ),
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E3A8A), Color(0xFF0F172A), Color(0xFF312E81)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF2563EB).withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -20,
            bottom: -20,
            child: Icon(
              Icons.directions_car,
              size: 180,
              color: Colors.white.withValues(alpha: 0.1),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  'DETRAN-MG • Atendimento digital',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF93C5FD),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Resolva a documentação do seu veículo sem sair de casa',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Acompanhe transferências, solicite licenciamento ou emissão de 2ª via da CNH em Minas Gerais.',
                style: TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: _selecionarServicoModal,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Novo Serviço'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveProcessesSection() {
    final order = _activeOrder;
    if (order == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.checklist, color: Color(0xFF38BDF8), size: 24),
              SizedBox(width: 8),
              Text(
                'Meus Processos Ativos',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: const Column(
              children: [
                Icon(Icons.inbox_outlined, size: 48, color: Color(0xFF64748B)),
                SizedBox(height: 12),
                Text(
                  'Nenhum processo ativo no momento',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Escolha um serviço no catálogo acima e inicie sua solicitação para acompanhá-la em tempo real.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          ),
        ],
      );
    }
    String vehicleName = order.clienteNome;
    String plate = '';
    if (order.clienteNome.contains('(Placa:')) {
      final parts = order.clienteNome.split('(Placa:');
      vehicleName = parts[0].replaceAll('Veículo:', '').trim();
      plate = parts[1].replaceAll(')', '').trim();
    }

    final vistoriaReprovada = order.status.toLowerCase().contains(
      'vistoria reprovada',
    );
    final normalizedStatus = order.status.toLowerCase();
    final isFinalized =
        normalizedStatus.contains('concluído') ||
        normalizedStatus.contains('concluido') ||
        normalizedStatus.contains('finalizado');
    int currentStepIndex = 0;
    if (order.etapas.isNotEmpty) {
      for (int i = 0; i < order.etapas.length; i++) {
        if (order.etapas[i].concluida || order.etapas[i].atual) {
          currentStepIndex = i + 1;
        }
      }
      if (currentStepIndex == 0) currentStepIndex = 1;
    } else {
      currentStepIndex = 1;
    }

    final totalSteps = order.etapas.isEmpty ? 7 : order.etapas.length;
    final progress = isFinalized
        ? 1.0
        : (currentStepIndex / totalSteps).clamp(0.1, 1.0).toDouble();
    final steps = order.etapas.isNotEmpty
        ? order.etapas.map((step) {
            final title = step.titulo.toLowerCase();
            final label = title.contains('instalação de placas')
                ? 'Placas'
                : title.contains('detran')
                ? 'DETRAN'
                : title.contains('crlv')
                ? 'CRLV'
                : step.titulo;
            return _StepInfo(
              label: label,
              isDone: step.concluida,
              isActive: step.atual,
            );
          }).toList()
        : const [
            _StepInfo(label: 'Solicitado', isDone: true, isActive: false),
            _StepInfo(label: 'Pagamento', isDone: false, isActive: true),
            _StepInfo(label: 'Vistoria', isDone: false, isActive: false),
            _StepInfo(label: 'Placas', isDone: false, isActive: false),
            _StepInfo(label: 'DETRAN', isDone: false, isActive: false),
            _StepInfo(label: 'CRLV', isDone: false, isActive: false),
            _StepInfo(label: 'Concluído', isDone: false, isActive: false),
          ];

    final previsao = vistoriaReprovada
        ? 'Reagendamento pendente'
        : order.vistoriaAgendada ?? 'Aguardando agendamento';
    final plateStage = order.etapas.where(
      (stage) => stage.titulo.toLowerCase().contains('placas'),
    );
    final plateStep = plateStage.isEmpty ? null : plateStage.first;
    final firstRegistration = order.servicoTitulo.toLowerCase().contains(
      'emplacamento',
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
    final osText = order.protocolo.startsWith('OS-')
        ? order.protocolo
        : 'OS-${order.protocolo}';
    final pagamentoStatus = order.pagamentoConfirmado
        ? 'Pagamento confirmado'
        : order.pagamentoPermitido
        ? 'Pagamento em aberto'
        : 'Pagamento pendente';
    final pagamentoColor = order.pagamentoConfirmado
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);
    final statusColor = vistoriaReprovada
        ? const Color(0xFFEF4444)
        : order.status.toLowerCase().contains('finalizado') ||
              (order.documentosEmitidos != null &&
                  order.documentosEmitidos!.isNotEmpty)
        ? const Color(0xFF34D399)
        : order.pagamentoConfirmado
        ? const Color(0xFF60A5FA)
        : const Color(0xFFFBBF24);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.checklist, color: Color(0xFF38BDF8), size: 24),
            SizedBox(width: 8),
            Text(
              'Meus Processos Ativos',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => TelaAcompanhamentoProcesso(pedido: order),
              ),
            ).then((_) => _loadActiveOrder());
          },
          borderRadius: BorderRadius.circular(20),
          child: _processCard(
            title: order.servicoTitulo.isNotEmpty
                ? order.servicoTitulo
                : 'Transferência de Propriedade',
            statusBadge: order.status,
            vistoriaReprovada: vistoriaReprovada,
            paymentBadge: pagamentoStatus,
            paymentColor: pagamentoColor,
            plateStatus: plateStatus,
            plateColor: plateColor,
            statusColor: statusColor,
            osProtocol: osText,
            vehicleName: vehicleName,
            plate: plate,
            progress: progress,
            steps: steps,
            previsao: previsao,
            onDetails: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TelaAcompanhamentoProcesso(pedido: order),
                ),
              ).then((_) => _loadActiveOrder());
            },
          ),
        ),
      ],
    );
  }

  Widget _processCard({
    required String title,
    required String statusBadge,
    required bool vistoriaReprovada,
    required String paymentBadge,
    required Color paymentColor,
    required String plateStatus,
    required Color plateColor,
    required Color statusColor,
    required String osProtocol,
    required String vehicleName,
    required String plate,
    required double progress,
    required List<_StepInfo> steps,
    required String previsao,
    VoidCallback? onDetails,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
                      title,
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
              const SizedBox(width: 8),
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
                  osProtocol,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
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
                label: vistoriaReprovada
                    ? 'Vistoria reprovada'
                    : previsao.isNotEmpty
                    ? 'Vistoria: $previsao'
                    : 'Vistoria: agendar',
                color: vistoriaReprovada
                    ? const Color(0xFFEF4444)
                    : const Color(0xFF38BDF8),
                icon: vistoriaReprovada
                    ? Icons.report_gmailerrorred_rounded
                    : Icons.event_available_rounded,
              ),
              _statusPill(
                label: plateStatus,
                color: plateColor,
                icon: Icons.directions_car_filled_rounded,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 13),
              children: [
                const TextSpan(
                  text: 'Veículo: ',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
                TextSpan(
                  text: vehicleName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(
                  text: ' (Placa: ',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
                TextSpan(
                  text: plate,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const TextSpan(
                  text: ')',
                  style: TextStyle(color: Color(0xFF94A3B8)),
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
            child: Row(children: steps.map((s) => _buildStepItem(s)).toList()),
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
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 13),
                      children: [
                        const TextSpan(
                          text: 'Previsão de Conclusão: ',
                          style: TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        TextSpan(
                          text: previsao,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: onDetails,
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

  Widget _buildStepItem(_StepInfo step) {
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
      iconWidget = const _DotsSpinnerIcon(size: 18, color: Color(0xFF38BDF8));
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

  Widget _buildFastActionsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 600 ? 4 : 2;
        final quickServices = _services.take(3).toList();
        return GridView.count(
          crossAxisCount: crossAxisCount,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: [
            for (var index = 0; index < quickServices.length; index++)
              _fastActionCard(
                icon: quickServices[index].icone,
                iconBgColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
                iconColor: const Color(0xFF60A5FA),
                title: quickServices[index].titulo,
                subtitle:
                    'Honorários: R\$ ${quickServices[index].valorHonorarios.toStringAsFixed(2).replaceAll(".", ",")}',
                onTap: () => _abrirServicoUpload(quickServices[index]),
              ),
            _fastActionCard(
              icon: Icons.add_circle_outline,
              iconBgColor: const Color(0xFF10B981).withValues(alpha: 0.15),
              iconColor: const Color(0xFF34D399),
              title: 'Novo Serviço',
              subtitle: 'Escolher Opção',
              onTap: _selecionarServicoModal,
            ),
          ],
        );
      },
    );
  }

  Widget _fastActionCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E293B)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepInfo {
  final String label;
  final bool isDone;
  final bool isActive;

  const _StepInfo({
    required this.label,
    required this.isDone,
    required this.isActive,
  });
}

class _DotsSpinnerIcon extends StatefulWidget {
  final double size;
  final Color color;

  const _DotsSpinnerIcon({
    this.size = 18,
    this.color = const Color(0xFF38BDF8),
  });

  @override
  State<_DotsSpinnerIcon> createState() => _DotsSpinnerIconState();
}

class _DotsSpinnerIconState extends State<_DotsSpinnerIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: CustomPaint(
        size: Size(widget.size, widget.size),
        painter: _DotsSpinnerPainter(color: widget.color),
      ),
    );
  }
}

class _DotsSpinnerPainter extends CustomPainter {
  final Color color;

  _DotsSpinnerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2.5;
    const dotCount = 8;
    const dotRadius = 1.35;

    for (int i = 0; i < dotCount; i++) {
      final angle = (i * 2 * math.pi) / dotCount - (math.pi / 2);
      final x = center.dx + radius * math.cos(angle);
      final y = center.dy + radius * math.sin(angle);
      final opacity = ((i + 1) / dotCount).clamp(0.2, 1.0);

      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(Offset(x, y), dotRadius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
