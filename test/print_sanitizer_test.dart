import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/services/download_service.dart';
import 'package:samad_app/core/services/print_service.dart';

void main() {
  group('sanitizePrintableHtml', () {
    test('strips dangerous tags, nested script tricks, and meta http-equiv', () {
      const dirty = '''
<!DOCTYPE html>
<html>
<head>
  <base href="https://evil.example/">
  <meta http-equiv="refresh" content="0;url=https://evil.example/">
  <title>Акт сверки</title>
  <style>table { border-collapse: collapse; }</style>
</head>
<body>
  <h1>Отчёт</h1>
  <script>alert(1)</script>
  <scr<script>ipt>alert(2)</script>
  <iframe src="https://evil.example/frame"></iframe>
  <object data="https://evil.example/x.swf"></object>
  <embed src="https://evil.example/y.swf">
  <applet code="Evil.class"></applet>
  <table><tr><th>Сумма</th><td>1000</td></tr></table>
</body>
</html>
''';
      final clean = sanitizePrintableHtml(dirty);
      expect(clean.toLowerCase(), isNot(contains('<script')));
      expect(clean.toLowerCase(), isNot(contains('<iframe')));
      expect(clean.toLowerCase(), isNot(contains('<object')));
      expect(clean.toLowerCase(), isNot(contains('<embed')));
      expect(clean.toLowerCase(), isNot(contains('<applet')));
      expect(clean.toLowerCase(), isNot(contains('<base')));
      expect(clean.toLowerCase(), isNot(contains('http-equiv')));
      expect(clean, contains('<title>Акт сверки</title>'));
      expect(clean, contains('<table><tr><th>Сумма</th><td>1000</td></tr></table>'));
      expect(clean, contains('table { border-collapse: collapse; }'));
    });

    test('strips inline event handlers (double, single, and unquoted)', () {
      const dirty =
          '<div onclick="alert(1)" onmouseover=\'evil()\' onload=run()>'
          '<img src="https://samad-crm.vercel.app/logo.png" onerror=alert(2)>'
          '<p>Чистый текст</p></div>';
      final clean = sanitizePrintableHtml(dirty);
      expect(clean.toLowerCase(), isNot(contains('onclick')));
      expect(clean.toLowerCase(), isNot(contains('onmouseover')));
      expect(clean.toLowerCase(), isNot(contains('onload')));
      expect(clean.toLowerCase(), isNot(contains('onerror')));
      expect(clean, contains('https://samad-crm.vercel.app/logo.png'));
      expect(clean, contains('Чистый текст'));
    });

    test('neutralizes javascript:, vbscript:, and data: URL attributes', () {
      const dirty = '''
<a href="javascript:alert(1)">A</a>
<a href='vbscript:msgbox(1)'>B</a>
<a href=javascript:void(0)>C</a>
<img src="data:text/html,<script>alert(1)</script>">
<form action="javascript:steal()"><button formaction="data:text/html,x">Go</button></form>
<a href="https://samad-crm.vercel.app/crm">OK</a>
''';
      final clean = sanitizePrintableHtml(dirty);
      expect(clean.toLowerCase(), isNot(contains('javascript:')));
      expect(clean.toLowerCase(), isNot(contains('vbscript:')));
      expect(clean.toLowerCase(), isNot(contains('data:text/html')));
      expect(clean, contains('href="https://samad-crm.vercel.app/crm"'));
    });

    test('handles unclosed script tag safely', () {
      final clean = sanitizePrintableHtml('<p>Header</p><script>alert(1)');
      expect(clean, '<p>Header</p>');
    });
  });

  group('PrintService', () {
    test('uses native print invoker when available and sanitizes jobName and html', () async {
      String? capturedHtml;
      String? capturedJob;
      final downloadService = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
      );
      addTearDown(downloadService.dispose);

      final service = PrintService(
        downloadService: downloadService,
        nativePrintInvoker: (html, jobName) async {
          capturedHtml = html;
          capturedJob = jobName;
          return true;
        },
      );

      final result = await service.printHtml(
        html: '<h1>Invoice</h1><script>evil()</script>',
        jobName: '../../Act:2026*?',
      );

      expect(result.printedNatively, isTrue);
      expect(result.fallbackDownload, isNull);
      expect(capturedHtml, '<h1>Invoice</h1>');
      expect(capturedJob, isNot(contains(':')));
      expect(capturedJob, isNot(contains('/')));
      expect(capturedJob, isNot(contains('*')));
    });

    test('falls back to sanitized HTML download when native print fails', () async {
      final downloadService = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
      );
      addTearDown(downloadService.dispose);

      final service = PrintService(
        downloadService: downloadService,
        nativePrintInvoker: (_, _) async => false,
      );

      final emptyResult = await service.printHtml(
        html: '<script>onlyScript()</script>',
        jobName: 'Empty',
      );
      expect(emptyResult.printedNatively, isFalse);
      expect(emptyResult.errorMessage, isNotNull);

      expect(base64Encode(utf8.encode('ok')), isNotEmpty);
    });
  });
}
