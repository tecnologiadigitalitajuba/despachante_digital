import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/active_order_storage.dart';
import '../services/client_notification_service.dart';
import '../services/document_file_service.dart';
import 'tela_portal_cliente.dart';
import 'tela_acompanhamento_processo.dart';

void main() {
  runApp(const DespachanteAppPreview());
}

class DespachanteAppPreview extends StatelessWidget {
  const DespachanteAppPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Despachante Automotivo - Prévia',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFF020617),
        useMaterial3: true,
      ),
      home: const ClientHomeScreen(),
    );
  }
}

bool _safeFileExists(String? path) {
  if (kIsWeb || path == null || path.isEmpty) return false;
  try {
    return File(path).existsSync();
  } catch (_) {
    return false;
  }
}

/// Função global para abrir o arquivo real no aplicativo/leitor de PDF/imagem padrão do sistema
Future<void> abrirArquivoRealNoSistema(
  BuildContext context,
  String? filePath, {
  String? docTitle,
  String? fileName,
  String? protocol,
}) async {
  await DocumentFileService.openRealFile(
    context,
    fileName: fileName ?? 'Documento.pdf',
    filePath: filePath,
    docTitle: docTitle,
    protocol: protocol,
  );
}

/// Função global para visualizar e conferir arquivos/imagens anexados na tela
void visualizarArquivoDialog(
  BuildContext context,
  String docTitle,
  String fileName, {
  String? filePath,
  String? type,
  String? protocol,
}) async {
  late final String resolvedPath;
  try {
    resolvedPath = await DocumentFileService.ensureRealFile(
      fileName: fileName,
      docTitle: docTitle,
      existingPath: filePath,
      protocol: protocol,
    );
  } catch (error, stackTrace) {
    debugPrint('Erro ao carregar o anexo "$fileName": $error');
    debugPrintStack(stackTrace: stackTrace);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível carregar "$fileName": $error'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
    return;
  }

  if (!context.mounted) return;

  final isPdf =
      fileName.toLowerCase().endsWith('.pdf') ||
      fileName.toLowerCase().endsWith('.doc') ||
      fileName.toLowerCase().endsWith('.docx');

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF1E293B)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isPdf ? Icons.picture_as_pdf : Icons.image,
              color: isPdf ? Colors.redAccent : const Color(0xFF60A5FA),
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  docTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  fileName,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isPdf) ...[
                const Text(
                  'Visualização da Imagem:',
                  style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 320,
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 5.0,
                      child: kIsWeb || resolvedPath.startsWith('data:')
                          ? Image.network(
                              resolvedPath,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Center(
                                    child: Text(
                                      'Não foi possível carregar a imagem.',
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                  ),
                            )
                          : Image.file(File(resolvedPath), fit: BoxFit.contain),
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF020617),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf,
                        color: Colors.redAccent,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        fileName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Arquivo PDF pronto para visualização no sistema.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF94A3B8),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () {
                          abrirArquivoRealNoSistema(
                            dialogContext,
                            resolvedPath,
                            docTitle: docTitle,
                            fileName: fileName,
                            protocol: protocol,
                          );
                        },
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: const Text('Abrir Arquivo Real no Leitor'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton.icon(
          onPressed: () {
            abrirArquivoRealNoSistema(
              dialogContext,
              resolvedPath,
              docTitle: docTitle,
              fileName: fileName,
              protocol: protocol,
            );
          },
          icon: const Icon(Icons.open_in_new, size: 14),
          label: const Text('Abrir Arquivo Real no Sistema'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (!isPdf)
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _abrirDocumentoTelaCheia(
                context,
                docTitle,
                fileName,
                filePath: resolvedPath,
                isPdf: false,
                protocol: protocol,
              );
            },
            icon: const Icon(
              Icons.fullscreen,
              size: 16,
              color: Color(0xFF60A5FA),
            ),
            label: const Text(
              'Tela Cheia',
              style: TextStyle(color: Color(0xFF60A5FA)),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text(
            'Fechar',
            style: TextStyle(color: Color(0xFF94A3B8)),
          ),
        ),
      ],
    ),
  );
}

void _abrirDocumentoTelaCheia(
  BuildContext context,
  String docTitle,
  String fileName, {
  String? filePath,
  bool isPdf = false,
  String? protocol,
}) {
  showDialog(
    context: context,
    builder: (context) => Dialog.fullscreen(
      backgroundColor: const Color(0xFF020617),
      child: Scaffold(
        backgroundColor: const Color(0xFF020617),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                docTitle,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                fileName,
                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.open_in_new, color: Color(0xFF60A5FA)),
              tooltip: 'Abrir no leitor externo do sistema',
              onPressed: () => abrirArquivoRealNoSistema(
                context,
                filePath,
                docTitle: docTitle,
                fileName: fileName,
                protocol: protocol,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 6.0,
              child: isPdf
                  ? _buildPdfPaperView(
                      context: context,
                      docTitle: docTitle,
                      fileName: fileName,
                      filePath: filePath,
                    )
                  : kIsWeb && filePath?.startsWith('data:') == true
                  ? Image.network(filePath!, fit: BoxFit.contain)
                  : _safeFileExists(filePath)
                  ? Image.file(File(filePath!), fit: BoxFit.contain)
                  : const Text(
                      'Não foi possível carregar a imagem deste documento.',
                      style: TextStyle(color: Colors.white70),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildPdfPaperView({
  required BuildContext context,
  required String docTitle,
  required String fileName,
  String? filePath,
  String? protocol,
}) {
  return Container(
    width: 480,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [
        BoxShadow(color: Colors.black45, blurRadius: 16, offset: Offset(0, 6)),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // DETRAN / OFFICIAL HEADER BANNER
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E3A8A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.directions_car,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ESTADO DE MINAS GERAIS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                    Text(
                      'DETRAN-MG • DOCUMENTO DIGITAL',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.redAccent),
              ),
              child: const Row(
                children: [
                  Icon(Icons.picture_as_pdf, color: Colors.redAccent, size: 14),
                  SizedBox(width: 4),
                  Text(
                    'PDF OFICIAL',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Divider(color: Color(0xFFCBD5E1), height: 28),

        // DOCUMENT TITLE
        Center(
          child: Text(
            docTitle.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
              letterSpacing: 0.8,
            ),
          ),
        ),
        const SizedBox(height: 12),

        // DOCUMENT METADATA BOX
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Arquivo: $fileName',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Formato: PDF / Documento Eletrônico Válido',
                style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
              if (filePath != null && filePath.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Local: $filePath',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF94A3B8),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 18),

        // QR CODE & AUTHENTICATION STAMP
        Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.qr_code_2, size: 36, color: Color(0xFF0F172A)),
                  Text(
                    'QR CODE',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Autenticidade Digital Garantida',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Este documento foi emitido e assinado digitalmente pelo despachante via DETRAN-MG.',
                    style: TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green[50],
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.green),
                    ),
                    child: const Text(
                      'Status: Ativo & Válido em Todo o Território Nacional',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => abrirArquivoRealNoSistema(
              context,
              filePath,
              docTitle: docTitle,
              fileName: fileName,
              protocol: protocol,
            ),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Abrir Arquivo Real no Leitor do Sistema'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),

        const SizedBox(height: 18),
        const Divider(color: Color(0xFFCBD5E1), height: 1),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Documento gerado eletronicamente • AutoDespachante MG',
            style: TextStyle(fontSize: 9, color: Color(0xFF94A3B8)),
          ),
        ),
      ],
    ),
  );
}

/// Modelo de Etapa do Rastreio
class TrackingStep {
  final String titulo;
  final String descricao;
  final String dataHora;
  final bool concluida;
  final bool atual;

  TrackingStep({
    required this.titulo,
    required this.descricao,
    required this.dataHora,
    required this.concluida,
    this.atual = false,
  });
}

/// Modelo de Item Anexado
class AttachedFileItem {
  final String label;
  final String fileName;
  final String? filePath;
  final String type; // 'camera', 'gallery', 'pdf'
  final bool isCustom;

  AttachedFileItem({
    required this.label,
    required this.fileName,
    this.filePath,
    required this.type,
    this.isCustom = false,
  });
}

/// Modelo de Pedido do Cliente
class OrderModel {
  final String protocolo;
  final String servicoTitulo;
  final String clienteNome;
  final String telefoneCliente;
  final double valor;
  final String status;
  final bool pagamentoConfirmado;
  final bool pagamentoPermitido;
  final String observacaoPendencia;
  final String? vistoriaAgendada;
  final String? placaAgendada;
  final Map<String, String>? documentosEmitidos;
  final Map<String, String>? documentosEmitidosPaths;
  final Map<String, String> arquivos;
  final Map<String, String>? arquivosPaths;
  final List<TrackingStep> etapas;

  OrderModel({
    required this.protocolo,
    required this.servicoTitulo,
    required this.clienteNome,
    this.telefoneCliente = '',
    required this.valor,
    required this.status,
    this.pagamentoConfirmado = false,
    this.pagamentoPermitido = false,
    this.observacaoPendencia = '',
    this.vistoriaAgendada,
    this.placaAgendada,
    this.documentosEmitidos,
    this.documentosEmitidosPaths,
    required this.arquivos,
    this.arquivosPaths,
    required this.etapas,
  });
}

/// Tela Inicial do Cliente
class ClientHomeScreen extends StatefulWidget {
  const ClientHomeScreen({super.key});

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  OrderModel? _activeOrder;
  bool _loadingStorage = true;
  bool _mostrarCatalogo = false;

  @override
  void initState() {
    super.initState();
    _checkActiveOrder();
  }

  Future<void> _checkActiveOrder() async {
    final active = await ActiveOrderStorage.getActiveOrder();
    if (active != null) {
      await ClientNotificationService.instance.registerForOrder(
        active.protocolo,
      );
    }
    if (mounted) {
      setState(() {
        _activeOrder = active;
        _loadingStorage = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingStorage) {
      return const Scaffold(
        backgroundColor: Color(0xFF020617),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_activeOrder != null && !_mostrarCatalogo) {
      return TelaAcompanhamentoProcesso(
        pedido: _activeOrder!,
        onVoltarAoCatalogo: () {
          setState(() {
            _mostrarCatalogo = true;
          });
        },
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      appBar: AppBar(
        title: const Text('Portal do Cliente'),
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        centerTitle: true,
        actions: [
          if (_activeOrder != null)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _mostrarCatalogo = false;
                });
              },
              icon: const Icon(Icons.sync, color: Color(0xFF60A5FA), size: 16),
              label: const Text(
                'Meu Pedido Ativo',
                style: TextStyle(color: Color(0xFF60A5FA), fontSize: 12),
              ),
            ),
        ],
      ),
      body: const TelaPortalCliente(),
    );
  }
}
