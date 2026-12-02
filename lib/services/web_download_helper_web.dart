// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:convert';
import 'dart:html' as html;
import 'dart:js' as js;

class WebDownloadHelper {
  static void openUrlInNewTab(String url) {
    try {
      html.window.open(url, '_blank');
    } catch (e) {
      // ignore
    }
  }

  static void downloadBase64File(
    String base64Data,
    String fileName,
    String mimeType,
  ) {
    try {
      final bytes = base64Decode(base64Data);
      final blob = html.Blob([bytes], mimeType);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', fileName)
        ..style.display = 'none';
      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
      html.Url.revokeObjectUrl(url);
    } catch (e) {
      // ignore
    }
  }

  static void promptPwaInstall() {
    try {
      js.context.callMethod('showInstallPrompt');
    } catch (e) {
      // ignore
    }
  }
}
