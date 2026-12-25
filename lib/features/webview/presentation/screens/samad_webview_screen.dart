import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/config/app_preferences.dart';
import '../../../../core/services/biometric_lock_service.dart';
import '../../../../theme/samad_theme.dart';
import '../../controller/samad_webview_controller.dart';
import '../../domain/webview_state.dart';
import '../widgets/bottom_bar.dart';
import '../widgets/download_banner.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_overlay.dart';
import '../widgets/lock_overlay.dart';
import '../widgets/menu_sheet.dart';
import '../widgets/offline_banner.dart';

/// Primary full-bleed WebView screen wrapped in Samad's grounded native shell.
class SamadWebViewScreen extends StatefulWidget {
  const SamadWebViewScreen({
    super.key,
    required this.config,
    required this.preferences,
    required this.themePreference,
    required this.initialBackgroundColor,
    required this.onThemePreferenceChanged,
    required this.onWebThemeBrightnessChanged,
    this.controller,
  });

  final AppConfig config;
  final AppPreferences preferences;
  final AppThemePreference themePreference;
  final Color initialBackgroundColor;
  final ValueChanged<AppThemePreference> onThemePreferenceChanged;
  final ValueChanged<Brightness?> onWebThemeBrightnessChanged;
  final SamadWebViewController? controller;

  @override
  State<SamadWebViewScreen> createState() => _SamadWebViewScreenState();
}

class _SamadWebViewScreenState extends State<SamadWebViewScreen>
    with WidgetsBindingObserver {
  static const Duration _doubleBackExitWindow = Duration(seconds: 2);
  static const Duration _authResumeGrace = Duration(milliseconds: 1200);

  late final SamadWebViewController _controller;
  late final bool _ownsController;

  String _appVersion = '1.0.0';
  DateTime? _lastBackPressedAt;
  DateTime? _lastAuthCompletedAt;
  int? _lastShownNoticeId;
  String? _lastUrl;
  Brightness? _lastSyncedWebBrightness;
  Brightness? _lastAppliedCanvasBrightness;
  late AppSection _defaultSection;

  bool _biometricsAvailable = false;
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _suppressNextLock = false;
  bool _isMenuOpen = false;
  String? _lockErrorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _defaultSection = widget.preferences.hasCustomStartSection
        ? widget.preferences.startSection
        : AppSection.fromPath(widget.config.startPath);

    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        SamadWebViewController(
          config: widget.config,
          preferences: widget.preferences,
          defaultShareOriginProvider: _fallbackShareOrigin,
          autoInitialize: false,
        );
    _lastUrl = _controller.state.currentUrl;
    _controller.addListener(_handleControllerChanged);
    _controller.onJsConfirm = _showJsConfirm;
    _controller.onJsAlert = _showJsAlert;

    if (_controller.biometricLockEnabled) {
      _isLocked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isLocked) {
          unawaited(_promptUnlock());
        }
      });
    }

    if (!_controller.isInitialized) {
      unawaited(
        _controller.initialize(backgroundColor: widget.initialBackgroundColor),
      );
    }
    unawaited(_loadAppVersion());
    unawaited(_checkBiometricsSupport());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_lastAppliedCanvasBrightness != brightness) {
      _lastAppliedCanvasBrightness = brightness;
      unawaited(
        _controller.setBackgroundColor(SamadTheme.paperColorFor(brightness)),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.biometricLockEnabled) {
      return;
    }
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_suppressNextLock || _isAuthenticating || _isWithinAuthGrace) {
          return;
        }
        if (!_isLocked && mounted) {
          setState(() {
            _isLocked = true;
            _lockErrorMessage = null;
          });
        }
      case AppLifecycleState.resumed:
        if (_suppressNextLock) {
          _suppressNextLock = false;
          if (_isLocked && mounted) {
            setState(() {
              _isLocked = false;
              _lockErrorMessage = null;
            });
          }
          return;
        }
        if (_isLocked && !_isAuthenticating && !_isWithinAuthGrace) {
          unawaited(_promptUnlock());
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  bool get _isWithinAuthGrace {
    final completed = _lastAuthCompletedAt;
    if (completed == null) {
      return false;
    }
    return DateTime.now().difference(completed) < _authResumeGrace;
  }

  Rect _fallbackShareOrigin() {
    if (!mounted) {
      return const Rect.fromLTWH(0, 0, 24, 24);
    }
    final size = MediaQuery.maybeSizeOf(context);
    if (size == null) {
      return const Rect.fromLTWH(0, 0, 24, 24);
    }
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: 24,
      height: 24,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_handleControllerChanged);
    _controller.onJsConfirm = null;
    _controller.onJsAlert = null;
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) {
        return;
      }
      final build = info.buildNumber.trim();
      setState(() {
        _appVersion = build.isEmpty ? info.version : '${info.version} ($build)';
      });
    } catch (_) {
      // Keep default version string if platform metadata is unavailable.
    }
  }

  Future<void> _checkBiometricsSupport() async {
    final supported = await _controller.isBiometricsSupported();
    if (!mounted) {
      return;
    }
    setState(() {
      _biometricsAvailable = supported;
    });
  }

  Future<void> _runExternalAction(Future<void> Function() action) async {
    _suppressNextLock = true;
    try {
      await action();
    } finally {
      // Keep the flag briefly in case the OS activity transition arrives after
      // the plugin Future completes (e.g. share sheet or external browser).
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          _suppressNextLock = false;
        }
      });
    }
  }

  Future<void> _promptUnlock() async {
    if (_isAuthenticating || !mounted) {
      return;
    }
    setState(() {
      _isAuthenticating = true;
      _lockErrorMessage = null;
    });
    final result = await _controller.authenticateForUnlock(
      reason: 'Подтвердите личность для входа в Samad',
    );
    _lastAuthCompletedAt = DateTime.now();
    if (!mounted) {
      return;
    }
    switch (result) {
      case BiometricAuthenticated():
        setState(() {
          _isAuthenticating = false;
          _isLocked = false;
          _lockErrorMessage = null;
        });
      case BiometricCancelled():
        setState(() {
          _isAuthenticating = false;
          _lockErrorMessage = null;
        });
      case BiometricUnavailable(:final reason):
        setState(() {
          _isAuthenticating = false;
          _lockErrorMessage = reason;
        });
      case BiometricAuthError(:final message):
        setState(() {
          _isAuthenticating = false;
          _lockErrorMessage = message;
        });
    }
  }

  Future<void> _resetSessionFromLock() async {
    await _controller.clearCacheAndCookies();
    if (!mounted) {
      return;
    }
    setState(() {
      _isLocked = false;
      _lockErrorMessage = null;
      _isAuthenticating = false;
    });
  }

  Future<bool> _handleBiometricLockToggle(bool enabled) async {
    if (enabled) {
      _isAuthenticating = true;
      final result = await _controller.authenticateForUnlock(
        reason: 'Подтвердите личность для включения входа по биометрии',
      );
      _lastAuthCompletedAt = DateTime.now();
      _isAuthenticating = false;
      if (!mounted) {
        return false;
      }
      if (result is! BiometricAuthenticated) {
        final message = switch (result) {
          BiometricUnavailable(:final reason) => reason,
          BiometricAuthError(:final message) => message,
          _ => 'Включение входа по биометрии отменено',
        };
        _showInlineMessage(message, isError: result is BiometricAuthError);
        return false;
      }
    }
    await _controller.setBiometricLockEnabled(enabled);
    if (!mounted) {
      return false;
    }
    _showInlineMessage(
      enabled ? 'Вход по биометрии включён' : 'Вход по биометрии выключен',
    );
    return true;
  }

  Future<bool> _showJsConfirm(String message) async {
    if (!mounted || _isLocked) {
      return false;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _showJsAlert(String message) async {
    if (!mounted || _isLocked) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  void _showInlineMessage(String message, {bool isError = false}) {
    final colors = context.samadColors;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Row(
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: isError ? colors.bad : colors.ok,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  void _handleControllerChanged() {
    if (!mounted) {
      return;
    }
    final state = _controller.state;

    // Close an open menu sheet if a deep link or push payload navigated away.
    if (_isMenuOpen && state.currentUrl != _lastUrl && state.isLoading) {
      _lastUrl = state.currentUrl;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_isMenuOpen) {
          return;
        }
        Navigator.of(context).maybePop();
      });
    } else {
      _lastUrl = state.currentUrl;
    }

    final webBrightness = state.webThemeBrightness;
    if (webBrightness != _lastSyncedWebBrightness) {
      _lastSyncedWebBrightness = webBrightness;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        widget.onWebThemeBrightnessChanged(webBrightness);
      });
    }

    final notice = state.notice;
    if (notice != null && notice.id != _lastShownNoticeId) {
      _lastShownNoticeId = notice.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _showNotice(notice);
        _controller.consumeNotice(notice.id);
      });
    }

    setState(() {});
  }

  void _showNotice(WebViewNotice notice) {
    final colors = context.samadColors;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final accent = switch (notice.kind) {
      NoticeKind.success => colors.ok,
      NoticeKind.warning => colors.brass,
      NoticeKind.error => colors.bad,
      NoticeKind.info => colors.action,
    };
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Row(
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(notice.message)),
          ],
        ),
      ),
    );
  }

  Future<void> _handlePopInvoked(bool didPop, Object? result) async {
    if (didPop) {
      return;
    }
    // Never navigate WebView history behind the privacy lock screen;
    // still allow double-back-to-exit so the user is not trapped.
    if (!_isLocked) {
      if (_controller.exitFullscreen()) {
        return;
      }
      final navigatedBack = await _controller.goBack();
      if (navigatedBack || !mounted) {
        return;
      }
    }
    final now = DateTime.now();
    final previous = _lastBackPressedAt;
    if (previous != null && now.difference(previous) < _doubleBackExitWindow) {
      await SystemNavigator.pop();
      return;
    }
    _lastBackPressedAt = now;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(
        duration: _doubleBackExitWindow,
        content: Text('Нажмите ещё раз для выхода'),
      ),
    );
  }

  Future<void> _openMenuSheet() async {
    if (_isMenuOpen || _isLocked) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    _isMenuOpen = true;
    final state = _controller.state;
    try {
      await SamadMenuSheet.show(
        context,
        currentSection: state.currentSection,
        defaultSection: _defaultSection,
        themePreference: widget.themePreference,
        currentUrl: state.currentUrl,
        appVersion: _appVersion,
        environmentLabel: widget.config.isCustomEnvironment
            ? widget.config.environmentLabel
            : null,
        biometricsAvailable: _biometricsAvailable,
        biometricLockEnabled: _controller.biometricLockEnabled,
        onBiometricLockChanged: _handleBiometricLockToggle,
        onSelectSection: (section) {
          unawaited(_controller.switchSection(section));
        },
        onSetDefaultSection: (section) {
          unawaited(_setDefaultSection(section));
        },
        onThemePreferenceChanged: widget.onThemePreferenceChanged,
        onReload: () {
          unawaited(_controller.reload());
        },
        onOpenPath: (path) {
          unawaited(_controller.loadUrl(widget.config.resolvePath(path)));
        },
        onCopyUrl: () {
          unawaited(_controller.copyCurrentUrl());
        },
        onOpenExternal: () {
          unawaited(
            _runExternalAction(_controller.openCurrentInExternalBrowser),
          );
        },
        onClearCache: () {
          unawaited(_controller.clearCacheAndCookies());
        },
      );
    } finally {
      _isMenuOpen = false;
    }
  }

  Future<void> _setDefaultSection(AppSection section) async {
    await widget.preferences.setStartSection(section);
    if (!mounted) {
      return;
    }
    setState(() {
      _defaultSection = section;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.samadColors;
    final state = _controller.state;
    final mediaQuery = MediaQuery.of(context);
    final isKeyboardOpen = mediaQuery.viewInsets.bottom > 0;
    final showTopProgress =
        state.isLoading && !state.isInitialLoad && !state.hasError;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopInvoked,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ExcludeSemantics(
            excluding: _isLocked,
            child: IgnorePointer(
              ignoring: _isLocked,
              child: TickerMode(
                enabled: !_isLocked,
                child: Scaffold(
                  backgroundColor: colors.paper,
                  resizeToAvoidBottomInset: true,
                  body: Column(
                    children: <Widget>[
                      // Matches the canvas-coloured samad-v2 header so status bar icons
                      // sit over a clean solid surface without a second native AppBar.
                      Container(
                        height: mediaQuery.padding.top,
                        width: double.infinity,
                        color: colors.paper,
                      ),
                      Expanded(
                        child: SafeArea(
                          top: false,
                          bottom: false,
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              if (_controller.isInitialized)
                                WebViewWidget.fromPlatformCreationParams(
                                  params: _controller.webViewWidgetParams,
                                )
                              else
                                ColoredBox(color: colors.paper),
                              if (showTopProgress)
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    child: LinearProgressIndicator(
                                      minHeight: 2,
                                      value:
                                          state.progress > 0 &&
                                              state.progress < 100
                                          ? state.progress / 100
                                          : null,
                                      color: colors.action,
                                      backgroundColor: Colors.transparent,
                                    ),
                                  ),
                                ),
                              if (state.isOffline &&
                                  !state.hasError &&
                                  !state.isInitialLoad)
                                Positioned(
                                  top: showTopProgress ? 2 : 0,
                                  left: 0,
                                  right: 0,
                                  child: SamadOfflineBanner(
                                    onRetry: () {
                                      unawaited(_controller.reload());
                                    },
                                  ),
                                ),
                              if (state.hasError && state.error != null)
                                Positioned.fill(
                                  child: SamadErrorView(
                                    error: state.error!,
                                    onRetry: () {
                                      unawaited(_controller.retry());
                                    },
                                    onOpenExternal: () {
                                      unawaited(
                                        _runExternalAction(
                                          _controller
                                              .openCurrentInExternalBrowser,
                                        ),
                                      );
                                    },
                                    onOpenMenu: () {
                                      unawaited(_openMenuSheet());
                                    },
                                  ),
                                ),
                              Positioned.fill(
                                child: SamadLoadingOverlay(
                                  visible:
                                      state.isInitialLoad && !state.hasError,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SafeArea(
                        top: false,
                        bottom: false,
                        child: SamadDownloadBanner(
                          status: state.downloadStatus,
                          onOpen: () {
                            unawaited(
                              _runExternalAction(
                                _controller.openDownloadedFile,
                              ),
                            );
                          },
                          onSave: () {
                            unawaited(
                              _runExternalAction(
                                _controller.saveDownloadedFile,
                              ),
                            );
                          },
                          onShare: (origin) {
                            unawaited(
                              _runExternalAction(
                                () => _controller.shareDownloadedFile(
                                  sharePositionOrigin:
                                      origin ?? _fallbackShareOrigin(),
                                ),
                              ),
                            );
                          },
                          onDismiss: _controller.dismissDownloadStatus,
                        ),
                      ),
                      if (!isKeyboardOpen)
                        SamadBottomBar(
                          currentSection: state.currentSection,
                          canGoBack: state.canGoBack,
                          isLoading: state.isLoading,
                          environmentLabel: widget.config.isCustomEnvironment
                              ? widget.config.environmentLabel
                              : null,
                          onBack: () {
                            HapticFeedback.selectionClick();
                            unawaited(_controller.goBack());
                          },
                          onOpenSections: () {
                            unawaited(_openMenuSheet());
                          },
                          onReload: () {
                            HapticFeedback.selectionClick();
                            unawaited(_controller.reload());
                          },
                          onOpenMenu: () {
                            unawaited(_openMenuSheet());
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_controller.fullscreenWidget case final fullscreen?)
            Positioned.fill(
              child: ColoredBox(
                color: colors.paper,
                child: SafeArea(child: fullscreen),
              ),
            ),
          if (_isLocked)
            Positioned.fill(
              child: SamadLockOverlay(
                isAuthenticating: _isAuthenticating,
                errorMessage: _lockErrorMessage,
                onUnlock: () {
                  unawaited(_promptUnlock());
                },
                onResetSession: () {
                  unawaited(_resetSessionFromLock());
                },
              ),
            ),
        ],
      ),
    );
  }
}
