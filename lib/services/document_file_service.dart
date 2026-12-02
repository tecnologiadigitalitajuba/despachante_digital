import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'web_download_helper.dart';

class DocumentFileService {
  /// Localiza o arquivo original no dispositivo ou no Firebase Storage.
  static Future<String> ensureRealFile({
    required String fileName,
    String? docTitle,
    String? existingPath,
    String? protocol,
  }) async {
    if (existingPath != null && existingPath.isNotEmpty) {
      if (existingPath.startsWith('http://') ||
          existingPath.startsWith('https://')) {
        return existingPath;
      }

      if (existingPath.startsWith('storage://')) {
        final objectPath = existingPath.substring('storage://'.length);
        final storageRef = FirebaseStorage.instance.ref(objectPath);
        if (kIsWeb) {
          try {
            final downloadUrl = await storageRef.getDownloadURL();
            return downloadUrl;
          } catch (_) {}
        }
        try {
          final bytes = await storageRef.getData(15 * 1024 * 1024);
          if (bytes != null && bytes.isNotEmpty) {
            final mimeType = _mimeType(fileName);
            if (kIsWeb) {
              return 'data:$mimeType;base64,${base64Encode(bytes)}';
            }

            final directory = await getApplicationDocumentsDirectory();
            final docsDir = Directory(
              '${directory.path}${Platform.pathSeparator}documentos_detran',
            );
            if (!await docsDir.exists()) {
              await docsDir.create(recursive: true);
            }
            final sanitizedName = fileName.replaceAll(
              RegExp(r'[\\/:*?"<>|]'),
              '_',
            );
            final targetFile = File(
              '${docsDir.path}${Platform.pathSeparator}$sanitizedName',
            );
            await targetFile.writeAsBytes(bytes, flush: true);
            return targetFile.path;
          }
        } catch (_) {}
      }

      if (existingPath.startsWith('data:')) {
        if (kIsWeb) return existingPath;
        try {
          final commaIndex = existingPath.indexOf(',');
          if (commaIndex != -1) {
            final base64Str = existingPath.substring(commaIndex + 1);
            final bytes = base64Decode(base64Str);
            final directory = await getApplicationDocumentsDirectory();
            final docsDir = Directory(
              '${directory.path}${Platform.pathSeparator}documentos_detran',
            );
            if (!await docsDir.exists()) {
              await docsDir.create(recursive: true);
            }

            final sanitizedName = fileName.replaceAll(
              RegExp(r'[\\/:*?"<>|]'),
              '_',
            );
            final targetFile = File(
              '${docsDir.path}${Platform.pathSeparator}$sanitizedName',
            );
            await targetFile.writeAsBytes(bytes, flush: true);
            return targetFile.path;
          }
        } catch (_) {}
      } else if (!kIsWeb) {
        try {
          final existingFile = File(existingPath);
          if (await existingFile.exists()) {
            return existingPath;
          }
        } catch (_) {}
      }
    }

    if (protocol != null && protocol.isNotEmpty) {
      try {
        for (final folder in [
          'solicitacoes/$protocol',
          'documentos_emitidos/$protocol',
        ]) {
          try {
            final listResult = await FirebaseStorage.instance
                .ref(folder)
                .listAll();
            final allRefs = <Reference>[...listResult.items];
            for (final prefix in listResult.prefixes) {
              try {
                final subResult = await prefix.listAll();
                allRefs.addAll(subResult.items);
              } catch (_) {}
            }

            final cleanTarget = fileName.toLowerCase().replaceAll(
              RegExp(r'^\d+_'),
              '',
            );

            for (final ref in allRefs) {
              final refNameLower = ref.name.toLowerCase();
              final refCleanName = refNameLower.replaceAll(
                RegExp(r'^\d+_'),
                '',
              );

              if (refNameLower.contains(cleanTarget) ||
                  cleanTarget.contains(refCleanName) ||
                  refNameLower.contains(fileName.toLowerCase()) ||
                  fileName.toLowerCase().contains(refNameLower)) {
                if (kIsWeb) {
                  try {
                    final downloadUrl = await ref.getDownloadURL();
                    return downloadUrl;
                  } catch (_) {}
                }
                final bytes = await ref.getData(15 * 1024 * 1024);
                if (bytes != null && bytes.isNotEmpty) {
                  if (kIsWeb) {
                    final mimeType = _mimeType(fileName);
                    return 'data:$mimeType;base64,${base64Encode(bytes)}';
                  }

                  final directory = await getApplicationDocumentsDirectory();
                  final docsDir = Directory(
                    '${directory.path}${Platform.pathSeparator}documentos_detran',
                  );
                  if (!await docsDir.exists()) {
                    await docsDir.create(recursive: true);
                  }
                  final sanitizedName = fileName.replaceAll(
                    RegExp(r'[\\/:*?"<>|]'),
                    '_',
                  );
                  final targetFile = File(
                    '${docsDir.path}${Platform.pathSeparator}$sanitizedName',
                  );
                  await targetFile.writeAsBytes(bytes, flush: true);
                  return targetFile.path;
                }
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    throw FileSystemException(
      'O arquivo original "$fileName" não foi encontrado no dispositivo nem no Storage.',
      fileName,
    );
  }

  static String _mimeType(String fileName) {
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  /// Abre o arquivo físico real no leitor/visualizador padrão do sistema operacional
  /// (ex: leitor de PDF, galeria de fotos, etc.)
  static Future<bool> openRealFile(
    BuildContext context, {
    required String fileName,
    String? filePath,
    String? docTitle,
    String? protocol,
  }) async {
    try {
      final realPath = await ensureRealFile(
        fileName: fileName,
        docTitle: docTitle,
        existingPath: filePath,
        protocol: protocol,
      );

      if (kIsWeb) {
        if (realPath.startsWith('http://') || realPath.startsWith('https://')) {
          WebDownloadHelper.openUrlInNewTab(realPath);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Abrindo "$fileName" em nova aba...'),
                backgroundColor: const Color(0xFF10B981),
              ),
            );
          }
          return true;
        }

        try {
          final commaIndex = realPath.indexOf(',');
          if (commaIndex != -1) {
            final base64Str = realPath.substring(commaIndex + 1);
            final mimeMatch = RegExp(r'data:([^;]+);').firstMatch(realPath);
            final mimeType = mimeMatch?.group(1) ?? 'application/octet-stream';

            WebDownloadHelper.downloadBase64File(base64Str, fileName, mimeType);

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Baixando/abrindo "$fileName"...'),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
            return true;
          }
        } catch (e) {
          debugPrint('Web download error: $e');
        }
        return false;
      }

      final file = File(realPath);
      if (!await file.exists()) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Arquivo não encontrado: $fileName'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return false;
      }

      bool opened = false;

      // 1. Tentar via OpenFilex (funciona perfeitamente em Android, iOS e Windows)
      try {
        final result = await OpenFilex.open(realPath);
        opened = result.type == ResultType.done;
      } catch (e) {
        debugPrint('OpenFilex error: $e');
      }

      // 2. Fallbacks específicos para Desktop se OpenFilex não abrir diretamente
      if (!opened && !kIsWeb) {
        if (Platform.isWindows) {
          try {
            final res = await Process.run('cmd', [
              '/c',
              'start',
              '""',
              realPath,
            ], runInShell: true);
            opened = res.exitCode == 0;
          } catch (_) {}

          if (!opened) {
            try {
              final res = await Process.run('explorer.exe', [realPath]);
              opened = res.exitCode == 0;
            } catch (_) {}
          }
        } else if (Platform.isMacOS) {
          try {
            final res = await Process.run('open', [realPath]);
            opened = res.exitCode == 0;
          } catch (_) {}
        } else if (Platform.isLinux) {
          try {
            final res = await Process.run('xdg-open', [realPath]);
            opened = res.exitCode == 0;
          } catch (_) {}
        }
      }

      if (context.mounted) {
        if (opened) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Abrindo "$fileName" no aplicativo do sistema...'),
              backgroundColor: const Color(0xFF10B981),
              duration: const Duration(seconds: 2),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Arquivo pronto em: $realPath\n(Instale um leitor de PDF/imagem para abrir automaticamente)',
              ),
              backgroundColor: Colors.blueGrey,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }

      return opened;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao abrir arquivo no sistema: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return false;
    }
  }
}
