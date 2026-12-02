import 'dart:convert';

import 'package:http/http.dart' as http;

import '../firebase/FireStoreDB.dart';

class CheckoutCobranca {
  const CheckoutCobranca({required this.id, required this.checkoutUrl});

  final int id;
  final String checkoutUrl;
}

class StatusCobranca {
  const StatusCobranca({required this.status, this.checkoutUrl});

  final String status;
  final String? checkoutUrl;
}

class MercadoPagoCobrancaService {
  MercadoPagoCobrancaService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? _defaultBaseUrl;

  static const String _productionBaseUrl =
      'https://api-mercado-pago-zjkt.onrender.com';

  static const _configuredBaseUrl = String.fromEnvironment(
    'API_COBRANCAS_BASE_URL',
  );

  static String get _defaultBaseUrl {
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
    return _productionBaseUrl;
  }

  final http.Client _client;
  final String _baseUrl;

  /// Acorda a API no Render antecipadamente (evita espera em caso de cold start)
  Future<void> ping() async {
    try {
      await _client.get(Uri.parse(_baseUrl)).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  Future<CheckoutCobranca> criarCheckout({
    required String firebaseIdToken,
    required String solicitacaoId,
    required String nome,
    required double valor,
    required String descricao,
    Map<String, String>? backUrls,
    String? autoReturn,
  }) async {
    if (firebaseIdToken.trim().isEmpty) {
      throw ArgumentError.value(firebaseIdToken, 'firebaseIdToken');
    }
    if (solicitacaoId.trim().isEmpty) {
      throw ArgumentError.value(solicitacaoId, 'solicitacaoId');
    }

    final payload = <String, dynamic>{
      'solicitacao_id': solicitacaoId,
      'nome': nome,
      'valor': valor,
      'descricao': descricao,
      'back_urls': backUrls ?? {
        'success': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_sucesso',
        'failure': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_falha',
        'pending': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_pendente',
      },
      'auto_return': autoReturn ?? 'approved',
    };

    final response = await _client
        .post(
          Uri.parse('${_baseUrl.replaceFirst(RegExp(r'/+$'), '')}/cobrancas'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $firebaseIdToken',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 90));

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'A API não conseguiu criar o checkout (HTTP ${response.statusCode}).',
        );
      }
      rethrow;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = decoded is Map<String, dynamic>
          ? (decoded['detail'] ?? decoded['message'] ?? decoded['error'])
                ?.toString()
          : null;
      throw Exception(
        detail ??
            'A API não conseguiu criar o checkout '
                '(HTTP ${response.statusCode}).',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Resposta inválida ao criar cobrança.');
    }
    final rawId = decoded['id'];
    final checkoutUrl =
        decoded['checkout_url'] ??
        decoded['init_point'] ??
        decoded['sandbox_init_point'] ??
        decoded['url'];

    if (rawId == null ||
        '$rawId'.trim().isEmpty ||
        checkoutUrl is! String ||
        checkoutUrl.trim().isEmpty) {
      throw const FormatException(
        'A API não retornou o ID e o link do checkout.',
      );
    }

    final id = int.tryParse('$rawId') ?? '$rawId'.hashCode.abs();

    return CheckoutCobranca(id: id, checkoutUrl: checkoutUrl.trim());
  }

  Stream<StatusCobranca?> acompanharStatus(String solicitacaoId) {
    return FireStoreDB.firestore
        .collection('solicitacoes_servico')
        .doc(solicitacaoId)
        .snapshots()
        .map((snapshot) {
          if (!snapshot.exists) return null;
          final dados = snapshot.data();
          if (dados == null) return null;

          final status =
              (dados['pagamentoStatus'] ??
                      dados['statusPagamento'] ??
                      (dados['pagamentoConfirmado'] == true
                          ? 'APPROVED'
                          : 'PENDENTE'))
                  as String;

          final checkoutUrl =
              (dados['checkoutUrl'] ??
                      dados['checkout_url'] ??
                      dados['init_point'] ??
                      dados['sandbox_init_point'])
                  as String?;

          return StatusCobranca(status: status, checkoutUrl: checkoutUrl);
        });
  }

  void dispose() => _client.close();
}
