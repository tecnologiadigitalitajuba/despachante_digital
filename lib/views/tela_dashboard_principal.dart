import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../firebase/FireStoreDB.dart';
import 'admin_servicos_page.dart';
import 'admin_kanban_page.dart';
import 'perfil_usuario_page.dart';
import 'tela_portal_cliente.dart';

class TelaDashboardPrincipal extends StatefulWidget {
  const TelaDashboardPrincipal({super.key});

  @override
  State<TelaDashboardPrincipal> createState() => _TelaDashboardPrincipalState();
}

typedef DashboardHome = TelaDashboardPrincipal;

class _TelaDashboardPrincipalState extends State<TelaDashboardPrincipal> {
  bool _isCheckingRole = true;
  bool _isStaff = false;
  StreamSubscription<User?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _checkUserRole();
    if (Firebase.apps.isNotEmpty) {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen((_) {
        _checkUserRole();
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkUserRole() async {
    if (Firebase.apps.isEmpty) {
      if (mounted) {
        setState(() {
          _isStaff = false;
          _isCheckingRole = false;
        });
      }
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      if (mounted) {
        setState(() {
          _isStaff = false;
          _isCheckingRole = false;
        });
      }
      return;
    }

    try {
      final token = await user.getIdTokenResult(true);
      final isAdmin = token.claims?['admin'] == true;
      final userDoc = await FireStoreDB.firestore
          .collection('usuarios')
          .doc(user.uid)
          .get();
      final isStaffRole = userDoc.data()?['papel'] == 'despachante';

      if (mounted) {
        setState(() {
          _isStaff = isAdmin || isStaffRole;
          _isCheckingRole = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isStaff = false;
          _isCheckingRole = false;
        });
      }
    }
  }

  void _openPerfilUsuario() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const PerfilUsuarioPage()),
    ).then((_) => _checkUserRole());
  }

  Widget _buildBrand({required String subtitle, required Color subtitleColor}) {
    final brandText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ShaderMask(
          shaderCallback: (bounds) =>
              const LinearGradient(colors: [Colors.white, Color(0xFFCBD5E1)])
                  .createShader(bounds),
          child: const Text(
            'AutoDespachante MG',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: subtitleColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: subtitleColor.withValues(alpha: 0.3)),
          ),
          child: Text(
            subtitle,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: subtitleColor,
            ),
          ),
        ),
      ],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF6366F1)],
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            _isStaff ? Icons.business_center : Icons.directions_car,
            color: Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(child: brandText),
      ],
    );
  }

  Widget _buildUserProfile() {
    final user = Firebase.apps.isEmpty
        ? null
        : FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim();
    final name = displayName?.isNotEmpty == true
        ? displayName!
        : (user?.email ?? 'Entrar');
    final initials = name.trim().split(RegExp(r'\s+')).take(2).map((part) {
      return part.isNotEmpty ? part[0].toUpperCase() : '';
    }).join();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_isStaff)
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AdminServicosPage()),
              );
            },
            tooltip: 'Gerenciar serviços',
            icon: const Icon(
              Icons.miscellaneous_services,
              color: Color(0xFF34D399),
            ),
          ),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: themeNotifier,
          builder: (context, mode, _) {
            final isDark = mode == ThemeMode.dark;
            return Container(
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF334155)),
              ),
              child: IconButton(
                onPressed: () {
                  themeNotifier.value =
                      isDark ? ThemeMode.light : ThemeMode.dark;
                },
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  color: isDark ? const Color(0xFFFBBF24) : const Color(0xFF4F46E5),
                  size: 18,
                ),
                tooltip: isDark ? 'Modo Claro' : 'Modo Escuro',
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                padding: EdgeInsets.zero,
              ),
            );
          },
        ),
        Tooltip(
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
            icon: const Icon(Icons.map_rounded, size: 16, color: Color(0xFFFBBF24)),
            label: const Text(
              'Praça Dr. José Brsaz, n° 55, Morro Chic (Frente à Rodoviária)',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFF1E293B),
              side: const BorderSide(color: Color(0xFF334155)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _openPerfilUsuario,
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF334155)),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2563EB), Color(0xFF4F46E5)],
                  ),
                ),
                child: Center(
                  child: Text(
                    initials.isEmpty ? 'CL' : initials,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  Text(
                    _isStaff ? 'Equipe / Despachante' : 'Portal do Cliente',
                    style: TextStyle(
                      fontSize: 10,
                      color: _isStaff
                          ? const Color(0xFF34D399)
                          : const Color(0xFF60A5FA),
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

  @override
  Widget build(BuildContext context) {
    if (_isCheckingRole) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF2563EB)),
        ),
      );
    }

    if (_isStaff) {
      // 1. DESPACHANTE: Vê EXCLUSIVAMENTE a tela do despachante
      return Scaffold(
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(68.0),
          child: Container(
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildBrand(
                    subtitle: 'Painel Despachante',
                    subtitleColor: const Color(0xFF34D399),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildUserProfile(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        body: const AdminKanbanPage(),
      );
    }

    // 2. CLIENTE: Vê EXCLUSIVAMENTE a tela do cliente (Portal do Cliente com header oficial único)
    return const ClientPortalPage();
  }
}

@Preview(name: 'DashboardHome - Compact Mode', size: Size(400, 500))
Widget dashboardHomePreview() {
  return const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: TelaDashboardPrincipal(),
  );
}
