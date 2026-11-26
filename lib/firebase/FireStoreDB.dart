// ignore_for_file: file_names

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

class FireStoreDB {
  /// Inicializa o Firebase utilizando as opções da plataforma atual geradas pelo FlutterFire.
  static Future<void> inicializar() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
    } catch (e, stack) {
      debugPrint('Aviso: Falha ao inicializar Firebase ($e). O aplicativo continuará em modo local.\n$stack');
    }
  }

  /// Alias de compatibilidade
  static Future<void> initialize() => inicializar();

  /// Instância do Cloud Firestore (Banco de Dados)
  static FirebaseFirestore get bancoDeDados => FirebaseFirestore.instance;
  static FirebaseFirestore get firestore => bancoDeDados;

  /// Instância do Firebase Storage (Armazenamento de arquivos/imagens)
  static FirebaseStorage get armazenamento => FirebaseStorage.instance;
  static FirebaseStorage get storage => armazenamento;

  /// Instância do Firebase Auth (Login e Autenticação)
  static FirebaseAuth get autenticacao => FirebaseAuth.instance;
  static FirebaseAuth get auth => autenticacao;

  /// Instância do Firebase Messaging (Notificações Push)
  static FirebaseMessaging get notificacoes => FirebaseMessaging.instance;
  static FirebaseMessaging get messaging => notificacoes;
}
