import 'package:flutter_test/flutter_test.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/navigation/url_policy.dart';
import 'package:samad_app/core/utils/js_helpers.dart';

void main() {
  final releaseConfig = AppConfig(
    baseUri: Uri.parse('https://samad-crm.vercel.app'),
    isDebug: false,
  );
  final debugConfig = AppConfig(
    baseUri: Uri.parse('https://samad-crm.vercel.app'),
    isDebug: true,
  );
  final customHostConfig = AppConfig(
    baseUri: Uri.parse('https://samad-crm.vercel.app'),
    customAllowedHosts: const <String>[
      'staging.samad.tj',
      'https://evil.example.com/path',
      '*.samad.tj',
      'user@samad.tj',
    ],
    isDebug: false,
  );

  final releasePolicy = UrlPolicy(releaseConfig);
  final debugPolicy = UrlPolicy(debugConfig);
  final customPolicy = UrlPolicy(customHostConfig);

  group('UrlPolicy - internal Samad pages', () {
    test('allows production host and main workspace routes', () {
      for (final url in const <String>[
        'https://samad-crm.vercel.app/',
        'https://samad-crm.vercel.app/crm',
        'https://samad-crm.vercel.app/crm/login',
        'https://samad-crm.vercel.app/crm/modules',
        'https://samad-crm.vercel.app/3d/panorama.html',
        'https://samad-crm.vercel.app/lk',
        'https://samad-crm.vercel.app/lk/payments?tab=schedule',
        'https://samad-crm.vercel.app/api/auth/me',
        'https://samad-crm.vercel.app/api/documents/contract/42?format=json',
        'https://SAMAD-CRM.VERCEL.APP/crm',
        'about:blank',
      ]) {
        final action = releasePolicy.classify(url);
        expect(action, isA<AllowInWebView>(), reason: 'Expected allow for $url');
      }
    });

    test('allows exact custom host and rejects malformed custom host rules', () {
      expect(
        customPolicy.classify('https://staging.samad.tj/crm'),
        isA<AllowInWebView>(),
      );
      expect(
        customPolicy.classify('https://evil.example.com/path'),
        isA<OpenExternalApp>(),
      );
      expect(
        customPolicy.classify('https://foo.samad.tj/crm'),
        isA<OpenExternalApp>(),
      );
      expect(
        customPolicy.classify('https://samad.tj/crm'),
        isA<OpenExternalApp>(),
      );
    });

    test('resolves AppSection cleanly from paths', () {
      expect(AppSection.fromPath('/'), AppSection.site);
      expect(AppSection.fromPath(''), AppSection.site);
      expect(AppSection.fromPath('/crm'), AppSection.crm);
      expect(AppSection.fromPath('/crm/leads'), AppSection.crm);
      expect(AppSection.fromPath('/crm/modules'), AppSection.settings);
      expect(AppSection.fromPath('/crm/users'), AppSection.settings);
      expect(AppSection.fromPath('/crm/clients'), AppSection.crm);
      expect(AppSection.fromPath('/lk'), AppSection.lk);
      expect(AppSection.fromPath('/lk/deals/1'), AppSection.lk);
    });

    test('keeps the start section saved by older versions as "admin"', () {
      expect(AppSection.fromId('admin'), AppSection.settings);
      expect(AppSection.fromId('admin').path, '/crm/modules');
    });

    test('allows only safe embedded frames', () {
      for (final url in const <String>[
        'about:srcdoc',
        'about:blank',
        'https://my.matterport.com/show/?m=abc',
        'https://samad-crm.vercel.app/3d/panorama.html',
      ]) {
        expect(releasePolicy.isEmbeddableFrameUrl(url), isTrue, reason: url);
      }
      for (final url in const <String>[
        'about:config',
        'http://example.com/tour',
        'https://user@example.com/',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'tel:+992900000000',
      ]) {
        expect(releasePolicy.isEmbeddableFrameUrl(url), isFalse, reason: url);
      }
    });

    test('bridge print snapshot escapes responsive class selectors for JS', () {
      final script = JsHelpers.buildBridgeScript(releaseConfig);
      expect(script, contains(r'.print\\:hidden, .md\\:hidden'));
      expect(script, contains('buildPagePrintHtml'));
    });

    test('normalizePath prevents protocol-relative and absolute overrides', () {
      expect(AppConfig.normalizePath('//evil.com'), AppConfig.defaultStartPath);
      expect(
        AppConfig.normalizePath('https://evil.com/crm'),
        AppConfig.defaultStartPath,
      );
      expect(AppConfig.normalizePath('crm/login'), '/crm/login');
      expect(AppConfig.normalizePath(''), '/');
    });
  });

  group('UrlPolicy - spoofing & host isolation', () {
    test('never allows spoofed subdomains or prefix/suffix lookalikes', () {
      for (final url in const <String>[
        'https://samad-crm.vercel.app.evil.com/crm',
        'https://evil-samad-crm.vercel.app/crm',
        'https://sub.samad-crm.vercel.app/crm',
        'https://samad-crm.vercel.app.tj/crm',
        'https://www.webrand.tj/',
        'https://api-production-5ce82752.up.railway.app/health',
        'https://example.com/crm',
      ]) {
        final action = releasePolicy.classify(url);
        expect(action, isA<OpenExternalApp>(), reason: 'Must exit WebView: $url');
        expect(
          (action as OpenExternalApp).kind,
          ExternalLinkKind.browser,
          reason: 'Should open external browser for $url',
        );
      }
    });

    test('blocks embedded userInfo spoofing attempts', () {
      for (final url in const <String>[
        'https://samad-crm.vercel.app@evil.com/crm',
        'https://user:pass@samad-crm.vercel.app/crm',
        'http://samad-crm.vercel.app@127.0.0.1/crm',
      ]) {
        final action = debugPolicy.classify(url);
        expect(action, isA<BlockUrl>(), reason: 'Must block userInfo URL: $url');
      }
    });
  });

  group('UrlPolicy - dangerous schemes & malformed input', () {
    test('blocks javascript, file, data, intent, content, blob, and others', () {
      for (final url in const <String>[
        'javascript:alert(1)',
        'JAVASCRIPT:fetch("/api/me")',
        'java\tscript:alert(1)',
        'java\nscript:alert(1)',
        'vbscript:msgbox(1)',
        'file:///etc/passwd',
        'content://media/external/images/media/1',
        'data:text/html,<script>alert(1)</script>',
        'blob:https://samad-crm.vercel.app/550e8400-e29b-41d4-a716-446655440000',
        'intent://evil/#Intent;scheme=https;package=com.evil;end',
        'ftp://samad-crm.vercel.app/file.pdf',
        'ftps://samad-crm.vercel.app/file.pdf',
        'ws://samad-crm.vercel.app/ws',
        'wss://samad-crm.vercel.app/ws',
        'chrome://settings',
        'view-source:https://samad-crm.vercel.app/crm',
        'jar:https://samad-crm.vercel.app/x.jar!/a',
        'filesystem:https://samad-crm.vercel.app/temporary/a',
        'about:srcdoc',
        'customscheme://open',
        '',
        '   ',
        '/relative-without-scheme',
      ]) {
        final action = releasePolicy.classify(url);
        expect(action, isA<BlockUrl>(), reason: 'Must block $url');
      }
    });

    test('rejects invalid tel numbers', () {
      expect(releasePolicy.classify('tel:12'), isA<BlockUrl>());
      expect(releasePolicy.classify('tel:abc'), isA<BlockUrl>());
      expect(releasePolicy.classify('tel:+123456789012345678901'), isA<BlockUrl>());
    });
  });

  group('UrlPolicy - external apps & messengers', () {
    test('routes tel, mailto, sms, tg, whatsapp to external apps', () {
      final tel = releasePolicy.classify('tel:+992900123456');
      expect(tel, isA<OpenExternalApp>());
      expect((tel as OpenExternalApp).kind, ExternalLinkKind.phone);

      final mailto = releasePolicy.classify('mailto:sales@samad.tj?subject=Hi');
      expect(mailto, isA<OpenExternalApp>());
      expect((mailto as OpenExternalApp).kind, ExternalLinkKind.email);

      final sms = releasePolicy.classify('sms:+992900123456?body=Hello');
      expect(sms, isA<OpenExternalApp>());
      expect((sms as OpenExternalApp).kind, ExternalLinkKind.sms);

      final smsto = releasePolicy.classify('smsto:+992900123456');
      expect(smsto, isA<OpenExternalApp>());
      expect((smsto as OpenExternalApp).kind, ExternalLinkKind.sms);

      final tg = releasePolicy.classify('tg://resolve?domain=samad_crm');
      expect(tg, isA<OpenExternalApp>());
      expect((tg as OpenExternalApp).kind, ExternalLinkKind.messenger);

      final waScheme = releasePolicy.classify('whatsapp://send?phone=992900123456');
      expect(waScheme, isA<OpenExternalApp>());
      expect((waScheme as OpenExternalApp).kind, ExternalLinkKind.messenger);
    });

    test('routes wa.me and t.me HTTPS links to messenger handler', () {
      for (final url in const <String>[
        'https://wa.me/992900123456',
        'https://api.whatsapp.com/send?phone=992900123456',
        'https://t.me/samad_crm',
        'https://telegram.me/samad_crm',
      ]) {
        final action = releasePolicy.classify(url);
        expect(action, isA<OpenExternalApp>(), reason: 'Expected external for $url');
        expect((action as OpenExternalApp).kind, ExternalLinkKind.messenger);
      }
    });
  });

  group('UrlPolicy - document & scan downloads', () {
    test('classifies PDF, DOCX, XLSX, CSV, ZIP and backend export routes', () {
      final contractPdf = releasePolicy.classify(
        'https://samad-crm.vercel.app/api/documents/contract/1042?format=pdf',
      );
      expect(contractPdf, isA<DownloadDocument>());
      expect(
        (contractPdf as DownloadDocument).suggestedFileName,
        'samad-contract-1042.pdf',
      );

      final actDocx = releasePolicy.classify(
        'https://samad-crm.vercel.app/api/documents/reconciliation/77?format=docx',
      );
      expect(actDocx, isA<DownloadDocument>());
      expect(
        (actDocx as DownloadDocument).suggestedFileName,
        'samad-reconciliation-77.docx',
      );

      final defaultExport = releasePolicy.classify(
        'https://samad-crm.vercel.app/api/documents/receipt/5',
      );
      expect(defaultExport, isA<DownloadDocument>());
      expect(
        (defaultExport as DownloadDocument).suggestedFileName,
        'samad-receipt-5.pdf',
      );

      final scan = releasePolicy.classify(
        'https://samad-crm.vercel.app/api/files/scans/passport_1.png',
      );
      expect(scan, isA<DownloadDocument>());
      expect((scan as DownloadDocument).suggestedFileName, 'passport_1.png');

      for (final ext in const <String>[
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'csv',
        'rtf',
        'odt',
        'ods',
        'zip',
      ]) {
        final url = 'https://samad-crm.vercel.app/exports/report.$ext';
        final action = releasePolicy.classify(url);
        expect(action, isA<DownloadDocument>(), reason: 'Expected download for .$ext');
        expect((action as DownloadDocument).suggestedFileName, 'report.$ext');
      }
    });

    test('does not hijack third-party PDF links into internal downloader', () {
      final externalPdf = releasePolicy.classify(
        'https://third-party.example.com/public.pdf',
      );
      expect(externalPdf, isA<OpenExternalApp>());
      expect((externalPdf as OpenExternalApp).kind, ExternalLinkKind.browser);
    });
  });

  group('UrlPolicy - debug vs release localhost & HTTP downgrade', () {
    test('allows localhost and 10.0.2.2 HTTP only in debug mode', () {
      for (final url in const <String>[
        'http://localhost:3000/crm',
        'http://127.0.0.1:3000/lk',
        'http://10.0.2.2:3000/crm/login',
      ]) {
        expect(
          debugPolicy.classify(url),
          isA<AllowInWebView>(),
          reason: 'Debug should allow $url',
        );
        expect(
          releasePolicy.classify(url),
          isNot(isA<AllowInWebView>()),
          reason: 'Release MUST NOT allow internal $url',
        );
      }
    });

    test('blocks HTTP downgrade to production Samad host in both modes', () {
      expect(
        releasePolicy.classify('http://samad-crm.vercel.app/crm'),
        isA<BlockUrl>(),
      );
      expect(
        debugPolicy.classify('http://samad-crm.vercel.app/crm'),
        isA<BlockUrl>(),
      );
    });

    test('AppConfig ignores non-HTTPS BASE_URL in release builds', () {
      final config = AppConfig(
        baseUri: Uri.parse('http://10.0.2.2:3000'),
        isDebug: false,
      );
      expect(config.baseUri.toString(), AppConfig.defaultBaseUrl);
      expect(config.allowedHosts.contains('10.0.2.2'), isFalse);
      expect(config.allowedHosts.contains('localhost'), isFalse);
    });

    test('AppConfig accepts local HTTP BASE_URL in debug builds', () {
      final config = AppConfig(
        baseUri: Uri.parse('http://10.0.2.2:3000/'),
        isDebug: true,
      );
      expect(config.baseUri.toString(), 'http://10.0.2.2:3000');
      expect(config.allowedOrigins.contains('http://10.0.2.2:3000'), isTrue);
      expect(config.isCustomEnvironment, isTrue);
      expect(config.environmentLabel, 'LOCAL');
    });
  });

  group('AppConfig - staging isolation & environment metadata', () {
    test('does not allow prod host internally when BASE_URL targets staging', () {
      final stagingConfig = AppConfig(
        baseUri: Uri.parse('https://staging.samad.tj'),
        isDebug: false,
      );
      final stagingPolicy = UrlPolicy(stagingConfig);

      expect(stagingConfig.isCustomEnvironment, isTrue);
      expect(stagingConfig.environmentLabel, 'STAGING');
      expect(
        stagingConfig.allowedHosts.contains('samad-crm.vercel.app'),
        isFalse,
      );
      expect(
        stagingPolicy.classify('https://staging.samad.tj/crm'),
        isA<AllowInWebView>(),
      );
      expect(
        stagingPolicy.classify('https://samad-crm.vercel.app/crm'),
        isA<OpenExternalApp>(),
      );
    });

    test('prod config reports non-custom with null environmentLabel', () {
      final prodConfig = AppConfig(
        baseUri: Uri.parse(AppConfig.defaultBaseUrl),
        isDebug: false,
      );
      expect(prodConfig.isCustomEnvironment, isFalse);
      expect(prodConfig.environmentLabel, isNull);
    });

    test('derives concise uppercase environmentLabel for dev, custom, and port overrides', () {
      expect(
        AppConfig(
          baseUri: Uri.parse('https://preview-123.vercel.app'),
          isDebug: false,
        ).environmentLabel,
        'DEV',
      );
      expect(
        AppConfig(
          baseUri: Uri.parse('https://very-long-client-sandbox.example.com'),
          isDebug: false,
        ).environmentLabel,
        'VERY-LONG-',
      );
      final customPort = AppConfig(
        baseUri: Uri.parse('https://samad-crm.vercel.app:8443'),
        isDebug: false,
      );
      expect(customPort.isCustomEnvironment, isTrue);
    });
  });
}
