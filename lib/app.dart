import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/app_config.dart';
import 'core/config/app_preferences.dart';
import 'features/webview/presentation/screens/samad_webview_screen.dart';
import 'theme/samad_theme.dart';

/// Root application widget managing Samad themes and system bar brightness.
class SamadApp extends StatefulWidget {
  const SamadApp({super.key, required this.config, required this.preferences});

  final AppConfig config;
  final AppPreferences preferences;

  @override
  State<SamadApp> createState() => _SamadAppState();
}

class _SamadAppState extends State<SamadApp> with WidgetsBindingObserver {
  late AppThemePreference _themePreference;
  Brightness? _webThemeBrightness;
  late Brightness _platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themePreference = widget.preferences.themePreference;
    _platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    _syncSystemOverlay();
  }

  @override
  void didChangePlatformBrightness() {
    final next = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (next == _platformBrightness) {
      return;
    }
    setState(() {
      _platformBrightness = next;
    });
    _syncSystemOverlay();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Brightness get _effectiveBrightness =>
      _themePreference.brightnessOverride ??
      _webThemeBrightness ??
      _platformBrightness;

  ThemeMode get _themeMode => switch (_themePreference) {
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
    AppThemePreference.system =>
      _webThemeBrightness == Brightness.dark
          ? ThemeMode.dark
          : _webThemeBrightness == Brightness.light
          ? ThemeMode.light
          : ThemeMode.system,
  };

  void _syncSystemOverlay() {
    SystemChrome.setSystemUIOverlayStyle(
      SamadTheme.overlayStyleFor(_effectiveBrightness),
    );
  }

  void _handleThemePreferenceChanged(AppThemePreference preference) {
    if (preference == _themePreference) {
      return;
    }
    setState(() {
      _themePreference = preference;
    });
    _syncSystemOverlay();
    unawaited(widget.preferences.setThemePreference(preference));
  }

  void _handleWebThemeBrightnessChanged(Brightness? brightness) {
    if (brightness == _webThemeBrightness) {
      return;
    }
    setState(() {
      _webThemeBrightness = brightness;
    });
    if (_themePreference == AppThemePreference.system) {
      _syncSystemOverlay();
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBrightness = _effectiveBrightness;
    final overlayStyle = SamadTheme.overlayStyleFor(effectiveBrightness);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: MaterialApp(
        title: 'Samad',
        debugShowCheckedModeBanner: false,
        theme: SamadTheme.light,
        darkTheme: SamadTheme.dark,
        themeMode: _themeMode,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('ru'), Locale('en')],
        home: SamadWebViewScreen(
          config: widget.config,
          preferences: widget.preferences,
          themePreference: _themePreference,
          initialBackgroundColor: SamadTheme.paperColorFor(effectiveBrightness),
          onThemePreferenceChanged: _handleThemePreferenceChanged,
          onWebThemeBrightnessChanged: _handleWebThemeBrightnessChanged,
        ),
      ),
    );
  }
}
