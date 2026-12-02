import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:aprendizado_flutter/services/mercado_pago_cobranca_service.dart';

void main() {
  test('creates checkout using the generated request document ID', () async {
    http.Request? sentRequest;
    final service = MercadoPagoCobrancaService(
      baseUrl: 'https://api.example.test/',
      client: MockClient((request) async {
        sentRequest = request;
        return http.Response(
          jsonEncode({
            'id': 42,
            'checkout_url': 'https://www.mercadopago.com/checkout/42',
          }),
          200,
        );
      }),
    );

    final checkout = await service.criarCheckout(
      firebaseIdToken: 'test-token',
      solicitacaoId: '54821',
      nome: 'Cliente Teste',
      valor: 380,
      descricao: 'Transferência de veículo',
    );

    expect(sentRequest!.url.path, '/cobrancas');
    expect(sentRequest!.headers['authorization'], 'Bearer test-token');
    expect(jsonDecode(sentRequest!.body), {
      'solicitacao_id': '54821',
      'nome': 'Cliente Teste',
      'valor': 380,
      'descricao': 'Transferência de veículo',
      'back_urls': {
        'success': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_sucesso',
        'failure': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_falha',
        'pending': 'https://aplicativo-despachante-online.firebaseapp.com/pagamento_pendente',
      },
      'auto_return': 'approved',
    });
    expect(checkout.id, 42);
    expect(checkout.checkoutUrl, 'https://www.mercadopago.com/checkout/42');
    service.dispose();
  });

  test('surfaces errors returned by the backend', () async {
    final service = MercadoPagoCobrancaService(
      baseUrl: 'https://api.example.test',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'detail': 'Solicitação 54821 não encontrada.'}),
          404,
        ),
      ),
    );

    await expectLater(
      service.criarCheckout(
        firebaseIdToken: 'test-token',
        solicitacaoId: '54821',
        nome: 'Cliente Teste',
        valor: 380,
        descricao: 'Transferência de veículo',
      ),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Solicitação 54821 não encontrada.'),
        ),
      ),
    );
    service.dispose();
  });

  test('creates checkout supporting standard Mercado Pago init_point and string ID', () async {
    final service = MercadoPagoCobrancaService(
      baseUrl: 'https://api.example.test',
      client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'id': '238472918-1a2b3c',
            'init_point': 'https://www.mercadopago.com.br/checkout/v1/redirect?pref_id=238472918-1a2b3c',
          }),
          200,
        );
      }),
    );

    final checkout = await service.criarCheckout(
      firebaseIdToken: 'test-token',
      solicitacaoId: '54821',
      nome: 'Cliente Teste',
      valor: 380,
      descricao: 'Transferência de veículo',
    );

    expect(checkout.id, isNotNull);
    expect(checkout.checkoutUrl, contains('mercadopago.com'));
    service.dispose();
  });
}
