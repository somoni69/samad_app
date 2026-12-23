import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'download_service.dart';

/// Outcome of attempting to print HTML natively.
@immutable
class PrintResult {
  const PrintResult({
    required this.printedNatively,
    this.fallbackDownload,
    this.errorMessage,
  });

  final bool printedNatively;
  final DownloadStatus? fallbackDownload;
  final String? errorMessage;
}

/// Strips active or dangerous HTML constructs from printable markup before
/// handing it to the native print engine or exporting it as a `.html` file.
///
/// Removes `<script>`, `<iframe>`, `<object>`, `<embed>`, `<applet>`, `<base>`,
/// `<meta http-equiv>`, inline `on*=` event handlers (quoted or unquoted), and
/// `javascript:` / `vbscript:` / `data:` URL attributes while preserving tables,
/// headings, `<style>`, and safe absolute HTTPS assets.
String sanitizePrintableHtml(String html) {
  var result = html.length > PrintService.maxHtmlChars
      ? html.substring(0, PrintService.maxHtmlChars)
      : html;

  final pairedDangerousTags = RegExp(
    r'<(script|iframe|object|applet)\b[^>]*>[\s\S]*?<\/\1\s*>',
    caseSensitive: false,
  );
  final standaloneDangerousTags = RegExp(
    r'<\/?(script|iframe|object|embed|applet|base)\b[^>]*>',
    caseSensitive: false,
  );
  final unclosedDangerousTag = RegExp(
    r'<(script|iframe|object|applet)\b[\s\S]*$',
    caseSensitive: false,
  );
  final metaHttpEquiv = RegExp(
    r'<meta\b[^>]*\bhttp-equiv\b[^>]*>',
    caseSensitive: false,
  );

  // Run multiple passes to defeat nested obfuscations like `<scr<script>ipt>`.
  // Strip unclosed dangerous tags before standalone tags so trailing payloads
  // like `<script>alert(1)` are removed completely instead of leaving text behind.
  for (var pass = 0; pass < 3; pass++) {
    final next = result
        .replaceAll(pairedDangerousTags, '')
        .replaceAll(unclosedDangerousTag, '')
        .replaceAll(standaloneDangerousTags, '')
        .replaceAll(metaHttpEquiv, '');
    if (next == result) {
      break;
    }
    result = next;
  }

  // Remove inline event handler attributes (double-quoted, single-quoted, unquoted).
  final inlineEventHandler = RegExp(
    r'''\s+on[a-z0-9_-]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'=<>`]+)''',
    caseSensitive: false,
  );
  result = result.replaceAll(inlineEventHandler, '');

  // Neutralize javascript:/vbscript:/data: in URL-bearing attributes.
  final dangerousUrlAttr = RegExp(
    r'''(\b(?:href|src|action|formaction|xlink:href)\s*=\s*)(?:"\s*(?:javascript|vbscript|data):[^"]*"|'\s*(?:javascript|vbscript|data):[^']*'|(?:\s*(?:javascript|vbscript|data):[^\s"'=<>`]+))''',
    caseSensitive: false,
  );
  result = result.replaceAllMapped(
    dangerousUrlAttr,
    (match) => '${match.group(1)}""',
  );

  return result;
}

/// Bridges printable HTML from Samad's `open-print.ts` to the OS print dialog
/// (`PrintManager` on Android, `UIPrintInteractionController` on iOS), falling
/// back to a sanitized downloadable `.html` file when native printing is
/// unavailable.
class PrintService {
  PrintService({
    required this._downloadService,
    Future<bool> Function(String html, String jobName)? nativePrintInvoker,
  }) : _nativePrintInvoker = nativePrintInvoker ?? _defaultNativePrintInvoker;

  static const MethodChannel channel = MethodChannel('tj.samad.samad_app/print');
  static const int maxHtmlChars = 4 * 1024 * 1024;
  static const int _maxJobNameLength = 80;

  final DownloadService _downloadService;
  final Future<bool> Function(String html, String jobName) _nativePrintInvoker;

  static Future<bool> _defaultNativePrintInvoker(
    String html,
    String jobName,
  ) async {
    try {
      final started = await channel.invokeMethod<bool>(
        'printHtml',
        <String, Object>{'html': html, 'jobName': jobName},
      );
      return started ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Prints [html] via the native print dialog or exports a sanitized `.html`
  /// file when native printing fails or is unsupported.
  Future<PrintResult> printHtml({
    required String html,
    required String jobName,
  }) async {
    final safeHtml = sanitizePrintableHtml(html).trim();
    if (safeHtml.isEmpty) {
      return const PrintResult(
        printedNatively: false,
        errorMessage: 'Нет данных для печати.',
      );
    }

    final safeJobName = _sanitizeJobName(jobName);
    try {
      final ok = await _nativePrintInvoker(safeHtml, safeJobName);
      if (ok) {
        return const PrintResult(printedNatively: true);
      }
    } catch (_) {
      // Fall through to safe HTML file export.
    }

    final fallback = await _downloadService.saveBytes(
      bytes: Uint8List.fromList(utf8.encode(safeHtml)),
      fileName: '$safeJobName.html',
      mimeType: 'text/html',
    );
    return PrintResult(
      printedNatively: false,
      fallbackDownload: fallback,
      errorMessage: fallback.isFailed ? fallback.errorMessage : null,
    );
  }

  static String _sanitizeJobName(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F<>:"/\\|?*]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      return 'Samad';
    }
    return cleaned.length > _maxJobNameLength
        ? cleaned.substring(0, _maxJobNameLength).trim()
        : cleaned;
  }
}
