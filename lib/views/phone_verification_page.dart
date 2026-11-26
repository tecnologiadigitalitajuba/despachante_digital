import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/input_formatters.dart';

class PhoneVerificationPage extends StatefulWidget {
  const PhoneVerificationPage({
    super.key,
    required this.requestId,
    required this.phoneNumber,
  });

  final String requestId;
  final String phoneNumber;

  @override
  State<PhoneVerificationPage> createState() => _PhoneVerificationPageState();
}

class _PhoneVerificationPageState extends State<PhoneVerificationPage> {
  late final TextEditingController _phoneController;
  final _codeController = TextEditingController();
  String? _verificationId;
  ConfirmationResult? _webConfirmation;
  int? _resendToken;
  bool _sendingCode = false;
  bool _verifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: widget.phoneNumber);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String _normalizePhone(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10 || digits.length == 11) digits = '55$digits';
    return '+$digits';
  }

  Future<void> _sendCode() async {
    final phone = _normalizePhone(_phoneController.text);
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 12 || digits.length > 13) {
      setState(() => _error = 'Informe um telefone brasileiro válido com DDD.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      setState(
        () => _error = 'Entre na sua conta antes de verificar o telefone.',
      );
      return;
    }
    if (user.phoneNumber != null &&
        _normalizePhone(user.phoneNumber!) != phone) {
      setState(() {
        _error = 'Sua conta já está vinculada a outro telefone. Entre com a conta que usa o número informado no pedido.';
      });
      return;
    }
    if (user.phoneNumber == phone) {
      await _claimRequest();
      return;
    }

    setState(() {
      _sendingCode = true;
      _error = null;
    });
    try {
      if (kIsWeb) {
        _webConfirmation = await user.linkWithPhoneNumber(phone);
        if (mounted) setState(() => _verificationId = 'web');
      } else {
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: phone,
          timeout: const Duration(seconds: 60),
          forceResendingToken: _resendToken,
          verificationCompleted: (credential) async {
            await _linkPhoneCredential(credential);
          },
          verificationFailed: (error) {
            if (mounted) _showError(_friendlyAuthError(error));
          },
          codeSent: (verificationId, resendToken) {
            if (!mounted) return;
            setState(() {
              _verificationId = verificationId;
              _resendToken = resendToken;
            });
          },
          codeAutoRetrievalTimeout: (verificationId) {
            if (!mounted) return;
            setState(() => _verificationId = verificationId);
          },
        );
      }
    } on FirebaseAuthException catch (error) {
      _showError(_friendlyAuthError(error));
    } on FirebaseFunctionsException catch (error) {
      _showError(
        error.message ?? 'Não foi possível associar o pedido à sua conta.',
      );
    } catch (_) {
      _showError('Não foi possível enviar o código. Tente novamente.');
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _confirmCode() async {
    final code = _codeController.text.trim();
    if (code.length < 6) {
      _showError('Digite o código de 6 dígitos recebido por SMS.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });

    try {
      if (kIsWeb) {
        final confirmation = _webConfirmation;
        if (confirmation == null) {
          throw StateError('Solicite um novo código SMS.');
        }
        await confirmation.confirm(code);
      } else {
        final verificationId = _verificationId;
        if (verificationId == null) {
          throw StateError('Solicite um novo código SMS.');
        }
        final credential = PhoneAuthProvider.credential(
          verificationId: verificationId,
          smsCode: code,
        );
        await FirebaseAuth.instance.currentUser!.linkWithCredential(credential);
      }
      await _claimRequest();
    } on FirebaseAuthException catch (error) {
      _showError(_friendlyAuthError(error));
    } on FirebaseFunctionsException catch (error) {
      _showError(
        error.message ?? 'Não foi possível associar o pedido à sua conta.',
      );
    } catch (error) {
      _showError(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _linkPhoneCredential(PhoneAuthCredential credential) async {
    if (_verifying || !mounted) return;
    setState(() => _verifying = true);
    try {
      await FirebaseAuth.instance.currentUser!.linkWithCredential(credential);
      await _claimRequest();
    } on FirebaseAuthException catch (error) {
      _showError(_friendlyAuthError(error));
    } on FirebaseFunctionsException catch (error) {
      _showError(
        error.message ?? 'Não foi possível associar o pedido à sua conta.',
      );
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _claimRequest() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('Entre em uma conta antes de continuar.');
    }
    await user.getIdToken(true);
    await FirebaseFunctions.instance
        .httpsCallable('claimServiceRequest')
        .call<void>({'requestId': widget.requestId});
    if (mounted) Navigator.pop(context, true);
  }

  String _friendlyAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-phone-number':
        return 'O telefone informado é inválido.';
      case 'invalid-verification-code':
        return 'O código SMS está incorreto.';
      case 'session-expired':
        return 'O código expirou. Solicite outro SMS.';
      case 'credential-already-in-use':
        return 'Este telefone já está associado a outra conta.';
      case 'too-many-requests':
        return 'Muitas tentativas. Aguarde antes de solicitar outro código.';
      default:
        return 'Não foi possível verificar o telefone. Confira o número e tente novamente.';
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    final codeSent = _verificationId != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmar telefone')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.verified_user_outlined, size: 52),
                const SizedBox(height: 16),
                Text(
                  'Confirme que este pedido é seu',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enviaremos um código ao telefone informado no pedido. '
                  'Após confirmar, ele será associado à sua conta para liberar o pagamento.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _phoneController,
                  enabled: !codeSent && !_sendingCode && !_verifying,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    BrazilianPhoneFormatter(),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Telefone com DDD',
                    hintText: '(31) 99999-9999',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (codeSent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _codeController,
                    enabled: !_verifying,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Código recebido por SMS',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _sendingCode || _verifying
                      ? null
                      : codeSent
                      ? _confirmCode
                      : _sendCode,
                  child: Text(
                    _sendingCode
                        ? 'Enviando código...'
                        : _verifying
                        ? 'Confirmando...'
                        : codeSent
                        ? 'Confirmar e continuar'
                        : 'Enviar código SMS',
                  ),
                ),
                if (codeSent) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _sendingCode || _verifying ? null : _sendCode,
                    child: const Text('Enviar outro código'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
