import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/solicitacao_servico.dart';
import '../models/services/servico_base.dart';
import '../services/active_order_storage.dart';
import '../services/authentication_flow.dart';
import '../services/document_file_service.dart';
import '../services/service_request_repository.dart';
import '../utils/input_formatters.dart';
import 'login_page.dart';
import 'tela_principal_cliente.dart';

class ServiceUploadScreen extends StatefulWidget {
  final ServicoBase servico;

  const ServiceUploadScreen({super.key, required this.servico});

  @override
  State<ServiceUploadScreen> createState() => _ServiceUploadScreenState();
}

class _UploadedDoc {
  final String label;
  String fileName;
  String filePath;
  bool isPdf;
  Uint8List bytes;

  _UploadedDoc({
    required this.label,
    required this.fileName,
    required this.filePath,
    required this.isPdf,
    required this.bytes,
  });
}

class _ServiceUploadScreenState extends State<ServiceUploadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _telefoneController = TextEditingController();
  final _placaController = TextEditingController();
  final _imagePicker = ImagePicker();

  final Map<String, _UploadedDoc> _documentosAnexados = {};
  final List<String> _documentosAdicionais = [];
  bool _enviando = false;
  bool _compradorCnpj = false;
  String _etapaEnvio = 'Enviando...';

  bool get _permiteCompradorCnpj =>
      widget.servico.id == 'transfer' ||
      widget.servico.id == 'transferencia_veiculo';

  List<String> get _documentosObrigatorios {
    final documents = widget.servico.documentosExigidos;
    if (!_compradorCnpj) return documents;

    return [
      ...documents.where(
        (document) => !document.toLowerCase().contains('cnh do comprador'),
      ),
      'Contrato Social da Empresa',
      'CNH dos Responsáveis',
    ];
  }

  List<String> get _documentosParaExibir => [
    ..._documentosObrigatorios,
    ..._documentosAdicionais,
  ];

  void _adicionarArquivoAdicional() {
    final label = 'Documento adicional ${_documentosAdicionais.length + 1}';
    setState(() => _documentosAdicionais.add(label));
    _mostrarOpcoesUpload(label);
  }

  @override
  void initState() {
    super.initState();
    _carregarDadosUsuario();
  }

  Future<void> _carregarDadosUsuario() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        if (user.displayName != null && user.displayName!.isNotEmpty) {
          _nomeController.text = user.displayName!;
        }
        if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty) {
          _telefoneController.text = user.phoneNumber!;
        }
        final doc = await FirebaseFirestore.instance
            .collection('usuarios')
            .doc(user.uid)
            .get();
        if (doc.exists) {
          final data = doc.data();
          if (data != null) {
            final nome = data['nome']?.toString();
            final telefone = data['telefone']?.toString();
            if (nome != null &&
                nome.isNotEmpty &&
                _nomeController.text.isEmpty) {
              _nomeController.text = nome;
            }
            if (telefone != null &&
                telefone.isNotEmpty &&
                _telefoneController.text.isEmpty) {
              _telefoneController.text = telefone;
            }
          }
        }
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _telefoneController.dispose();
    _placaController.dispose();
    super.dispose();
  }

  Future<void> _selecionarPdf(String docLabel) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isNotEmpty) {
        final file = files.first;
        final effectivePath = file.path ?? file.name;
        if (effectivePath.isNotEmpty) {
          final bytes = await file.readAsBytes();
          setState(() {
            _documentosAnexados[docLabel] = _UploadedDoc(
              label: docLabel,
              fileName: file.name,
              filePath: effectivePath,
              isPdf: true,
              bytes: bytes,
            );
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Arquivo PDF "${file.name}" anexado com sucesso!',
                ),
                backgroundColor: const Color(0xFF10B981),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao selecionar PDF: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _selecionarFoto(String docLabel, ImageSource source) async {
    try {
      final xFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
      );
      if (xFile != null) {
        final bytes = await xFile.readAsBytes();
        setState(() {
          _documentosAnexados[docLabel] = _UploadedDoc(
            label: docLabel,
            fileName: xFile.name,
            filePath: xFile.path,
            isPdf: false,
            bytes: bytes,
          );
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Foto anexada para "$docLabel" com sucesso!'),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao capturar foto: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  void _mostrarOpcoesUpload(String docLabel) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Text(
                  'Anexar: $docLabel',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const Divider(color: Color(0xFF334155)),
              ListTile(
                leading: const Icon(
                  Icons.picture_as_pdf,
                  color: Colors.redAccent,
                ),
                title: const Text(
                  'Selecionar Documento PDF',
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: const Text(
                  'Escolha um arquivo PDF no seu celular/computador',
                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(bottomContext);
                  _selecionarPdf(docLabel);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF60A5FA)),
                title: const Text(
                  'Tirar Foto Agora (Câmera)',
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: const Text(
                  'Tire uma foto nítida do documento',
                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(bottomContext);
                  _selecionarFoto(docLabel, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library,
                  color: Color(0xFF34D399),
                ),
                title: const Text(
                  'Escolher da Galeria',
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: const Text(
                  'Selecione uma imagem já salva',
                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(bottomContext);
                  _selecionarFoto(docLabel, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUploadError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  Future<void> _enviarSolicitacao() async {
    if (!_formKey.currentState!.validate()) return;

    final documentosPendentes = _documentosObrigatorios
        .where((documento) => !_documentosAnexados.containsKey(documento))
        .toList(growable: false);
    if (documentosPendentes.isNotEmpty) {
      _showUploadError('Faltam anexar: ${documentosPendentes.join(', ')}.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      try {
        await ensureAnonymousSession();
      } on FirebaseAuthException catch (error) {
        if (error.code != 'admin-restricted-operation' &&
            error.code != 'operation-not-allowed') {
          _showUploadError(
            'Não foi possível autenticar (${error.code}). Tente novamente.',
          );
          return;
        }
        if (!mounted) return;
        await Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => const LoginPage()));
        if (FirebaseAuth.instance.currentUser == null) return;
      } on StateError catch (error) {
        _showUploadError(error.message);
        return;
      }
    }

    if (FirebaseAuth.instance.currentUser == null) {
      _showUploadError('Entre na sua conta para enviar a solicitação.');
      return;
    }

    setState(() {
      _enviando = true;
      _etapaEnvio = 'Preparando solicitação...';
    });

    try {
      // Gera ID único sem depender do Firestore estar disponível
      final protocoloNum = Firebase.apps.isNotEmpty
          ? FirebaseFirestore.instance
                .collection('solicitacoes_servico')
                .doc()
                .id
          : 'REQ-${DateTime.now().millisecondsSinceEpoch}';
      final clienteNome = _nomeController.text.trim();
      final clienteTelefone = _telefoneController.text.trim();
      final placa = _placaController.text.trim().toUpperCase();
      final serviceFields = <String, String>{
        if (placa.isNotEmpty) 'plate': placa,
        'client': clienteNome,
        'phone': clienteTelefone,
        if (_permiteCompradorCnpj) 'compradorCnpj': _compradorCnpj.toString(),
      };

      final arquivosMap = <String, String>{};
      final arquivosPathsMap = <String, String>{};
      final attachments = <AnexoSolicitacaoServico>[];
      final repository = ServiceRequestRepository();

      final documentosEnviados = <String>[
        ..._documentosObrigatorios,
        ..._documentosAdicionais.where(
          (document) => _documentosAnexados.containsKey(document),
        ),
      ];
      for (final doc in documentosEnviados) {
        final anexado = _documentosAnexados[doc];
        if (anexado != null) {
          final savedPath = await repository.saveAttachment(
            requestId: protocoloNum,
            fileName: anexado.fileName,
            sourcePath: anexado.filePath,
            fileBytes: anexado.bytes,
          );

          arquivosMap[doc] = anexado.fileName;
          arquivosPathsMap[doc] = savedPath;
          attachments.add(
            AnexoSolicitacaoServico(
              tipoDocumento: doc,
              nomeArquivo: anexado.fileName,
              caminhoLocal: savedPath,
            ),
          );
        }
      }

      final pedido = OrderModel(
        protocolo: protocoloNum,
        servicoTitulo: widget.servico.titulo,
        clienteNome: clienteNome,
        telefoneCliente: clienteTelefone,
        valor: widget.servico.valorHonorarios,
        status: 'Aguardando Análise dos Documentos',
        pagamentoConfirmado: false,
        pagamentoPermitido: false,
        observacaoPendencia: 'Solicitação criada! Seus documentos foram recebidos pelo despachante e estão em análise prévia.',
        vistoriaAgendada: null,
        documentosEmitidos: null,
        documentosEmitidosPaths: null,
        arquivos: arquivosMap,
        arquivosPaths: arquivosPathsMap,
        etapas: [
          TrackingStep(
            titulo: 'Solicitado',
            descricao: 'Solicitação e documentos recebidos.',
            dataHora: 'Recebido',
            concluida: true,
            atual: false,
          ),
          TrackingStep(
            titulo: 'Pagamento',
            descricao:
                'Aguardando análise dos documentos e liberação do pagamento.',
            dataHora: 'Pendente',
            concluida: false,
            atual: true,
          ),
          TrackingStep(
            titulo: 'Vistoria',
            descricao: 'Aguardando confirmação do pagamento para agendamento.',
            dataHora: 'Pendente',
            concluida: false,
            atual: false,
          ),
          TrackingStep(
            titulo: 'DETRAN',
            descricao: widget.servico.id.startsWith('1_emplacamento')
                ? 'Aguardando aprovação da vistoria para envio automático ao DETRAN.'
                : 'Aguardando envio do processo ao DETRAN.',
            dataHora: widget.servico.id.startsWith('1_emplacamento')
                ? 'Após aprovação da vistoria'
                : 'Pendente',
            concluida: false,
            atual: false,
          ),
          TrackingStep(
            titulo: 'Instalação de Placas',
            descricao: widget.servico.id.startsWith('1_emplacamento')
                ? 'Aguardando envio ao DETRAN antes da instalação.'
                : 'Após a vistoria, confirmar se haverá troca de placa.',
            dataHora: widget.servico.id.startsWith('1_emplacamento')
                ? 'Aguardando DETRAN'
                : 'A definir após vistoria',
            concluida: false,
            atual: false,
          ),
          TrackingStep(
            titulo: 'CRLV Emitido',
            descricao: 'Aguardando emissão do documento do veículo.',
            dataHora: 'Pendente',
            concluida: false,
            atual: false,
          ),
          TrackingStep(
            titulo: 'Concluído',
            descricao: 'Processo ainda em andamento.',
            dataHora: 'Pendente',
            concluida: false,
            atual: false,
          ),
        ],
      );

      await repository.save(
        SolicitacaoServico(
          id: protocoloNum,
          idServico: widget.servico.id,
          nomeServico: widget.servico.titulo,
          nomeCliente: clienteNome,
          telefoneCliente: clienteTelefone,
          criadoEm: DateTime.now(),
          campos: serviceFields,
          anexos: attachments,
        ),
        requireFirestoreSync: true,
        firestoreFields: {
          'servicoTitulo': pedido.servicoTitulo,
          'valor': pedido.valor,
          'clienteNome': pedido.clienteNome,
          'nomeCliente': pedido.clienteNome,
          'customerName': pedido.clienteNome,
          'telefoneCliente': pedido.telefoneCliente,
          'customerPhone': pedido.telefoneCliente,
          'status': pedido.status,
          'pagamentoPermitido': pedido.pagamentoPermitido,
          'pagamentoConfirmado': pedido.pagamentoConfirmado,
          'observacaoPendencia': pedido.observacaoPendencia,
          'vistoriaAgendada': pedido.vistoriaAgendada,
          'placaAgendada': pedido.placaAgendada,
          'etapas': pedido.etapas
              .map(
                (etapa) => {
                  'titulo': etapa.titulo,
                  'descricao': etapa.descricao,
                  'dataHora': etapa.dataHora,
                  'concluida': etapa.concluida,
                  'atual': etapa.atual,
                },
              )
              .toList(),
          'detranAutomationReady': false,
        },
        onProgress: (message) {
          if (mounted) setState(() => _etapaEnvio = message);
        },
      );
      await ActiveOrderStorage.saveActiveOrder(pedido, syncFirestore: false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Serviço OS-$protocoloNum iniciado com sucesso!'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
        Navigator.pop(context, pedido);
      }
    } on StateError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao enviar solicitação: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _enviando = false;
          _etapaEnvio = 'Enviando...';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final valorStr = widget.servico.valorHonorarios
        .toStringAsFixed(2)
        .replaceAll('.', ',');

    return PopScope(
      canPop: !_enviando,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _enviando) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Aguarde: os arquivos estão sendo enviados.'),
              backgroundColor: Color(0xFFF59E0B),
            ),
          );
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF020617),
        appBar: AppBar(
          title: Text(
            widget.servico.titulo,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          automaticallyImplyLeading: !_enviando,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // CARD CABEÇALHO SERVIÇO
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            widget.servico.icone,
                            color: const Color(0xFF60A5FA),
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.servico.titulo,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  widget.servico.subtitulo,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFFFFFFF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF020617).withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Honorários Despachante + Taxas:',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFFCBD5E1),
                              ),
                            ),
                            Text(
                              'R\$ $valorStr',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF34D399),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.servico.orientacoes,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFFFFFFF),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // DADOS DO CLIENTE
                const Text(
                  '1. Seus Dados',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nomeController,
                  enabled: !_enviando,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Nome Completo *',
                    labelStyle: TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: Color(0xFF0F172A),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(
                      Icons.person,
                      color: Color(0xFF60A5FA),
                      size: 18,
                    ),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? 'Informe seu nome'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _telefoneController,
                  enabled: !_enviando,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    BrazilianPhoneFormatter(),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Telefone WhatsApp *',
                    labelStyle: TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: Color(0xFF0F172A),
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(
                      Icons.phone,
                      color: Color(0xFF60A5FA),
                      size: 18,
                    ),
                  ),
                  validator: (val) {
                    final digits = val?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
                    if (digits.isEmpty) return 'Informe seu WhatsApp';
                    if (digits.length < 10 || digits.length > 11) {
                      return 'Informe um telefone válido com DDD';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                if (!widget.servico.id.startsWith('1_emplacamento') &&
                    widget.servico.id != 'first_registration') ...[
                  TextFormField(
                    controller: _placaController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [BrazilianPlateFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Placa do Veículo (Opcional)',
                      labelStyle: TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: Color(0xFF0F172A),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(
                        Icons.credit_card,
                        color: Color(0xFF60A5FA),
                        size: 18,
                      ),
                    ),
                    validator: (value) {
                      final plate = value?.trim().toUpperCase() ?? '';
                      if (plate.isEmpty) return null;
                      final isValid =
                          RegExp(r'^[A-Z]{3}-?[0-9]{4}$').hasMatch(plate) ||
                          RegExp(r'^[A-Z]{3}[0-9][A-Z][0-9]{2}$')
                              .hasMatch(plate);
                      return isValid ? null : 'Informe uma placa válida';
                    },
                  ),
                  const SizedBox(height: 10),
                ],

                if (_permiteCompradorCnpj) ...[
                  CheckboxListTile(
                    value: _compradorCnpj,
                    onChanged: _enviando
                        ? null
                        : (value) {
                            setState(() {
                              _compradorCnpj = value ?? false;
                              if (!_compradorCnpj) {
                                _documentosAnexados.remove(
                                  'Contrato Social da Empresa',
                                );
                                _documentosAnexados.remove(
                                  'CNH dos Responsáveis',
                                );
                              }
                            });
                          },
                    title: const Text(
                      'O comprador é pessoa jurídica (CNPJ)',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Ative para anexar o contrato social e as CNHs dos responsáveis.',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 11),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: const Color(0xFF2563EB),
                  ),
                  if (_compradorCnpj)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Se houver mais de um responsável, reúna as CNHs em um único PDF ou anexe os arquivos extras abaixo.',
                        style: TextStyle(
                          color: Color(0xFFCBD5E1),
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],

                // DOCUMENTOS OBRIGATÓRIOS E ARQUIVOS ADICIONAIS
                const Text(
                  '2. Anexar Documentos (PDF ou Foto)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Envie os arquivos reais do seu celular/computador. Você poderá abrir o arquivo real a qualquer momento.',
                  style: TextStyle(fontSize: 12, color: Color(0xFFB6C7DF)),
                ),
                const SizedBox(height: 12),

                ..._documentosParaExibir.map((docLabel) {
                  final docAnexado = _documentosAnexados[docLabel];
                  final anexado = docAnexado != null;
                  final obrigatorio = _documentosObrigatorios.contains(
                    docLabel,
                  );

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: anexado
                            ? const Color(0xFF10B981)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              anexado
                                  ? (docAnexado.isPdf
                                        ? Icons.picture_as_pdf
                                        : Icons.image)
                                  : Icons.upload_file,
                              color: anexado
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFF60A5FA),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '$docLabel${obrigatorio ? " *" : " (opcional)"}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (anexado)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'Anexado',
                                  style: TextStyle(
                                    color: Color(0xFF34D399),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (anexado) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Arquivo: ${docAnexado.fileName}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFCBD5E1),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              ElevatedButton.icon(
                                onPressed: _enviando
                                    ? null
                                    : () => DocumentFileService.openRealFile(
                                        context,
                                        fileName: docAnexado.fileName,
                                        filePath: docAnexado.filePath,
                                        docTitle: docLabel,
                                      ),
                                icon: const Icon(Icons.open_in_new, size: 14),
                                label: const Text('Abrir Arquivo Real'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: _enviando
                                    ? null
                                    : () => _mostrarOpcoesUpload(docLabel),
                                icon: const Icon(
                                  Icons.sync,
                                  size: 14,
                                  color: Color(0xFFCBD5E1),
                                ),
                                label: const Text(
                                  'Alterar',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFCBD5E1),
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: Color(0xFF334155),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ] else ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _enviando
                                  ? null
                                  : () => _mostrarOpcoesUpload(docLabel),
                              icon: const Icon(
                                Icons.add,
                                size: 16,
                                color: Color(0xFF60A5FA),
                              ),
                              label: const Text(
                                'Anexar Arquivo (PDF ou Foto)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF60A5FA),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: Color(0xFF2563EB),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _enviando ? null : _adicionarArquivoAdicional,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Adicionar arquivo adicional'),
                ),

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _enviando ? null : _enviarSolicitacao,
                    icon: _enviando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle, size: 20),
                    label: Text(
                      _enviando ? _etapaEnvio : 'Confirmar e Enviar Pedido',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF047857),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
