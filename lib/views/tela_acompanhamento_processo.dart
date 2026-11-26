import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dialogs/agendar_instalacao_placa_dialog.dart';
import '../dialogs/agendar_vistoria_dialog.dart';
import '../services/active_order_storage.dart';
import '../services/authentication_flow.dart';
import '../services/document_file_service.dart';
import '../services/mercado_pago_cobranca_service.dart';
import 'tela_principal_cliente.dart';

/// Tela separada e dedicada para o Acompanhamento / Rastreio do Serviço em Andamento.
class TelaAcompanhamentoProcesso extends StatefulWidget {
  final OrderModel pedido;
  final VoidCallback? onVoltarAoCatalogo;
  final Stream<StatusCobranca?>? statusCobrancaStream;

  const TelaAcompanhamentoProcesso({
    super.key,
    required this.pedido,
    this.onVoltarAoCatalogo,
    this.statusCobrancaStream,
  });

  @override
  State<TelaAcompanhamentoProcesso> createState() =>
      _TelaAcompanhamentoProcessoState();
}

class _TelaAcompanhamentoProcessoState
    extends State<TelaAcompanhamentoProcesso> {
  late OrderModel _pedidoAtual;
  late final MercadoPagoCobrancaService _cobrancaService;
  StreamSubscription<StatusCobranca?>? _assinaturaCobranca;
  StatusCobranca? _statusCobranca;
  String? _erroCobranca;
  bool _criandoCheckout = false;
  bool _recebeuStatusCobranca = false;
  bool _pendenciasVistoriaResolvidas = false;

  @override
  void initState() {
    super.initState();
    _pedidoAtual = widget.pedido;
    _cobrancaService = MercadoPagoCobrancaService();
    if (_pedidoAtual.pagamentoConfirmado) {
      _pedidoAtual = _pedidoComPagamento(false);
    }
    if (widget.statusCobrancaStream != null) {
      _acompanharCobranca(widget.statusCobrancaStream!);
    } else if (Firebase.apps.isNotEmpty) {
      _acompanharCobranca(
        _cobrancaService.acompanharStatus(_pedidoAtual.protocolo),
      );
    } else {
      _erroCobranca =
          'Não foi possível conectar ao Firebase para confirmar o pagamento.';
    }
  }

  void _acompanharCobranca(Stream<StatusCobranca?> statusStream) {
    _assinaturaCobranca = statusStream.listen(
      (status) async {
        if (!mounted) return;
        setState(() {
          _statusCobranca = status;
          _erroCobranca = null;
        });
        try {
          await _aplicarConfirmacaoDoGateway(
            status?.status.toUpperCase() == 'APPROVED',
            force: !_recebeuStatusCobranca,
          );
          _recebeuStatusCobranca = true;
        } catch (error, stackTrace) {
          debugPrint('Falha ao salvar status da cobrança: $error');
          debugPrintStack(stackTrace: stackTrace);
          if (mounted) {
            setState(() {
              _erroCobranca =
                  'Não foi possível atualizar o status do pagamento.';
            });
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Falha ao acompanhar cobrança: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) {
          setState(() {
            _erroCobranca =
                'Não foi possível acompanhar o pagamento em tempo real.';
          });
        }
      },
    );
  }

  OrderModel _pedidoComPagamento(bool pago) {
    final observacao = _pedidoAtual.observacaoPendencia;
    final observacaoLower = observacao.toLowerCase();
    final observacaoPagamento = pago
        ? observacaoLower.contains('pagamento confirmado') ||
              observacaoLower.contains('pagamento liberado') ||
              observacaoLower.contains('aguardando pagamento')
        : observacaoLower.contains('pagamento confirmado');
    return OrderModel(
      protocolo: _pedidoAtual.protocolo,
      servicoTitulo: _pedidoAtual.servicoTitulo,
      clienteNome: _pedidoAtual.clienteNome,
      telefoneCliente: _pedidoAtual.telefoneCliente,
      valor: _pedidoAtual.valor,
      status: _pedidoAtual.status,
      pagamentoConfirmado: pago,
      pagamentoPermitido: _pedidoAtual.pagamentoPermitido,
      observacaoPendencia: observacaoPagamento
          ? pago
                ? 'Pagamento confirmado pelo Mercado Pago. Por favor, agende a vistoria veicular.'
                : 'Aguardando confirmação do pagamento pelo Mercado Pago.'
          : observacao,
      vistoriaAgendada: _pedidoAtual.vistoriaAgendada,
      placaAgendada: _pedidoAtual.placaAgendada,
      documentosEmitidos: _pedidoAtual.documentosEmitidos,
      documentosEmitidosPaths: _pedidoAtual.documentosEmitidosPaths,
      arquivos: _pedidoAtual.arquivos,
      arquivosPaths: _pedidoAtual.arquivosPaths,
      etapas: _pedidoAtual.etapas.map((e) {
        final titulo = e.titulo.toLowerCase();
        if (titulo.contains('pagamento')) {
          return TrackingStep(
            titulo: e.titulo,
            descricao: pago
                ? 'Pagamento efetuado e confirmado pelo Mercado Pago.'
                : 'Aguardando confirmação do pagamento pelo Mercado Pago.',
            dataHora: pago ? 'Concluído' : 'Pendente',
            concluida: pago,
            atual: false,
          );
        } else if (pago && titulo.contains('vistoria')) {
          return TrackingStep(
            titulo: e.titulo,
            descricao: 'Pagamento confirmado. Agende a vistoria do veículo.',
            dataHora: 'Aguardando agendamento',
            concluida: false,
            atual: true,
          );
        }
        return e;
      }).toList(),
    );
  }

  Future<void> _aplicarConfirmacaoDoGateway(
    bool pago, {
    bool force = false,
  }) async {
    if (!force && _pedidoAtual.pagamentoConfirmado == pago) return;

    final pedidoAtualizado = _pedidoComPagamento(pago);
    await ActiveOrderStorage.saveActiveOrder(pedidoAtualizado);

    if (mounted) {
      setState(() => _pedidoAtual = pedidoAtualizado);
    }
  }

  Future<void> _abrirCheckout() async {
    if (_criandoCheckout || _pedidoAtual.pagamentoConfirmado) return;

    setState(() {
      _criandoCheckout = true;
      _erroCobranca = null;
    });

    try {
      final authenticated = await requireRegisteredUser(context);
      if (!authenticated || !mounted) return;

      var checkoutUrl = _statusCobranca?.checkoutUrl;

      if (checkoutUrl == null || checkoutUrl.isEmpty) {
        final user = FirebaseAuth.instance.currentUser;
        if (user == null || user.isAnonymous) {
          throw StateError('Entre em uma conta cadastrada para pagar.');
        }
        final checkout = await _cobrancaService.criarCheckout(
          firebaseIdToken: (await user.getIdToken(true))!,
          solicitacaoId: _pedidoAtual.protocolo,
          nome: _pedidoAtual.clienteNome,
          valor: _pedidoAtual.valor,
          descricao: _pedidoAtual.servicoTitulo,
        );
        checkoutUrl = checkout.checkoutUrl;
        if (mounted) {
          setState(() {
            _statusCobranca = StatusCobranca(
              status: 'PENDENTE',
              checkoutUrl: checkoutUrl,
            );
          });
        }
      }

      final uri = Uri.tryParse(checkoutUrl);
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        throw const FormatException(
          'A API retornou um link de checkout inválido.',
        );
      }

      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        try {
          launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {}
      }

      if (!launched) {
        throw Exception('Não foi possível abrir o checkout do Mercado Pago.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _erroCobranca = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _criandoCheckout = false);
    }
  }

  String get _mensagemStatusCobranca {
    switch (_statusCobranca?.status.toUpperCase()) {
      case 'PENDENTE':
      case 'PENDING':
      case 'IN_PROCESS':
      case 'IN_MEDIATION':
      case 'AUTHORIZED':
        return 'Aguardando confirmação do Mercado Pago.';
      case 'REJECTED':
        return 'Pagamento recusado pelo Mercado Pago.';
      case 'CANCELLED':
        return 'Pagamento cancelado.';
      case 'REFUNDED':
        return 'Pagamento estornado.';
      case 'CHARGED_BACK':
        return 'Pagamento contestado.';
      case 'ERRO':
        return 'Não foi possível criar o checkout. Tente novamente.';
      default:
        return '';
    }
  }

  @override
  void dispose() {
    _assinaturaCobranca?.cancel();
    _cobrancaService.dispose();
    super.dispose();
  }

  void _agendarVistoria(String dataHoraVistoria) async {
    if (!_pedidoAtual.pagamentoConfirmado) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Antes da vistoria, é necessário concluir o pagamento do serviço.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final pedidoAtualizado = OrderModel(
      protocolo: _pedidoAtual.protocolo,
      servicoTitulo: _pedidoAtual.servicoTitulo,
      clienteNome: _pedidoAtual.clienteNome,
      telefoneCliente: _pedidoAtual.telefoneCliente,
      valor: _pedidoAtual.valor,
      status: 'Vistoria Agendada ($dataHoraVistoria)',
      pagamentoConfirmado: _pedidoAtual.pagamentoConfirmado,
      pagamentoPermitido: _pedidoAtual.pagamentoPermitido,
      observacaoPendencia:
          'Vistoria agendada para $dataHoraVistoria. Compareça ao posto autorizado.',
      vistoriaAgendada: dataHoraVistoria,
      placaAgendada: _pedidoAtual.placaAgendada,
      documentosEmitidos: _pedidoAtual.documentosEmitidos,
      documentosEmitidosPaths: _pedidoAtual.documentosEmitidosPaths,
      arquivos: _pedidoAtual.arquivos,
      arquivosPaths: _pedidoAtual.arquivosPaths,
      etapas: _pedidoAtual.etapas.map((e) {
        final titulo = e.titulo.toLowerCase();
        if (titulo.contains('vistoria')) {
          return TrackingStep(
            titulo: e.titulo,
            descricao: 'Vistoria agendada para $dataHoraVistoria.',
            dataHora: dataHoraVistoria,
            concluida: false,
            atual: true,
          );
        } else if (titulo.contains('instalação de placas')) {
          return TrackingStep(
            titulo: e.titulo,
            descricao: e.descricao,
            dataHora: e.dataHora,
            concluida: false,
            atual: false,
          );
        }
        return e;
      }).toList(),
    );

    final etapasAtualizadas = pedidoAtualizado.etapas;
    if (!etapasAtualizadas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('vistoria') ||
          etapa.titulo.toLowerCase().contains('agendar'),
    )) {
      etapasAtualizadas.add(
        TrackingStep(
          titulo: 'Vistoria',
          descricao: 'Vistoria reagendada para $dataHoraVistoria',
          dataHora: dataHoraVistoria,
          concluida: false,
          atual: true,
        ),
      );
    }

    final pedidoComEtapaVistoria = OrderModel(
      protocolo: pedidoAtualizado.protocolo,
      servicoTitulo: pedidoAtualizado.servicoTitulo,
      clienteNome: pedidoAtualizado.clienteNome,
      telefoneCliente: pedidoAtualizado.telefoneCliente,
      valor: pedidoAtualizado.valor,
      status: pedidoAtualizado.status,
      pagamentoConfirmado: pedidoAtualizado.pagamentoConfirmado,
      pagamentoPermitido: pedidoAtualizado.pagamentoPermitido,
      observacaoPendencia: pedidoAtualizado.observacaoPendencia,
      vistoriaAgendada: pedidoAtualizado.vistoriaAgendada,
      placaAgendada: pedidoAtualizado.placaAgendada,
      documentosEmitidos: pedidoAtualizado.documentosEmitidos,
      documentosEmitidosPaths: pedidoAtualizado.documentosEmitidosPaths,
      arquivos: pedidoAtualizado.arquivos,
      arquivosPaths: pedidoAtualizado.arquivosPaths,
      etapas: etapasAtualizadas,
    );

    await ActiveOrderStorage.saveActiveOrder(pedidoComEtapaVistoria);

    if (mounted) {
      setState(() {
        _pedidoAtual = pedidoComEtapaVistoria;
        _pendenciasVistoriaResolvidas = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Vistoria agendada com sucesso para $dataHoraVistoria!',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  void _abrirAgendamentoVistoria() {
    if (!_pedidoAtual.pagamentoConfirmado) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Antes da vistoria, é necessário concluir o pagamento do serviço.',
          ),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (_) =>
          AgendarVistoriaDialog(onAgendamentoConfirmado: _agendarVistoria),
    );
  }

  void _agendarPlaca(String dataHoraPlaca) async {
    final pedidoAtualizado = OrderModel(
      protocolo: _pedidoAtual.protocolo,
      servicoTitulo: _pedidoAtual.servicoTitulo,
      clienteNome: _pedidoAtual.clienteNome,
      telefoneCliente: _pedidoAtual.telefoneCliente,
      valor: _pedidoAtual.valor,
      status: 'Instalação de Placa Agendada ($dataHoraPlaca)',
      pagamentoConfirmado: _pedidoAtual.pagamentoConfirmado,
      pagamentoPermitido: _pedidoAtual.pagamentoPermitido,
      observacaoPendencia: 'Instalação de placa agendada para $dataHoraPlaca.',
      vistoriaAgendada: _pedidoAtual.vistoriaAgendada,
      placaAgendada: dataHoraPlaca,
      documentosEmitidos: _pedidoAtual.documentosEmitidos,
      documentosEmitidosPaths: _pedidoAtual.documentosEmitidosPaths,
      arquivos: _pedidoAtual.arquivos,
      arquivosPaths: _pedidoAtual.arquivosPaths,
      etapas: _pedidoAtual.etapas.map((e) {
        final title = e.titulo.toLowerCase();
        if (title.contains('placas') || title.contains('instalação')) {
          return TrackingStep(
            titulo: e.titulo,
            descricao: 'Instalação de placa agendada para $dataHoraPlaca.',
            dataHora: dataHoraPlaca,
            concluida: false,
            atual: true,
          );
        }
        return e;
      }).toList(),
    );

    await ActiveOrderStorage.saveActiveOrder(pedidoAtualizado);

    if (mounted) {
      setState(() => _pedidoAtual = pedidoAtualizado);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Instalação de placa agendada com sucesso para $dataHoraPlaca!',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  void _abrirAgendamentoPlaca() {
    showDialog(
      context: context,
      builder: (_) =>
          AgendarInstalacaoPlacaDialog(onAgendamentoConfirmado: _agendarPlaca),
    );
  }

  @override
  Widget build(BuildContext context) {
    final valorFormatado = _pedidoAtual.valor
        .toStringAsFixed(2)
        .replaceAll('.', ',');
    final vistoriaReprovada = _pedidoAtual.status.toLowerCase().contains(
      'vistoria reprovada',
    );

    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        title: const Text('Acompanhamento'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF60A5FA)),
            tooltip: 'Atualizar Status',
            onPressed: () async {
              final latest = await ActiveOrderStorage.getActiveOrder();
              if (!mounted) return;
              setState(() {
                if (latest != null) {
                  _pedidoAtual = latest;
                }
              });
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // OBSERVATION / PENDENCY NOTICE FROM DISPATCHER
            if (_pedidoAtual.observacaoPendencia.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFF87171),
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          vistoriaReprovada
                              ? 'Vistoria reprovada — resolva as pendências:'
                              : 'Mensagem do Despachante:',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFFCA5A5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _pedidoAtual.observacaoPendencia,
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // CARD DE SERVIÇO EM ANDAMENTO E PROTOCOLO
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.4),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blue.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Protocolo #${_pedidoAtual.protocolo}',
                          style: const TextStyle(
                            color: Color(0xFF60A5FA),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: vistoriaReprovada
                              ? const Color(0xFFDC2626).withValues(alpha: 0.2)
                              : _pedidoAtual.pagamentoConfirmado
                              ? const Color(0xFF10B981).withValues(alpha: 0.2)
                              : const Color(0xFFF59E0B).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: vistoriaReprovada
                                ? const Color(0xFFDC2626).withValues(alpha: 0.5)
                                : _pedidoAtual.pagamentoConfirmado
                                ? const Color(0xFF10B981).withValues(alpha: 0.4)
                                : const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _pedidoAtual.status,
                          style: TextStyle(
                            color: vistoriaReprovada
                                ? const Color(0xFFFCA5A5)
                                : _pedidoAtual.pagamentoConfirmado
                                ? const Color(0xFF34D399)
                                : const Color(0xFFFBBF24),
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _pedidoAtual.servicoTitulo,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Solicitante: ${_pedidoAtual.clienteNome}',
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // BLOCO DE STATUS DO PAGAMENTO E BOTÕES
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _pedidoAtual.pagamentoConfirmado
                          ? const Color(0xFF10B981).withValues(alpha: 0.15)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _pedidoAtual.pagamentoConfirmado
                            ? const Color(0xFF10B981).withValues(alpha: 0.3)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _pedidoAtual.pagamentoConfirmado
                                      ? Icons.check_circle
                                      : Icons.pending,
                                  color: _pedidoAtual.pagamentoConfirmado
                                      ? const Color(0xFF34D399)
                                      : const Color(0xFFFBBF24),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _pedidoAtual.pagamentoConfirmado
                                      ? 'Honorários pagos'
                                      : 'Pagamento pendente',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: _pedidoAtual.pagamentoConfirmado
                                        ? const Color(0xFFD1FAE5)
                                        : const Color(0xFFFDE68A),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'R\$ $valorFormatado',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),

                        // SE O PAGAMENTO AINDA NÃO FOI PERMITIDO PELO DESPACHANTE
                        if (!_pedidoAtual.pagamentoConfirmado &&
                            !_pedidoAtual.pagamentoPermitido) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF2563EB)
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: const Row(
                              children: [
                                Icon(
                                  Icons.hourglass_top,
                                  color: Color(0xFF60A5FA),
                                  size: 16,
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Seus documentos estão em análise pelo despachante. O pagamento será liberado assim que forem aprovados.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF93C5FD),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // O checkout é criado no backend e o status vem do Firestore.
                        if (!_pedidoAtual.pagamentoConfirmado &&
                            _pedidoAtual.pagamentoPermitido) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Antes da vistoria, é necessário concluir o pagamento do serviço.',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFFDE68A),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (_mensagemStatusCobranca.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              _mensagemStatusCobranca,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFCBD5E1),
                              ),
                            ),
                          ],
                          if (_erroCobranca != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _erroCobranca!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFFCA5A5),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _criandoCheckout
                                  ? null
                                  : _abrirCheckout,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                child: _criandoCheckout
                                    ? Column(
                                        key: const ValueKey('loading'),
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white,
                                                    ),
                                              ),
                                              SizedBox(width: 8),
                                              Text('Carregando pagamento...'),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            child:
                                                const LinearProgressIndicator(
                                                  minHeight: 4,
                                                  backgroundColor: Color(
                                                    0x66FFFFFF,
                                                  ),
                                                  valueColor:
                                                      AlwaysStoppedAnimation<
                                                        Color
                                                      >(Colors.white),
                                                ),
                                          ),
                                        ],
                                      )
                                    : Row(
                                        key: const ValueKey('idle'),
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.open_in_new,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _statusCobranca?.checkoutUrl != null
                                                ? 'Continuar pagamento'
                                                : 'Pagar com Mercado Pago',
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // SEÇÃO DE DOCUMENTOS EMITIDOS (PDF - CRLV-e / GUIA DE IPVA)
            if (_pedidoAtual.documentosEmitidos != null &&
                _pedidoAtual.documentosEmitidos!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF065F46),
                      Color(0xFF047857),
                      Color(0xFF064E3B),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF34D399).withValues(alpha: 0.5),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.verified,
                          color: Color(0xFFA7F3D0),
                          size: 22,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Documentos Oficiais Emitidos (PDF)',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Seus documentos foram gerados e emitidos pelo despachante. Abra para visualizar ou faça o download abaixo:',
                      style: TextStyle(fontSize: 12, color: Color(0xFFD1FAE5)),
                    ),
                    const SizedBox(height: 14),
                    ..._pedidoAtual.documentosEmitidos!.entries.map(
                      (doc) => Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF020617),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.4),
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
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      final path = _pedidoAtual
                                          .documentosEmitidosPaths?[doc.key];
                                      visualizarArquivoDialog(
                                        context,
                                        doc.key,
                                        doc.value,
                                        filePath: path,
                                        protocol: _pedidoAtual.protocolo,
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.visibility,
                                      size: 16,
                                    ),
                                    label: const Text('Abrir / Visualizar'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF2563EB),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () async {
                                      final path = _pedidoAtual
                                          .documentosEmitidosPaths?[doc.key];
                                      final realPath =
                                          await DocumentFileService.ensureRealFile(
                                            fileName: doc.value,
                                            docTitle: doc.key,
                                            existingPath: path,
                                            protocol: _pedidoAtual.protocolo,
                                          );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Download concluído! Arquivo salvo em:\n$realPath',
                                          ),
                                          backgroundColor: const Color(
                                            0xFF10B981,
                                          ),
                                          duration: const Duration(seconds: 4),
                                          action: SnackBarAction(
                                            label: 'ABRIR',
                                            textColor: Colors.white,
                                            onPressed: () =>
                                                DocumentFileService.openRealFile(
                                                  context,
                                                  fileName: doc.value,
                                                  filePath: realPath,
                                                  docTitle: doc.key,
                                                  protocol:
                                                      _pedidoAtual.protocolo,
                                                ),
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.download, size: 16),
                                    label: const Text('Baixar PDF'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // SEÇÃO DE AGENDAMENTO DE VISTORIA PÓS-PAGAMENTO
            if (_pedidoAtual.pagamentoConfirmado &&
                (vistoriaReprovada ||
                    _pedidoAtual.vistoriaAgendada == null ||
                    _pedidoAtual.vistoriaAgendada!.isEmpty)) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E3A8A), Color(0xFF2563EB)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF60A5FA).withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.event_note,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          vistoriaReprovada
                              ? 'Próximo Passo: Reagendar Vistoria'
                              : 'Próximo Passo: Agendamento de Vistoria',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      vistoriaReprovada
                          ? 'Depois de resolver as pendências informadas pelo despachante, confirme abaixo para escolher uma nova data e horário.'
                          : 'Escolha o dia (segunda a sexta, exceto feriados) e horário (09:00 às 11:00 ou 13:00 às 16:00) para a vistoria veicular.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                    if (vistoriaReprovada) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _pendenciasVistoriaResolvidas,
                        activeColor: const Color(0xFF10B981),
                        checkColor: Colors.white,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Já resolvi as pendências do veículo',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onChanged: (value) => setState(
                          () => _pendenciasVistoriaResolvidas = value ?? false,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed:
                            vistoriaReprovada && !_pendenciasVistoriaResolvidas
                            ? null
                            : _abrirAgendamentoVistoria,
                        icon: const Icon(Icons.calendar_month, size: 18),
                        label: Text(
                          vistoriaReprovada
                              ? 'Reagendar Vistoria'
                              : 'Agendar Vistoria Agora',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1E3A8A),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_pedidoAtual.vistoriaAgendada != null &&
                _pedidoAtual.vistoriaAgendada!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Color(0xFF34D399),
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Vistoria Agendada com Sucesso!',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _pedidoAtual.vistoriaAgendada!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // SEÇÃO DE AGENDAMENTO DE INSTALAÇÃO DE PLACAS (PÓS-DETRAN / PLACAS)
            if (_pedidoAtual.etapas.any(
                  (e) =>
                      (e.titulo.toLowerCase().contains('placas') ||
                          e.titulo.toLowerCase().contains('instalação')) &&
                      e.atual,
                ) &&
                (_pedidoAtual.placaAgendada == null ||
                    _pedidoAtual.placaAgendada!.isEmpty)) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF047857), Color(0xFF059669)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF34D399).withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.directions_car,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Próximo Passo: Agendamento de Instalação de Placa',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Processo encaminhado pelo DETRAN. Escolha o dia (segunda a sexta, exceto feriados) e horário (09:30 às 11:30 ou 13:00 às 17:00) para a instalação da placa.',
                      style: TextStyle(fontSize: 12, color: Color(0xFFD1FAE5)),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _abrirAgendamentoPlaca,
                        icon: const Icon(Icons.calendar_month, size: 18),
                        label: const Text('Agendar Instalação de Placa'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF064E3B),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_pedidoAtual.placaAgendada != null &&
                _pedidoAtual.placaAgendada!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Color(0xFF34D399),
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Instalação de Placa Agendada com Sucesso!',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF34D399),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _pedidoAtual.placaAgendada!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // LINHA DO TEMPO DO ANDAMENTO
            const Text(
              'Andamento do Processo',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pedidoAtual.etapas.length,
              itemBuilder: (context, index) {
                final etapa = _pedidoAtual.etapas[index];
                final isLast = index == _pedidoAtual.etapas.length - 1;

                Color corIndicador = const Color(0xFF475569);
                IconData iconeIndicador = Icons.radio_button_unchecked;

                if (etapa.concluida) {
                  corIndicador = const Color(0xFF10B981);
                  iconeIndicador = Icons.check_circle;
                } else if (etapa.atual) {
                  corIndicador = const Color(0xFF2563EB);
                  iconeIndicador = Icons.timelapse;
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Icon(iconeIndicador, color: corIndicador, size: 24),
                          if (!isLast)
                            Expanded(
                              child: Container(
                                width: 2,
                                color: etapa.concluida
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 24.0),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: etapa.atual
                                    ? const Color(0xFF2563EB)
                                    : const Color(0xFF1E293B),
                                width: etapa.atual ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        etapa.titulo,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: etapa.concluida || etapa.atual
                                              ? Colors.white
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      etapa.dataHora,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  etapa.descricao,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: etapa.concluida || etapa.atual
                                        ? const Color(0xFFCBD5E1)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),

            // DOCUMENTOS ENVIADOS NO PEDIDO
            Text(
              'Documentos Enviados (${_pedidoAtual.arquivos.length}) - Toque para conferir',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            ..._pedidoAtual.arquivos.entries.map((entry) {
              final path = _pedidoAtual.arquivosPaths?[entry.key];
              return Card(
                color: const Color(0xFF0F172A),
                margin: const EdgeInsets.only(bottom: 8),
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Color(0xFF1E293B)),
                ),
                child: ListTile(
                  dense: true,
                  onTap: () => visualizarArquivoDialog(
                    context,
                    entry.key,
                    entry.value,
                    filePath: path,
                    protocol: _pedidoAtual.protocolo,
                  ),
                  leading: Icon(
                    entry.value.endsWith('.pdf')
                        ? Icons.picture_as_pdf
                        : Icons.image,
                    color: entry.value.endsWith('.pdf')
                        ? Colors.redAccent
                        : const Color(0xFF60A5FA),
                  ),
                  title: Text(
                    entry.key,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  subtitle: Text(
                    'Arquivo: ${entry.value} • Toque para ver',
                    style: const TextStyle(color: Color(0xFF94A3B8)),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.remove_red_eye,
                          color: Color(0xFF60A5FA),
                          size: 20,
                        ),
                        tooltip: 'Visualizar documento',
                        onPressed: () => visualizarArquivoDialog(
                          context,
                          entry.key,
                          entry.value,
                          filePath: path,
                          protocol: _pedidoAtual.protocolo,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.open_in_new,
                          color: Color(0xFF34D399),
                          size: 18,
                        ),
                        tooltip: 'Abrir no leitor do sistema',
                        onPressed: () => DocumentFileService.openRealFile(
                          context,
                          fileName: entry.value,
                          filePath: path,
                          docTitle: entry.key,
                          protocol: _pedidoAtual.protocolo,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 20),

            // BOTÃO DE CONTATO WHATSAPP
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Abrindo conversa de suporte no WhatsApp...',
                      ),
                      backgroundColor: Color(0xFF059669),
                    ),
                  );
                },
                icon: const Icon(Icons.chat, color: Color(0xFF34D399)),
                label: const Text(
                  'Dúvidas sobre o serviço? Falar no WhatsApp',
                  style: TextStyle(color: Colors.white),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF10B981)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // BOTÃO PARA VER CATÁLOGO DE SERVIÇOS / NOVO PEDIDO
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton.icon(
                onPressed: () async {
                  if (widget.onVoltarAoCatalogo != null) {
                    widget.onVoltarAoCatalogo!();
                  } else {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ClientHomeScreen(),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.apps, color: Color(0xFF60A5FA)),
                label: const Text(
                  'Ver Catálogo de Serviços / Solicitar Outro',
                  style: TextStyle(color: Color(0xFF60A5FA)),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // BOTÃO PARA LIMPAR O PEDIDO ATIVO (PARA TESTES/NOVO)
            Center(
              child: TextButton(
                onPressed: () async {
                  await ActiveOrderStorage.clearActiveOrder();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Serviço ativo concluído/removido.'),
                      ),
                    );
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ClientHomeScreen(),
                      ),
                    );
                  }
                },
                child: const Text(
                  'Concluir / Encerrar Acompanhamento',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
