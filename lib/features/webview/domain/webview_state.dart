import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/webview_error.dart';
import '../../../core/services/download_service.dart';

/// Semantic severity for transient native toast/snackbar messages.
enum NoticeKind { info, success, warning, error }

/// One-shot transient notice emitted by the WebView controller.
@immutable
class WebViewNotice {
  const WebViewNotice({
    required this.id,
    required this.message,
    this.kind = NoticeKind.info,
  });

  final int id;
  final String message;
  final NoticeKind kind;
}

/// Immutable UI state snapshot for the Samad WebView screen.
@immutable
class WebViewState {
  const WebViewState({
    required this.progress,
    required this.isLoading,
    required this.isInitialLoad,
    required this.currentUrl,
    required this.pageTitle,
    required this.canGoBack,
    required this.canGoForward,
    required this.isOffline,
    required this.downloadStatus,
    required this.pullToRefreshEnabled,
    required this.currentSection,
    this.error,
    this.notice,
    this.webThemeBrightness,
  });

  factory WebViewState.initial({
    required Uri startUri,
    required AppSection initialSection,
  }) => WebViewState(
    progress: 0,
    isLoading: true,
    isInitialLoad: true,
    currentUrl: startUri.toString(),
    pageTitle: 'Samad',
    canGoBack: false,
    canGoForward: false,
    isOffline: false,
    downloadStatus: const DownloadStatus.idle(),
    pullToRefreshEnabled: false,
    currentSection: initialSection,
  );

  final int progress;
  final bool isLoading;
  final bool isInitialLoad;
  final String currentUrl;
  final String pageTitle;
  final bool canGoBack;
  final bool canGoForward;
  final AppWebViewError? error;
  final bool isOffline;
  final DownloadStatus downloadStatus;
  final WebViewNotice? notice;
  final bool pullToRefreshEnabled;
  final AppSection currentSection;
  final Brightness? webThemeBrightness;

  bool get hasError => error != null;

  WebViewState copyWith({
    int? progress,
    bool? isLoading,
    bool? isInitialLoad,
    String? currentUrl,
    String? pageTitle,
    bool? canGoBack,
    bool? canGoForward,
    AppWebViewError? error,
    bool clearError = false,
    bool? isOffline,
    DownloadStatus? downloadStatus,
    WebViewNotice? notice,
    bool clearNotice = false,
    bool? pullToRefreshEnabled,
    AppSection? currentSection,
    Brightness? webThemeBrightness,
    bool clearWebThemeBrightness = false,
  }) {
    return WebViewState(
      progress: progress ?? this.progress,
      isLoading: isLoading ?? this.isLoading,
      isInitialLoad: isInitialLoad ?? this.isInitialLoad,
      currentUrl: currentUrl ?? this.currentUrl,
      pageTitle: pageTitle ?? this.pageTitle,
      canGoBack: canGoBack ?? this.canGoBack,
      canGoForward: canGoForward ?? this.canGoForward,
      error: clearError ? null : (error ?? this.error),
      isOffline: isOffline ?? this.isOffline,
      downloadStatus: downloadStatus ?? this.downloadStatus,
      notice: clearNotice ? null : (notice ?? this.notice),
      pullToRefreshEnabled: pullToRefreshEnabled ?? this.pullToRefreshEnabled,
      currentSection: currentSection ?? this.currentSection,
      webThemeBrightness: clearWebThemeBrightness
          ? null
          : (webThemeBrightness ?? this.webThemeBrightness),
    );
  }
}
