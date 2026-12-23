import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Semantic category for WebView, HTTP, and connectivity failures.
enum WebViewErrorKind {
  noInternet,
  timeout,
  serverError,
  sslError,
  forbidden,
  notFound,
  cancelled,
  unknown,
}

/// User-facing Russian error model mapped from platform WebView/HTTP failures.
@immutable
class AppWebViewError {
  const AppWebViewError({
    required this.kind,
    required this.title,
    required this.description,
    required this.isRetryable,
    this.statusCode,
    this.failedUrl,
    this.isMainFrame = true,
  });

  factory AppWebViewError.offline({String? url}) => AppWebViewError(
    kind: WebViewErrorKind.noInternet,
    title: 'Нет подключения к интернету',
    description:
        'Проверьте Wi-Fi или мобильную сеть и попробуйте загрузить страницу снова.',
    isRetryable: true,
    failedUrl: url,
  );

  /// Maps platform [WebResourceError] codes (Android WebView + iOS WKWebView).
  factory AppWebViewError.fromWebResourceError({
    required int errorCode,
    required String description,
    required WebResourceErrorType? errorType,
    String? url,
    bool isMainFrame = true,
  }) {
    // iOS NSURLErrorCancelled (-999) occurs naturally on fast redirects/navigations.
    if (errorCode == -999) {
      return AppWebViewError(
        kind: WebViewErrorKind.cancelled,
        title: 'Загрузка прервана',
        description: 'Переход был отменён до завершения загрузки.',
        isRetryable: true,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }

    // SSL/TLS errors are never bypassed.
    if (errorType == WebResourceErrorType.failedSslHandshake ||
        (errorCode <= -1200 && errorCode >= -1206) ||
        errorCode == -11) {
      return AppWebViewError(
        kind: WebViewErrorKind.sslError,
        title: 'Небезопасное соединение',
        description:
            'Не удалось проверить сертификат сервера. Проверьте дату и время на устройстве или смените сеть.',
        isRetryable: false,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }

    // Timeouts (Android -8, iOS -1001).
    if (errorType == WebResourceErrorType.timeout ||
        errorCode == -8 ||
        errorCode == -1001) {
      return AppWebViewError(
        kind: WebViewErrorKind.timeout,
        title: 'Сервер не отвечает',
        description:
            'Превышено время ожидания ответа. Повторите попытку через несколько секунд.',
        isRetryable: true,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }

    // Host lookup / connection / offline (Android -2, -6, -7; iOS -1003..-1009).
    if (errorType == WebResourceErrorType.hostLookup ||
        errorType == WebResourceErrorType.connect ||
        errorCode == -2 ||
        errorCode == -6 ||
        errorCode == -7 ||
        errorCode == -1003 ||
        errorCode == -1004 ||
        errorCode == -1005 ||
        errorCode == -1009) {
      return AppWebViewError(
        kind: WebViewErrorKind.noInternet,
        title: 'Нет связи с сервером',
        description:
            'Проверьте подключение к интернету и убедитесь, что сайт Samad доступен.',
        isRetryable: true,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }

    // File not found (-14).
    if (errorType == WebResourceErrorType.fileNotFound || errorCode == -14) {
      return AppWebViewError(
        kind: WebViewErrorKind.notFound,
        title: 'Страница не найдена',
        description: 'Запрошенный адрес недоступен или был перемещён.',
        isRetryable: false,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }

    return AppWebViewError(
      kind: WebViewErrorKind.unknown,
      title: 'Не удалось открыть страницу',
      description:
          'Произошла ошибка загрузки. Попробуйте обновить страницу или открыть её в браузере.',
      isRetryable: true,
      failedUrl: url,
      isMainFrame: isMainFrame,
    );
  }

  /// Maps HTTP error status codes (4xx/5xx) to clear Russian copy.
  factory AppWebViewError.fromHttpStatus({
    required int statusCode,
    String? url,
    bool isMainFrame = true,
  }) {
    if (statusCode == 401 || statusCode == 403) {
      return AppWebViewError(
        kind: WebViewErrorKind.forbidden,
        title: 'Доступ ограничен',
        description:
            'Сессия истекла или недостаточно прав. Войдите в систему повторно.',
        isRetryable: true,
        statusCode: statusCode,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }
    if (statusCode == 404) {
      return AppWebViewError(
        kind: WebViewErrorKind.notFound,
        title: 'Страница не найдена',
        description: 'Запрошенный раздел не найден (код 404).',
        isRetryable: false,
        statusCode: statusCode,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }
    if (statusCode == 408 || statusCode == 504) {
      return AppWebViewError(
        kind: WebViewErrorKind.timeout,
        title: 'Сервер долго отвечает',
        description: 'Превышено время ожидания (код $statusCode). Повторите попытку.',
        isRetryable: true,
        statusCode: statusCode,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }
    if (statusCode >= 500) {
      return AppWebViewError(
        kind: WebViewErrorKind.serverError,
        title: 'Временная ошибка сервера',
        description:
            'Сервер Samad сейчас недоступен (код $statusCode). Попробуйте обновить позже.',
        isRetryable: true,
        statusCode: statusCode,
        failedUrl: url,
        isMainFrame: isMainFrame,
      );
    }
    return AppWebViewError(
      kind: WebViewErrorKind.unknown,
      title: 'Ошибка загрузки ($statusCode)',
      description: 'Не удалось получить страницу. Повторите попытку.',
      isRetryable: true,
      statusCode: statusCode,
      failedUrl: url,
      isMainFrame: isMainFrame,
    );
  }

  final WebViewErrorKind kind;
  final String title;
  final String description;
  final bool isRetryable;
  final int? statusCode;
  final String? failedUrl;
  final bool isMainFrame;

  bool get isCancelled => kind == WebViewErrorKind.cancelled;
}
