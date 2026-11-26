import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../models/catalogo_servicos.dart';
import '../models/solicitacao_servico.dart';
import '../services/authentication_flow.dart';
import '../services/ocr_service.dart';
import '../services/service_request_repository.dart';
import '../utils/input_formatters.dart';
import 'login_page.dart';

class NewServiceRequestPage extends StatefulWidget {
  const NewServiceRequestPage({super.key, this.initialServiceId});

  final String? initialServiceId;

  @override
  State<NewServiceRequestPage> createState() => _NewServiceRequestPageState();
}

class _NewServiceRequestPageState extends State<NewServiceRequestPage> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _ocrService = OcrService();
  final _repository = ServiceRequestRepository();
  final _customerName = TextEditingController();
  final _customerPhone = TextEditingController();
  final List<AnexoSolicitacaoServico> _attachments = [];
  final String _requestId = DateTime.now().microsecondsSinceEpoch.toString();
  late DefinicaoServico _service;
  late Map<String, TextEditingController> _fieldControllers;
  String _documentType = '';
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _service = catalogoServicos.firstWhere(
      (service) => service.id == widget.initialServiceId,
      orElse: () => catalogoServicos.first,
    );
    _documentType = _service.documentTypes.first;
    _createFieldControllers();
    _carregarDadosUsuario();
  }

  Future<void> _carregarDadosUsuario() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        if (user.displayName != null && user.displayName!.isNotEmpty) {
          _customerName.text = user.displayName!;
        }
        if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty) {
          _customerPhone.text = user.phoneNumber!;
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
            if (nome != null && nome.isNotEmpty && _customerName.text.isEmpty) {
              _customerName.text = nome;
            }
            if (telefone != null &&
                telefone.isNotEmpty &&
                _customerPhone.text.isEmpty) {
              _customerPhone.text = telefone;
            }
          }
        }
        if (mounted) setState(() {});
      }
    } catch (_) {}
  }

  void _createFieldControllers() {
    _fieldControllers = {
      for (final field in _service.fields) field.key: TextEditingController(),
    };
  }

  void _changeService(String? id) {
    if (id == null || id == _service.id) return;
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    setState(() {
      _service = servicoPorId(id);
      _documentType = _service.documentTypes.first;
      _fieldControllers = {};
      _createFieldControllers();
    });
  }

  Future<void> _addDocument(ImageSource source) async {
    setState(() => _isBusy = true);
    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 2400,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();

      final path = await _repository.saveAttachment(
        requestId: _requestId,
        fileName: image.name,
        sourcePath: image.path,
        fileBytes: bytes,
      );
      final attachment = AnexoSolicitacaoServico(
        tipoDocumento: _documentType,
        nomeArquivo: image.name,
        caminhoLocal: path,
      );
      setState(() => _attachments.add(attachment));

      final allowedFields = _service.ocrFieldsFor(_documentType);
      if (allowedFields.isNotEmpty) {
        final recognized = await _ocrService.recognizeNeededFields(
          image,
          allowedFields,
        );
        for (final entry in recognized.entries) {
          final controller = _fieldControllers[entry.key];
          if (controller != null && entry.value.isNotEmpty) {
            controller.text = entry.value;
          }
        }
        if (mounted) {
          final message = recognized.isEmpty
              ? 'Documento anexado. Confira e preencha os dados manualmente.'
              : '${recognized.length} dado(s) identificado(s). Confira antes de continuar.';
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(message)));
        }
      }
    } on PlatformException catch (error) {
      if (mounted) {
        _showError(
          'Não foi possível acessar a imagem: ${error.message ?? error.code}.',
        );
      }
    } on UnsupportedError catch (error) {
      if (mounted) {
        _showError(error.message ?? 'OCR indisponível neste dispositivo.');
      }
    } on FileSystemException catch (error) {
      if (mounted) {
        _showError('Não foi possível guardar o documento: ${error.message}.');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _addPdf() async {
    setState(() => _isBusy = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isEmpty || !mounted) return;

      final file = files.single;
      final sourcePath = file.path ?? file.name;
      final bytes = await file.readAsBytes();

      final path = await _repository.saveAttachment(
        requestId: _requestId,
        fileName: file.name,
        sourcePath: sourcePath,
        fileBytes: bytes,
      );
      setState(() {
        _attachments.add(
          AnexoSolicitacaoServico(
            tipoDocumento: _documentType,
            nomeArquivo: file.name,
            caminhoLocal: path,
          ),
        );
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF anexado com sucesso.')),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        _showError(
          'Não foi possível selecionar o PDF: ${error.message ?? error.code}.',
        );
      }
    } on FileSystemException catch (error) {
      if (mounted) {
        _showError('Não foi possível guardar o PDF: ${error.message}.');
      }
    } on StateError catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _removeAttachment(int index) async {
    final attachment = _attachments[index];
    setState(() => _isBusy = true);
    try {
      await _repository.deleteAttachment(attachment);
      if (mounted) setState(() => _attachments.removeAt(index));
    } on FileSystemException catch (error) {
      if (mounted) {
        _showError('Não foi possível remover o arquivo: ${error.message}.');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _chooseImageSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Tirar foto'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null && mounted) await _addDocument(source);
  }

  Future<void> _reviewAndSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (FirebaseAuth.instance.currentUser == null) {
      try {
        await ensureAnonymousSession();
      } on FirebaseAuthException catch (error) {
        if (error.code != 'admin-restricted-operation' &&
            error.code != 'operation-not-allowed') {
          _showError('Não foi possível autenticar (${error.code}).');
          return;
        }
        if (!mounted) return;
        await Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => const LoginPage()));
        if (!mounted) return;
      } on StateError catch (error) {
        _showError(error.message);
        return;
      }
    }

    if (FirebaseAuth.instance.currentUser == null) {
      _showError('Entre na sua conta para salvar a solicitação no Firebase.');
      return;
    }

    if (_attachments.isEmpty) {
      _showError('Anexe ao menos um documento para enviar a solicitação.');
      return;
    }
    final missingDocuments = _service.missingRequiredDocumentTypes(
      _attachments.map((attachment) => attachment.tipoDocumento).toSet(),
    );
    if (missingDocuments.isNotEmpty) {
      _showError('Faltam anexar: ${missingDocuments.join(', ')}.');
      return;
    }

    if (!mounted) return;
    final fields = <String, String>{
      for (final field in _service.fields)
        if (_fieldControllers[field.key]!.text.trim().isNotEmpty)
          field.key: _fieldControllers[field.key]!.text.trim(),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Revise a solicitação'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Serviço: ${_service.title}'),
                const SizedBox(height: 8),
                Text('Cliente: ${_customerName.text.trim()}'),
                Text('Telefone: ${_customerPhone.text.trim()}'),
                const Divider(),
                ..._service.fields
                    .where((field) => fields.containsKey(field.key))
                    .map(
                      (field) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('${field.label}: ${fields[field.key]}'),
                      ),
                    ),
                const Divider(),
                Text('Documentos anexados: ${_attachments.length}'),
                ..._attachments.map((item) => Text('• ${item.documentType}')),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Voltar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await _repository.save(
        SolicitacaoServico(
          id: _requestId,
          idServico: _service.id,
          nomeServico: _service.title,
          nomeCliente: _customerName.text.trim(),
          telefoneCliente: _customerPhone.text.trim(),
          criadoEm: DateTime.now(),
          campos: fields,
          anexos: List.unmodifiable(_attachments),
        ),
        requireFirestoreSync: true,
      );
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (error) {
      _showError(error.message);
    } on FileSystemException catch (error) {
      _showError('Erro ao salvar os arquivos: ${error.message}.');
    } on PlatformException catch (error) {
      _showError('Erro ao salvar localmente: ${error.message ?? error.code}.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String? _validateField(DefinicaoCampoSolicitacao field, String? value) {
    final text = value?.trim() ?? '';
    if (field.required && text.isEmpty) return 'Campo obrigatório';
    if ((field.key == 'plate' || field.key == 'placa') && text.isNotEmpty) {
      final plate = text.toUpperCase();
      final isValid =
          RegExp(r'^[A-Z]{3}-?[0-9]{4}$').hasMatch(plate) ||
          RegExp(r'^[A-Z]{3}[0-9][A-Z][0-9]{2}$').hasMatch(plate);
      if (!isValid) return 'Informe uma placa válida';
    }
    if ((field.key == 'buyerCpf' ||
            field.key == 'sellerCpf' ||
            field.key == 'ownerCpf') &&
        text.isNotEmpty &&
        text.replaceAll(RegExp(r'\D'), '').length != 11) {
      return 'Informe um CPF com 11 dígitos';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10 || digits.length > 11) {
      return 'Informe um telefone com DDD';
    }
    return null;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red.shade800),
    );
  }

  @override
  void dispose() {
    _customerName.dispose();
    _customerPhone.dispose();
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nova solicitação')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Escolha o serviço e envie fotos ou PDFs legíveis. O OCR retorna apenas os campos necessários e você confere tudo antes de salvar. Este checklist é inicial e deve ser validado com as exigências vigentes do Detran-MG.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _service.id,
              decoration: const InputDecoration(
                labelText: 'Serviço',
                border: OutlineInputBorder(),
              ),
              items: catalogoServicos
                  .map(
                    (service) => DropdownMenuItem(
                      value: service.id,
                      child: Text(service.title),
                    ),
                  )
                  .toList(),
              onChanged: _isBusy || _attachments.isNotEmpty
                  ? null
                  : _changeService,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _customerName,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Seu nome',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value?.trim().isNotEmpty ?? false)
                  ? null
                  : 'Informe seu nome',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _customerPhone,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                BrazilianPhoneFormatter(),
              ],
              decoration: const InputDecoration(
                labelText: 'Telefone com DDD',
                border: OutlineInputBorder(),
              ),
              validator: _validatePhone,
            ),
            const SizedBox(height: 16),
            ..._service.fields.map(
              (field) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  controller: _fieldControllers[field.key],
                  textCapitalization:
                      field.key == 'plate' || field.key == 'placa'
                      ? TextCapitalization.characters
                      : field.keyboardType == 'number'
                      ? TextCapitalization.none
                      : TextCapitalization.words,
                  inputFormatters: field.key == 'plate' || field.key == 'placa'
                      ? [BrazilianPlateFormatter()]
                      : const [],
                  keyboardType: field.keyboardType == 'number'
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: field.label,
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) => _validateField(field, value),
                ),
              ),
            ),
            const SizedBox(height: 4),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _documentType,
              decoration: const InputDecoration(
                labelText: 'Tipo do documento que vai anexar',
                border: OutlineInputBorder(),
              ),
              items: _service.documentTypes
                  .map(
                    (type) => DropdownMenuItem(value: type, child: Text(type)),
                  )
                  .toList(),
              onChanged: _isBusy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _documentType = value);
                    },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : _chooseImageSource,
              icon: const Icon(Icons.add_a_photo),
              label: Text(
                _isBusy
                    ? 'Processando documento...'
                    : 'Anexar foto do documento',
              ),
            ),
            OutlinedButton.icon(
              onPressed: _isBusy ? null : _addPdf,
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Anexar arquivo PDF'),
            ),
            if (_isBusy) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
            if (_attachments.isNotEmpty) ...[
              const SizedBox(height: 12),
              ..._attachments.asMap().entries.map(
                (entry) => Card(
                  color: const Color(0xFF0F172A),
                  child: ListTile(
                    leading: SizedBox(
                      width: 48,
                      height: 48,
                      child: entry.value.fileName.toLowerCase().endsWith('.pdf')
                          ? const Icon(Icons.picture_as_pdf, color: Colors.red)
                          : Image.file(
                              File(entry.value.localPath),
                              fit: BoxFit.cover,
                            ),
                    ),
                    title: Text(entry.value.documentType),
                    subtitle: Text(
                      entry.value.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: 'Remover',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _isBusy
                          ? null
                          : () => _removeAttachment(entry.key),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Teste local: os dados e documentos ficam salvos apenas neste aparelho. A integração Firebase será necessária para receber solicitações em outro dispositivo.',
              style: TextStyle(color: Colors.amber, fontSize: 12),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isBusy ? null : _reviewAndSave,
              icon: const Icon(Icons.send),
              label: const Text('Revisar e enviar'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
