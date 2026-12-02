import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase/FireStoreDB.dart';
import '../models/services/registro_servicos.dart';
import '../views/tela_principal_cliente.dart';

/// Gerenciador de persistência do serviço em andamento.
/// Salva o pedido ativo no dispositivo para que, ao reabrir o aplicativo,
/// a tela de acompanhamento seja exibida automaticamente.
class ActiveOrderStorage {
  static const String _keyActiveOrder = 'despachante_active_order_v5';

  static bool isDetranPlateApprovalRecorded(OrderModel order) {
    return order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('instalação de placas') &&
          etapa.descricao.toLowerCase().contains('aprovado pelo detran'),
    );
  }

  static TrackingStep? _findStage(
    List<TrackingStep> etapas,
    bool Function(String title) matches,
  ) {
    for (final etapa in etapas) {
      if (matches(etapa.titulo.toLowerCase())) return etapa;
    }
    return null;
  }

  static List<TrackingStep> _normalizarEtapas({
    required List<TrackingStep> etapas,
    required String servicoTitulo,
    required String status,
    required bool pagamentoConfirmado,
    required String? vistoriaAgendada,
    required bool hasDocuments,
    required bool hasIpvaGuide,
  }) {
    final normalizedStatus = status.toLowerCase();
    final isFinalized =
        normalizedStatus.contains('concluído') ||
        normalizedStatus.contains('concluido') ||
        normalizedStatus.contains('finalizado');
    final isRejected = normalizedStatus.contains('vistoria reprovada');
    final inspectionScheduled = normalizedStatus.contains('vistoria agendada');
    final inspectionApproved =
        (etapas.any(
              (etapa) =>
                  etapa.titulo.toLowerCase().contains('vistoria') &&
                  etapa.concluida,
            ) &&
            !inspectionScheduled) ||
        normalizedStatus.contains('detran') ||
        normalizedStatus.contains('instalação de placas pendente') ||
        normalizedStatus.contains('aguardando envio ao detran') ||
        isFinalized;
    final plateStage = _findStage(etapas, (title) => title.contains('placas'));
    final firstRegistration = servicoTitulo.toLowerCase().contains(
      'emplacamento',
    );
    final ipvaGuidePending = firstRegistration && hasDocuments && !hasIpvaGuide;
    final plateSkipped =
        plateStage?.descricao.toLowerCase().contains('dispensada') == true;
    final plateInstalled = plateStage?.concluida == true && !plateSkipped;
    final detranStage = _findStage(etapas, (title) => title.contains('detran'));
    final detranDelivered =
        normalizedStatus.contains('entregue') &&
            normalizedStatus.contains('detran') ||
        normalizedStatus.contains('em análise no detran') ||
        normalizedStatus.contains('aprovado pelo detran') ||
        detranStage?.concluida == true;
    final plateAuthorized =
        plateStage?.descricao.toLowerCase().contains('aprovado pelo detran') ==
            true ||
        normalizedStatus.contains('aprovado pelo detran');
    final plateActive =
        inspectionApproved &&
        !isRejected &&
        !isFinalized &&
        (!firstRegistration || (detranDelivered && plateAuthorized)) &&
        !plateSkipped &&
        !plateInstalled &&
        (firstRegistration || plateStage != null);

    final paymentStage = _findStage(
      etapas,
      (title) => title.contains('pagamento'),
    );
    final inspectionStage = _findStage(
      etapas,
      (title) => title.contains('vistoria') || title.contains('agendar'),
    );
    final crlvStage = _findStage(
      etapas,
      (title) =>
          title.contains('crlv') || title.contains('emissão de documentos'),
    );
    final completedStage = _findStage(
      etapas,
      (title) => title.contains('conclu'),
    );
    final detranDone = hasDocuments || isFinalized || detranDelivered;
    final detranActive =
        normalizedStatus.contains('detran') && !detranDone && !isRejected;
    final crlvDone = hasDocuments || isFinalized;

    final normalizedStages = <TrackingStep>[
      TrackingStep(
        titulo: 'Solicitado',
        descricao: 'Solicitação e documentos recebidos.',
        dataHora: 'Recebido',
        concluida: true,
        atual: false,
      ),
      TrackingStep(
        titulo: 'Pagamento',
        descricao: pagamentoConfirmado
            ? 'Pagamento confirmado.'
            : paymentStage?.descricao ?? 'Aguardando liberação e pagamento.',
        dataHora: pagamentoConfirmado
            ? 'Concluído'
            : paymentStage?.dataHora ?? 'Pendente',
        concluida: pagamentoConfirmado,
        atual: !pagamentoConfirmado,
      ),
      TrackingStep(
        titulo: 'Vistoria',
        descricao: isRejected
            ? inspectionStage?.descricao ??
                  'Vistoria reprovada; resolva as pendências.'
            : vistoriaAgendada != null && vistoriaAgendada.isNotEmpty
            ? 'Vistoria agendada para $vistoriaAgendada.'
            : inspectionStage?.descricao ?? 'Aguardando agendamento.',
        dataHora: isRejected
            ? 'Reprovada'
            : vistoriaAgendada ?? inspectionStage?.dataHora ?? 'Pendente',
        concluida: inspectionApproved && !isRejected,
        atual:
            isRejected ||
            (pagamentoConfirmado && !inspectionApproved && !isFinalized),
      ),
      TrackingStep(
        titulo: 'DETRAN',
        descricao: detranDelivered
            ? 'Processo entregue automaticamente ao DETRAN.'
            : detranDone
            ? detranStage?.descricao ?? 'Processo enviado ao DETRAN.'
            : firstRegistration
            ? inspectionApproved
                  ? 'Envio automático de segunda a sexta às 13h, após a vistoria aprovada.'
                  : 'Aguardando aprovação da vistoria para envio automático ao DETRAN.'
            : detranStage?.descricao ?? 'Aguardando envio ao DETRAN.',
        dataHora: detranDelivered
            ? 'Entregue às 13h'
            : detranDone
            ? detranStage?.dataHora ?? 'Concluído'
            : firstRegistration
            ? inspectionApproved
                  ? 'Segunda a sexta às 13h'
                  : 'Após aprovação da vistoria'
            : detranStage?.dataHora ?? 'Pendente',
        concluida: detranDone,
        atual: detranActive,
      ),
      TrackingStep(
        titulo: 'Instalação de Placas',
        descricao: plateSkipped
            ? plateStage!.descricao
            : plateInstalled
            ? plateStage!.descricao
            : firstRegistration
            ? detranDelivered
                  ? plateAuthorized
                        ? plateStage!.descricao
                        : 'Aguardando autorização do DETRAN para instalação.'
                  : 'Aguardando envio ao DETRAN antes da instalação.'
            : 'Após a vistoria, confirmar se haverá troca de placa.',
        dataHora: plateSkipped
            ? 'Dispensada'
            : plateInstalled
            ? plateStage!.dataHora
            : firstRegistration
            ? detranDelivered
                  ? plateAuthorized
                        ? plateStage!.dataHora
                        : 'Aguardando autorização do DETRAN'
                  : 'Aguardando envio ao DETRAN'
            : 'A definir após vistoria',
        concluida:
            plateSkipped ||
            plateInstalled ||
            (isFinalized && !firstRegistration),
        atual: plateActive,
      ),
      TrackingStep(
        titulo: 'CRLV Emitido',
        descricao: crlvDone
            ? crlvStage?.descricao ?? 'Documento do veículo emitido.'
            : crlvStage?.descricao ?? 'Aguardando emissão do CRLV.',
        dataHora: crlvDone
            ? crlvStage?.dataHora ?? 'Concluído'
            : crlvStage?.dataHora ?? 'Pendente',
        concluida: crlvDone,
        atual: normalizedStatus.contains('crlv') && !isFinalized,
      ),
      if (firstRegistration && hasDocuments)
        TrackingStep(
          titulo: 'Guia de IPVA',
          descricao: hasIpvaGuide
              ? 'Guia de IPVA enviada ao cliente.'
              : 'CRLV enviado; aguardando envio da Guia de IPVA.',
          dataHora: hasIpvaGuide ? 'Enviada' : 'Pendente',
          concluida: hasIpvaGuide,
          atual: ipvaGuidePending,
        ),
      TrackingStep(
        titulo: 'Concluído',
        descricao: isFinalized
            ? completedStage?.descricao ?? 'Processo concluído.'
            : 'Processo ainda em andamento.',
        dataHora: isFinalized
            ? completedStage?.dataHora ?? 'Concluído'
            : 'Pendente',
        concluida: isFinalized,
        atual: hasDocuments && !isFinalized,
      ),
    ];
    return normalizedStages;
  }

  static Future<void> saveActiveOrder(
    OrderModel order, {
    bool requireFirestoreSync = false,
    bool syncFirestore = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (syncFirestore && requireFirestoreSync) {
      await _syncOrderToFirestore(order, required: true);
    }

    final map = {
      'protocolo': order.protocolo,
      'servicoTitulo': order.servicoTitulo,
      'clienteNome': order.clienteNome,
      'telefoneCliente': order.telefoneCliente,
      'valor': order.valor,
      'status': order.status,
      'pagamentoConfirmado': order.pagamentoConfirmado,
      'pagamentoPermitido': order.pagamentoPermitido,
      'observacaoPendencia': order.observacaoPendencia,
      'vistoriaAgendada': order.vistoriaAgendada,
      'placaAgendada': order.placaAgendada,
      'documentosEmitidos': order.documentosEmitidos,
      'documentosEmitidosPaths': order.documentosEmitidosPaths,
      'arquivos': order.arquivos,
      'arquivosPaths': order.arquivosPaths,
      'etapas': order.etapas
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
    };
    await prefs.setString(_keyActiveOrder, jsonEncode(map));
    if (syncFirestore && !requireFirestoreSync) {
      await _syncOrderToFirestore(order, required: false);
    }
  }

  static bool isReadyForDetranAutomation(OrderModel order) {
    final firstRegistration = order.servicoTitulo.toLowerCase().contains(
      'emplacamento',
    );
    final inspectionApproved = order.etapas.any(
      (etapa) =>
          etapa.titulo.toLowerCase().contains('vistoria') && etapa.concluida,
    );
    final status = order.status.toLowerCase();
    final alreadyDelivered =
        status.contains('entregue ao detran') ||
        order.etapas.any(
          (etapa) =>
              etapa.titulo.toLowerCase().contains('detran') && etapa.concluida,
        );
    final rejected =
        status.contains('vistoria reprovada') ||
        status.contains('concluído') ||
        status.contains('concluido') ||
        status.contains('finalizado');

    return firstRegistration &&
        inspectionApproved &&
        !alreadyDelivered &&
        !rejected;
  }

  static Future<void> _syncOrderToFirestore(
    OrderModel order, {
    required bool required,
  }) async {
    if (Firebase.apps.isEmpty) {
      if (required) {
        throw StateError('Firebase não foi inicializado neste aparelho.');
      }
      return;
    }

    try {
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        final credential = await FirebaseAuth.instance.signInAnonymously();
        user = credential.user;
      }
      final authenticatedUser = user;
      if (authenticatedUser == null) {
        if (required) {
          throw StateError('Faça login para sincronizar o processo.');
        }
        return;
      }
      final reference = FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(order.protocolo);
      final userDocument = await FireStoreDB.firestore
          .collection('usuarios')
          .doc(authenticatedUser.uid)
          .get();
      final token = await authenticatedUser.getIdTokenResult();
      final isStaff =
          token.claims?['admin'] == true ||
          userDocument.data()?['papel'] == 'despachante';

      try {
        await FireStoreDB.firestore.runTransaction((transaction) async {
          final snapshot = await transaction.get(reference);

          final values = <String, Object?>{
            'servicoTitulo': order.servicoTitulo,
            'clienteNome': order.clienteNome,
            'nomeCliente': order.clienteNome,
            'customerName': order.clienteNome,
            'telefoneCliente': order.telefoneCliente,
            'customerPhone': order.telefoneCliente,
            'status': order.status,
            'pagamentoPermitido': order.pagamentoPermitido,
            'pagamentoConfirmado': order.pagamentoConfirmado,
            'observacaoPendencia': order.observacaoPendencia,
            'vistoriaAgendada': order.vistoriaAgendada,
            'placaAgendada': order.placaAgendada,
            'etapas': order.etapas
                .map(
                  (etapa) => {
                    'titulo': etapa.titulo,
                    'descricao': etapa.descricao,
                    'dataHora': etapa.dataHora,
                    'concluida': etapa.concluida,
                    'atual': etapa.atual,
                  },
                )
                .toList(),
            'detranAutomationReady': isReadyForDetranAutomation(order),
            'documentosEmitidos': order.documentosEmitidos,
            'documentosEmitidosPaths': order.documentosEmitidosPaths,
            'atualizadoEm': FieldValue.serverTimestamp(),
          };

          if (!snapshot.exists) {
            // A criação do documento oficial é feita pelo repositório na
            // solicitação. Cliente nunca cria um registro local direto no Firestore.
            if (!isStaff) return;
            values.addAll({
              'ownerUid': authenticatedUser.uid,
              'clienteUid': authenticatedUser.uid,
              'ownerEmail': authenticatedUser.email,
            });
            transaction.set(reference, values);
            return;
          }

          if (isStaff) {
            if (snapshot.data()?['pagamentoConfirmado'] == true) {
              values['pagamentoConfirmado'] = true;
            }
            transaction.set(reference, values, SetOptions(merge: true));
            return;
          }

          // A confirmação de pagamento é gravada somente pelo backend do gateway ou pelo cliente quando confirmado.
          final clientValues = <String, Object?>{
            'status': order.status,
            'ownerUid': authenticatedUser.uid,
            'clienteUid': authenticatedUser.uid,
            if (order.pagamentoConfirmado) 'pagamentoConfirmado': true,
            if (order.vistoriaAgendada != null &&
                order.vistoriaAgendada!.isNotEmpty)
              'vistoriaAgendada': order.vistoriaAgendada,
            if (order.placaAgendada != null && order.placaAgendada!.isNotEmpty)
              'placaAgendada': order.placaAgendada,
            'atualizadoEm': FieldValue.serverTimestamp(),
          };
          if (clientValues.containsKey('vistoriaAgendada') ||
              clientValues.containsKey('placaAgendada') ||
              clientValues.containsKey('pagamentoConfirmado') ||
              order.status != snapshot.data()?['status']) {
            transaction.update(reference, clientValues);
          }
        });
      } catch (txError) {
        debugPrint(
          'Transação Firestore falhou, tentando update direto: $txError',
        );
        final clientValues = <String, Object?>{
          'status': order.status,
          'ownerUid': authenticatedUser.uid,
          'clienteUid': authenticatedUser.uid,
          if (order.pagamentoConfirmado) 'pagamentoConfirmado': true,
          if (order.vistoriaAgendada != null &&
              order.vistoriaAgendada!.isNotEmpty)
            'vistoriaAgendada': order.vistoriaAgendada,
          if (order.placaAgendada != null && order.placaAgendada!.isNotEmpty)
            'placaAgendada': order.placaAgendada,
          'atualizadoEm': FieldValue.serverTimestamp(),
        };
        if (clientValues.containsKey('vistoriaAgendada') ||
            clientValues.containsKey('placaAgendada') ||
            clientValues.containsKey('pagamentoConfirmado')) {
          try {
            await reference.update(clientValues);
          } catch (updateError) {
            debugPrint('Update direto também falhou: $updateError');
            if (required) rethrow;
          }
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Falha ao sincronizar o processo com o Firestore: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (required) rethrow;
    }
  }

  static Future<Map<String, dynamic>?> _getServerOrder(String protocolo) async {
    if (Firebase.apps.isEmpty) return null;

    try {
      final snapshot = await FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(protocolo)
          .get();
      return snapshot.data();
    } catch (error, stackTrace) {
      debugPrint('Falha ao atualizar o processo pelo Firestore: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  static Future<OrderModel?> getActiveOrder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyActiveOrder);
      if (raw == null || raw.isEmpty) {
        // Sem pedido local (ex.: reinstalação ou troca de aparelho):
        // restaura o processo aberto do próprio usuário no Firestore.
        return await _orderFromCurrentUserOnFirestore();
      }

      final map = jsonDecode(raw) as Map<String, dynamic>;
      final localStages =
          (map['etapas'] as List<dynamic>?)?.map((e) {
            final em = e as Map<String, dynamic>;
            return TrackingStep(
              titulo: em['titulo'] as String,
              descricao: em['descricao'] as String,
              dataHora: em['dataHora'] as String,
              concluida: em['concluida'] as bool? ?? false,
              atual: em['atual'] as bool? ?? false,
            );
          }).toList() ??
          [];

      final arquivosMap =
          (map['arquivos'] as Map<String, dynamic>?)?.map(
            (key, value) => MapEntry(key, value.toString()),
          ) ??
          {};

      final arquivosPathsMap = (map['arquivosPaths'] as Map<String, dynamic>?)
          ?.map((key, value) => MapEntry(key, value.toString()));

      final documentosEmitidosMap =
          (map['documentosEmitidos'] as Map<String, dynamic>?)?.map(
            (key, value) => MapEntry(key, value.toString()),
          );

      final documentosEmitidosPathsMap =
          (map['documentosEmitidosPaths'] as Map<String, dynamic>?)?.map(
            (key, value) => MapEntry(key, value.toString()),
          );

      final serviceTitle = map['servicoTitulo'] as String;
      final serverOrder = await _getServerOrder(map['protocolo'] as String);
      final deliveredByDetran = serverOrder?['detranDeliveredAt'] != null;
      final status =
          serverOrder?['status'] as String? ??
          (deliveredByDetran ? 'Entregue ao DETRAN' : map['status'] as String);
      final serverStages = serverOrder?['etapas'] as List<dynamic>?;
      final etapasList = serverStages == null
          ? localStages
          : serverStages.map((stage) {
              final item = stage as Map<String, dynamic>;
              return TrackingStep(
                titulo: item['titulo'] as String,
                descricao: item['descricao'] as String? ?? '',
                dataHora: item['dataHora'] as String? ?? 'Pendente',
                concluida: item['concluida'] as bool? ?? false,
                atual: item['atual'] as bool? ?? false,
              );
            }).toList();
      final paymentConfirmed = serverOrder != null
          ? serverOrder['pagamentoConfirmado'] == true
          : map['pagamentoConfirmado'] as bool? ?? false;
      final inspectionAppointment =
          serverOrder?['vistoriaAgendada'] as String? ??
          map['vistoriaAgendada'] as String?;
      final plateAppointment =
          serverOrder?['placaAgendada'] as String? ??
          map['placaAgendada'] as String?;

      final serverEmittedDocuments =
          (serverOrder?['documentosEmitidos'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          );
      final emittedDocuments = <String, String>{
        ...?documentosEmitidosMap,
        ...?serverEmittedDocuments,
      };

      final serverEmittedPaths =
          (serverOrder?['documentosEmitidosPaths'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          );
      final emittedDocumentPaths = <String, String>{
        ...?documentosEmitidosPathsMap,
        ...?serverEmittedPaths,
      };
      final clientName =
          (serverOrder?['clienteNome'] ??
                  serverOrder?['nomeCliente'] ??
                  serverOrder?['customerName'] ??
                  map['clienteNome'])
              as String? ??
          'Cliente';
      final clientPhone =
          (serverOrder?['telefoneCliente'] ??
                  serverOrder?['telefone'] ??
                  serverOrder?['customerPhone'] ??
                  map['telefoneCliente'])
              as String? ??
          '';
      final rawValor =
          (serverOrder?['valor'] as num?)?.toDouble() ??
          (map['valor'] as num?)?.toDouble() ??
          0.0;
      final orderValue = RegistroServicos.obterValorHonorarios(
        id:
            serverOrder?['idServico']?.toString() ??
            serverOrder?['serviceId']?.toString(),
        titulo: serviceTitle,
        valorOriginal: rawValor,
      );

      return OrderModel(
        protocolo: map['protocolo'] as String,
        servicoTitulo: serviceTitle,
        clienteNome: clientName,
        telefoneCliente: clientPhone,
        valor: orderValue,
        status: status,
        pagamentoConfirmado: paymentConfirmed,
        pagamentoPermitido:
            serverOrder?['pagamentoPermitido'] as bool? ??
            map['pagamentoPermitido'] as bool? ??
            false,
        observacaoPendencia:
            serverOrder?['observacaoPendencia'] as String? ??
            map['observacaoPendencia'] as String? ??
            '',
        vistoriaAgendada: inspectionAppointment,
        placaAgendada: plateAppointment,
        documentosEmitidos: emittedDocuments,
        documentosEmitidosPaths: emittedDocumentPaths,
        arquivos: arquivosMap,
        arquivosPaths: arquivosPathsMap,
        etapas: _normalizarEtapas(
          etapas: etapasList,
          servicoTitulo: serviceTitle,
          status: status,
          pagamentoConfirmado: paymentConfirmed,
          vistoriaAgendada: inspectionAppointment,
          hasDocuments: emittedDocuments.isNotEmpty,
          hasIpvaGuide: emittedDocuments.keys.any(
            (key) => key.toLowerCase().contains('ipva'),
          ),
        ),
      );
    } catch (e) {
      return null;
    }
  }

  /// Restaura o pedido aberto do usuário diretamente do Firestore quando não
  /// há cache local (nova instalação, troca de aparelho ou conta conectada).
  static Future<OrderModel?> _orderFromCurrentUserOnFirestore() async {
    if (Firebase.apps.isEmpty) return null;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return null;

      final snapshot = await FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .where('ownerUid', isEqualTo: user.uid)
          .get()
          .timeout(const Duration(seconds: 20));
      if (snapshot.docs.isEmpty) return null;

      Map<String, dynamic>? best;
      int bestSort = -1;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final rawStatus = (data['status'] ?? '').toString().toLowerCase();
        if (rawStatus.contains('concluído') ||
            rawStatus.contains('concluido') ||
            rawStatus.contains('finalizado')) {
          continue;
        }
        final createdAt = data['createdAt'] ?? data['criadoEm'];
        final sortKey = createdAt is Timestamp
            ? createdAt.millisecondsSinceEpoch
            : (createdAt is int ? createdAt : 0);
        if (sortKey >= bestSort) {
          bestSort = sortKey;
          best = data;
        }
      }
      if (best == null) return null;

      final data = best;
      final serviceTitle =
          (data['servicoTitulo'] ??
                  data['serviceName'] ??
                  data['nomeServico'] ??
                  'Solicitação de serviço')
              .toString();
      final status = (data['status'] ?? 'Aguardando Análise dos Documentos')
          .toString();
      final clientName =
          (data['clienteNome'] ??
                  data['nomeCliente'] ??
                  data['customerName'] ??
                  'Cliente')
              .toString();
      final clientPhone =
          (data['telefoneCliente'] ?? data['customerPhone'] ?? '').toString();
      final inspectionAppointment = data['vistoriaAgendada']?.toString();
      final plateAppointment = data['placaAgendada']?.toString();
      final pagamentoConfirmado = data['pagamentoConfirmado'] == true;

      final serverStages = data['etapas'] as List<dynamic>?;
      final etapasList =
          serverStages
              ?.whereType<Map>()
              .map(
                (stage) => TrackingStep(
                  titulo: stage['titulo']?.toString() ?? 'Etapa',
                  descricao: stage['descricao']?.toString() ?? '',
                  dataHora: stage['dataHora']?.toString() ?? 'Pendente',
                  concluida: stage['concluida'] == true,
                  atual: stage['atual'] == true,
                ),
              )
              .toList() ??
          <TrackingStep>[];

      final emittedDocuments = (data['documentosEmitidos'] as Map?)?.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
      final emittedPaths = (data['documentosEmitidosPaths'] as Map?)?.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
      final campos = (data['campos'] as Map?)?.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );

      final rawValor = (data['valor'] as num?)?.toDouble() ?? 0.0;
      final orderValue = RegistroServicos.obterValorHonorarios(
        id: data['idServico']?.toString() ?? data['serviceId']?.toString(),
        titulo: serviceTitle,
        valorOriginal: rawValor,
      );

      return OrderModel(
        protocolo: (data['id'] ?? data['protocolo'] ?? '').toString(),
        servicoTitulo: serviceTitle,
        clienteNome: clientName,
        telefoneCliente: clientPhone,
        valor: orderValue,
        status: status,
        pagamentoConfirmado: pagamentoConfirmado,
        pagamentoPermitido: data['pagamentoPermitido'] == true,
        observacaoPendencia: (data['observacaoPendencia'] ?? '').toString(),
        vistoriaAgendada: inspectionAppointment,
        placaAgendada: plateAppointment,
        documentosEmitidos: emittedDocuments,
        documentosEmitidosPaths: emittedPaths,
        arquivos: campos ?? const {},
        etapas: _normalizarEtapas(
          etapas: etapasList,
          servicoTitulo: serviceTitle,
          status: status,
          pagamentoConfirmado: pagamentoConfirmado,
          vistoriaAgendada: inspectionAppointment,
          hasDocuments: emittedDocuments?.isNotEmpty ?? false,
          hasIpvaGuide:
              emittedDocuments?.keys.any(
                (key) => key.toLowerCase().contains('ipva'),
              ) ??
              false,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Falha ao restaurar pedido do Firestore: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  static Future<void> clearActiveOrder() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyActiveOrder);
  }
}
