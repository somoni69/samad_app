import 'package:flutter/foundation.dart';

import '../navigation/url_policy.dart';

/// Parsed push notification payload with safe in-app route resolution.
@immutable
class PushNotificationPayload {
  const PushNotificationPayload({
    this.title,
    this.body,
    this.path,
  });

  final String? title;
  final String? body;
  final String? path;

  /// Parses a push data map, retaining [path] only when it resolves to an
  /// allowed internal Samad page under [urlPolicy].
  factory PushNotificationPayload.fromMap(
    Map<String, Object?> data, {
    required UrlPolicy urlPolicy,
  }) {
    final rawTitle = data['title'];
    final rawBody = data['body'];
    final rawPath = data['path'] ?? data['route'] ?? data['url'];

    String? safePath;
    if (rawPath is String) {
      final resolved = resolveCandidatePath(rawPath, urlPolicy: urlPolicy);
      if (resolved != null) {
        safePath = resolved.hasQuery
            ? '${resolved.path}?${resolved.query}'
            : resolved.path;
      }
    }

    return PushNotificationPayload(
      title: rawTitle is String && rawTitle.trim().isNotEmpty
          ? rawTitle.trim()
          : null,
      body: rawBody is String && rawBody.trim().isNotEmpty
          ? rawBody.trim()
          : null,
      path: safePath,
    );
  }

  /// Resolves [path] into a validated internal Samad [Uri], or `null` if invalid.
  Uri? resolveSafeUri(UrlPolicy urlPolicy) {
    final raw = path;
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    return resolveCandidatePath(raw, urlPolicy: urlPolicy);
  }

  /// Validates either a relative path (`/crm/leads`) or a full first-party URL.
  static Uri? resolveCandidatePath(
    String raw, {
    required UrlPolicy urlPolicy,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('//')) {
      return null;
    }
    final Uri candidate;
    if (trimmed.startsWith('/')) {
      candidate = urlPolicy.config.baseUri.resolve(trimmed);
    } else {
      final parsed = Uri.tryParse(trimmed);
      if (parsed == null || parsed.scheme.isEmpty) {
        return null;
      }
      candidate = parsed;
    }
    final action = urlPolicy.classifyUri(candidate);
    if (action is AllowInWebView && action.uri.scheme.toLowerCase() != 'about') {
      return action.uri;
    }
    return null;
  }
}

/// Abstract contract for future FCM / APNs push notification integration.
abstract interface class PushNotificationService {
  Future<void> initialize();
  Future<String?> getToken();
  Stream<PushNotificationPayload> get onNotificationTap;
  Future<void> dispose();
}

/// Default no-op implementation used until Firebase / APNs credentials exist.
class NoOpPushNotificationService implements PushNotificationService {
  const NoOpPushNotificationService();

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<PushNotificationPayload> get onNotificationTap =>
      const Stream<PushNotificationPayload>.empty();

  @override
  Future<void> dispose() async {}
}
