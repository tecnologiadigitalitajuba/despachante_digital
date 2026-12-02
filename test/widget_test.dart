import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/main.dart';
import 'package:aprendizado_flutter/views/new_service_request_page.dart';
import 'package:aprendizado_flutter/views/tela_acompanhamento_processo.dart';
import 'package:aprendizado_flutter/views/tela_principal_cliente.dart';

void main() {
  testWidgets('AutoDespachante smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const AutoDespachanteApp());

    expect(find.text('AutoDespachante MG'), findsAtLeast(1));
    expect(find.text('Serviços Principais'), findsOneWidget);
    expect(find.text('Escolher Serviço'), findsAtLeast(1));
    expect(find.text('1º Emplacamento Carro — Pessoa Física'), findsOneWidget);
    expect(find.text('1º Emplacamento Moto'), findsOneWidget);
    expect(find.text('1º Emplacamento Carro — Pessoa Jurídica'), findsOneWidget);
    expect(find.text('Transferência de Propriedade'), findsOneWidget);
  });

  testWidgets('Transfer request form fits a phone screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: NewServiceRequestPage(initialServiceId: 'transfer'),
      ),
    );
    await tester.scrollUntilVisible(
      find.text('CPF do comprador'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('CPF do vendedor'), findsOneWidget);
    expect(find.text('CPF do comprador'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Process tracking header fits a phone screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: TelaAcompanhamentoProcesso(
          pedido: OrderModel(
            protocolo: 'OS-20261121-123456',
            servicoTitulo: 'Transferência de Veículo',
            clienteNome: 'Cliente de Teste',
            valor: 250,
            status: 'Aguardando pagamento',
            arquivos: const {},
            etapas: [
              TrackingStep(
                titulo: 'Pagamento',
                descricao: 'Aguardando confirmação.',
                dataHora: 'Pendente',
                concluida: false,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
