import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../dialogs/agendar_instalacao_placa_dialog.dart';
import '../dialogs/agendar_vistoria_dialog.dart';
import '../firebase/FireStoreDB.dart';
import '../models/services/emplacamento_moto_service.dart';
import '../models/services/emplacamento_pf_service.dart';
import '../models/services/emplacamento_pj_service.dart';
import '../models/services/registro_servicos.dart';
import '../models/services/servico_base.dart';
import '../models/services/transferencia_veiculo_service.dart';
import '../services/active_order_storage.dart';
import '../services/client_notification_service.dart';
import '../services/mercado_pago_cobranca_service.dart';
import '../services/service_catalog_repository.dart';
import '../services/web_download_helper.dart';
import 'admin_kanban_page.dart';
import 'admin_servicos_page.dart';
import 'perfil_usuario_page.dart';
import 'service_upload_screen.dart';
import 'tela_acompanhamento_processo.dart';
import 'tela_principal_cliente.dart';

class _CatalogServiceItem {
  final int id;
  final String category;
  final String categoryLabel;
  final IconData icon;
  final String title;
  final String desc;
  final String eta;
  final ServicoBase? servicoBase;

  const _CatalogServiceItem({
    required this.id,
    required this.category,
    required this.categoryLabel,
    required this.icon,
    required this.title,
    required this.desc,
    required this.eta,
    this.servicoBase,
  });
}

class TelaPortalCliente extends StatefulWidget {
  const TelaPortalCliente({super.key});

  @override
  State<TelaPortalCliente> createState() => _TelaPortalClienteState();
}

typedef ClientPortalPage = TelaPortalCliente;

class _TelaPortalClienteState extends State<TelaPortalCliente>
    with WidgetsBindingObserver {
  // Paleta reativa ao tema Claro/Escuro
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get colBg => _isDark ? const Color(0xFF070B14) : const Color(0xFFF8FAFC);
  Color get colCard => _isDark ? const Color(0xFF0F1623) : Colors.white;
  Color get colSurface => _isDark ? const Color(0xFF141D2E) : const Color(0xFFF1F5F9);
  Color get colBorderSubtle => _isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
  Color get colTextTitle => _isDark ? Colors.white : const Color(0xFF0F172A);
  Color get colTextMuted => _isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B);

  static const Color colBluePrimary = Color(0xFF2563EB);
  static const Color colBlueLight = Color(0xFF2563EB);
  static const Color colEmerald = Color(0xFF10B981);
  static const Color colAmber = Color(0xFFF59E0B);

  static const List<Map<String, String>> _categories = [
    {'id': 'all', 'label': 'Todos (3)'},
    {'id': '0km', 'label': 'Emplacamento'},
    {'id': 'transferencia', 'label': 'Transferência'},
  ];

  List<_CatalogServiceItem> _servicesCatalog = [];

  String _currentCategory = 'all';
  OrderModel? _activeOrder;
  bool _isLoadingOrder = true;
  bool _isStaff = false;
  bool _pushNotificationsEnabled = false;
  bool _isEnablingPushNotifications = false;

  final _serviceCatalogRepository = ServiceCatalogRepository();
  List<ServicoBase> _realServices = RegistroServicos.todosServicos;
  StreamSubscription<List<ServicoBase>>? _serviceSubscription;
  StreamSubscription<User?>? _authSubscription;
  int _activeOrderLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MercadoPagoCobrancaService().ping();

    _initCatalog();
    _loadActiveOrder();
    _checkStaffStatus();

    if (Firebase.apps.isNotEmpty) {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen((_) {
        if (mounted) setState(() {});
        _loadActiveOrder();
        _checkStaffStatus();
      });
    }

    _serviceSubscription = _serviceCatalogRepository.streamActive().listen(
      (services) {
        if (!mounted) return;
        setState(() {
          _realServices = services;
          _initCatalog();
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Erro ao escutar catálogo de serviços: $error');
      },
    );
  }

  void _initCatalog() {
    _servicesCatalog = [
      _CatalogServiceItem(
        id: 1,
        category: '0km',
        categoryLabel: 'Emplacamento • Pessoa Física',
        icon: Icons.directions_car_filled_rounded,
        title: '1º Emplacamento Carro — Pessoa Física',
        desc: 'Emplacamento de veículo 0 km para pessoa física, com suporte na documentação e no registro junto ao DETRAN-MG.',
        eta: 'No mesmo dia a 1 dias útil',
        servicoBase:
            _findService('1_emplacamento_pf') ?? const EmplacamentoPfService(),
      ),
      _CatalogServiceItem(
        id: 2,
        category: '0km',
        categoryLabel: 'Emplacamento • Moto',
        icon: Icons.two_wheeler_rounded,
        title: '1º Emplacamento Moto',
        desc: 'Emplacamento de motocicleta 0 km, com suporte na documentação e no registro junto ao DETRAN-MG.',
        eta: 'No mesmo dia a 1 dias útil',
        servicoBase:
            _findService('1_emplacamento_moto') ??
            const EmplacamentoMotoService(),
      ),
      _CatalogServiceItem(
        id: 3,
        category: '0km',
        categoryLabel: 'Emplacamento • Pessoa Jurídica',
        icon: Icons.business_rounded,
        title: '1º Emplacamento Carro — Pessoa Jurídica',
        desc: 'Emplacamento de veículo 0 km registrado em nome de empresa, com orientação sobre a documentação necessária.',
        eta: 'No mesmo dia a 1 dias útil',
        servicoBase:
            _findService('1_emplacamento_pj') ?? const EmplacamentoPjService(),
      ),
      _CatalogServiceItem(
        id: 4,
        category: 'transferencia',
        categoryLabel: 'Transferência',
        icon: Icons.sync_alt_rounded,
        title: 'Transferência de Propriedade',
        desc: 'Compra e venda de veículo em MG ou de outro estado, com ATPV-e e vistoria.',
        eta: 'No mesmo dia a 1 dias útil',
        servicoBase:
            _findService('transferencia_veiculo') ??
            const TransferenciaVeiculoService(),
      ),
    ];
  }

  ServicoBase? _findService(String id) {
    try {
      return _realServices.firstWhere(
        (s) =>
            s.id == id ||
            s.id == '1_$id' ||
            id == '1_${s.id}' ||
            s.id.replaceAll('1_', '') == id.replaceAll('1_', ''),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _serviceSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadActiveOrder();
      _checkStaffStatus();
    }
  }

  Future<void> _checkStaffStatus() async {
    if (Firebase.apps.isEmpty) {
      if (mounted) setState(() => _isStaff = false);
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      if (mounted) setState(() => _isStaff = false);
      return;
    }
    try {
      final token = await user.getIdTokenResult(true);
      final isAdmin = token.claims?['admin'] == true;
      final doc = await FireStoreDB.firestore
          .collection('usuarios')
          .doc(user.uid)
          .get();
      final isStaffRole = doc.data()?['papel'] == 'despachante';
      if (mounted) setState(() => _isStaff = isAdmin || isStaffRole);
    } catch (_) {
      if (mounted) setState(() => _isStaff = false);
    }
  }

  Future<void> _loadActiveOrder() async {
    debugPrint('[USER_FLOW] [PORTAL] Verificando pedido ativo do cliente...');
    final gen = ++_activeOrderLoadGeneration;
    final active = await ActiveOrderStorage.getActiveOrder();
    debugPrint(
      '[USER_FLOW] [PORTAL] Pedido ativo encontrado: ${active?.protocolo ?? 'Nenhum'}',
    );
    if (!mounted || gen != _activeOrderLoadGeneration) return;

    setState(() {
      _activeOrder = active;
      _isLoadingOrder = false;
    });

    if (active != null) {
      try {
        final enabled = await ClientNotificationService.instance
            .registerForOrder(active.protocolo);
        if (mounted) {
          setState(() => _pushNotificationsEnabled = enabled);
        }
      } catch (e) {
        debugPrint('Registro de notificações: $e');
      }
    }
  }

  Future<void> _enablePushNotifications() async {
    final order = _activeOrder;
    if (order == null || _isEnablingPushNotifications) return;

    setState(() => _isEnablingPushNotifications = true);
    try {
      final enabled = await ClientNotificationService.instance.registerForOrder(
        order.protocolo,
        requestPermission: true,
      );
      if (mounted) {
        setState(() => _pushNotificationsEnabled = enabled);
      }
    } finally {
      if (mounted) {
        setState(() => _isEnablingPushNotifications = false);
      }
    }
  }

  void _copyProtocol(String protocol) {
    Clipboard.setData(ClipboardData(text: protocol));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: colEmerald, size: 16),
            const SizedBox(width: 8),
            Text('Protocolo $protocol copiado!'),
          ],
        ),
        backgroundColor: colSurface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: colEmerald.withValues(alpha: 0.4)),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _solicitarServico(_CatalogServiceItem item) async {
    debugPrint(
      '[USER_FLOW] [CATALOGO] Usuário selecionou o serviço: ${item.title} (ID: ${item.id}). Abrindo tela de upload.',
    );
    final servicoParaUpload = item.servicoBase ?? _realServices.first;

    final pedidoCriado = await Navigator.of(context).push<OrderModel>(
      MaterialPageRoute(
        builder: (_) => ServiceUploadScreen(servico: servicoParaUpload),
      ),
    );

    if (!mounted) return;
    if (pedidoCriado != null) {
      setState(() => _activeOrder = pedidoCriado);
      await ActiveOrderStorage.saveActiveOrder(pedidoCriado);
    } else {
      _loadActiveOrder();
    }
  }

  void _abrirSeletorServicos() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: colCard,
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
                    color: colBorderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Escolha o Serviço Desejado',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colTextTitle,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: _servicesCatalog.length,
                  itemBuilder: (context, index) {
                    final srv = _servicesCatalog[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: colBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colBorderSubtle),
                      ),
                      child: ListTile(
                        leading: Icon(srv.icon, color: colBluePrimary),
                        title: Text(
                          srv.title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colTextTitle,
                          ),
                        ),
                        subtitle: Text(
                          srv.desc,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: colTextMuted),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                        onTap: () {
                          Navigator.pop(context);
                          _solicitarServico(srv);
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

  void _abrirAcompanhamento(OrderModel order) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => TelaAcompanhamentoProcesso(
              pedido: order,
              onVoltarAoCatalogo: () => Navigator.pop(context),
            ),
          ),
        )
        .then((_) => _loadActiveOrder());
  }

  void _abrirPagamento(OrderModel order) {
    _abrirAcompanhamento(order);
  }

  void _abrirAgendamentoVistoria(OrderModel order) {
    if (!order.pagamentoConfirmado) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'O pagamento precisa estar confirmado antes de agendar a vistoria.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (_) => AgendarVistoriaDialog(
        onAgendamentoConfirmado: (dataHora) async {
          final novoPedido = OrderModel(
            protocolo: order.protocolo,
            servicoTitulo: order.servicoTitulo,
            clienteNome: order.clienteNome,
            telefoneCliente: order.telefoneCliente,
            valor: order.valor,
            status: 'Vistoria agendada para $dataHora',
            pagamentoConfirmado: order.pagamentoConfirmado,
            pagamentoPermitido: order.pagamentoPermitido,
            observacaoPendencia: order.observacaoPendencia,
            vistoriaAgendada: dataHora,
            placaAgendada: order.placaAgendada,
            documentosEmitidos: order.documentosEmitidos,
            documentosEmitidosPaths: order.documentosEmitidosPaths,
            arquivos: order.arquivos,
            arquivosPaths: order.arquivosPaths,
            etapas: order.etapas,
          );
          try {
            await ActiveOrderStorage.saveActiveOrder(
              novoPedido,
              requireFirestoreSync: true,
            );
          } catch (error, stackTrace) {
            debugPrint('Falha ao salvar agendamento da vistoria: $error');
            debugPrintStack(stackTrace: stackTrace);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Erro ao sincronizar agendamento com o servidor: $error',
                  ),
                  backgroundColor: const Color(0xFFDC2626),
                ),
              );
            }
            return;
          }
          if (mounted) {
            setState(() => _activeOrder = novoPedido);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Vistoria agendada com sucesso para $dataHora!'),
                backgroundColor: const Color(0xFF10B981),
              ),
            );
          }
        },
      ),
    );
  }

  void _abrirAgendamentoPlacas(OrderModel order) {
    final detranApproved =
        order.etapas.any(
          (e) => e.titulo.toLowerCase().contains('detran') && e.concluida,
        ) ||
        ActiveOrderStorage.isDetranPlateApprovalRecorded(order);

    if (!detranApproved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'O agendamento da instalação de placas só será liberado após a liberação do DETRAN.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (_) => AgendarInstalacaoPlacaDialog(
        onAgendamentoConfirmado: (dataHora) async {
          final novoPedido = OrderModel(
            protocolo: order.protocolo,
            servicoTitulo: order.servicoTitulo,
            clienteNome: order.clienteNome,
            telefoneCliente: order.telefoneCliente,
            valor: order.valor,
            status: 'Instalação de placas agendada para $dataHora',
            pagamentoConfirmado: order.pagamentoConfirmado,
            pagamentoPermitido: order.pagamentoPermitido,
            observacaoPendencia: order.observacaoPendencia,
            vistoriaAgendada: order.vistoriaAgendada,
            placaAgendada: dataHora,
            documentosEmitidos: order.documentosEmitidos,
            documentosEmitidosPaths: order.documentosEmitidosPaths,
            arquivos: order.arquivos,
            arquivosPaths: order.arquivosPaths,
            etapas: order.etapas,
          );
          await ActiveOrderStorage.saveActiveOrder(novoPedido);
          setState(() => _activeOrder = novoPedido);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim();
    final userName = displayName?.isNotEmpty == true
        ? displayName!
        : (user?.email?.split('@').first ?? 'Entrar / Cadastrar');
    final initials = userName.split(' ').take(2).map((p) {
      return p.isNotEmpty ? p[0].toUpperCase() : '';
    }).join();

    return Scaffold(
      backgroundColor: colBg,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER FIXO NO ESTILO OFICIAL DO HTML
            _buildHeader(
              userName: userName,
              initials: initials.isEmpty ? 'LL' : initials,
              isLoggedIn: user != null && !user.isAnonymous,
            ),

            // CONTEÚDO PRINCIPAL ROLÁVEL
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1152),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (kIsWeb) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 24),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.install_mobile_rounded, color: Colors.white, size: 28),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Instale o Aplicativo no seu Celular!',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      SizedBox(height: 3),
                                      Text(
                                        'Acesse rápido direto da sua tela inicial, sem ocupar memória.',
                                        style: TextStyle(
                                          color: Color(0xFFDBEAFE),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ElevatedButton.icon(
                                  onPressed: () => WebDownloadHelper.promptPwaInstall(),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Instalar App'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF2563EB),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // SEÇÃO 1: RESUMO DO PROCESSO EM ANDAMENTO
                        _buildActiveProcessSection(),

                        const SizedBox(height: 28),

                        // SEÇÃO 2: SERVIÇOS DISPONÍVEIS
                        const SizedBox(height: 28),
                        _buildServicesCatalogSection(),

                        const SizedBox(height: 48),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== HEADER OFICIAL ====================
  Widget _buildHeader({
    required String userName,
    required String initials,
    required bool isLoggedIn,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _isDark ? const Color(0xE6070B14) : Colors.white,
        border: Border(bottom: BorderSide(color: colBorderSubtle)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1152),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth > 750;

              final actionsWidget = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isStaff) ...[
                    IconButton(
                      tooltip: 'Painel Despachante (Kanban)',
                      icon: const Icon(
                        Icons.business_center_rounded,
                        color: colEmerald,
                        size: 20,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminKanbanPage(),
                          ),
                        ).then((_) => _loadActiveOrder());
                      },
                    ),
                    IconButton(
                      tooltip: 'Gerenciar Serviços',
                      icon: const Icon(
                        Icons.miscellaneous_services_rounded,
                        color: colBlueLight,
                        size: 20,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AdminServicosPage(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                  ],

                  // Botão Alternador de Tema (Claro / Escuro)
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: themeNotifier,
                    builder: (context, mode, _) {
                      final isDark = mode == ThemeMode.dark;
                      return Container(
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: isDark ? colCard : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colBorderSubtle),
                        ),
                        child: IconButton(
                          onPressed: () {
                            themeNotifier.value = isDark
                                ? ThemeMode.light
                                : ThemeMode.dark;
                          },
                          icon: Icon(
                            isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            color: isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF4F46E5),
                            size: 18,
                          ),
                          tooltip: isDark
                              ? 'Mudar para Modo Claro'
                              : 'Mudar para Modo Escuro',
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      );
                    },
                  ),

                  // Botão de Localização do Despachante
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    child: Tooltip(
                      message: 'Praça Doutor José Brsaz, n° 55, Morro Chic, fica em frente a Rodoviaria do lado do Novo Hotel',
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final query = Uri.encodeComponent('Praça Doutor José Brsaz, 55, Morro Chic, Itajubá - MG');
                          final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
                          try {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          } catch (_) {
                            try {
                              await launchUrl(uri, mode: LaunchMode.platformDefault);
                            } catch (_) {}
                          }
                        },
                        icon: const Icon(Icons.map_rounded, size: 16, color: colAmber),
                        label: const Text(
                          'Praça Dr. José Brsaz, n° 55, Morro Chic (Frente à Rodoviária)',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _isDark ? colCard : const Color(0xFFF1F5F9),
                          foregroundColor: colTextTitle,
                          side: BorderSide(color: colBorderSubtle),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ),
                ],
              );

              final userProfileWidget = InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PerfilUsuarioPage(),
                    ),
                  ).then((_) {
                    if (mounted) setState(() {});
                    _loadActiveOrder();
                    _checkStaffStatus();
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [colBluePrimary, colEmerald],
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          initials,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            userName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: colTextTitle,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            isLoggedIn ? 'Belo Horizonte • MG' : 'Entrar',
                            style: TextStyle(
                              fontSize: 10,
                              color: isLoggedIn ? colTextMuted : colBlueLight,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );

              final logoAndTitle = Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colBluePrimary,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: colBluePrimary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.directions_car_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'AutoDespachante MG',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: colTextTitle,
                                  letterSpacing: -0.3,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: colSurface,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: colBorderSubtle),
                              ),
                              child: const Text(
                                'Portal',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Atendimento digital DETRAN-MG',
                          style: TextStyle(fontSize: 10, color: colTextMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              );

              if (isWide) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: logoAndTitle),
                    const SizedBox(width: 12),
                    actionsWidget,
                    const SizedBox(width: 12),
                    Container(height: 24, width: 1, color: colBorderSubtle),
                    const SizedBox(width: 12),
                    userProfileWidget,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: logoAndTitle),
                      const SizedBox(width: 8),
                      userProfileWidget,
                    ],
                  ),
                  const SizedBox(height: 10),
                  Divider(color: colBorderSubtle, height: 1),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: actionsWidget,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ==================== SEÇÃO 1: RESUMO DO PROCESSO ATIVO ====================
  Widget _buildActiveProcessSection() {
    if (_isLoadingOrder) {
      return Container(
        height: 180,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(color: colBluePrimary),
      );
    }

    final order = _activeOrder;

    // CASO 1: Nenhum processo ativo no momento
    if (order == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: colBlueLight,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'SEU PROCESSO EM ANDAMENTO',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: colTextMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              color: colCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colBorderSubtle),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: colSurface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 26,
                    color: colBlueLight,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Nenhum processo ativo no momento',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: colTextTitle,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Escolha um serviço no catálogo abaixo para enviar seus documentos e iniciar seu processo 100% digital.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: colTextMuted,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _abrirSeletorServicos,
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: const Text('Escolher Serviço'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colBluePrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // CASO 2: Pedido Ativo Real Encontrado
    final protocolText = order.protocolo.startsWith('OS-')
        ? order.protocolo
        : 'OS-${order.protocolo}';

    String vehicleName = order.clienteNome;
    String plate = 'Placa: A definir';
    bool plateReady = false;

    if (order.clienteNome.contains('(Placa:')) {
      final parts = order.clienteNome.split('(Placa:');
      vehicleName = parts[0].replaceAll('Veículo:', '').trim();
      plate = 'Placa: ${parts[1].replaceAll(')', '').trim()}';
      plateReady = true;
    }

    // Cálculo do progresso e etapa atual
    int currentStepIndex = 1;
    String currentStepName = 'Análise de Documentos';
    if (order.etapas.isNotEmpty) {
      for (int i = 0; i < order.etapas.length; i++) {
        if (order.etapas[i].concluida || order.etapas[i].atual) {
          currentStepIndex = i + 1;
          currentStepName = order.etapas[i].titulo;
        }
      }
    }

    final totalSteps = order.etapas.isEmpty ? 6 : order.etapas.length;
    final normalizedStatus = order.status.toLowerCase();
    final isFinalized =
        normalizedStatus.contains('concluído') ||
        normalizedStatus.contains('concluido') ||
        normalizedStatus.contains('finalizado');
    final double percent = isFinalized
        ? 1.0
        : (currentStepIndex / totalSteps).clamp(0.16, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Linha superior com label e protocolo copiável
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: colBlueLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PROCESSO EM ANDAMENTO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                        color: colTextMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              onTap: () => _copyProtocol(protocolText),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Prot: ',
                      style: TextStyle(fontSize: 11, color: colTextMuted),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 85),
                      child: Text(
                        protocolText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: Color(0xFFCBD5E1),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.copy_rounded,
                      size: 12,
                      color: colTextMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Card do Processo mais compacto
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colBorderSubtle),
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Linha Superior: Identificação + Barra de Progresso
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth > 650;
                  final infoPart = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            order.servicoTitulo.isNotEmpty
                                ? order.servicoTitulo
                                : '1º Emplacamento Carro (Pessoa Física)',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: colTextTitle,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: plateReady
                                  ? colEmerald.withValues(alpha: 0.15)
                                  : colSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: plateReady
                                    ? colEmerald.withValues(alpha: 0.3)
                                    : colBorderSubtle,
                              ),
                            ),
                            child: Text(
                              plate,
                              style: TextStyle(
                                fontSize: 10,
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                color: plateReady
                                    ? colEmerald
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontSize: 11,
                            color: colTextMuted,
                          ),
                          children: [
                            const TextSpan(text: 'Proprietário(a): '),
                            TextSpan(
                              text: vehicleName,
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final progressPart = SizedBox(
                    width: isWide ? 260 : double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Etapa $currentStepIndex de $totalSteps • ${(percent * 100).toInt()}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: colTextTitle,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                currentStepName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: colBlueLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 8,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: colBg,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: colBorderSubtle),
                          ),
                          padding: const EdgeInsets.all(1),
                          child: LayoutBuilder(
                            builder: (context, barBox) {
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: barBox.maxWidth * percent,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(3),
                                    gradient: const LinearGradient(
                                      colors: [colBluePrimary, colEmerald],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  );

                  if (isWide) {
                    return Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: infoPart),
                            const SizedBox(width: 16),
                            progressPart,
                          ],
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          color: colBorderSubtle,
                          thickness: 1,
                          height: 1,
                        ),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      infoPart,
                      const SizedBox(height: 12),
                      progressPart,
                      const SizedBox(height: 12),
                      Divider(
                        color: colBorderSubtle,
                        thickness: 1,
                        height: 1,
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 12),

              // Destaque Absoluto: Banner da Próxima Ação Real
              _buildRealNextStepBanner(order),

              if (kIsWeb) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed:
                        _pushNotificationsEnabled ||
                            _isEnablingPushNotifications
                        ? null
                        : _enablePushNotifications,
                    icon: _isEnablingPushNotifications
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _pushNotificationsEnabled
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_none_outlined,
                          ),
                    label: Text(
                      _isEnablingPushNotifications
                          ? 'Ativando notificações...'
                          : 'Ativar notificações neste navegador',
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Rodapé Discreto do Card Resumo
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: 14,
                          color: colBlueLight,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.vistoriaAgendada != null
                                ? 'Vistoria: ${order.vistoriaAgendada}'
                                : order.placaAgendada != null
                                ? 'Instalação: ${order.placaAgendada}'
                                : 'Status: ${order.status}',
                            style: TextStyle(
                              fontSize: 11,
                              color: colTextMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => _abrirAcompanhamento(order),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Text(
                            'Acompanhar',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: colBlueLight,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: colBlueLight,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Banner dinâmico inteligente baseado no estado real do pedido
  Widget _buildRealNextStepBanner(OrderModel order) {
    final statusLower = order.status.toLowerCase();
    final isFinal =
        statusLower.contains('concluído') ||
        statusLower.contains('concluido') ||
        statusLower.contains('finalizado');
    final needsPayment = !order.pagamentoConfirmado;
    final needsVistoria =
        order.pagamentoConfirmado && order.vistoriaAgendada == null;
    final detranApproved =
        order.etapas.any(
          (e) => e.titulo.toLowerCase().contains('detran') && e.concluida,
        ) ||
        ActiveOrderStorage.isDetranPlateApprovalRecorded(order);

    final needsPlacas =
        order.pagamentoConfirmado &&
        order.vistoriaAgendada != null &&
        order.placaAgendada == null &&
        detranApproved &&
        (order.servicoTitulo.toLowerCase().contains('emplacamento') ||
            order.servicoTitulo.toLowerCase().contains('transferência') ||
            order.servicoTitulo.toLowerCase().contains('transferencia'));

    Color bannerBg;
    Color bannerBorder;
    Color iconBoxBg;
    Color iconBoxBorder;
    Color iconColor;
    Color tagBg;
    Color tagTextColor;
    Color btnBg;
    Color btnTextColor;
    IconData iconData;
    String tagText;
    String timeText;
    String titleText;
    String descText;
    String btnText;
    VoidCallback onBtnTap;

    if (isFinal) {
      bannerBg = colEmerald.withValues(alpha: 0.10);
      bannerBorder = colEmerald.withValues(alpha: 0.35);
      iconBoxBg = colEmerald.withValues(alpha: 0.20);
      iconBoxBorder = colEmerald.withValues(alpha: 0.30);
      iconColor = colEmerald;
      tagBg = colEmerald.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFF6EE7B7);
      btnBg = colEmerald;
      btnTextColor = const Color(0xFF020617);
      iconData = Icons.check_circle_outline_rounded;
      tagText = 'PROCESSO 100% CONCLUÍDO';
      timeText = 'Documentos prontos';
      titleText = 'CRLV Digital e Documentos disponíveis!';
      descText = 'Seu processo foi finalizado com sucesso. Acesse para visualizar ou baixar seu documento digital.';
      btnText = 'Acessar CRLV Digital';
      onBtnTap = () => _abrirAcompanhamento(order);
    } else if (needsPayment && !order.pagamentoPermitido) {
      bannerBg = colBluePrimary.withValues(alpha: 0.10);
      bannerBorder = colBluePrimary.withValues(alpha: 0.35);
      iconBoxBg = colBluePrimary.withValues(alpha: 0.20);
      iconBoxBorder = colBluePrimary.withValues(alpha: 0.30);
      iconColor = colBlueLight;
      tagBg = colBluePrimary.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFF93C5FD);
      btnBg = colBluePrimary;
      btnTextColor = Colors.white;
      iconData = Icons.hourglass_top_rounded;
      tagText = 'ETAPA 2 • ANÁLISE DOS DOCUMENTOS';
      timeText = 'Aguardando liberação do pagamento';
      titleText = 'Seus documentos estão em análise';
      descText = 'O pagamento ficará disponível assim que o despachante concluir a análise dos documentos.';
      btnText = 'Acompanhar processo';
      onBtnTap = () => _abrirAcompanhamento(order);
    } else if (needsPayment) {
      bannerBg = colBluePrimary.withValues(alpha: 0.10);
      bannerBorder = colBluePrimary.withValues(alpha: 0.35);
      iconBoxBg = colBluePrimary.withValues(alpha: 0.20);
      iconBoxBorder = colBluePrimary.withValues(alpha: 0.30);
      iconColor = colBlueLight;
      tagBg = colBluePrimary.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFF93C5FD);
      btnBg = colBluePrimary;
      btnTextColor = Colors.white;
      iconData = Icons.qr_code_2_rounded;
      tagText = 'AGUARDANDO PAGAMENTO • PRÓXIMO PASSO';
      timeText = 'Compensação imediata via PIX';
      titleText = 'Realize o pagamento das taxas do DETRAN-MG';
      descText =
          'Efetue o pagamento de R\$ ${order.valor.toStringAsFixed(2)} via PIX ou Cartão de Crédito para liberarmos a próxima etapa.';
      btnText = 'Pagar Taxas (PIX / Cartão)';
      onBtnTap = () => _abrirPagamento(order);
    } else if (needsVistoria) {
      bannerBg = colAmber.withValues(alpha: 0.10);
      bannerBorder = colAmber.withValues(alpha: 0.35);
      iconBoxBg = colAmber.withValues(alpha: 0.20);
      iconBoxBorder = colAmber.withValues(alpha: 0.30);
      iconColor = const Color(0xFFFBBF24);
      tagBg = colAmber.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFFFCD34D);
      btnBg = colAmber;
      btnTextColor = const Color(0xFF020617);
      iconData = Icons.calendar_month_rounded;
      tagText = 'PRÓXIMO PASSO • VISTORIA OBRIGATÓRIA';
      timeText = 'Atendimento em 20 minutos';
      titleText = 'Agende a Vistoria ECV em uma unidade credenciada';
      descText = 'Pagamento confirmado! Escolha o melhor dia e horário para realizar a vistoria eletrônica do veículo.';
      btnText = 'Agendar Vistoria ECV';
      onBtnTap = () => _abrirAgendamentoVistoria(order);
    } else if (needsPlacas) {
      bannerBg = colAmber.withValues(alpha: 0.10);
      bannerBorder = colAmber.withValues(alpha: 0.35);
      iconBoxBg = colAmber.withValues(alpha: 0.20);
      iconBoxBorder = colAmber.withValues(alpha: 0.30);
      iconColor = const Color(0xFFFBBF24);
      tagBg = colAmber.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFFFCD34D);
      btnBg = colAmber;
      btnTextColor = const Color(0xFF020617);
      iconData = Icons.directions_car_filled_rounded;
      tagText = 'APROVADO PELO DETRAN • PRÓXIMO PASSO';
      timeText = 'Instalação obrigatória';
      titleText = 'Placa gerada! Agende a instalação';
      descText = 'Seu veículo já foi autorizado pelo DETRAN-MG. Agende a fixação das placas Mercosul.';
      btnText = 'Agendar Instalação de Placas';
      onBtnTap = () => _abrirAgendamentoPlacas(order);
    } else {
      bannerBg = colBluePrimary.withValues(alpha: 0.10);
      bannerBorder = colBluePrimary.withValues(alpha: 0.35);
      iconBoxBg = colBluePrimary.withValues(alpha: 0.20);
      iconBoxBorder = colBluePrimary.withValues(alpha: 0.30);
      iconColor = colBlueLight;
      tagBg = colBluePrimary.withValues(alpha: 0.20);
      tagTextColor = const Color(0xFF93C5FD);
      btnBg = colBluePrimary;
      btnTextColor = Colors.white;
      iconData = Icons.verified_user_outlined;
      tagText = 'EM ANÁLISE • DETRAN-MG';
      timeText = 'Previsão: 1 a 2 dias úteis';
      titleText = 'Processo em andamento no DETRAN-MG';
      descText = 'Nossa equipe está protocolando e acompanhando todas as etapas do seu processo junto ao órgão estadual.';
      btnText = 'Ver Detalhes do Processo';
      onBtnTap = () => _abrirAcompanhamento(order);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bannerBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 700;

          final content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBoxBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: iconBoxBorder),
                ),
                child: Icon(iconData, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tagBg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tagText,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                              color: tagTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            timeText,
                            style: TextStyle(
                              fontSize: 11,
                              color: colTextMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      titleText,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: colTextTitle,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      descText,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFCBD5E1),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final button = ElevatedButton(
            onPressed: onBtnTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: btnBg,
              foregroundColor: btnTextColor,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 4,
            ),
            child: Text(
              btnText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          );

          if (isWide) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: content),
                const SizedBox(width: 20),
                button,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              content,
              const SizedBox(height: 14),
              SizedBox(width: double.infinity, child: button),
            ],
          );
        },
      ),
    );
  }

  // ==================== SERVIÇOS DISPONÍVEIS ====================
  Widget _buildServicesCatalogSection() {
    final filtered = _currentCategory == 'all'
        ? _servicesCatalog
        : _servicesCatalog
              .where((s) => s.category == _currentCategory)
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cabeçalho da seção, filtros e atalho para escolher um serviço
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 700;

            final headerText = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Serviços Principais',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: colTextTitle,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Escolha o serviço ideal e comece seu atendimento digital.',
                  style: TextStyle(fontSize: 13, color: colTextMuted),
                ),
              ],
            );

            final filterPills = SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((cat) {
                  final isSel = _currentCategory == cat['id'];
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () {
                        setState(() => _currentCategory = cat['id']!);
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: isSel ? colBluePrimary : colCard,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSel ? colBluePrimary : colBorderSubtle,
                          ),
                        ),
                        child: Text(
                          cat['label']!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSel ? Colors.white : colTextMuted,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            );

            final chooseServiceButton = ElevatedButton.icon(
              onPressed: _abrirSeletorServicos,
              icon: const Icon(Icons.add_circle_outline, size: 16),
              label: const Text('Escolher Serviço'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            );

            if (isWide) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: headerText),
                  const SizedBox(width: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      filterPills,
                      const SizedBox(width: 8),
                      chooseServiceButton,
                    ],
                  ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                headerText,
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: filterPills),
                    const SizedBox(width: 8),
                    chooseServiceButton,
                  ],
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 20),

        // Grid de Serviços (1 coluna mobile, 2 tablet, 3 desktop)
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            int crossAxisCount = 3;
            if (width < 550) {
              crossAxisCount = 1;
            } else if (width < 950) {
              crossAxisCount = 2;
            }

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent: 250,
              ),
              itemBuilder: (context, index) {
                final srv = filtered[index];
                return _buildServiceCard(srv);
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildServiceCard(_CatalogServiceItem srv) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colBorderSubtle),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colBluePrimary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(srv.icon, color: colBlueLight, size: 20),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: colBorderSubtle),
                      ),
                      child: Text(
                        srv.categoryLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: colTextMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                srv.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: colTextTitle,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                srv.desc,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: colTextMuted,
                  height: 1.35,
                ),
              ),
            ],
          ),
          Column(
            children: [
              Divider(color: colBorderSubtle, thickness: 1, height: 1),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 13,
                          color: colEmerald,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            srv.eta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFCBD5E1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _solicitarServico(srv),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 12),
                    label: const Text('Solicitar'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                      elevation: 2,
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
}
