import 'package:flutter/material.dart';

import '../models/services/servico_base.dart';
import '../services/service_catalog_repository.dart';

class AdminServicosPage extends StatefulWidget {
  const AdminServicosPage({super.key});

  @override
  State<AdminServicosPage> createState() => _AdminServicosPageState();
}

class _AdminServicosPageState extends State<AdminServicosPage> {
  final _repository = ServiceCatalogRepository();
  late final Stream<List<ServicoBase>> _servicesStream;

  @override
  void initState() {
    super.initState();
    _servicesStream = _repository.streamAll();
  }

  Future<void> _editService([ServicoBase? service]) async {
    final titleController = TextEditingController(text: service?.titulo ?? '');
    final subtitleController = TextEditingController(
      text: service?.subtitulo ?? '',
    );
    final priceController = TextEditingController(
      text:
          service?.valorHonorarios.toStringAsFixed(2).replaceAll('.', ',') ??
          '',
    );
    final instructionsController = TextEditingController(
      text: service?.orientacoes ?? '',
    );
    final documentsController = TextEditingController(
      text: service?.documentosExigidos.join('\n') ?? '',
    );
    var isCnpj = service?.isCnpj ?? false;
    var saving = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF0F172A),
            title: Text(
              service == null ? 'Adicionar serviço' : 'Editar serviço',
              style: const TextStyle(color: Colors.white),
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _input(titleController, 'Nome do serviço'),
                    const SizedBox(height: 12),
                    _input(subtitleController, 'Resumo', maxLines: 2),
                    const SizedBox(height: 12),
                    _input(
                      priceController,
                      'Valor dos honorários (R\$)',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _input(
                      instructionsController,
                      'Orientações ao cliente',
                      maxLines: 4,
                    ),
                    const SizedBox(height: 12),
                    _input(
                      documentsController,
                      'Documentos exigidos (um por linha)',
                      maxLines: 5,
                    ),
                    CheckboxListTile(
                      value: isCnpj,
                      onChanged: saving
                          ? null
                          : (value) =>
                                setDialogState(() => isCnpj = value ?? false),
                      title: const Text(
                        'Serviço para pessoa jurídica (CNPJ)',
                        style: TextStyle(color: Colors.white),
                      ),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        final title = titleController.text.trim();
                        final rawPrice = priceController.text.trim();
                        final normalizedPrice = rawPrice.contains(',')
                            ? rawPrice.replaceAll('.', '').replaceAll(',', '.')
                            : rawPrice;
                        final price = double.tryParse(normalizedPrice);
                        final documents = documentsController.text
                            .split('\n')
                            .map((document) => document.trim())
                            .where((document) => document.isNotEmpty)
                            .toSet()
                            .toList();
                        if (title.isEmpty || price == null || price < 0) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Informe o nome e um valor válido para o serviço.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (documents.isEmpty) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Informe pelo menos um documento exigido.',
                              ),
                            ),
                          );
                          return;
                        }

                        setDialogState(() => saving = true);
                        try {
                          await _repository.save(
                            id: service?.id,
                            titulo: title,
                            subtitulo: subtitleController.text,
                            valorHonorarios: price,
                            orientacoes: instructionsController.text,
                            documentosExigidos: documents,
                            isCnpj: isCnpj,
                          );
                          if (!dialogContext.mounted) return;
                          Navigator.pop(dialogContext);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  service == null
                                      ? 'Serviço adicionado.'
                                      : 'Serviço atualizado.',
                                ),
                                backgroundColor: const Color(0xFF10B981),
                              ),
                            );
                          }
                        } catch (error) {
                          setDialogState(() => saving = false);
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Não foi possível salvar o serviço: $error',
                                ),
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                            );
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Salvar'),
              ),
            ],
          ),
        ),
      );
    } finally {
      titleController.dispose();
      subtitleController.dispose();
      priceController.dispose();
      instructionsController.dispose();
      documentsController.dispose();
    }
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFFCBD5E1)),
        border: const OutlineInputBorder(),
      ),
    );
  }

  Future<void> _setServiceActive(ServicoBase service, bool active) async {
    try {
      await _repository.setActive(service.id, active);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            active
                ? 'Serviço ativado no catálogo.'
                : 'Serviço removido do catálogo de clientes.',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível atualizar o serviço: $error'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        title: const Text('Gerenciar Serviços'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _editService,
        icon: const Icon(Icons.add),
        label: const Text('Adicionar serviço'),
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<ServicoBase>>(
        stream: _servicesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Erro ao carregar serviços: ${snapshot.error}',
                  style: const TextStyle(color: Color(0xFFFCA5A5)),
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final services = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const Text(
                'Edite nome, preço, orientações e documentos. Remover desativa o serviço para novos pedidos, mantendo os processos existentes.',
                style: TextStyle(color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 12),
              for (final service in services)
                Card(
                  color: const Color(0xFF0F172A),
                  child: ListTile(
                    title: Text(
                      service.titulo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      '${service.ativo ? "Ativo" : "Removido"} · R\$ ${service.valorHonorarios.toStringAsFixed(2).replaceAll(".", ",")} · ${service.documentosExigidos.length} documento(s)',
                      style: TextStyle(
                        color: service.ativo
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFFFCA5A5),
                      ),
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: 'Editar',
                          onPressed: () => _editService(service),
                          icon: const Icon(
                            Icons.edit_outlined,
                            color: Color(0xFF60A5FA),
                          ),
                        ),
                        IconButton(
                          tooltip: service.ativo ? 'Remover' : 'Ativar',
                          onPressed: () =>
                              _setServiceActive(service, !service.ativo),
                          icon: Icon(
                            service.ativo
                                ? Icons.remove_circle_outline
                                : Icons.restore,
                            color: service.ativo
                                ? const Color(0xFFF87171)
                                : const Color(0xFF34D399),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
