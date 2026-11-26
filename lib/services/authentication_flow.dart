import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../views/login_page.dart';

Future<void> ensureAnonymousSession() async {
  if (Firebase.apps.isEmpty) {
    throw StateError('O serviço de autenticação está indisponível.');
  }

  final auth = FirebaseAuth.instance;
  if (auth.currentUser == null) {
    await auth.signInAnonymously();
  }
}

Future<bool> requireRegisteredUser(BuildContext context) async {
  if (Firebase.apps.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('O serviço de autenticação está indisponível.'),
        backgroundColor: Color(0xFFEF4444),
      ),
    );
    return false;
  }

  final currentUser = FirebaseAuth.instance.currentUser;
  if (currentUser != null && !currentUser.isAnonymous) return true;

  await Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => const LoginPage()),
  );
  if (!context.mounted) return false;
  final user = FirebaseAuth.instance.currentUser;
  return user != null && !user.isAnonymous;
}
