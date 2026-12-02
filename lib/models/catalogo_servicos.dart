class DefinicaoCampoSolicitacao {
  const DefinicaoCampoSolicitacao({
    required this.key,
    required this.label,
    required this.required,
    this.keyboardType,
    this.ocrKey,
  });

  final String key;
  final String label;
  final bool required;
  final String? keyboardType;
  final String? ocrKey;
}

typedef RequestFieldDefinition = DefinicaoCampoSolicitacao;

class DefinicaoServico {
  const DefinicaoServico({
    required this.id,
    required this.title,
    required this.documentTypes,
    required this.fields,
  });

  final String id;
  final String title;
  final List<String> documentTypes;
  final List<DefinicaoCampoSolicitacao> fields;

  Set<String> get requiredDocumentTypes => switch (id) {
    'transfer' => const {
      'ATPV-e / recibo de compra e venda',
      'CNH do Comprador',
    },
    'first_registration' => const {
      'Nota fiscal do veículo',
      'CNH do Proprietário (CPF)',
    },
    '1_emplacamento_moto' => const {
      'Nota Fiscal da Moto (DANFE)',
      'CNH do Proprietário (CPF)',
    },
    _ => const {},
  };

  List<String> missingRequiredDocumentTypes(Set<String> attachedTypes) =>
      requiredDocumentTypes
          .where((documentType) => !attachedTypes.contains(documentType))
          .toList(growable: false);

  Set<String> ocrFieldsFor(String documentType) {
    if (id == 'other') return const {};

    final normalizedDocumentType = documentType.toUpperCase();
    final supported = switch (id) {
      'transfer'
          when normalizedDocumentType.contains('ATPV-E') ||
              normalizedDocumentType.contains('RECIBO') ||
              normalizedDocumentType.contains('CRV') =>
        const {
          'plate',
          'renavam',
          'chassis',
          'sellerName',
          'sellerCpf',
          'buyerName',
          'buyerCpf',
          'saleDate',
        },
      'transfer' => const {'plate', 'renavam', 'chassis'},
      'first_registration' || '1_emplacamento_moto'
          when normalizedDocumentType.contains('NOTA FISCAL') =>
        const {
          'chassis',
          'engineNumber',
          'invoiceNumber',
          'ownerName',
          'ownerCpf',
        },
      'first_registration' || '1_emplacamento_moto' => const {'chassis', 'engineNumber'},
      'crlv' ||
      'crv_copy' ||
      'ipva' ||
      'licensing' ||
      'fines' => const {'plate', 'renavam'},
      _ => const <String>{},
    };

    return fields
        .where((field) => supported.contains(field.key) && field.ocrKey != null)
        .map((field) => field.ocrKey!)
        .toSet();
  }
}

typedef ServiceDefinition = DefinicaoServico;

const catalogoServicos = <DefinicaoServico>[
  DefinicaoServico(
    id: 'transfer',
    title: 'Transferência de propriedade',
    documentTypes: [
      'ATPV-e / recibo de compra e venda',
      'CRLV',
      'CNH do Comprador',
    ],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
      DefinicaoCampoSolicitacao(
        key: 'chassis',
        label: 'Chassi',
        required: false,
        ocrKey: 'chassis',
      ),
      DefinicaoCampoSolicitacao(
        key: 'sellerName',
        label: 'Nome do vendedor',
        required: true,
        ocrKey: 'sellerName',
      ),
      DefinicaoCampoSolicitacao(
        key: 'sellerCpf',
        label: 'CPF do vendedor',
        required: true,
        keyboardType: 'number',
        ocrKey: 'sellerCpf',
      ),
      DefinicaoCampoSolicitacao(
        key: 'buyerName',
        label: 'Nome do comprador',
        required: true,
        ocrKey: 'buyerName',
      ),
      DefinicaoCampoSolicitacao(
        key: 'buyerCpf',
        label: 'CPF do comprador',
        required: true,
        keyboardType: 'number',
        ocrKey: 'buyerCpf',
      ),
      DefinicaoCampoSolicitacao(
        key: 'saleDate',
        label: 'Data da venda',
        required: false,
        ocrKey: 'saleDate',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'first_registration',
    title: '1º emplacamento',
    documentTypes: [
      'Nota fiscal do veículo',
      'CNH do Proprietário (CPF)',
      'CRLV / documento do veículo',
      'Outro documento',
    ],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'chassis',
        label: 'Chassi',
        required: true,
        ocrKey: 'chassis',
      ),
      DefinicaoCampoSolicitacao(
        key: 'engineNumber',
        label: 'Número do motor',
        required: false,
        ocrKey: 'engineNumber',
      ),
      DefinicaoCampoSolicitacao(
        key: 'invoiceNumber',
        label: 'Número da nota fiscal',
        required: false,
        ocrKey: 'invoiceNumber',
      ),
      DefinicaoCampoSolicitacao(
        key: 'ownerName',
        label: 'Nome do proprietário',
        required: true,
        ocrKey: 'ownerName',
      ),
      DefinicaoCampoSolicitacao(
        key: 'ownerCpf',
        label: 'CPF do proprietário',
        required: true,
        keyboardType: 'number',
        ocrKey: 'ownerCpf',
      ),
    ],
  ),
  DefinicaoServico(
    id: '1_emplacamento_moto',
    title: '1º emplacamento moto',
    documentTypes: [
      'Nota Fiscal da Moto (DANFE)',
      'CNH do Proprietário (CPF)',
      'CRLV / documento do veículo',
      'Outro documento',
    ],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'chassis',
        label: 'Chassi',
        required: true,
        ocrKey: 'chassis',
      ),
      DefinicaoCampoSolicitacao(
        key: 'engineNumber',
        label: 'Número do motor',
        required: false,
        ocrKey: 'engineNumber',
      ),
      DefinicaoCampoSolicitacao(
        key: 'invoiceNumber',
        label: 'Número da nota fiscal',
        required: false,
        ocrKey: 'invoiceNumber',
      ),
      DefinicaoCampoSolicitacao(
        key: 'ownerName',
        label: 'Nome do proprietário',
        required: true,
        ocrKey: 'ownerName',
      ),
      DefinicaoCampoSolicitacao(
        key: 'ownerCpf',
        label: 'CPF do proprietário',
        required: true,
        keyboardType: 'number',
        ocrKey: 'ownerCpf',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'crlv',
    title: 'Emissão / impressão do CRLV',
    documentTypes: [
      'CRLV',
      'ATPV-e / recibo de compra e venda',
      'Outro documento',
    ],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'crv_copy',
    title: '2ª via do recibo CRV',
    documentTypes: ['CRLV', 'CRV / ATPV-e', 'Outro documento'],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'ipva',
    title: 'Guia de IPVA',
    documentTypes: ['CRLV', 'Outro documento do veículo'],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'licensing',
    title: 'Guia de licenciamento',
    documentTypes: ['CRLV', 'Outro documento do veículo'],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'fines',
    title: 'Consulta / guia de multas',
    documentTypes: ['CRLV', 'Outro documento do veículo'],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa',
        required: true,
        ocrKey: 'plate',
      ),
      DefinicaoCampoSolicitacao(
        key: 'renavam',
        label: 'RENAVAM',
        required: true,
        ocrKey: 'renavam',
      ),
    ],
  ),
  DefinicaoServico(
    id: 'other',
    title: 'Outro serviço',
    documentTypes: ['CRLV', 'CRV / ATPV-e', 'Nota fiscal', 'Outro documento'],
    fields: [
      DefinicaoCampoSolicitacao(
        key: 'description',
        label: 'Descreva o serviço',
        required: true,
      ),
      DefinicaoCampoSolicitacao(
        key: 'plate',
        label: 'Placa (opcional)',
        required: false,
      ),
    ],
  ),
];

const serviceCatalog = catalogoServicos;

DefinicaoServico servicoPorId(String id) =>
    catalogoServicos.firstWhere((service) => service.id == id);

DefinicaoServico serviceById(String id) => servicoPorId(id);
