import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase/FireStoreDB.dart';
import '../models/solicitacao_servico.dart';

class ServiceRequestRepository {
  static const _storageKey = 'local_service_requests_v1';
  static const _operationTimeout = Duration(seconds: 90);

  /// Converte um documento Firestore em [SolicitacaoServico].
  static SolicitacaoServico _fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    final rawFields = data['campos'] ?? data['fields'];
    final fields = rawFields is Map ? rawFields : const <Object?, Object?>{};
    final nomeCliente =
        (data['clienteNome'] ??
                data['nomeCliente'] ??
                data['customerName'] ??
                fields['client'] ??
                fields['nome'] ??
                fields['nomeCliente'] ??
                'Cliente')
            .toString();
    final telefoneCliente =
        (data['telefoneCliente'] ??
                data['telefone'] ??
                data['customerPhone'] ??
                fields['phone'] ??
                fields['telefone'] ??
                fields['telefoneCliente'] ??
                '')
            .toString();

    return SolicitacaoServico.fromJson({
      ...data,
      'id': doc.id,
      'idServico':
          data['idServico'] ??
          data['serviceId'] ??
          data['servicoTitulo'] ??
          'other',
      'nomeServico':
          data['nomeServico'] ??
          data['serviceName'] ??
          data['servicoTitulo'] ??
          'Serviço',
      'nomeCliente': nomeCliente,
      'clienteNome': nomeCliente,
      'customerName': nomeCliente,
      'telefoneCliente': telefoneCliente,
      'customerPhone': telefoneCliente,
      'criadoEm':
          data['criadoEm'] ??
          data['createdAt'] ??
          DateTime.now().toIso8601String(),
      'campos': fields,
      'anexos':
          data['anexos'] ?? data['attachments'] ?? <Map<String, Object?>>[],
    });
  }

  /// Carrega as solicitações do usuário atual (cliente).
  Future<List<SolicitacaoServico>> loadAll() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        User? user = FirebaseAuth.instance.currentUser;
        if (user == null) {
          try {
            final credential = await FirebaseAuth.instance.signInAnonymously();
            user = credential.user;
          } catch (_) {}
        }
        if (user == null) {
          return const [];
        }
        final snapshot = await FireStoreDB.firestore
            .collection('solicitacoes_servico')
            .where('ownerUid', isEqualTo: user.uid)
            .get();

        final serverList = snapshot.docs.map(_fromDoc).toList()
          ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
        await _saveLocalCache(serverList);
        return serverList;
      } catch (error) {
        debugPrint('Erro ao carregar do Firestore: $error');
      }
    }

    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_storageKey);
    if (encoded == null) return const [];

    final decoded = jsonDecode(encoded) as List<Object?>;
    return decoded
        .map(
          (item) => SolicitacaoServico.fromJson(item! as Map<String, Object?>),
        )
        .toList()
      ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
  }

  /// Carrega TODAS as solicitações (uso exclusivo do despachante/admin).
  /// A coleção solicitacoes_servico é a fonte única dos pedidos.
  Future<List<SolicitacaoServico>> loadAllAdmin() async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final snapshot = await FireStoreDB.firestore
            .collection('solicitacoes_servico')
            .get();
        final serverList = snapshot.docs.map(_fromDoc).toList()
          ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
        return serverList;
      } catch (error, stackTrace) {
        debugPrint(
          'Erro ao carregar solicitacoes_servico (despachante): $error',
        );
        debugPrintStack(stackTrace: stackTrace);
        throw StateError(
          'Não foi possível carregar as solicitações do Firebase. '
          'Verifique a conexão e se a conta está cadastrada em usuarios/{uid} '
          'com papel "despachante". Detalhes: $error',
        );
      }
    }
    return const [];
  }

  /// Stream em tempo real de TODAS as solicitações (despachante/admin).
  /// Atualiza a tela automaticamente quando um pedido for adicionado, modificado ou excluído no Firebase.
  Stream<List<SolicitacaoServico>> streamAllAdmin() {
    if (Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return FireStoreDB.firestore
        .collection('solicitacoes_servico')
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs.map(_fromDoc).toList()
            ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
          return list;
        });
  }

  /// Stream em tempo real das solicitações do cliente por UID.
  Stream<List<SolicitacaoServico>> streamAll(String uid) {
    if (Firebase.apps.isEmpty) {
      return Stream.value(const []);
    }
    return FireStoreDB.firestore
        .collection('solicitacoes_servico')
        .where('ownerUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs.map(_fromDoc).toList()
            ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
          return list;
        });
  }

  /// Stream em tempo real de uma única solicitação pelo ID.
  Stream<SolicitacaoServico?> streamRequest(String id) {
    if (Firebase.apps.isEmpty) {
      return Stream.value(null);
    }
    return FireStoreDB.firestore
        .collection('solicitacoes_servico')
        .doc(id)
        .snapshots()
        .map((doc) => doc.exists ? _fromDoc(doc) : null);
  }

  Future<void> _saveLocalCache(List<SolicitacaoServico> list) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _storageKey,
        jsonEncode(list.map((item) => item.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<String> saveAttachment({
    required String requestId,
    required String fileName,
    String? sourcePath,
    Uint8List? fileBytes,
  }) async {
    if (fileBytes == null &&
        sourcePath != null &&
        sourcePath.isNotEmpty &&
        !sourcePath.startsWith('blob:') &&
        !sourcePath.startsWith('data:')) {
      try {
        final f = File(sourcePath);
        if (await f.exists()) {
          fileBytes = await f.readAsBytes();
        }
      } catch (_) {}
    }

    if (fileBytes != null && fileBytes.isNotEmpty) {
      final candidateExtension = fileName.contains('.')
          ? fileName.split('.').last.toLowerCase()
          : 'pdf';
      final mimeType =
          const {'jpg', 'jpeg', 'png', 'webp'}.contains(candidateExtension)
          ? 'image/${candidateExtension == 'jpg' ? 'jpeg' : candidateExtension}'
          : 'application/pdf';
      return 'data:$mimeType;base64,${base64Encode(fileBytes)}';
    }

    if (sourcePath != null && sourcePath.isNotEmpty) {
      return sourcePath;
    }

    return 'web_blob_$fileName';
  }

  Future<void> deleteAttachment(AnexoSolicitacaoServico attachment) async {
    if (kIsWeb) return;
    final file = File(attachment.caminhoLocal);
    if (await file.exists()) await file.delete();
  }

  Future<void> save(
    SolicitacaoServico request, {
    bool requireFirestoreSync = false,
    Map<String, Object?> firestoreFields = const {},
    void Function(String message)? onProgress,
  }) async {
    if (!requireFirestoreSync) {
      await _cacheRequest(request);
    }

    if (Firebase.apps.isEmpty) {
      if (requireFirestoreSync) {
        throw StateError('Firebase não foi inicializado neste aparelho.');
      }
      return;
    }

    try {
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        try {
          final credential = await FirebaseAuth.instance.signInAnonymously();
          user = credential.user;
        } catch (error) {
          debugPrint(
            'Não foi possível autenticar para sincronizar a solicitação: $error',
          );
          if (requireFirestoreSync) rethrow;
          return;
        }
      }
      if (user == null) {
        if (requireFirestoreSync) {
          throw StateError('Faça login para sincronizar a solicitação.');
        }
        return;
      }

      final batch = FireStoreDB.firestore.batch();
      final requestRef = FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(request.id);
      final requestData = request.toJson()
        ..remove('anexos')
        ..remove('attachments');

      batch.set(requestRef, {
        ...requestData,
        ...firestoreFields,
        'ownerUid': user.uid,
        'ownerEmail': user.email ?? '',
        'clienteUid': user.uid,
        'atualizadoEm': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final userRef = FireStoreDB.firestore
          .collection('usuarios')
          .doc(user.uid);
      onProgress?.call('Salvando a solicitação no Firebase...');
      final userSnapshot = await userRef.get().timeout(_operationTimeout);
      batch.set(userRef, {
        'nome': request.nomeCliente,
        'telefone': request.telefoneCliente,
        'email': user.email ?? '',
        'papel': userSnapshot.data()?['papel'] ?? 'cliente',
        'ultimoPedidoId': request.id,
        'ultimoServico': request.nomeServico,
        'atualizadoEm': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await batch.commit().timeout(_operationTimeout);

      final storedAttachments = <AnexoSolicitacaoServico>[];
      for (var index = 0; index < request.anexos.length; index++) {
        final attachment = request.anexos[index];
        onProgress?.call(
          'Enviando documento ${index + 1} de ${request.anexos.length}: '
          '${attachment.nomeArquivo}',
        );
        final bytes = await _readAttachmentBytes(attachment);
        if (bytes.isEmpty || bytes.length >= 15 * 1024 * 1024) {
          throw StateError(
            '${attachment.nomeArquivo} precisa ter entre 1 byte e 15 MB.',
          );
        }
        final contentType = _attachmentContentType(attachment.nomeArquivo);
        final safeName = attachment.nomeArquivo.replaceAll(
          RegExp(r'[^A-Za-z0-9._-]'),
          '_',
        );
        final objectPath =
            'solicitacoes/${request.id}/${user.uid}/${index}_$safeName';
        final reference = FirebaseStorage.instance.ref(objectPath);
        await reference
            .putData(bytes, SettableMetadata(contentType: contentType))
            .timeout(_operationTimeout);
        storedAttachments.add(
          AnexoSolicitacaoServico(
            tipoDocumento: attachment.tipoDocumento,
            nomeArquivo: attachment.nomeArquivo,
            caminhoLocal: 'storage://$objectPath',
          ),
        );
      }

      onProgress?.call('Finalizando o envio dos documentos...');
      if (storedAttachments.isNotEmpty) {
        final serializedAttachments = storedAttachments
            .map((attachment) => attachment.toJson())
            .toList();
        await requestRef
            .update({
              'anexos': serializedAttachments,
              'attachments': serializedAttachments,
              'atualizadoEm': FieldValue.serverTimestamp(),
            })
            .timeout(_operationTimeout);
      }
      try {
        await _cacheRequest(
          SolicitacaoServico(
            id: request.id,
            idServico: request.idServico,
            nomeServico: request.nomeServico,
            nomeCliente: request.nomeCliente,
            telefoneCliente: request.telefoneCliente,
            criadoEm: request.criadoEm,
            campos: request.campos,
            anexos: storedAttachments,
          ),
        );
      } catch (error, stackTrace) {
        debugPrint(
          'Solicitação sincronizada, mas o cache local falhou: $error',
        );
        debugPrintStack(stackTrace: stackTrace);
      }
    } catch (error, stackTrace) {
      debugPrint('Falha ao sincronizar solicitação com o Firestore: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (requireFirestoreSync) {
        if (error is FirebaseException && error.code == 'permission-denied') {
          throw StateError(
            'O Firebase recusou a gravação da solicitação. Publique as regras '
            'atualizadas de firestore.rules no projeto Firebase usado pelo app.',
          );
        }
        rethrow;
      }
    }
  }

  Future<void> _cacheRequest(SolicitacaoServico request) async {
    final preferences = await SharedPreferences.getInstance();
    final cachedRequests = <SolicitacaoServico>[];
    final encodedCache = preferences.getString(_storageKey);
    if (encodedCache != null) {
      try {
        final decoded = jsonDecode(encodedCache) as List<Object?>;
        cachedRequests.addAll(
          decoded.map(
            (item) => SolicitacaoServico.fromJson(
              Map<String, Object?>.from(item! as Map),
            ),
          ),
        );
      } catch (error, stackTrace) {
        debugPrint('Erro ao ler cache local de solicitações: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
    final updated = [
      request,
      ...cachedRequests.where((item) => item.id != request.id),
    ];
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(updated.map((item) => item.toJson()).toList()),
    );
    if (!saved) {
      throw StateError('Não foi possível salvar a solicitação neste aparelho.');
    }
  }

  Future<Uint8List> _readAttachmentBytes(
    AnexoSolicitacaoServico attachment,
  ) async {
    final path = attachment.caminhoLocal;
    if (path.startsWith('data:')) {
      final comma = path.indexOf(',');
      if (comma < 0) {
        throw StateError('O arquivo ${attachment.nomeArquivo} está inválido.');
      }
      try {
        return Uint8List.fromList(base64Decode(path.substring(comma + 1)));
      } on FormatException {
        throw StateError('Não foi possível ler ${attachment.nomeArquivo}.');
      }
    }

    if (!kIsWeb && path.isNotEmpty) {
      final file = File(path);
      if (await file.exists()) return file.readAsBytes();
    }

    throw StateError(
      'Não foi possível acessar ${attachment.nomeArquivo} para enviar ao Firebase.',
    );
  }

  String _attachmentContentType(String fileName) {
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => throw StateError(
        'Formato não permitido para ${fileName.isEmpty ? 'o arquivo' : fileName}.',
      ),
    };
  }
}
