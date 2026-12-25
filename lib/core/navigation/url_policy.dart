import 'package:flutter/foundation.dart';

import '../config/app_config.dart';

/// Category of an external link handed off to the OS via `url_launcher`.
enum ExternalLinkKind { phone, email, sms, messenger, browser }

/// Decision returned by [UrlPolicy] for a navigation or link request.
@immutable
sealed class UrlAction {
  const UrlAction();
}

/// Safe first-party page allowed to load inside the embedded WebView.
final class AllowInWebView extends UrlAction {
  const AllowInWebView(this.uri);

  final Uri uri;
}

/// Link that must open in an external native app or system browser.
final class OpenExternalApp extends UrlAction {
  const OpenExternalApp(this.uri, {required this.kind});

  final Uri uri;
  final ExternalLinkKind kind;
}

/// First-party file/export URL to download natively with scoped cookie forwarding.
final class DownloadDocument extends UrlAction {
  const DownloadDocument(this.uri, {this.suggestedFileName});

  final Uri uri;
  final String? suggestedFileName;
}

/// Disallowed or malformed URL that must never navigate or launch.
final class BlockUrl extends UrlAction {
  const BlockUrl(this.uri, {required this.reason});

  final Uri? uri;
  final String reason;
}

/// Strict URL classifier governing WebView navigation and link routing.
class UrlPolicy {
  const UrlPolicy(this.config);

  final AppConfig config;

  static const Set<String> _blockedSchemes = <String>{
    'javascript',
    'vbscript',
    'file',
    'content',
    'data',
    'blob',
    'intent',
    'ftp',
    'ftps',
    'ws',
    'wss',
    'chrome',
    'filesystem',
    'view-source',
    'jar',
  };

  static const Set<String> _messengerHosts = <String>{
    'wa.me',
    'www.wa.me',
    'api.whatsapp.com',
    't.me',
    'www.t.me',
    'telegram.me',
    'www.telegram.me',
  };

  static const Set<String> _downloadExtensions = <String>{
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
  };

  /// Parses and classifies a raw URL string.
  UrlAction classify(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return const BlockUrl(null, reason: 'Пустая ссылка.');
    }
    if (_containsControlChars(trimmed)) {
      return const BlockUrl(null, reason: 'Недопустимые символы в ссылке.');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.isEmpty) {
      return const BlockUrl(null, reason: 'Некорректный формат ссылки.');
    }
    return classifyUri(uri);
  }

  /// Classifies a parsed [Uri].
  UrlAction classifyUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();

    if (_blockedSchemes.contains(scheme)) {
      return BlockUrl(uri, reason: 'Схема «$scheme:» запрещена.');
    }

    if (scheme == 'about') {
      if (uri.toString().toLowerCase() == 'about:blank') {
        return AllowInWebView(uri);
      }
      return BlockUrl(uri, reason: 'Служебная страница заблокирована.');
    }

    switch (scheme) {
      case 'tel':
        return _isValidTel(uri)
            ? OpenExternalApp(uri, kind: ExternalLinkKind.phone)
            : BlockUrl(uri, reason: 'Некорректный номер телефона.');
      case 'mailto':
        return OpenExternalApp(uri, kind: ExternalLinkKind.email);
      case 'sms':
      case 'smsto':
        return OpenExternalApp(uri, kind: ExternalLinkKind.sms);
      case 'tg':
      case 'whatsapp':
        return OpenExternalApp(uri, kind: ExternalLinkKind.messenger);
      case 'http':
      case 'https':
        return _classifyWebUri(uri, scheme: scheme);
      default:
        return BlockUrl(uri, reason: 'Неподдерживаемая схема «$scheme:».');
    }
  }

  /// Whether a non-main-frame request may load as embedded content.
  ///
  /// iOS reports iframes (contract preview via `srcdoc`, third-party 3D tours)
  /// and `target="_blank"` links alike as non-main-frame. Links allowed here are
  /// re-requested in the main frame by the plugin, where [classify] applies.
  bool isEmbeddableFrameUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.userInfo.isNotEmpty) {
      return false;
    }
    switch (uri.scheme.toLowerCase()) {
      case 'about':
        final path = uri.path.toLowerCase();
        return path == 'blank' || path == 'srcdoc';
      case 'https':
        return uri.host.isNotEmpty;
      case 'http':
        return config.isAllowedInternalUri(uri);
      default:
        return false;
    }
  }

  UrlAction _classifyWebUri(Uri uri, {required String scheme}) {
    if (uri.host.trim().isEmpty || uri.userInfo.isNotEmpty) {
      return BlockUrl(uri, reason: 'Недопустимый адрес ссылки.');
    }

    final host = uri.host.trim().toLowerCase();

    // Prevent HTTP downgrade navigation to internal Samad hosts in release mode.
    if (scheme == 'http' && config.isAllowedInternalHost(host)) {
      if (!config.isAllowedInternalUri(uri)) {
        return BlockUrl(
          uri,
          reason: 'Незащищённое HTTP-подключение запрещено.',
        );
      }
    }

    if (scheme == 'https' && _messengerHosts.contains(host)) {
      return OpenExternalApp(uri, kind: ExternalLinkKind.messenger);
    }

    if (config.isAllowedInternalUri(uri)) {
      if (isDownloadUri(uri)) {
        return DownloadDocument(
          uri,
          suggestedFileName: _suggestFileName(uri),
        );
      }
      return AllowInWebView(uri);
    }

    // Any non-internal http/https link leaves the authenticated WebView.
    return OpenExternalApp(uri, kind: ExternalLinkKind.browser);
  }

  /// True when an internal Samad URI points to a downloadable document or scan.
  bool isDownloadUri(Uri uri) {
    final path = uri.path.toLowerCase();

    // Backend PDF/DOCX exports: /api/documents/:kind/:id?format=pdf|docx
    if (path.startsWith('${AppConfig.apiPathPrefix}/documents/')) {
      final format = uri.queryParameters['format']?.toLowerCase();
      if (format == 'json') {
        return false;
      }
      return true;
    }

    // Authenticated stored scans: /api/files/scans/:name
    if (path.startsWith('${AppConfig.apiPathPrefix}/files/scans/')) {
      return true;
    }

    final lastSegment = uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last.toLowerCase()
        : '';
    final dotIndex = lastSegment.lastIndexOf('.');
    if (dotIndex > 0 && dotIndex < lastSegment.length - 1) {
      final ext = lastSegment.substring(dotIndex + 1);
      if (_downloadExtensions.contains(ext)) {
        return true;
      }
    }

    return false;
  }

  static String? _suggestFileName(Uri uri) {
    if (uri.pathSegments.isEmpty) {
      return null;
    }
    final last = uri.pathSegments.last;
    if (last.isEmpty) {
      return null;
    }
    final path = uri.path.toLowerCase();
    if (path.startsWith('${AppConfig.apiPathPrefix}/documents/')) {
      final format = uri.queryParameters['format']?.toLowerCase();
      final kind = uri.pathSegments.length >= 3 ? uri.pathSegments[2] : 'doc';
      final ext = format == 'docx' ? 'docx' : 'pdf';
      return 'samad-$kind-$last.$ext';
    }
    return last;
  }

  static bool _isValidTel(Uri uri) {
    final raw = uri.path.isNotEmpty ? uri.path : uri.toString().substring(4);
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 3 && digits.length <= 20;
  }

  static bool _containsControlChars(String value) {
    for (final unit in value.codeUnits) {
      if (unit < 0x20 || unit == 0x7F) {
        return true;
      }
    }
    return false;
  }
}
