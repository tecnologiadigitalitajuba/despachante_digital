import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class OcrService {
  Future<Map<String, String>> recognizeNeededFields(
    XFile image,
    Set<String> allowedFields,
  ) async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      throw UnsupportedError('O OCR está disponível no app Android e iOS.');
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      return extractAllowedFields(result.text, allowedFields);
    } finally {
      await recognizer.close();
    }
  }

  static Map<String, String> extractAllowedFields(
    String recognizedText,
    Set<String> allowedFields,
  ) {
    final text = _normalize(recognizedText);
    final lines = text.split(RegExp(r'[\r\n]+'));
    final extracted = <String, String>{};

    if (allowedFields.contains('plate')) {
      final plate = RegExp(r'\b[A-Z]{3}[- ]?[0-9][A-Z0-9][0-9]{2}\b')
          .firstMatch(text)
          ?.group(0);
      if (plate != null) extracted['plate'] = plate.replaceAll(' ', '-');
    }

    if (allowedFields.contains('renavam')) {
      final value = _labeledValue(lines, const [
        'RENAVAM',
      ], RegExp(r'\b\d{9,11}\b'));
      if (value != null) extracted['renavam'] = value;
    }

    if (allowedFields.contains('chassis')) {
      final value = _labeledValue(lines, const [
        'CHASSI',
        'NUMERO DO CHASSI',
      ], RegExp(r'\b[A-HJ-NPR-Z0-9]{17}\b'));
      if (value != null) extracted['chassis'] = value;
    }

    if (allowedFields.contains('engineNumber')) {
      final value = _labeledValue(lines, const [
        'NUMERO DO MOTOR',
        'MOTOR',
      ], RegExp(r'\b[A-Z0-9]{5,20}\b'));
      if (value != null) extracted['engineNumber'] = value;
    }

    if (allowedFields.contains('invoiceNumber')) {
      final value = _labeledValue(lines, const [
        'NUMERO DA NOTA FISCAL',
        'NOTA FISCAL',
        'NF-E',
      ], RegExp(r'\b\d{3,15}\b'));
      if (value != null) extracted['invoiceNumber'] = value;
    }

    if (allowedFields.contains('sellerCpf')) {
      final value = _labeledValue(lines, const [
        'VENDEDOR',
        'ALIENANTE',
      ], RegExp(r'\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b'));
      if (value != null) extracted['sellerCpf'] = value;
    }

    if (allowedFields.contains('buyerCpf')) {
      final value = _labeledValue(lines, const [
        'COMPRADOR',
        'ADQUIRENTE',
      ], RegExp(r'\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b'));
      if (value != null) extracted['buyerCpf'] = value;
    }

    if (allowedFields.contains('ownerCpf')) {
      final value = _labeledValue(lines, const [
        'PROPRIETARIO',
        'ADQUIRENTE',
        'COMPRADOR',
      ], RegExp(r'\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b'));
      if (value != null) extracted['ownerCpf'] = value;
    }

    if (allowedFields.contains('sellerName')) {
      final value = _labeledName(lines, const [
        'NOME DO VENDEDOR',
        'VENDEDOR',
        'ALIENANTE',
      ]);
      if (value != null) extracted['sellerName'] = value;
    }

    if (allowedFields.contains('buyerName')) {
      final value = _labeledName(lines, const [
        'NOME DO COMPRADOR',
        'COMPRADOR',
        'ADQUIRENTE',
      ]);
      if (value != null) extracted['buyerName'] = value;
    }

    if (allowedFields.contains('ownerName')) {
      final value = _labeledName(lines, const [
        'NOME DO PROPRIETARIO',
        'PROPRIETARIO',
        'ADQUIRENTE',
      ]);
      if (value != null) extracted['ownerName'] = value;
    }

    if (allowedFields.contains('saleDate')) {
      final value = _labeledValue(lines, const [
        'DATA DA VENDA',
        'DATA DA TRANSFERENCIA',
      ], RegExp(r'\b\d{2}[./-]\d{2}[./-]\d{4}\b'));
      if (value != null) {
        extracted['saleDate'] = value.replaceAll('.', '/').replaceAll('-', '/');
      }
    }

    return extracted;
  }

  static String? _labeledValue(
    List<String> lines,
    List<String> labels,
    RegExp valuePattern,
  ) {
    for (var index = 0; index < lines.length; index++) {
      if (!labels.any(lines[index].contains)) continue;

      for (final candidate in lines.skip(index).take(2)) {
        final value = valuePattern.firstMatch(candidate)?.group(0);
        if (value != null) return value;
      }
    }
    return null;
  }

  static String? _labeledName(List<String> lines, List<String> labels) {
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      String? label;
      for (final candidate in labels) {
        if (line.contains(candidate)) {
          label = candidate;
          break;
        }
      }
      if (label == null) continue;

      final sameLine = line
          .substring(line.indexOf(label) + label.length)
          .replaceFirst(RegExp(r'^[\s:.-]+'), '')
          .trim();
      if (_looksLikeName(sameLine)) return sameLine;
      if (index + 1 < lines.length && _looksLikeName(lines[index + 1])) {
        return lines[index + 1].trim();
      }
    }
    return null;
  }

  static bool _looksLikeName(String value) =>
      value.length >= 5 &&
      RegExp(r'[A-Z]').hasMatch(value) &&
      !RegExp(r'\d').hasMatch(value) &&
      !value.contains('CPF') &&
      !value.contains('CNPJ');

  static String _normalize(String value) {
    const replacements = {
      'Á': 'A',
      'À': 'A',
      'Â': 'A',
      'Ã': 'A',
      'Ä': 'A',
      'É': 'E',
      'Ê': 'E',
      'Ë': 'E',
      'Í': 'I',
      'Î': 'I',
      'Ï': 'I',
      'Ó': 'O',
      'Ô': 'O',
      'Õ': 'O',
      'Ö': 'O',
      'Ú': 'U',
      'Û': 'U',
      'Ü': 'U',
      'Ç': 'C',
    };
    var normalized = value.toUpperCase();
    for (final replacement in replacements.entries) {
      normalized = normalized.replaceAll(replacement.key, replacement.value);
    }
    return normalized;
  }
}
