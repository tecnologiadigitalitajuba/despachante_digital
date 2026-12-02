import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../services/active_order_storage.dart';
import '../services/social_auth_service.dart';
import '../utils/input_formatters.dart';
import 'tela_cadastro_page.dart';
import 'tela_dashboard_principal.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _obscurePassword = true;
  final email = TextEditingController();
  final senha = TextEditingController();
  bool _isLoading = false;
  final _socialAuthService = SocialAuthService();

  @override
  void dispose() {
    email.dispose();
    senha.dispose();
    super.dispose();
  }

  Future<void> _logar() async {
    final emailText = email.text.trim();
    if (emailText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digite seu e-mail'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    } else if (senha.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digite sua senha'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    } else if (senha.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digite sua senha (mínimo 6 caracteres)'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    } else if (!emailText.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digite um e-mail válido'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
    } else {
      setState(() => _isLoading = true);
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: emailText,
          password: senha.text,
        );
        await _claimActiveOrder();
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const TelaDashboardPrincipal()),
          (route) => false,
        );
      } on FirebaseAuthException catch (error) {
        if (!mounted) return;
        String message = 'Não foi possível entrar. Tente novamente.';
        if (error.code == 'invalid-credential' ||
            error.code == 'wrong-password' ||
            error.code == 'user-not-found') {
          message = 'E-mail ou senha incorretos.';
        } else if (error.code == 'operation-not-allowed') {
          message = 'Login por e-mail/senha está desativado no Firebase Authentication.';
        } else if (error.code == 'unauthorized-domain') {
          message = 'Autorize tecnologiadigitalitajuba.github.io em Firebase Authentication > Settings > Authorized domains.';
        } else if (error.code == 'too-many-requests') {
          message = 'Muitas tentativas. Aguarde alguns minutos.';
        } else if (error.code == 'network-request-failed') {
          message = 'Sem conexão. Verifique sua internet.';
        } else {
          message = 'Falha no login (Firebase Auth: ${error.code}).';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$message (código: ${error.code})'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      } on FirebaseException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Falha no login (Firebase ${error.code}).'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Falha inesperada no login: ${error.runtimeType}.'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _claimActiveOrder() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return;
      final activeOrder = await ActiveOrderStorage.getActiveOrder();
      if (activeOrder != null && activeOrder.protocolo.isNotEmpty) {
        await user.getIdToken(true);
        await FirebaseFunctions.instance
            .httpsCallable('claimServiceRequest')
            .call<void>({'requestId': activeOrder.protocolo});
      }
    } catch (_) {}
  }

  Future<void> _entrarComProvedor(String provedor) async {
    setState(() => _isLoading = true);
    try {
      if (provedor == 'Google') {
        await _socialAuthService.signInWithGoogle();
      } else if (provedor == 'Apple') {
        await _socialAuthService.signInWithApple();
      } else {
        await _socialAuthService.signInWithFacebook();
      }
      await _claimActiveOrder();
      if (!mounted) return;
      Navigator.pop(context);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'account-exists-with-different-credential' =>
          'Este e-mail já está cadastrado com outro método de acesso.',
        'cancelled-popup-request' ||
        'web-context-cancelled' => 'A autenticação foi cancelada.',
        'operation-not-allowed' =>
          'O provedor $provedor está desativado no Firebase Authentication.',
        'unauthorized-domain' => 'O domínio deste site não está autorizado no Firebase Authentication.',
        'popup-blocked' => 'O navegador bloqueou a janela de autenticação. Permita pop-ups para este site.',
        _ => 'Não foi possível entrar com $provedor.',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$message (código: ${error.code})'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Falha ao entrar com $provedor (Firebase ${error.code}).',
          ),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      final message = provedor == 'Google' && error.code == 'sign_in_failed'
          ? 'Falha no Google. Confira se o provedor está ativado no Firebase e se a impressão digital SHA-1/SHA-256 deste app foi cadastrada.'
          : 'Falha ao entrar com $provedor (código: ${error.code}).';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Falha inesperada ao entrar com $provedor: ${error.runtimeType}.',
          ),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: const Text(
          'Acesso ao Sistema',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF1E293B)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header Icon / Brand
                Container(
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.directions_car,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'AutoDespachante MG',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Entre com suas credenciais para continuar',
                  style: TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B).withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: Color(0xFF60A5FA), size: 16),
                          SizedBox(width: 6),
                          Text(
                            'Por que fazer login ou cadastro?',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        '• Acompanhe o andamento dos seus pedidos em tempo real\n'
                        '• Agende vistoria e instalação de placas com facilidade\n'
                        '• Acesse documentos e comprovantes de forma segura',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFFCBD5E1),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Username / Nome Field
                TextField(
                  controller: email,
                  key: const ValueKey('UsernameField'),
                  keyboardType: TextInputType.emailAddress,
                  inputFormatters: [EmailFormatter()],
                  enabled: !_isLoading,
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'E-mail',
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFCBD5E1),
                    ),
                    prefixIcon: const Icon(
                      Icons.person_outline,
                      color: Color(0xFF60A5FA),
                      size: 20,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF020617),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Password Field
                TextField(
                  controller: senha,
                  key: const ValueKey('PasswordField'),
                  obscureText: _obscurePassword,
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Senha',
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFCBD5E1),
                    ),
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                      color: Color(0xFF60A5FA),
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: const Color(0xFFCBD5E1),
                        size: 20,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF020617),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF1E293B)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    key: const ValueKey('LoginButton'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: _isLoading ? null : _logar,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.login, size: 18),
                        SizedBox(width: 8),
                        Text('Entrar'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () => _entrarComProvedor('Google'),
                    icon: const Icon(Icons.g_mobiledata, size: 25),
                    label: const Text('Continuar com Google'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF334155)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (!kIsWeb) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: _isLoading
                          ? null
                          : () => _entrarComProvedor('Apple'),
                      icon: const Icon(Icons.apple, size: 22),
                      label: const Text('Continuar com Apple'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF334155)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                /*SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () => _entrarComProvedor('Facebook'),
                    icon: const Icon(Icons.facebook, size: 20),
                    label: const Text('Continuar com Facebook'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF334155)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),*/
                const SizedBox(height: 16),

                // Register Link
                TextButton(
                  key: const ValueKey('Cadastrar usuário'),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const TelaCadastroPage(),
                      ),
                    );
                  },
                  child: const Text(
                    'Não possui uma conta? Cadastre-se',
                    style: TextStyle(
                      color: Color(0xFF60A5FA),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
