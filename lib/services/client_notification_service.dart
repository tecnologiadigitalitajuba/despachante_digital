import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../firebase/FireStoreDB.dart';

final GlobalKey<ScaffoldMessengerState> clientNotificationMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

class ClientNotificationService {
  ClientNotificationService._();

  static final ClientNotificationService instance =
      ClientNotificationService._();

  String? _registeredProtocol;
  String? _registeringProtocol;
  bool _initialized = false;

  Future<void> registerForOrder(String protocol) async {
    if (Firebase.apps.isEmpty || kIsWeb) return;
    if (_registeredProtocol == protocol && _initialized) return;
    if (_registeringProtocol == protocol) return;
    _registeringProtocol = protocol;

    try {
      final messaging = FireStoreDB.notificacoes;
      final permission = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permission.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) return;

      if (!await _saveToken(protocol, token)) return;
      _registeredProtocol = protocol;
      if (_initialized) return;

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
    } catch (error, stackTrace) {
      debugPrint('Não foi possível ativar notificações do cliente: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (_registeringProtocol == protocol) _registeringProtocol = null;
    }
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
