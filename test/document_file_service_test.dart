import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aprendizado_flutter/services/document_file_service.dart';

void main() {
  test('does not fabricate missing official CRLV or IPVA documents', () async {
    for (final document in [
      ('CRLV-e', 'crlv.pdf'),
      ('Guia de IPVA', 'ipva.pdf'),
    ]) {
      await expectLater(
        DocumentFileService.ensureRealFile(
          fileName: document.$2,
          docTitle: document.$1,
        ),
        throwsA(isA<FileSystemException>()),
      );
    }
  });
}
