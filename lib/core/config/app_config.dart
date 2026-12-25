import 'package:flutter/foundation.dart';

/// Major sections available inside the Samad web workspace.
enum AppSection {
  crm(id: 'crm', path: '/crm', label: 'CRM', shortLabel: 'CRM'),
  lk(
    id: 'lk',
    path: '/lk',
    label: 'Кабинет покупателя',
    shortLabel: 'Кабинет',
  ),
  // `id` stays 'admin' so a start section saved by app versions <= 1.0.1 still resolves.
  settings(
    id: 'admin',
    path: '/crm/modules',
    label: 'Настройки CRM',
    shortLabel: 'Настройки',
  ),
  site(id: 'site', path: '/', label: 'Сайт Samad', shortLabel: 'Сайт');

  const AppSection({
    required this.id,
    required this.path,
    required this.label,
    required this.shortLabel,
  });

  /// CRM screens grouped under "Настройки" in the web sidebar (`navParent: modules`).
  static const Set<String> _settingsPaths = <String>{
    '/crm/modules',
    '/crm/users',
    '/crm/rules',
    '/crm/sms',
    '/crm/audit',
    '/crm/activity',
  };

  final String id;
  final String path;
  final String label;
  final String shortLabel;

  /// Resolves a persisted section identifier back to an [AppSection].
  static AppSection fromId(String? id) {
    for (final section in values) {
      if (section.id == id) {
        return section;
      }
    }
    return AppSection.crm;
  }

  /// Infers the active [AppSection] from a normalized URL path.
  static AppSection fromPath(String path) {
    final normalized = path.isEmpty ? '/' : path.toLowerCase();
    if (_settingsPaths.contains(normalized)) {
      return AppSection.settings;
    }
    if (normalized == '/lk' || normalized.startsWith('/lk/')) {
      return AppSection.lk;
    }
    if (normalized == '/crm' || normalized.startsWith('/crm/')) {
      return AppSection.crm;
    }
    return AppSection.site;
  }
}

/// Immutable runtime configuration for the Samad WebView wrapper.
@immutable
class AppConfig {
  AppConfig({
    required Uri baseUri,
    String startPath = defaultStartPath,
    Iterable<String> customAllowedHosts = const <String>[],
    this.isDebug = kDebugMode,
  }) : baseUri = _normalizeBaseUri(baseUri, isDebug: isDebug),
       startPath = normalizePath(startPath),
       allowedHosts = Set<String>.unmodifiable(
         _buildAllowedHosts(
           baseUri: _normalizeBaseUri(baseUri, isDebug: isDebug),
           customAllowedHosts: customAllowedHosts,
           isDebug: isDebug,
         ),
       );

  /// Reads `--dart-define` values with safe production defaults.
  factory AppConfig.fromEnvironment({bool isDebug = kDebugMode}) {
    const rawBaseUrl = String.fromEnvironment(
      'BASE_URL',
      defaultValue: defaultBaseUrl,
    );
    const rawStartPath = String.fromEnvironment(
      'START_PATH',
      defaultValue: defaultStartPath,
    );
    const rawCustomHosts = String.fromEnvironment('CUSTOM_ALLOWED_HOSTS');

    final parsedBase = Uri.tryParse(rawBaseUrl.trim());
    final safeBase = parsedBase != null
        ? _normalizeBaseUri(parsedBase, isDebug: isDebug)
        : Uri.parse(defaultBaseUrl);

    final extraHosts = rawCustomHosts
        .split(',')
        .map((host) => host.trim().toLowerCase())
        .where((host) => host.isNotEmpty);

    return AppConfig(
      baseUri: safeBase,
      startPath: rawStartPath,
      customAllowedHosts: extraHosts,
      isDebug: isDebug,
    );
  }

  static const String defaultBaseUrl = 'https://www.samad.tj';
  static const String defaultStartPath = '/crm';
  static const String privacyPath = '/privacy';
  static const String deleteAccountPath = '/delete-account';
  static const String jsBridgeChannelName = 'SamadBridge';

  /// Same-origin API proxy prefix used by Samad web app so session cookies
  /// (`__Host-samad_session`, `__Host-samad_admin`) remain first-party.
  static const String apiPathPrefix = '/api';

  /// Maximum size accepted for direct HTTP document downloads (50 MB).
  static const int maxDownloadBytes = 50 * 1024 * 1024;

  /// Maximum size accepted for JS-bridged `blob:` downloads (20 MB).
  static const int maxBlobDownloadBytes = 20 * 1024 * 1024;

  /// Network timeout for file downloads.
  static const Duration downloadTimeout = Duration(seconds: 45);

  /// Local development hosts permitted ONLY when [isDebug] is true.
  static const Set<String> debugLocalHosts = <String>{
    'localhost',
    '127.0.0.1',
    '10.0.2.2',
  };

  final Uri baseUri;
  final String startPath;
  final Set<String> allowedHosts;
  final bool isDebug;

  /// True when the app is pointed at a non-production `BASE_URL` or host.
  bool get isCustomEnvironment =>
      baseUri.host.toLowerCase() != Uri.parse(defaultBaseUrl).host.toLowerCase() ||
      baseUri.scheme.toLowerCase() != 'https' ||
      (baseUri.hasPort && baseUri.port != 443);

  /// Short uppercase label shown only for non-production environments.
  ///
  /// Returns `null` on production (`https://www.samad.tj`).
  String? get environmentLabel {
    if (!isCustomEnvironment) {
      return null;
    }
    final host = baseUri.host.toLowerCase();
    if (debugLocalHosts.contains(host)) {
      return 'LOCAL';
    }
    if (host.contains('staging') || host.contains('stage')) {
      return 'STAGING';
    }
    if (host.contains('dev') || host.contains('preview')) {
      return 'DEV';
    }
    final firstLabel = host.split('.').first.replaceAll(RegExp(r'[^a-z0-9-]'), '');
    if (firstLabel.isEmpty) {
      return 'CUSTOM';
    }
    final upper = firstLabel.toUpperCase();
    return upper.length > 10 ? upper.substring(0, 10) : upper;
  }

  /// Initial URI opened when launching the app without a custom section.
  Uri get startUri => resolvePath(startPath);

  /// Resolves a relative app path against [baseUri] without escaping origin.
  Uri resolvePath(String path) {
    final normalized = normalizePath(path);
    final resolved = baseUri.resolve(normalized);
    if (!isAllowedInternalUri(resolved)) {
      return baseUri.replace(path: defaultStartPath, query: '', fragment: '');
    }
    return resolved;
  }

  /// Resolves the canonical URI for an [AppSection].
  Uri sectionUri(AppSection section) => resolvePath(section.path);

  /// Returns true only on exact host match (prevents suffix/prefix spoofing).
  bool isAllowedInternalHost(String host) {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) {
      return false;
    }
    return allowedHosts.contains(normalized);
  }

  /// Checks whether [uri] is a safe first-party Samad navigation target.
  ///
  /// Enforces HTTPS in release builds, rejects embedded credentials (`user@`),
  /// and allows HTTP solely for local development hosts when [isDebug] is true.
  bool isAllowedInternalUri(Uri uri) {
    if (uri.userInfo.isNotEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.trim().toLowerCase();
    if (!isAllowedInternalHost(host)) {
      return false;
    }
    if (scheme == 'https') {
      return true;
    }
    if (scheme == 'http' && isDebug && debugLocalHosts.contains(host)) {
      return true;
    }
    return false;
  }

  /// Allowed origins (`scheme://host[:port]`) for strict JS origin checks.
  Set<String> get allowedOrigins {
    final origins = <String>{_originOf(baseUri)};
    for (final host in allowedHosts) {
      origins.add('https://$host');
      if (isDebug && debugLocalHosts.contains(host)) {
        final portSuffix =
            baseUri.hasPort && baseUri.host.toLowerCase() == host
            ? ':${baseUri.port}'
            : '';
        origins.add('http://$host$portSuffix');
      }
    }
    return Set<String>.unmodifiable(origins);
  }

  /// Ensures a relative path starts with a single `/` and is not protocol-relative.
  static String normalizePath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty || trimmed == '/') {
      return '/';
    }
    if (trimmed.startsWith('//') || trimmed.contains('://')) {
      return defaultStartPath;
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  static Uri _normalizeBaseUri(Uri candidate, {required bool isDebug}) {
    final scheme = candidate.scheme.toLowerCase();
    final host = candidate.host.trim().toLowerCase();
    if (host.isEmpty || candidate.userInfo.isNotEmpty) {
      return Uri.parse(defaultBaseUrl);
    }
    final isHttps = scheme == 'https';
    final isDebugHttp =
        scheme == 'http' && isDebug && debugLocalHosts.contains(host);
    if (!isHttps && !isDebugHttp) {
      return Uri.parse(defaultBaseUrl);
    }
    final trimmedPath = candidate.path.endsWith('/')
        ? candidate.path.substring(0, candidate.path.length - 1)
        : candidate.path;
    return candidate.replace(
      scheme: scheme,
      host: host,
      path: trimmedPath,
      query: null,
      fragment: null,
    );
  }

  static Set<String> _buildAllowedHosts({
    required Uri baseUri,
    required Iterable<String> customAllowedHosts,
    required bool isDebug,
  }) {
    // Isolate non-prod environments: only trust the configured base host,
    // explicit CUSTOM_ALLOWED_HOSTS, and debug-only local development hosts.
    final hosts = <String>{baseUri.host.toLowerCase()};
    for (final rawHost in customAllowedHosts) {
      final sanitized = _sanitizeHost(rawHost);
      if (sanitized != null) {
        hosts.add(sanitized);
      }
    }
    if (isDebug) {
      hosts.addAll(debugLocalHosts);
    }
    return hosts;
  }

  static String? _sanitizeHost(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty ||
        lower.contains('/') ||
        lower.contains('@') ||
        lower.contains('*') ||
        lower.contains(' ')) {
      return null;
    }
    final parsed = Uri.tryParse('https://$lower');
    if (parsed == null || parsed.host.isEmpty) {
      return null;
    }
    return parsed.host.toLowerCase();
  }

  static String _originOf(Uri uri) {
    final isDefaultPort =
        !uri.hasPort ||
        (uri.scheme == 'https' && uri.port == 443) ||
        (uri.scheme == 'http' && uri.port == 80);
    final portPart = isDefaultPort ? '' : ':${uri.port}';
    return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$portPart';
  }
}
