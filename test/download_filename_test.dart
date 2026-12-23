import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/errors/webview_error.dart';
import 'package:samad_app/core/services/download_service.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  group('DownloadService.sanitizeFileName', () {
    test('strips POSIX, Windows, and percent-encoded path traversal', () {
      expect(DownloadService.sanitizeFileName('../../etc/passwd'), 'passwd');
      expect(
        DownloadService.sanitizeFileName(r'..\..\Windows\System32\cmd.exe'),
        'cmd.exe',
      );
      expect(
        DownloadService.sanitizeFileName('..%2F..%2Fsecret%2Fcontract.pdf'),
        'contract.pdf',
      );
      expect(DownloadService.sanitizeFileName('../../../'), 'samad-document');
      expect(DownloadService.sanitizeFileName('   .   '), 'samad-document');
      expect(
        DownloadService.sanitizeFileName('', fallbackName: 'report.csv'),
        'report.csv',
      );
    });

    test('replaces illegal OS and control characters', () {
      expect(
        DownloadService.sanitizeFileName('Договор<№1>:2026*?"|test\x00.pdf'),
        'Договор_№1__2026____test.pdf',
      );
    });

    test('handles Windows reserved device names safely', () {
      expect(DownloadService.sanitizeFileName('CON.pdf'), 'file_CON.pdf');
      expect(DownloadService.sanitizeFileName('nul.docx'), 'file_nul.docx');
      expect(DownloadService.sanitizeFileName('LPT1'), 'file_LPT1');
    });

    test('truncates long names while preserving extension', () {
      final longName = '${'a' * 160}.xlsx';
      final result = DownloadService.sanitizeFileName(longName);
      expect(result.length, lessThanOrEqualTo(100));
      expect(result, endsWith('.xlsx'));
      expect(result, isNot(startsWith('.')));
    });

    test('infers extension from MIME type when missing', () {
      expect(
        DownloadService.sanitizeFileName(
          'export',
          mimeType: 'application/pdf; charset=utf-8',
        ),
        'export.pdf',
      );
      expect(
        DownloadService.sanitizeFileName('units', mimeType: 'text/csv'),
        'units.csv',
      );
      expect(
        DownloadService.sanitizeFileName(
          'act',
          mimeType:
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
        'act.docx',
      );
    });

    test('parses Content-Disposition RFC 5987, quoted, and plain filenames', () {
      expect(
        DownloadService.parseContentDispositionFileName(
          "attachment; filename*=UTF-8''%D0%94%D0%BE%D0%B3%D0%BE%D0%B2%D0%BE%D1%80.pdf",
        ),
        'Договор.pdf',
      );
      expect(
        DownloadService.parseContentDispositionFileName(
          'attachment; filename="reconciliation-42.docx"',
        ),
        'reconciliation-42.docx',
      );
      expect(
        DownloadService.parseContentDispositionFileName(
          'attachment; filename=units.csv; size=120',
        ),
        'units.csv',
      );
      expect(DownloadService.parseContentDispositionFileName(null), isNull);
      expect(DownloadService.parseContentDispositionFileName('   '), isNull);
    });
  });

  group('DownloadService cookie scoping & redirects', () {
    test('buildCookieHeader enforces RFC 6265 path match and rejects CRLF/semicolons', () {
      final header = DownloadService.buildCookieHeader(
        const <WebViewCookie>[
          WebViewCookie(
            name: '__Host-samad_session',
            value: 'abc=123==',
            domain: 'samad-crm.vercel.app',
            path: '/',
          ),
          WebViewCookie(
            name: 'admin_only',
            value: 'secret',
            domain: 'samad-crm.vercel.app',
            path: '/crm/admin',
          ),
          WebViewCookie(
            name: 'evil\r\nX-Injected',
            value: '1',
            domain: 'samad-crm.vercel.app',
            path: '/',
          ),
          WebViewCookie(
            name: 'semi',
            value: 'a;b=c',
            domain: 'samad-crm.vercel.app',
            path: '/',
          ),
        ],
        Uri.parse('https://samad-crm.vercel.app/api/documents/contract/1'),
      );
      expect(header, '__Host-samad_session=abc=123==');
    });

    test('does not leak cookies when internal endpoint redirects to third-party host', () async {
      final capturedHeaders = <String, Map<String, String>>{};
      final tempDir = await Directory.systemTemp.createTemp('samad_dl_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final client = MockClient((http.Request request) async {
        capturedHeaders[request.url.toString()] = Map<String, String>.from(
          request.headers,
        );
        if (request.url.host == 'samad-crm.vercel.app') {
          return http.Response(
            '',
            302,
            headers: <String, String>{
              HttpHeaders.locationHeader:
                  'https://cdn.third-party.example/signed.pdf',
            },
          );
        }
        return http.Response(
          'PDF-DATA',
          200,
          headers: <String, String>{
            HttpHeaders.contentTypeHeader: 'application/pdf',
            'content-disposition': 'attachment; filename="../../evil.pdf"',
          },
        );
      });

      final service = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
        client: client,
        cookieProvider: (_) async => const <WebViewCookie>[
          WebViewCookie(
            name: '__Host-samad_session',
            value: 'top-secret-cookie',
            domain: 'samad-crm.vercel.app',
          ),
        ],
        directoryProvider: () async => tempDir,
      );
      addTearDown(service.dispose);

      final result = await service.downloadUrl(
        Uri.parse('https://samad-crm.vercel.app/api/documents/contract/9'),
      );

      expect(result.isCompleted, isTrue);
      expect(result.fileName, 'evil.pdf');
      expect(
        capturedHeaders['https://samad-crm.vercel.app/api/documents/contract/9']
            ?[HttpHeaders.cookieHeader],
        '__Host-samad_session=top-secret-cookie',
      );
      expect(
        capturedHeaders['https://cdn.third-party.example/signed.pdf']
            ?[HttpHeaders.cookieHeader],
        isNull,
      );

      final saved = File(result.filePath!);
      expect(await saved.exists(), isTrue);
      expect(saved.parent.path, '${tempDir.path}${Platform.pathSeparator}downloads');
      expect(await saved.readAsString(), 'PDF-DATA');
    });

    test('blocks redirect downgrade to plain HTTP in release mode', () async {
      final client = MockClient((http.Request request) async {
        return http.Response(
          '',
          302,
          headers: <String, String>{
            HttpHeaders.locationHeader: 'http://samad-crm.vercel.app/file.pdf',
          },
        );
      });

      final service = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
        client: client,
        cookieProvider: (_) async => const <WebViewCookie>[],
      );
      addTearDown(service.dispose);

      final result = await service.downloadUrl(
        Uri.parse('https://samad-crm.vercel.app/file.pdf'),
      );
      expect(result.isFailed, isTrue);
    });

    test('openFile and shareFile reject paths outside managed downloads dir', () async {
      final tempDir = await Directory.systemTemp.createTemp('samad_guard_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final outsideFile = File('${tempDir.path}${Platform.pathSeparator}outside.pdf');
      await outsideFile.writeAsString('secret');

      final service = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
        directoryProvider: () async => tempDir,
      );
      addTearDown(service.dispose);

      final openResult = await service.openFile(outsideFile.path);
      final shareResult = await service.shareFile(outsideFile.path);
      expect(openResult.success, isFalse);
      expect(shareResult.success, isFalse);
    });

    test('tryDecodeBase64 handles valid and invalid base64', () {
      final decoded = tryDecodeBase64(base64Encode(utf8.encode('samad')));
      expect(decoded, isNotNull);
      expect(utf8.decode(decoded!), 'samad');
      expect(tryDecodeBase64('***invalid***'), isNull);
    });

    test('parseRawCookieHeader splits on first = only and rejects CRLF/empty names', () {
      final uri = Uri.parse('https://samad-crm.vercel.app/api/documents/contract/1');
      final cookies = DownloadService.parseRawCookieHeader(
        '__Host-samad_session=tok_abc==; vercel_sig=k1=v1=v2=; =emptyName; '
        'noEquals; bad\r\nX-Inject=1; ctrl\x00=2; second=ok',
        domain: uri,
      );

      expect(cookies.map((c) => '${c.name}:${c.value}').toList(), <String>[
        '__Host-samad_session:tok_abc==',
        'vercel_sig:k1=v1=v2=',
        'second:ok',
      ]);

      final header = DownloadService.buildCookieHeaderFromRaw(
        '__Host-samad_session=tok_abc==; vercel_sig=k1=v1=v2=; bad\nName=1',
        targetUri: uri,
      );
      expect(header, '__Host-samad_session=tok_abc==; vercel_sig=k1=v1=v2=');
      expect(
        DownloadService.buildCookieHeaderFromRaw('   ', targetUri: uri),
        isNull,
      );
    });

    test('rawCookieHeaderProvider preserves = padding on internal host and strips on redirect', () async {
      final capturedHeaders = <String, Map<String, String>>{};
      final tempDir = await Directory.systemTemp.createTemp('samad_raw_cookie_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final client = MockClient((http.Request request) async {
        capturedHeaders[request.url.toString()] = Map<String, String>.from(
          request.headers,
        );
        if (request.url.host == 'staging.samad.tj') {
          return http.Response(
            '',
            302,
            headers: <String, String>{
              HttpHeaders.locationHeader: 'https://cdn.other.example/doc.pdf',
            },
          );
        }
        return http.Response('OK', 200);
      });

      final service = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://staging.samad.tj'),
          isDebug: false,
        ),
        client: client,
        rawCookieHeaderProvider: (_) async =>
            '__Host-samad_session=abc=123==; _vercel_jwt=sig=xyz=',
        directoryProvider: () async => tempDir,
      );
      addTearDown(service.dispose);

      final result = await service.downloadUrl(
        Uri.parse('https://staging.samad.tj/api/documents/contract/5'),
      );
      expect(result.isCompleted, isTrue);
      expect(
        capturedHeaders['https://staging.samad.tj/api/documents/contract/5']
            ?[HttpHeaders.cookieHeader],
        '__Host-samad_session=abc=123==; _vercel_jwt=sig=xyz=',
      );
      expect(
        capturedHeaders['https://cdn.other.example/doc.pdf']
            ?[HttpHeaders.cookieHeader],
        isNull,
      );
    });

    test('saveToDevice rejects paths outside managed downloads dir', () async {
      final tempDir = await Directory.systemTemp.createTemp('samad_save_guard_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final outsideFile = File('${tempDir.path}${Platform.pathSeparator}outside.pdf');
      await outsideFile.writeAsString('secret');

      final service = DownloadService(
        config: AppConfig(
          baseUri: Uri.parse('https://samad-crm.vercel.app'),
          isDebug: false,
        ),
        directoryProvider: () async => tempDir,
      );
      addTearDown(service.dispose);

      final result = await service.saveToDevice(outsideFile.path);
      expect(result.success, isFalse);
      expect(result.cancelled, isFalse);
    });
  });

  group('AppWebViewError Russian mapping', () {
    test('maps SSL, offline, timeout, cancelled, and fileNotFound errors', () {
      final ssl = AppWebViewError.fromWebResourceError(
        errorCode: -1200,
        description: 'SSL error',
        errorType: WebResourceErrorType.failedSslHandshake,
      );
      expect(ssl.kind, WebViewErrorKind.sslError);
      expect(ssl.isRetryable, isFalse);
      expect(ssl.title, 'Небезопасное соединение');

      final cancelled = AppWebViewError.fromWebResourceError(
        errorCode: -999,
        description: 'Cancelled',
        errorType: null,
      );
      expect(cancelled.isCancelled, isTrue);

      final timeout = AppWebViewError.fromWebResourceError(
        errorCode: -8,
        description: 'Timeout',
        errorType: WebResourceErrorType.timeout,
      );
      expect(timeout.kind, WebViewErrorKind.timeout);
      expect(timeout.isRetryable, isTrue);

      final offline = AppWebViewError.fromWebResourceError(
        errorCode: -1009,
        description: 'Offline',
        errorType: WebResourceErrorType.connect,
      );
      expect(offline.kind, WebViewErrorKind.noInternet);
      expect(offline.isRetryable, isTrue);

      final notFound = AppWebViewError.fromWebResourceError(
        errorCode: -14,
        description: 'File not found',
        errorType: WebResourceErrorType.fileNotFound,
      );
      expect(notFound.kind, WebViewErrorKind.notFound);
      expect(notFound.isRetryable, isFalse);
    });

    test('maps HTTP status codes to clear Russian messages', () {
      final e401 = AppWebViewError.fromHttpStatus(statusCode: 401);
      expect(e401.kind, WebViewErrorKind.forbidden);
      expect(e401.statusCode, 401);

      final e404 = AppWebViewError.fromHttpStatus(statusCode: 404);
      expect(e404.kind, WebViewErrorKind.notFound);
      expect(e404.isRetryable, isFalse);

      final e504 = AppWebViewError.fromHttpStatus(statusCode: 504);
      expect(e504.kind, WebViewErrorKind.timeout);
      expect(e504.isRetryable, isTrue);

      final e500 = AppWebViewError.fromHttpStatus(statusCode: 500);
      expect(e500.kind, WebViewErrorKind.serverError);
      expect(e500.description, contains('500'));
    });
  });
}
