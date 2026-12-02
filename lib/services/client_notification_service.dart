import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../firebase/FireStoreDB.dart';

const _webVapidKey = String.fromEnvironment('FCM_VAPID_KEY');

final GlobalKey<ScaffoldMessengerState> clientNotificationMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

class ClientNotificationService {
  ClientNotificationService._();

  static final ClientNotificationService instance =
      ClientNotificationService._();

  String? _registeredProtocol;
  String? _registeringProtocol;
  bool _initialized = false;

  Future<bool> registerForOrder(
    String protocol, {
    bool requestPermission = false,
  }) async {
    if (Firebase.apps.isEmpty) {
      _showMessage('Notificações indisponíveis: Firebase não foi iniciado.');
      return false;
    }
    if (kIsWeb && _webVapidKey.isEmpty) {
      _showMessage(
        'Notificações web indisponíveis: falta configurar a chave VAPID.',
      );
      return false;
    }
    if (_registeredProtocol == protocol && _initialized) return true;
    if (_registeringProtocol == protocol) return false;
    _registeringProtocol = protocol;

    try {
      final messaging = FireStoreDB.notificacoes;
      if (kIsWeb && !await messaging.isSupported()) {
        _showMessage('Este navegador não oferece suporte a notificações push.');
        return false;
      }

      final settings = await messaging.getNotificationSettings();
      var permission = settings.authorizationStatus;
      if (permission != AuthorizationStatus.authorized &&
          permission != AuthorizationStatus.provisional) {
        if (kIsWeb && !requestPermission) return false;
        final requested = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        permission = requested.authorizationStatus;
      }

      if (permission != AuthorizationStatus.authorized &&
          permission != AuthorizationStatus.provisional) {
        _showMessage(
          kIsWeb
              ? 'Permita notificações do site nas configurações do navegador e tente novamente.'
              : 'Permita notificações do AutoDespachante nas configurações do Android.',
        );
        return false;
      }

      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken(
        vapidKey: kIsWeb ? _webVapidKey : null,
        serviceWorkerScriptPath: kIsWeb ? 'firebase-messaging-sw.js' : null,
      );
      if (token == null || token.isEmpty) {
        _showMessage('O Firebase não forneceu um token para este dispositivo.');
        return false;
      }

      if (!await _saveToken(protocol, token)) {
        _showMessage(
          'Não foi possível salvar o token. Confira sua conexão e as regras do Firebase.',
        );
        return false;
      }
      _registeredProtocol = protocol;
      if (_initialized) return true;

      _initialized = true;
      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((newToken) {
        final currentProtocol = _registeredProtocol;
        if (currentProtocol != null) {
          unawaited(_saveToken(currentProtocol, newToken).then((_) {}));
        }
      });

      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        if (notification == null) return;
        clientNotificationMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              notification.body == null
                  ? notification.title ?? 'Atualização do processo'
                  : '${notification.title ?? 'Atualização do processo'}: '
                        '${notification.body}',
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      });
      return true;
    } catch (error, stackTrace) {
      debugPrint('Não foi possível ativar notificações do cliente: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showMessage('Falha ao ativar notificações: $error');
      return false;
    } finally {
      if (_registeringProtocol == protocol) _registeringProtocol = null;
    }
  }

  void _showMessage(String message) {
    clientNotificationMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
    );
    debugPrint('[FCM] $message');
  }

  Future<bool> _saveToken(String protocol, String token) async {
    try {
      await FireStoreDB.firestore
          .collection('solicitacoes_servico')
          .doc(protocol)
          .set({
            'clientFcmTokens': FieldValue.arrayUnion([token]),
          }, SetOptions(merge: true));
      return true;
    } catch (error, stackTrace) {
      debugPrint('Não foi possível registrar notificações do cliente: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }
}
