import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../firebase/FireStoreDB.dart';
import '../models/services/registro_servicos.dart';
import '../models/services/servico_base.dart';

class ManagedService extends ServicoBase {
  const ManagedService({
    required super.id,
    required super.titulo,
    required super.subtitulo,
    required super.valorHonorarios,
    required super.orientacoes,
    required super.documentosExigidos,
    required super.icone,
    required super.isCnpj,
    required super.ativo,
  });
}

class ServiceCatalogRepository {
  static const _collection = 'catalogo_servicos';

  Stream<List<ServicoBase>> streamActive() => _stream(includeInactive: false);

  Stream<List<ServicoBase>> streamAll() => _stream(includeInactive: true);

  Stream<List<ServicoBase>> _stream({required bool includeInactive}) {
    if (Firebase.apps.isEmpty) {
      return Stream.value(RegistroServicos.todosServicos);
    }

    return FireStoreDB.firestore.collection(_collection).snapshots().map((
      snapshot,
    ) {
      final services = <String, ServicoBase>{
        for (final service in RegistroServicos.todosServicos)
          service.id: service,
      };

      for (final document in snapshot.docs) {
        final data = document.data();
        final original = services[document.id];
        final rawDocuments = data['documentosExigidos'];
        final documents = rawDocuments is List
            ? rawDocuments.map((value) => value.toString()).toList()
            : original?.documentosExigidos ?? const <String>[];
        services[document.id] = ManagedService(
          id: document.id,
          titulo: data['titulo']?.toString() ?? original?.titulo ?? 'Serviço',
          subtitulo: data['subtitulo']?.toString() ?? original?.subtitulo ?? '',
          valorHonorarios:
              (data['valorHonorarios'] as num?)?.toDouble() ??
              original?.valorHonorarios ??
              0,
          orientacoes:
              data['orientacoes']?.toString() ?? original?.orientacoes ?? '',
          documentosExigidos: documents,
          icone: original?.icone ?? Icons.miscellaneous_services,
          isCnpj: data['isCnpj'] as bool? ?? original?.isCnpj ?? false,
          ativo: data['ativo'] as bool? ?? true,
        );
      }

      final result =
          services.values
              .where((service) => includeInactive || service.ativo)
              .toList()
            ..sort(
              (a, b) =>
                  a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase()),
            );
      return result;
    });
  }

  Future<void> save({
    String? id,
    required String titulo,
    required String subtitulo,
    required double valorHonorarios,
    required String orientacoes,
    required List<String> documentosExigidos,
    required bool isCnpj,
    bool ativo = true,
  }) async {
    final collection = FireStoreDB.firestore.collection(_collection);
    final reference = id == null ? collection.doc() : collection.doc(id);
    await reference.set({
      'titulo': titulo.trim(),
      'subtitulo': subtitulo.trim(),
      'valorHonorarios': valorHonorarios,
      'orientacoes': orientacoes.trim(),
      'documentosExigidos': documentosExigidos,
      'isCnpj': isCnpj,
      'ativo': ativo,
      'atualizadoEm': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> setActive(String id, bool active) async {
    await FireStoreDB.firestore.collection(_collection).doc(id).set({
      'ativo': active,
      'atualizadoEm': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
