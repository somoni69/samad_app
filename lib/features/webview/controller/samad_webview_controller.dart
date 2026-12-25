import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/app_preferences.dart';
import '../../../core/errors/webview_error.dart';
import '../../../core/navigation/url_policy.dart';
import '../../../core/services/biometric_lock_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/deep_link_service.dart';
import '../../../core/services/download_service.dart';
import '../../../core/services/external_launcher.dart';
import '../../../core/services/print_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/utils/js_helpers.dart';
import '../domain/webview_state.dart';

/// Orchestrates the embedded Samad WebView, strict URL routing, downloads,
/// native printing, biometric lock, deep links, Android file uploads,
/// connectivity tracking, and the origin-checked JS bridge.
class SamadWebViewController extends ChangeNotifier {
  SamadWebViewController({
    required this.config,
    required this.preferences,
    UrlPolicy? urlPolicy,
    ExternalLauncher? externalLauncher,
    DownloadService? downloadService,
    PrintService? printService,
    BiometricLockService? biometricLockService,
    DeepLinkService? deepLinkService,
    ConnectivityService? connectivityService,
    this._defaultShareOriginProvider,
    bool autoInitialize = true,
  }) : urlPolicy = urlPolicy ?? UrlPolicy(config),
       _externalLauncher = externalLauncher ?? const ExternalLauncher(),
       _downloadService = downloadService ?? DownloadService(config: config),
       _ownsDownloadService = downloadService == null,
       _biometricLockService = biometricLockService ?? BiometricLockService(),
       _connectivityService = connectivityService ?? ConnectivityService(),
       _state = WebViewState.initial(
         startUri: _resolveInitialUri(config, preferences),
         initialSection: AppSection.fromPath(
           _resolveInitialUri(config, preferences).path,
         ),
       ) {
    _printService = printService ?? PrintService(downloadService: _downloadService);
    _deepLinkService = deepLinkService ?? DeepLinkService(urlPolicy: this.urlPolicy);
    if (autoInitialize) {
      unawaited(initialize());
    }
  }

  static const int _maxBridgeMessageLength = 512 * 1024;
  static const int _maxConcurrentBlobTransfers = 2;
  static const int _maxConcurrentPrintTransfers = 2;
  static const int _maxShareTextLength = 4000;
  static const Duration _initialLoadTimeout = Duration(seconds: 22);
  static const Duration _firstPaintPollInterval = Duration(milliseconds: 80);
  static const Duration _blobTransferTtl = Duration(seconds: 30);
  static const Duration _autoReconnectCooldown = Duration(seconds: 6);
  static const Set<String> _nonDocumentExtensions = <String>{
    'js',
    'mjs',
    'css',
    'png',
    'jpg',
    'jpeg',
    'webp',
    'gif',
    'svg',
    'ico',
    'woff',
    'woff2',
    'ttf',
    'otf',
    'eot',
    'json',
    'map',
    'webmanifest',
    'txt',
    'xml',
  };

  final AppConfig config;
  final AppPreferences preferences;
  final UrlPolicy urlPolicy;
  final ExternalLauncher _externalLauncher;
  final DownloadService _downloadService;
  final bool _ownsDownloadService;
  late final PrintService _printService;
  final BiometricLockService _biometricLockService;
  late final DeepLinkService _deepLinkService;
  final ConnectivityService _connectivityService;
  final Rect Function()? _defaultShareOriginProvider;

  late final WebViewController _webViewController;
  final WebViewCookieManager _cookieManager = WebViewCookieManager();

  WebViewState _state;
  bool _initialized = false;
  bool _disposed = false;
  bool _isReloadingOnReconnect = false;
  bool _autoRetryAttemptedForOffline = false;
  DateTime? _lastAutoRetryAt;
  int _noticeSeq = 0;
  Uri? _pendingMainFrameUri;
  Uri? _pendingDeepLinkUri;
  Timer? _initialLoadTimer;
  Timer? _firstPaintTimer;
  bool _firstPaintProbeRunning = false;
  late final String _bridgeScript = JsHelpers.buildBridgeScript(config);
  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<Uri>? _deepLinkSub;
  final Map<String, _PendingBlobTransfer> _pendingBlobs =
      <String, _PendingBlobTransfer>{};
  final Map<String, _PendingPrintTransfer> _pendingPrints =
      <String, _PendingPrintTransfer>{};

  /// Shows a native dialog for the page's `confirm()`; `false` when unset.
  Future<bool> Function(String message)? onJsConfirm;

  /// Shows a native dialog for the page's `alert()`.
  Future<void> Function(String message)? onJsAlert;

  static const MethodChannel _deviceChannel = MethodChannel(
    'tj.samad.samad_app/device',
  );
  bool _useHybridComposition = false;

  /// Platform parameters for the `WebViewWidget`.
  ///
  /// On Android 10+ hybrid composition scrolls far smoother than the default
  /// texture mode; older versions copy every frame through main memory.
  PlatformWebViewWidgetCreationParams get webViewWidgetParams {
    final platform = webViewController.platform;
    return platform is AndroidWebViewController
        ? AndroidWebViewWidgetCreationParams(
            controller: platform,
            displayWithHybridComposition: _useHybridComposition,
          )
        : PlatformWebViewWidgetCreationParams(controller: platform);
  }

  Future<bool> _supportsFastHybridComposition() async {
    if (kIsWeb || !Platform.isAndroid) {
      return false;
    }
    try {
      return (await _deviceChannel.invokeMethod<int>('sdkInt') ?? 0) >= 29;
    } catch (_) {
      return false;
    }
  }

  Widget? _fullscreenWidget;
  VoidCallback? _exitFullscreen;

  /// Android view for the page's `requestFullscreen()`, or null when inactive.
  Widget? get fullscreenWidget => _fullscreenWidget;

  /// Leaves page fullscreen. Returns `false` when it was not active.
  bool exitFullscreen() {
    if (_fullscreenWidget == null) {
      return false;
    }
    final exit = _exitFullscreen;
    _setFullscreen(null, null);
    exit?.call();
    return true;
  }

  void _setFullscreen(Widget? widget, VoidCallback? exit) {
    if (_disposed) {
      return;
    }
    _fullscreenWidget = widget;
    _exitFullscreen = exit;
    notifyListeners();
  }

  /// Latest immutable UI state snapshot.
  WebViewState get state => _state;

  /// Whether biometric/device-passcode app lock is enabled in preferences.
  bool get biometricLockEnabled => preferences.biometricLockEnabled;

  /// Biometric authentication helper exposed for the lock overlay & menu.
  BiometricLockService get biometricLockService => _biometricLockService;

  /// Whether the device supports biometrics or secure passcode unlock.
  Future<bool> isBiometricsSupported() => _biometricLockService.isSupported();

  /// Prompts biometric/passcode authentication for unlocking or enabling lock.
  Future<BiometricAuthResult> authenticateForUnlock({
    String reason = 'Подтвердите личность для входа в Samad',
  }) => _biometricLockService.authenticate(reason: reason);

  /// Persists the biometric app lock setting.
  Future<void> setBiometricLockEnabled(bool enabled) async {
    await preferences.setBiometricLockEnabled(enabled);
    notifyListeners();
  }

  /// Whether [initialize] has completed and [webViewController] is ready.
  bool get isInitialized => _initialized;

  /// Platform WebView controller passed to `WebViewWidget`.
  WebViewController get webViewController {
    assert(_initialized, 'SamadWebViewController.initialize() was not called.');
    return _webViewController;
  }

  /// Creates and configures the underlying platform WebView controller.
  Future<void> initialize({Color? backgroundColor}) async {
    if (_initialized || _disposed) {
      return;
    }

    final initialUri = _resolveInitialUri(config, preferences);
    // Run independent platform lookups alongside WebView setup.
    final onlineCheck = _connectivityService.checkOnline();
    final deepLinkLookup = _deepLinkService.getInitialSafeLink();
    final hybridCheck = _supportsFastHybridComposition();
    final params = _buildCreationParams();
    final controller = WebViewController.fromPlatformCreationParams(params);
    _webViewController = controller;

    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    if (backgroundColor != null) {
      await controller.setBackgroundColor(backgroundColor);
    }

    await controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: _handleProgress,
        onPageStarted: _handlePageStarted,
        onPageFinished: _handlePageFinished,
        onWebResourceError: _handleWebResourceError,
        onHttpError: _handleHttpError,
        onUrlChange: _handleUrlChange,
        onNavigationRequest: _handleNavigationRequest,
      ),
    );

    await controller.addJavaScriptChannel(
      AppConfig.jsBridgeChannelName,
      onMessageReceived: _handleBridgeMessage,
    );

    await _configurePlatformController(controller);
    // Without these handlers iOS silently answers every confirm() with "no".
    await controller.setOnJavaScriptConfirmDialog(
      (request) async => await onJsConfirm?.call(request.message) ?? false,
    );
    await controller.setOnJavaScriptAlertDialog(
      (request) async => onJsAlert?.call(request.message),
    );

    _useHybridComposition = await hybridCheck;
    if (_disposed) {
      return;
    }
    _initialized = true;
    _listenConnectivity();
    _listenDeepLinks();

    final initialDeepLink =
        _pendingDeepLinkUri ?? await deepLinkLookup;
    _pendingDeepLinkUri = null;
    if (_disposed) {
      return;
    }
    final launchUri = initialDeepLink ?? initialUri;

    final isOnline = await onlineCheck;
    if (_disposed) {
      return;
    }
    if (!isOnline) {
      _updateState(
        _state.copyWith(
          isOffline: true,
          isLoading: false,
          isInitialLoad: false,
          currentUrl: launchUri.toString(),
          currentSection: AppSection.fromPath(launchUri.path),
          error: AppWebViewError.offline(url: launchUri.toString()),
        ),
      );
      return;
    }

    _startInitialLoadTimer();
    _pendingMainFrameUri = launchUri;
    unawaited(controller.loadRequest(launchUri));
    notifyListeners();
  }

  /// Updates the native WebView canvas background color when theme changes.
  Future<void> setBackgroundColor(Color color) async {
    if (!_initialized || _disposed) {
      return;
    }
    try {
      await _webViewController.setBackgroundColor(color);
    } catch (_) {
      // Non-fatal visual polish call.
    }
  }

  /// Reloads the current page (or retries the start URL if none loaded).
  Future<void> reload() async {
    if (!_initialized || _disposed) {
      return;
    }
    final isOnline = await _connectivityService.checkOnline();
    if (_disposed) {
      return;
    }
    if (!isOnline) {
      _updateState(
        _state.copyWith(
          isOffline: true,
          isLoading: false,
          isInitialLoad: false,
          error: AppWebViewError.offline(url: _state.currentUrl),
        ),
      );
      return;
    }
    _updateState(
      _state.copyWith(
        isOffline: false,
        isLoading: true,
        progress: 10,
        clearError: true,
      ),
    );
    await _webViewController.reload();
  }

  /// Retries the failed URL (or current/start URL).
  Future<void> retry() async {
    if (!_initialized || _disposed) {
      return;
    }
    final rawTarget = _state.error?.failedUrl ?? _state.currentUrl;
    final parsed = Uri.tryParse(rawTarget);
    if (parsed != null && config.isAllowedInternalUri(parsed)) {
      await loadUrl(parsed);
      return;
    }
    await loadUrl(config.startUri);
  }

  /// Navigates back in WebView history. Returns `false` when at history root.
  Future<bool> goBack() async {
    if (!_initialized || _disposed) {
      return false;
    }
    try {
      final canBack = await _webViewController.canGoBack();
      if (!canBack) {
        return false;
      }
      await _webViewController.goBack();
      await _syncNavigationState();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Navigates forward in WebView history if available.
  Future<void> goForward() async {
    if (!_initialized || _disposed) {
      return;
    }
    try {
      if (await _webViewController.canGoForward()) {
        await _webViewController.goForward();
        await _syncNavigationState();
      }
    } catch (_) {
      // Non-fatal navigation error.
    }
  }

  /// Navigates to the configured home URI (`config.startUri`).
  Future<void> goHome() => loadUrl(config.startUri);

  /// Switches to a top-level Samad section (`/crm`, `/lk`, `/crm/modules`, `/`).
  Future<void> switchSection(
    AppSection section, {
    bool saveAsDefault = false,
  }) async {
    if (saveAsDefault) {
      await preferences.setStartSection(section);
    }
    await loadUrl(config.sectionUri(section));
  }

  /// Safely navigates only when [uri] passes [UrlPolicy] as internal.
  Future<void> loadUrl(Uri uri) async {
    if (!_initialized || _disposed) {
      return;
    }
    final action = urlPolicy.classifyUri(uri);
    switch (action) {
      case AllowInWebView(:final uri):
        _pendingMainFrameUri = uri;
        _updateState(
          _state.copyWith(
            isLoading: true,
            progress: 10,
            currentUrl: uri.toString(),
            currentSection: AppSection.fromPath(uri.path),
            clearError: true,
          ),
        );
        await _webViewController.loadRequest(uri);
      case OpenExternalApp(:final uri):
        await _launchExternal(uri);
      case DownloadDocument(:final uri, :final suggestedFileName):
        unawaited(_startDownload(uri, suggestedFileName: suggestedFileName));
      case BlockUrl(:final reason):
        _emitNotice(reason, kind: NoticeKind.warning);
    }
  }

  /// Opens the current page in the system browser.
  Future<void> openCurrentInExternalBrowser() async {
    final uri = Uri.tryParse(_state.currentUrl) ?? config.startUri;
    await _launchExternal(uri);
  }

  /// Copies the current page link to the clipboard.
  Future<void> copyCurrentUrl() async {
    final url = _state.currentUrl.isNotEmpty
        ? _state.currentUrl
        : config.startUri.toString();
    try {
      await Clipboard.setData(ClipboardData(text: url));
      _emitNotice('Ссылка скопирована', kind: NoticeKind.success);
    } catch (_) {
      _emitNotice('Не удалось скопировать ссылку', kind: NoticeKind.error);
    }
  }

  /// Clears cookies, WebView cache, local storage, and cached downloads.
  Future<void> clearCacheAndCookies({bool reloadStart = true}) async {
    if (!_initialized || _disposed) {
      return;
    }
    try {
      await _cookieManager.clearCookies();
      await _webViewController.clearCache();
      await _webViewController.clearLocalStorage();
      await _downloadService.clearDownloads();
      await preferences.setBiometricLockEnabled(false);
      _pendingBlobs.clear();
      _pendingPrints.clear();
      _updateState(
        _state.copyWith(downloadStatus: const DownloadStatus.idle()),
      );
      _emitNotice('Кэш и cookies очищены', kind: NoticeKind.success);
      if (reloadStart) {
        await loadUrl(config.startUri);
      }
    } catch (_) {
      _emitNotice('Не удалось полностью очистить данные', kind: NoticeKind.error);
    }
  }

  /// Opens the most recently downloaded file using an external viewer app.
  Future<void> openDownloadedFile() async {
    final path = _state.downloadStatus.filePath;
    if (path == null) {
      return;
    }
    final result = await _downloadService.openFile(
      path,
      mimeType: _state.downloadStatus.mimeType,
    );
    if (!result.success && result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  /// Shares the most recently downloaded file via the OS share sheet.
  Future<void> shareDownloadedFile({Rect? sharePositionOrigin}) async {
    final path = _state.downloadStatus.filePath;
    if (path == null) {
      return;
    }
    final result = await _downloadService.shareFile(
      path,
      mimeType: _state.downloadStatus.mimeType,
      sharePositionOrigin: sharePositionOrigin,
    );
    if (!result.success && result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  /// Exports the most recently downloaded file to user-selected device storage
  /// (Downloads / Files) via the OS save dialog.
  Future<void> saveDownloadedFile() async {
    final status = _state.downloadStatus;
    final path = status.filePath;
    if (path == null) {
      return;
    }
    final result = await _downloadService.saveToDevice(
      path,
      fileName: status.fileName,
      mimeType: status.mimeType,
    );
    if (_disposed || result.cancelled) {
      return;
    }
    if (result.success) {
      _emitNotice('Файл сохранён на устройство', kind: NoticeKind.success);
    } else if (result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  /// Dismisses the download status banner.
  void dismissDownloadStatus() {
    if (_state.downloadStatus.isIdle) {
      return;
    }
    _updateState(_state.copyWith(downloadStatus: const DownloadStatus.idle()));
  }

  /// Validates and routes an incoming App Link / Universal Link.
  ///
  /// Queues the URI if called before [initialize] completes.
  void handleIncomingUri(Uri uri) {
    final safeUri = _deepLinkService.validateIncomingUri(uri);
    if (safeUri == null || _disposed) {
      return;
    }
    if (!_initialized) {
      _pendingDeepLinkUri = safeUri;
      return;
    }
    unawaited(loadUrl(safeUri));
  }

  /// Validates and navigates to a push notification payload route.
  Future<void> handlePushNotification(PushNotificationPayload payload) async {
    final safeUri = payload.resolveSafeUri(urlPolicy);
    if (safeUri == null || _disposed) {
      return;
    }
    if (!_initialized) {
      _pendingDeepLinkUri = safeUri;
      return;
    }
    await loadUrl(safeUri);
  }

  /// Marks a transient notice as displayed so it will not repeat on rebuild.
  void consumeNotice(int noticeId) {
    if (_state.notice?.id == noticeId) {
      _updateState(_state.copyWith(clearNotice: true));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _initialLoadTimer?.cancel();
    _initialLoadTimer = null;
    _stopFirstPaintWatch();
    unawaited(_connectivitySub?.cancel());
    _connectivitySub = null;
    unawaited(_deepLinkSub?.cancel());
    _deepLinkSub = null;
    _pendingBlobs.clear();
    _pendingPrints.clear();
    if (_ownsDownloadService) {
      _downloadService.dispose();
    }
    super.dispose();
  }

  static Uri _resolveInitialUri(AppConfig config, AppPreferences preferences) {
    if (preferences.hasCustomStartSection) {
      return config.sectionUri(preferences.startSection);
    }
    return config.startUri;
  }

  PlatformWebViewControllerCreationParams _buildCreationParams() {
    if (!kIsWeb && Platform.isIOS) {
      return WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{
          PlaybackMediaTypes.audio,
          PlaybackMediaTypes.video,
        },
      );
    }
    return const PlatformWebViewControllerCreationParams();
  }

  Future<void> _configurePlatformController(
    WebViewController controller,
  ) async {
    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      await AndroidWebViewController.enableDebugging(!kReleaseMode);
      await platform.setMediaPlaybackRequiresUserGesture(true);
      await platform.setAllowFileAccess(false);
      await platform.setMixedContentMode(MixedContentMode.neverAllow);
      await platform.setOverScrollMode(WebViewOverScrollMode.never);
      await platform.setOnShowFileSelector(_handleAndroidFileSelection);
      await platform.setCustomWidgetCallbacks(
        onShowCustomWidget: _setFullscreen,
        onHideCustomWidget: () => _setFullscreen(null, null),
      );
      // Samad sets Permissions-Policy: camera=(), microphone=(), geolocation=().
      await platform.setOnPlatformPermissionRequest((request) {
        unawaited(request.deny());
      });
    } else if (platform is WebKitWebViewController) {
      await platform.setInspectable(kDebugMode);
      await platform.setAllowsBackForwardNavigationGestures(true);
      await platform.setAllowsLinkPreview(false);
      await platform.setOnPlatformPermissionRequest((request) {
        unawaited(request.deny());
      });
      await platform.setOnCanGoBackChange((canGoBack) {
        if (!_disposed && canGoBack != _state.canGoBack) {
          _updateState(_state.copyWith(canGoBack: canGoBack));
        }
      });
    }
  }

  Future<List<String>> _handleAndroidFileSelection(
    FileSelectorParams params,
  ) async {
    try {
      final selection = _resolveFilePickerFilter(params.acceptTypes);
      final allowMultiple = params.mode == FileSelectorMode.openMultiple;
      final List<PlatformFile> files;
      if (allowMultiple) {
        files = await FilePicker.pickFiles(
          type: selection.type,
          allowedExtensions: selection.extensions,
        );
      } else {
        final single = await FilePicker.pickFile(
          type: selection.type,
          allowedExtensions: selection.extensions,
        );
        files = single == null ? const <PlatformFile>[] : <PlatformFile>[single];
      }

      if (files.isEmpty) {
        return const <String>[];
      }

      final uris = <String>[];
      for (final file in files) {
        final path = file.path;
        if (path != null && path.isNotEmpty) {
          uris.add(Uri.file(path).toString());
        } else {
          uris.add(file.uri.toString());
        }
      }
      return uris;
    } catch (_) {
      _emitNotice('Не удалось выбрать файл', kind: NoticeKind.error);
      return const <String>[];
    }
  }

  ({FileType type, List<String>? extensions}) _resolveFilePickerFilter(
    List<String> acceptTypes,
  ) {
    final normalized = acceptTypes
        .expand((raw) => raw.split(','))
        .map((token) => token.trim().toLowerCase())
        .where((token) => token.isNotEmpty)
        .toList();

    if (normalized.isEmpty || normalized.contains('*/*')) {
      return (type: FileType.any, extensions: null);
    }

    final extensions = <String>{};
    var wantsAnyImage = false;
    for (final token in normalized) {
      if (token == 'image/*') {
        wantsAnyImage = true;
      } else if (token.startsWith('.') && token.length > 1) {
        extensions.add(token.substring(1));
      } else if (token == 'image/png') {
        extensions.add('png');
      } else if (token == 'image/jpeg' || token == 'image/jpg') {
        extensions.addAll(const <String>['jpg', 'jpeg']);
      } else if (token == 'image/webp') {
        extensions.add('webp');
      } else if (token == 'application/pdf') {
        extensions.add('pdf');
      } else if (token == 'text/csv' || token == 'application/csv') {
        extensions.add('csv');
      } else if (token ==
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document') {
        extensions.add('docx');
      } else if (token ==
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') {
        extensions.add('xlsx');
      }
    }

    if (extensions.isNotEmpty) {
      if (wantsAnyImage) {
        extensions.addAll(const <String>['png', 'jpg', 'jpeg', 'webp']);
      }
      return (type: FileType.custom, extensions: extensions.toList());
    }
    if (wantsAnyImage) {
      return (type: FileType.image, extensions: null);
    }
    return (type: FileType.any, extensions: null);
  }

  void _listenDeepLinks() {
    unawaited(_deepLinkSub?.cancel());
    _deepLinkSub = _deepLinkService.safeLinkStream.listen((uri) {
      if (_disposed) {
        return;
      }
      unawaited(loadUrl(uri));
    });
  }

  void _listenConnectivity() {
    unawaited(_connectivitySub?.cancel());
    _connectivitySub = _connectivityService.onStatusChanged.listen((online) {
      if (_disposed) {
        return;
      }
      final wasOffline = _state.isOffline;
      _updateState(_state.copyWith(isOffline: !online));

      if (!online) {
        _autoRetryAttemptedForOffline = false;
        return;
      }

      if (wasOffline) {
        _emitNotice('Соединение восстановлено', kind: NoticeKind.success);
      }

      // Auto-retry once when recovering from an offline/network error (never
      // discarding unsaved form input on a live page), guarded against rapid flaps.
      final onRecoverableNetworkError =
          _state.hasError &&
          (_state.error!.kind == WebViewErrorKind.noInternet ||
              _state.error!.kind == WebViewErrorKind.timeout);
      if (onRecoverableNetworkError &&
          (wasOffline || !_autoRetryAttemptedForOffline) &&
          !_isReloadingOnReconnect &&
          _canAutoRetryNow()) {
        _autoRetryAttemptedForOffline = true;
        _lastAutoRetryAt = DateTime.now();
        _isReloadingOnReconnect = true;
        unawaited(
          retry().whenComplete(() {
            _isReloadingOnReconnect = false;
          }),
        );
      }
    });
  }

  bool _canAutoRetryNow() {
    final last = _lastAutoRetryAt;
    if (last == null) {
      return true;
    }
    return DateTime.now().difference(last) >= _autoReconnectCooldown;
  }

  void _startInitialLoadTimer() {
    _initialLoadTimer?.cancel();
    _initialLoadTimer = Timer(_initialLoadTimeout, () {
      if (_disposed || !_state.isInitialLoad) {
        return;
      }
      // Never trap the user behind an infinite splash overlay.
      _updateState(_state.copyWith(isInitialLoad: false));
    });
  }

  /// Reveals the page as soon as it paints instead of waiting for every
  /// image and script to finish loading.
  void _watchFirstPaint() {
    _firstPaintTimer ??= Timer.periodic(_firstPaintPollInterval, (_) async {
      if (_disposed || !_state.isInitialLoad) {
        _stopFirstPaintWatch();
        return;
      }
      if (_firstPaintProbeRunning) {
        return;
      }
      _firstPaintProbeRunning = true;
      try {
        final painted = await _webViewController.runJavaScriptReturningResult(
          JsHelpers.firstPaintProbe,
        );
        if (painted.toString() == 'true' && !_disposed && !_state.hasError) {
          _stopFirstPaintWatch();
          _updateState(_state.copyWith(isInitialLoad: false));
          await _injectBridgeScript();
        }
      } catch (_) {
        // The page is still navigating; onPageFinished remains the fallback.
      } finally {
        _firstPaintProbeRunning = false;
      }
    });
  }

  void _stopFirstPaintWatch() {
    _firstPaintTimer?.cancel();
    _firstPaintTimer = null;
  }

  void _handleProgress(int progress) {
    if (_disposed) {
      return;
    }
    final clamped = progress.clamp(0, 100);
    if (clamped == _state.progress && _state.isLoading == clamped < 100) {
      return;
    }
    _updateState(
      _state.copyWith(
        progress: clamped,
        isLoading: clamped < 100,
      ),
    );
  }

  void _handlePageStarted(String url) {
    if (_disposed) {
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null) {
      _pendingMainFrameUri = uri;
    }
    if (_state.isInitialLoad) {
      _watchFirstPaint();
    }
    _updateState(
      _state.copyWith(
        isLoading: true,
        progress: _state.progress < 10 ? 10 : _state.progress,
        currentUrl: url,
        currentSection: uri != null
            ? AppSection.fromPath(uri.path)
            : _state.currentSection,
        clearError: true,
      ),
    );
  }

  Future<void> _handlePageFinished(String url) async {
    if (_disposed) {
      return;
    }
    _initialLoadTimer?.cancel();
    _initialLoadTimer = null;
    // Reveal the page first: the calls below wait for the busy web renderer.
    if (_state.isInitialLoad) {
      _updateState(_state.copyWith(isInitialLoad: false));
    }

    final uri = Uri.tryParse(url);
    if (uri != null && config.isAllowedInternalUri(uri)) {
      await _injectBridgeScript();
      if (!uri.path.startsWith(AppConfig.apiPathPrefix)) {
        unawaited(preferences.setLastVisitedPath(uri.path));
      }
    }

    String title = _state.pageTitle;
    var canBack = _state.canGoBack;
    var canForward = _state.canGoForward;
    try {
      final fetchedTitle = await _webViewController.getTitle();
      if (fetchedTitle != null && fetchedTitle.trim().isNotEmpty) {
        title = fetchedTitle.trim();
      }
      canBack = await _webViewController.canGoBack();
      canForward = await _webViewController.canGoForward();
    } catch (_) {
      // Ignore transient WebView state read errors during navigation.
    }

    if (_disposed) {
      return;
    }
    _autoRetryAttemptedForOffline = false;
    _updateState(
      _state.copyWith(
        progress: 100,
        isLoading: false,
        isInitialLoad: false,
        currentUrl: url,
        pageTitle: title,
        canGoBack: canBack,
        canGoForward: canForward,
        currentSection: uri != null
            ? AppSection.fromPath(uri.path)
            : _state.currentSection,
      ),
    );
  }

  void _handleUrlChange(UrlChange change) {
    final url = change.url;
    if (_disposed || url == null || url.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri != null && config.isAllowedInternalUri(uri)) {
      unawaited(_injectBridgeScript());
      if (!uri.path.startsWith(AppConfig.apiPathPrefix)) {
        unawaited(preferences.setLastVisitedPath(uri.path));
      }
    }
    _updateState(
      _state.copyWith(
        currentUrl: url,
        currentSection: uri != null
            ? AppSection.fromPath(uri.path)
            : _state.currentSection,
      ),
    );
    unawaited(_syncNavigationState());
  }

  void _handleWebResourceError(WebResourceError error) {
    if (_disposed) {
      return;
    }
    if (error.isForMainFrame == false) {
      return;
    }
    final mapped = AppWebViewError.fromWebResourceError(
      errorCode: error.errorCode,
      description: error.description,
      errorType: error.errorType,
      url: error.url ?? _state.currentUrl,
      isMainFrame: error.isForMainFrame ?? true,
    );
    if (mapped.isCancelled) {
      return;
    }
    _initialLoadTimer?.cancel();
    _initialLoadTimer = null;
    _updateState(
      _state.copyWith(
        isLoading: false,
        isInitialLoad: false,
        progress: 0,
        error: mapped,
      ),
    );
  }

  void _handleHttpError(HttpResponseError error) {
    if (_disposed) {
      return;
    }
    final statusCode = error.response?.statusCode;
    final requestUri = error.request?.uri ?? error.response?.uri;
    if (statusCode == null || statusCode < 400 || requestUri == null) {
      return;
    }
    final headers = error.response?.headers ?? const <String, String>{};
    if (!isMainFrameHttpError(
      requestUri: requestUri,
      statusCode: statusCode,
      headers: headers,
    )) {
      return;
    }
    _initialLoadTimer?.cancel();
    _initialLoadTimer = null;
    _updateState(
      _state.copyWith(
        isLoading: false,
        isInitialLoad: false,
        error: AppWebViewError.fromHttpStatus(
          statusCode: statusCode,
          url: requestUri.toString(),
        ),
      ),
    );
  }

  /// Determines whether an HTTP error belongs to a top-level document request
  /// (including server-side 302 redirects whose final target returns 4xx/5xx
  /// before `onPageStarted` fires) while filtering out API/RSC/asset errors.
  @visibleForTesting
  bool isMainFrameHttpError({
    required Uri requestUri,
    required int statusCode,
    Map<String, String> headers = const <String, String>{},
  }) {
    final path = requestUri.path.toLowerCase();
    // Never replace the entire CRM SPA on API subrequests (e.g. 401 before login)
    // or Next.js static chunks/RSC prefetches.
    if (path.startsWith(AppConfig.apiPathPrefix) ||
        path.startsWith('/_next/') ||
        requestUri.queryParameters.containsKey('_rsc')) {
      return false;
    }
    if (_isCurrentMainFrameUri(requestUri)) {
      return true;
    }
    if (!config.isAllowedInternalUri(requestUri)) {
      return false;
    }
    if (_hasNonDocumentExtension(requestUri)) {
      return false;
    }
    final contentType = _headerValueIgnoreCase(headers, 'content-type');
    if (contentType != null && contentType.toLowerCase().contains('text/html')) {
      return true;
    }
    // Fallback for redirected document responses where headers omit content-type.
    return statusCode >= 500 && _state.isLoading;
  }

  static bool _hasNonDocumentExtension(Uri uri) {
    if (uri.pathSegments.isEmpty) {
      return false;
    }
    final last = uri.pathSegments.last.toLowerCase();
    final dot = last.lastIndexOf('.');
    if (dot <= 0 || dot >= last.length - 1) {
      return false;
    }
    return _nonDocumentExtensions.contains(last.substring(dot + 1));
  }

  static String? _headerValueIgnoreCase(
    Map<String, String> headers,
    String targetKey,
  ) {
    final lowerTarget = targetKey.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lowerTarget) {
        return entry.value;
      }
    }
    return null;
  }

  NavigationDecision _handleNavigationRequest(NavigationRequest request) {
    if (!request.isMainFrame && urlPolicy.isEmbeddableFrameUrl(request.url)) {
      return NavigationDecision.navigate;
    }
    final action = urlPolicy.classify(request.url);
    switch (action) {
      case AllowInWebView(:final uri):
        if (request.isMainFrame && uri.scheme != 'about') {
          _pendingMainFrameUri = uri;
        }
        return NavigationDecision.navigate;
      case OpenExternalApp(:final uri):
        unawaited(_launchExternal(uri));
        return NavigationDecision.prevent;
      case DownloadDocument(:final uri, :final suggestedFileName):
        unawaited(_startDownload(uri, suggestedFileName: suggestedFileName));
        return NavigationDecision.prevent;
      case BlockUrl(:final reason):
        if (request.isMainFrame) {
          _emitNotice(reason, kind: NoticeKind.warning);
        }
        return NavigationDecision.prevent;
    }
  }

  void _handleBridgeMessage(JavaScriptMessage message) {
    if (_disposed) {
      return;
    }
    // Strict origin gate: ignore JS messages when WebView is not on Samad origin.
    if (!_isCurrentUrlAllowedInternal()) {
      return;
    }
    final raw = message.message;
    if (raw.isEmpty || raw.length > _maxBridgeMessageLength) {
      return;
    }

    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return;
      }
      payload = decoded;
    } on FormatException {
      return;
    }

    final type = payload['type'];
    if (type is! String || type.isEmpty) {
      return;
    }

    switch (type) {
      case 'themeChanged':
        _handleThemeChanged(payload['theme']);
      case 'print':
        _emitNotice(
          'Не удалось подготовить страницу к печати. Откройте её в браузере.',
          kind: NoticeKind.info,
        );
      case 'openUrl':
      case 'downloadUrl':
        _handleBridgeUrl(payload['url'], forceDownload: type == 'downloadUrl');
      case 'downloadBlobStart':
        _handleBlobStart(payload);
      case 'downloadBlobChunk':
        _handleBlobChunk(payload);
      case 'downloadBlobFinish':
        unawaited(_handleBlobFinish(payload));
      case 'downloadBlobError':
        _handleBlobError(payload);
      case 'printHtmlStart':
        _handlePrintStart(payload);
      case 'printHtmlChunk':
        _handlePrintChunk(payload);
      case 'printHtmlFinish':
        unawaited(_handlePrintFinish(payload));
      case 'share':
        unawaited(_handleBridgeShare(payload));
      case 'haptic':
        _handleBridgeHaptic(payload['style']);
      default:
        // Unknown bridge message types are ignored silently.
        break;
    }
  }

  void _handleThemeChanged(Object? rawTheme) {
    if (rawTheme == 'light') {
      if (_state.webThemeBrightness != Brightness.light) {
        _updateState(_state.copyWith(webThemeBrightness: Brightness.light));
      }
    } else if (rawTheme == 'dark') {
      if (_state.webThemeBrightness != Brightness.dark) {
        _updateState(_state.copyWith(webThemeBrightness: Brightness.dark));
      }
    } else if (rawTheme == 'system' && _state.webThemeBrightness != null) {
      _updateState(_state.copyWith(clearWebThemeBrightness: true));
    }
  }

  void _handleBridgeUrl(Object? rawUrl, {required bool forceDownload}) {
    if (rawUrl is! String || rawUrl.trim().isEmpty) {
      return;
    }
    final action = urlPolicy.classify(rawUrl);
    switch (action) {
      case AllowInWebView(:final uri):
        if (forceDownload) {
          unawaited(_startDownload(uri));
        } else {
          unawaited(loadUrl(uri));
        }
      case OpenExternalApp(:final uri):
        unawaited(_launchExternal(uri));
      case DownloadDocument(:final uri, :final suggestedFileName):
        unawaited(_startDownload(uri, suggestedFileName: suggestedFileName));
      case BlockUrl(:final reason):
        _emitNotice(reason, kind: NoticeKind.warning);
    }
  }

  void _handleBlobStart(Map<String, dynamic> payload) {
    _pruneStaleBlobTransfers();
    final id = payload['id'];
    final fileName = payload['fileName'];
    final mimeType = payload['mimeType'];
    final totalLength = payload['totalLength'];

    if (id is! String || id.isEmpty || id.length > 64) {
      return;
    }
    if (_pendingBlobs.length >= _maxConcurrentBlobTransfers) {
      _emitNotice('Дождитесь завершения текущей загрузки файла.', kind: NoticeKind.warning);
      return;
    }

    const maxBase64Length = ((AppConfig.maxBlobDownloadBytes + 2) ~/ 3) * 4;
    if (totalLength is int && (totalLength < 0 || totalLength > maxBase64Length)) {
      _emitNotice(
        'Файл слишком большой для сохранения (лимит 20 МБ).',
        kind: NoticeKind.error,
      );
      return;
    }

    _pendingBlobs[id] = _PendingBlobTransfer(
      fileName: fileName is String ? fileName : 'samad-document',
      mimeType: mimeType is String ? mimeType : null,
      maxBase64Length: maxBase64Length,
    );
    _updateState(
      _state.copyWith(
        downloadStatus: DownloadStatus(
          phase: DownloadPhase.downloading,
          fileName: DownloadService.sanitizeFileName(
            fileName is String ? fileName : 'samad-document',
            mimeType: mimeType is String ? mimeType : null,
          ),
        ),
      ),
    );
  }

  void _handleBlobChunk(Map<String, dynamic> payload) {
    final id = payload['id'];
    final data = payload['data'];
    if (id is! String || data is! String) {
      return;
    }
    final transfer = _pendingBlobs[id];
    if (transfer == null) {
      return;
    }
    if (transfer.buffer.length + data.length > transfer.maxBase64Length) {
      _pendingBlobs.remove(id);
      _updateState(
        _state.copyWith(
          downloadStatus: const DownloadStatus(
            phase: DownloadPhase.failed,
            errorMessage: 'Превышен допустимый размер файла (20 МБ).',
          ),
        ),
      );
      return;
    }
    transfer.buffer.write(data);
  }

  Future<void> _handleBlobFinish(Map<String, dynamic> payload) async {
    final id = payload['id'];
    if (id is! String) {
      return;
    }
    final transfer = _pendingBlobs.remove(id);
    if (transfer == null) {
      return;
    }
    final bytes = tryDecodeBase64(transfer.buffer.toString());
    if (bytes == null) {
      final fail = DownloadStatus(
        phase: DownloadPhase.failed,
        fileName: DownloadService.sanitizeFileName(transfer.fileName),
        errorMessage: 'Повреждённые данные файла.',
      );
      _updateState(_state.copyWith(downloadStatus: fail));
      _emitNotice(fail.errorMessage!, kind: NoticeKind.error);
      return;
    }

    final result = await _downloadService.saveBytes(
      bytes: bytes,
      fileName: transfer.fileName,
      mimeType: transfer.mimeType,
    );
    if (_disposed) {
      return;
    }
    _autoRetryAttemptedForOffline = false;
    _updateState(_state.copyWith(downloadStatus: result));
    if (result.isCompleted) {
      _emitNotice('Файл сохранён: ${result.fileName}', kind: NoticeKind.success);
    } else if (result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  void _handleBlobError(Map<String, dynamic> payload) {
    final id = payload['id'];
    if (id is String) {
      _pendingBlobs.remove(id);
    }
    final rawMessage = payload['message'];
    final message = (rawMessage is String && rawMessage.trim().isNotEmpty)
        ? rawMessage.trim()
        : 'Не удалось сохранить файл.';
    _updateState(
      _state.copyWith(
        downloadStatus: DownloadStatus(
          phase: DownloadPhase.failed,
          errorMessage: message,
        ),
      ),
    );
    _emitNotice(message, kind: NoticeKind.error);
  }

  void _handlePrintStart(Map<String, dynamic> payload) {
    _pruneStalePrintTransfers();
    final id = payload['id'];
    final title = payload['title'];
    final totalLength = payload['totalLength'];
    if (id is! String || id.isEmpty || id.length > 64) {
      return;
    }
    if (_pendingPrints.length >= _maxConcurrentPrintTransfers) {
      _emitNotice('Дождитесь подготовки предыдущего документа.', kind: NoticeKind.warning);
      return;
    }
    if (totalLength is int &&
        (totalLength < 0 || totalLength > PrintService.maxHtmlChars)) {
      _emitNotice('Документ слишком большой для печати.', kind: NoticeKind.error);
      return;
    }
    _pendingPrints[id] = _PendingPrintTransfer(
      title: title is String ? title : 'Samad',
    );
  }

  void _handlePrintChunk(Map<String, dynamic> payload) {
    final id = payload['id'];
    final data = payload['data'];
    if (id is! String || data is! String) {
      return;
    }
    final transfer = _pendingPrints[id];
    if (transfer == null) {
      return;
    }
    if (transfer.buffer.length + data.length > PrintService.maxHtmlChars) {
      _pendingPrints.remove(id);
      _emitNotice('Документ слишком большой для печати.', kind: NoticeKind.error);
      return;
    }
    transfer.buffer.write(data);
  }

  Future<void> _handlePrintFinish(Map<String, dynamic> payload) async {
    final id = payload['id'];
    if (id is! String) {
      return;
    }
    final transfer = _pendingPrints.remove(id);
    if (transfer == null) {
      return;
    }
    final result = await _printService.printHtml(
      html: transfer.buffer.toString(),
      jobName: transfer.title,
    );
    if (_disposed) {
      return;
    }
    if (result.printedNatively) {
      return;
    }
    final fallback = result.fallbackDownload;
    if (fallback != null) {
      _updateState(_state.copyWith(downloadStatus: fallback));
      if (fallback.isCompleted) {
        _emitNotice(
          'Документ сохранён для печати: ${fallback.fileName}',
          kind: NoticeKind.success,
        );
      } else if (fallback.errorMessage != null) {
        _emitNotice(fallback.errorMessage!, kind: NoticeKind.error);
      }
      return;
    }
    if (result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  Future<void> _handleBridgeShare(Map<String, dynamic> payload) async {
    final rawText = payload['text'];
    final rawUrl = payload['url'];

    final text = (rawText is String && rawText.trim().isNotEmpty)
        ? rawText.trim().substring(
            0,
            rawText.trim().length.clamp(0, _maxShareTextLength),
          )
        : null;

    Uri? shareUri;
    if (rawUrl is String && rawUrl.trim().isNotEmpty) {
      final parsed = Uri.tryParse(rawUrl.trim());
      if (parsed != null &&
          (parsed.scheme == 'https' || parsed.scheme == 'http') &&
          parsed.userInfo.isEmpty &&
          parsed.host.isNotEmpty) {
        shareUri = parsed;
      }
    }

    if (text == null && shareUri == null) {
      return;
    }
    try {
      final origin =
          _defaultShareOriginProvider?.call() ??
          (!kIsWeb && Platform.isIOS
              ? const Rect.fromLTWH(0, 0, 10, 10)
              : null);
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          uri: shareUri,
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _emitNotice('Не удалось открыть меню отправки', kind: NoticeKind.error);
    }
  }

  void _handleBridgeHaptic(Object? style) {
    switch (style) {
      case 'light':
        unawaited(HapticFeedback.lightImpact());
      case 'selection':
        unawaited(HapticFeedback.selectionClick());
      default:
        break;
    }
  }

  Future<void> _startDownload(Uri uri, {String? suggestedFileName}) async {
    final result = await _downloadService.downloadUrl(
      uri,
      suggestedFileName: suggestedFileName,
      onProgress: (status) {
        if (!_disposed) {
          _updateState(_state.copyWith(downloadStatus: status));
        }
      },
    );
    if (_disposed) {
      return;
    }
    _autoRetryAttemptedForOffline = false;
    _updateState(_state.copyWith(downloadStatus: result));
    if (result.isCompleted) {
      _emitNotice('Файл сохранён: ${result.fileName}', kind: NoticeKind.success);
    } else if (result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.error);
    }
  }

  Future<void> _launchExternal(Uri uri) async {
    final result = await _externalLauncher.open(uri);
    if (!result.success && result.errorMessage != null) {
      _emitNotice(result.errorMessage!, kind: NoticeKind.warning);
    }
  }

  Future<void> _injectBridgeScript() async {
    try {
      await _webViewController.runJavaScript(
        _bridgeScript,
      );
    } catch (_) {
      // Non-fatal if frame vanished during redirect.
    }
  }

  Future<void> _syncNavigationState() async {
    if (!_initialized || _disposed) {
      return;
    }
    try {
      final canBack = await _webViewController.canGoBack();
      final canForward = await _webViewController.canGoForward();
      if (!_disposed &&
          (canBack != _state.canGoBack || canForward != _state.canGoForward)) {
        _updateState(
          _state.copyWith(canGoBack: canBack, canGoForward: canForward),
        );
      }
    } catch (_) {
      // Ignore transient navigation read errors.
    }
  }

  bool _isCurrentUrlAllowedInternal() {
    final parsed = Uri.tryParse(_state.currentUrl);
    if (parsed == null) {
      return false;
    }
    return config.isAllowedInternalUri(parsed);
  }

  bool _isCurrentMainFrameUri(Uri candidate) {
    final reference = _pendingMainFrameUri ?? Uri.tryParse(_state.currentUrl);
    if (reference == null) {
      return false;
    }
    return reference.host.toLowerCase() == candidate.host.toLowerCase() &&
        reference.path == candidate.path;
  }

  void _pruneStaleBlobTransfers() {
    final now = DateTime.now();
    _pendingBlobs.removeWhere(
      (_, transfer) => now.difference(transfer.createdAt) > _blobTransferTtl,
    );
  }

  void _pruneStalePrintTransfers() {
    final now = DateTime.now();
    _pendingPrints.removeWhere(
      (_, transfer) => now.difference(transfer.createdAt) > _blobTransferTtl,
    );
  }

  void _emitNotice(String message, {NoticeKind kind = NoticeKind.info}) {
    if (_disposed) {
      return;
    }
    _noticeSeq++;
    _updateState(
      _state.copyWith(
        notice: WebViewNotice(id: _noticeSeq, message: message, kind: kind),
      ),
    );
  }

  void _updateState(WebViewState next) {
    if (_disposed) {
      return;
    }
    _state = next;
    notifyListeners();
  }
}

class _PendingBlobTransfer {
  _PendingBlobTransfer({
    required this.fileName,
    required this.mimeType,
    required this.maxBase64Length,
  }) : createdAt = DateTime.now();

  final String fileName;
  final String? mimeType;
  final int maxBase64Length;
  final DateTime createdAt;
  final StringBuffer buffer = StringBuffer();
}

class _PendingPrintTransfer {
  _PendingPrintTransfer({required this.title}) : createdAt = DateTime.now();

  final String title;
  final DateTime createdAt;
  final StringBuffer buffer = StringBuffer();
}
