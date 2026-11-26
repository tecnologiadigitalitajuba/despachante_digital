import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase/FireStoreDB.dart';
import 'services/client_notification_service.dart';
import 'views/tela_dashboard_principal.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FireStoreDB.inicializar();
  if (Firebase.apps.isNotEmpty) {
    final auth = FirebaseAuth.instance;
    if (kIsWeb) {
      try {
        await auth.setPersistence(Persistence.LOCAL);
      } catch (e) {
        debugPrint('Aviso de persistência Auth web: $e');
      }
    }
    await auth.authStateChanges().first;
  }
  runApp(const AutoDespachanteApp());
}

class AutoDespachanteApp extends StatelessWidget {
  const AutoDespachanteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: clientNotificationMessengerKey,
      title: 'AutoDespachante MG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF020617), // bg-slate-950
        primaryColor: const Color(0xFF2563EB),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF2563EB),
          secondary: Color(0xFF10B981),
          surface: Color(0xFF0F172A), // bg-slate-900
        ),
        fontFamily: 'Inter',
      ),
      home: const TelaDashboardPrincipal(),
    );
  }
}
