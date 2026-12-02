import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aprendizado_flutter/services/mercado_pago_cobranca_service.dart';
import 'package:aprendizado_flutter/services/active_order_storage.dart';
import 'package:aprendizado_flutter/views/tela_acompanhamento_processo.dart';
import 'package:aprendizado_flutter/views/tela_principal_cliente.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  OrderModel createOrder({
    bool pagamentoConfirmado = false,
    bool pagamentoPermitido = true,
    String? status,
    String observacaoPendencia = '',
    String? vistoriaAgendada,
    String servicoTitulo = 'Transferência de veículo',
    List<TrackingStep> etapas = const [],
    Map<String, String>? documentosEmitidos,
  }) {
    return OrderModel(
      protocolo: '123456',
      servicoTitulo: servicoTitulo,
      clienteNome: 'Cliente Teste',
      valor: 380,
      status:
          status ??
          (pagamentoConfirmado ? 'Em andamento' : 'Aguardando Pagamento'),
      pagamentoConfirmado: pagamentoConfirmado,
      pagamentoPermitido: pagamentoPermitido,
      observacaoPendencia: observacaoPendencia,
      vistoriaAgendada: vistoriaAgendada,
      documentosEmitidos: documentosEmitidos,
      arquivos: const {},
      etapas: etapas,
    );
  }

  testWidgets(
    'exibe checkout Mercado Pago para processo com pagamento pendente',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(home: TelaAcompanhamentoProcesso(pedido: createOrder())),
      );

      expect(find.text('Pagamento pendente'), findsOneWidget);
      expect(find.text('Pagar com Mercado Pago'), findsOneWidget);
      expect(find.text('Pagar serviço via Pix'), findsNothing);
      expect(find.text('Pagar no Cartão'), findsNothing);
      expect(find.text('R\$ 380,00'), findsOneWidget);
    },
  );

  testWidgets('oculta checkout para processo pago', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: TelaAcompanhamentoProcesso(
          pedido: createOrder(pagamentoConfirmado: true),
          statusCobrancaStream: Stream.value(
            const StatusCobranca(status: 'APPROVED'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Honorários pagos'), findsOneWidget);
    expect(find.text('Pagar com Mercado Pago'), findsNothing);
  });

  testWidgets('keeps payment confirmed after a later pending gateway status', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: TelaAcompanhamentoProcesso(
          pedido: createOrder(),
          statusCobrancaStream: Stream.fromIterable(const [
            StatusCobranca(status: 'APPROVED'),
            StatusCobranca(status: 'PENDING'),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Honorários pagos'), findsOneWidget);
    expect(find.text('Pagar com Mercado Pago'), findsNothing);
  });

  testWidgets(
    'exibe aviso obrigatório antes da vistoria quando o pagamento ainda não foi confirmado',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TelaAcompanhamentoProcesso(
            pedido: createOrder(
              pagamentoConfirmado: false,
              pagamentoPermitido: true,
            ),
          ),
        ),
      );

      expect(
        find.text(
          'Antes da vistoria, é necessário concluir o pagamento do serviço.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'permite reagendar vistoria reprovada após confirmar resolução das pendências',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          home: TelaAcompanhamentoProcesso(
            pedido: createOrder(
              pagamentoConfirmado: true,
              status: 'Vistoria Reprovada',
              observacaoPendencia: 'Regularizar os pneus do veículo.',
              vistoriaAgendada: '12/Nov/2026 às 10:00',
            ),
            statusCobrancaStream: Stream.value(
              const StatusCobranca(status: 'APPROVED'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vistoria Reprovada'), findsOneWidget);
      expect(find.text('Regularizar os pneus do veículo.'), findsOneWidget);
      expect(find.text('Reagendar Vistoria'), findsOneWidget);

      var reagendarButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Reagendar Vistoria'),
      );
      expect(reagendarButton.onPressed, isNull);

      final confirmacao = find.text('Já resolvi as pendências do veículo');
      await tester.ensureVisible(confirmacao);
      await tester.tap(confirmacao);
      await tester.pumpAndSettle();

      reagendarButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Reagendar Vistoria'),
      );
      expect(reagendarButton.onPressed, isNotNull);
    },
  );

  test('persists payment status with the active order', () async {
    SharedPreferences.setMockInitialValues({});
    final order = createOrder();

    await ActiveOrderStorage.saveActiveOrder(order);
    final restored = await ActiveOrderStorage.getActiveOrder();

    expect(restored?.pagamentoConfirmado, isFalse);
    expect(restored?.valor, order.valor);
  });

  test(
    'keeps Detran before plate installation for first registration',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ActiveOrderStorage.saveActiveOrder(
        createOrder(
          servicoTitulo: '1º Emplacamento (Pessoa Física)',
          etapas: [
            TrackingStep(
              titulo: 'Solicitado',
              descricao: 'Recebido',
              dataHora: 'Recebido',
              concluida: true,
            ),
          ],
        ),
      );

      final restored = await ActiveOrderStorage.getActiveOrder();

      expect(restored?.etapas.map((stage) => stage.titulo).toList(), [
        'Solicitado',
        'Pagamento',
        'Vistoria',
        'DETRAN',
        'Instalação de Placas',
        'CRLV Emitido',
        'Concluído',
      ]);
      expect(restored?.etapas[4].dataHora, 'Aguardando envio ao DETRAN');
      expect(restored?.etapas[4].concluida, isFalse);
    },
  );

  test(
    'marks the Detran stage complete when delivered automatically',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ActiveOrderStorage.saveActiveOrder(
        createOrder(
          servicoTitulo: '1º Emplacamento (Pessoa Física)',
          status: 'Entregue ao DETRAN',
        ),
      );

      final restored = await ActiveOrderStorage.getActiveOrder();
      final detran = restored!.etapas.firstWhere(
        (stage) => stage.titulo == 'DETRAN',
      );

      expect(detran.concluida, isTrue);
      expect(detran.dataHora, 'Entregue às 13h');
    },
  );

  test('recognizes a process already in analysis at Detran', () async {
    SharedPreferences.setMockInitialValues({});
    await ActiveOrderStorage.saveActiveOrder(
      createOrder(
        servicoTitulo: '1º Emplacamento (Pessoa Física)',
        status: 'Em Análise no DETRAN',
      ),
    );

    final restored = await ActiveOrderStorage.getActiveOrder();
    final detran = restored!.etapas.firstWhere(
      (stage) => stage.titulo == 'DETRAN',
    );

    expect(detran.concluida, isTrue);
  });

  test(
    'queues first registration after inspection without waiting for plates',
    () {
      final order = createOrder(
        servicoTitulo: '1º Emplacamento (Pessoa Física)',
        status: 'Aguardando envio automático ao DETRAN',
        etapas: [
          TrackingStep(
            titulo: 'Vistoria',
            descricao: 'Aprovada',
            dataHora: 'Concluída',
            concluida: true,
          ),
          TrackingStep(
            titulo: 'Instalação de Placas',
            descricao: 'Aguardando autorização do DETRAN',
            dataHora: 'Pendente',
            concluida: false,
          ),
        ],
      );

      expect(ActiveOrderStorage.isReadyForDetranAutomation(order), isTrue);
      expect(
        ActiveOrderStorage.isReadyForDetranAutomation(
          createOrder(
            servicoTitulo: '1º Emplacamento (Pessoa Física)',
            etapas: const [],
          ),
        ),
        isFalse,
      );
    },
  );

  test(
    'activates plate scheduling only after the Detran approval is recorded',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ActiveOrderStorage.saveActiveOrder(
        createOrder(
          servicoTitulo: '1º Emplacamento (Pessoa Física)',
          status: 'Entregue ao DETRAN',
          etapas: [
            TrackingStep(
              titulo: 'Vistoria',
              descricao: 'Vistoria aprovada.',
              dataHora: 'Concluída',
              concluida: true,
            ),
            TrackingStep(
              titulo: 'DETRAN',
              descricao: 'Processo entregue ao DETRAN.',
              dataHora: 'Entregue às 13h',
              concluida: true,
            ),
            TrackingStep(
              titulo: 'Instalação de Placas',
              descricao: 'Aprovado pelo DETRAN. O cliente já pode agendar a instalação da placa.',
              dataHora: 'Aguardando agendamento do cliente',
              concluida: false,
              atual: true,
            ),
          ],
        ),
      );

      final restored = await ActiveOrderStorage.getActiveOrder();
      final plateStage = restored!.etapas.firstWhere(
        (stage) => stage.titulo == 'Instalação de Placas',
      );

      expect(plateStage.atual, isTrue);
      expect(plateStage.concluida, isFalse);
      expect(plateStage.descricao, contains('Aprovado pelo DETRAN'));
    },
  );

  test('requires an explicit Detran plate approval stage before enabling scheduling', () {
    final statusOnly = createOrder(
      servicoTitulo: '1º Emplacamento (Pessoa Física)',
      status: 'Aprovado pelo DETRAN - agendar instalação',
      etapas: [
        TrackingStep(
          titulo: 'DETRAN',
          descricao: 'Processo entregue ao DETRAN.',
          dataHora: 'Entregue',
          concluida: true,
        ),
      ],
    );
    final approvedStage = createOrder(
      servicoTitulo: '1º Emplacamento (Pessoa Física)',
      status: 'Aprovado pelo DETRAN - agendar instalação',
      etapas: [
        TrackingStep(
          titulo: 'Instalação de Placas',
          descricao: 'Aprovado pelo DETRAN. Cliente pode agendar.',
          dataHora: 'Aguardando agendamento',
          concluida: false,
        ),
      ],
    );

    expect(
      ActiveOrderStorage.isDetranPlateApprovalRecorded(statusOnly),
      isFalse,
    );
    expect(
      ActiveOrderStorage.isDetranPlateApprovalRecorded(approvedStage),
      isTrue,
    );
  });

  test('does not mark first-registration plates installed just because the process is finalized', () async {
    SharedPreferences.setMockInitialValues({});
    await ActiveOrderStorage.saveActiveOrder(
      createOrder(
        servicoTitulo: '1º Emplacamento (Pessoa Física)',
        status: 'Concluído',
        documentosEmitidos: const {'CRLV-e': 'crlv.pdf'},
        etapas: [
          TrackingStep(
            titulo: 'Instalação de Placas',
            descricao: 'Aprovado pelo DETRAN. Aguardando instalação.',
            dataHora: 'Aguardando',
            concluida: false,
          ),
        ],
      ),
    );

    final restored = await ActiveOrderStorage.getActiveOrder();
    final plateStage = restored!.etapas.firstWhere(
      (stage) => stage.titulo == 'Instalação de Placas',
    );

    expect(plateStage.concluida, isFalse);
  });

  test('keeps CRLV emission separate from process completion', () async {
    SharedPreferences.setMockInitialValues({});
    await ActiveOrderStorage.saveActiveOrder(
      createOrder(
        pagamentoConfirmado: true,
        status: 'CRLV Emitido - Aguardando Conclusão',
        documentosEmitidos: const {'CRLV-e': 'crlv.pdf'},
      ),
    );

    final restored = await ActiveOrderStorage.getActiveOrder();

    expect(restored?.etapas[5].concluida, isTrue);
    expect(restored?.etapas[6].concluida, isFalse);
    expect(restored?.etapas[6].atual, isTrue);
  });

  test(
    'keeps first registration open while the IPVA guide is pending',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ActiveOrderStorage.saveActiveOrder(
        createOrder(
          servicoTitulo: '1º Emplacamento (Pessoa Física)',
          status: 'CRLV Emitido - Guia IPVA pendente',
          documentosEmitidos: const {
            'CRLV-e / Documento Oficial (PDF)': 'crlv.pdf',
          },
        ),
      );

      final restored = await ActiveOrderStorage.getActiveOrder();
      final ipva = restored!.etapas.firstWhere(
        (stage) => stage.titulo == 'Guia de IPVA',
      );
      final completed = restored.etapas.firstWhere(
        (stage) => stage.titulo == 'Concluído',
      );

      expect(ipva.concluida, isFalse);
      expect(ipva.atual, isTrue);
      expect(completed.concluida, isFalse);
    },
  );

  test(
    'marks the IPVA guide sent without auto-completing the process',
    () async {
      SharedPreferences.setMockInitialValues({});
      await ActiveOrderStorage.saveActiveOrder(
        createOrder(
          servicoTitulo: '1º Emplacamento (Pessoa Física)',
          status: 'CRLV Emitido - Aguardando Conclusão',
          documentosEmitidos: const {
            'CRLV-e / Documento Oficial (PDF)': 'crlv.pdf',
            'Guia de IPVA (1º Emplacamento PDF)': 'ipva.pdf',
          },
        ),
      );

      final restored = await ActiveOrderStorage.getActiveOrder();
      final ipva = restored!.etapas.firstWhere(
        (stage) => stage.titulo == 'Guia de IPVA',
      );
      final completed = restored.etapas.firstWhere(
        (stage) => stage.titulo == 'Concluído',
      );

      expect(ipva.concluida, isTrue);
      expect(completed.concluida, isFalse);
    },
  );

  test(
    'confirma pagamento e atualiza status para sincronização do despachante',
    () async {
      SharedPreferences.setMockInitialValues({});
      final initial = createOrder(
        pagamentoConfirmado: false,
        pagamentoPermitido: true,
        status: 'Aguardando Pagamento',
      );
      await ActiveOrderStorage.saveActiveOrder(initial);

      final paidOrder = OrderModel(
        protocolo: initial.protocolo,
        servicoTitulo: initial.servicoTitulo,
        clienteNome: initial.clienteNome,
        telefoneCliente: initial.telefoneCliente,
        valor: initial.valor,
        status: 'Aguardando Agendamento de Vistoria',
        pagamentoConfirmado: true,
        pagamentoPermitido: true,
        observacaoPendencia: 'Pagamento confirmado.',
        arquivos: const {},
        etapas: initial.etapas,
      );
      await ActiveOrderStorage.saveActiveOrder(paidOrder);

      final restored = await ActiveOrderStorage.getActiveOrder();
      expect(restored?.pagamentoConfirmado, isTrue);
      expect(
        restored?.etapas.firstWhere((e) => e.titulo == 'Pagamento').concluida,
        isTrue,
      );
    },
  );
}
