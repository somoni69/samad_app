import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/config/app_preferences.dart';
import 'theme/samad_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    if (kDebugMode) {
      debugPrint('FlutterError: ${details.exceptionAsString()}');
    } else if (!kReleaseMode) {
      final firstFrame = details.stack?.toString().split('\n').firstOrNull;
      debugPrint(
        'FlutterError (${details.exception.runtimeType}) '
        'in ${details.library ?? 'unknown'}: ${firstFrame ?? ''}',
      );
    }
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    if (kDebugMode) {
      debugPrint('Uncaught platform error: $error\n$stack');
    } else if (!kReleaseMode) {
      final frames = stack.toString().split('\n').take(5).join('\n');
      debugPrint('Uncaught platform error (${error.runtimeType}):\n$frames');
    }
    return true;
  };

  final config = AppConfig.fromEnvironment();
  final preferences = await AppPreferences.create();

  final platformBrightness =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;
  final initialBrightness =
      preferences.themePreference.brightnessOverride ?? platformBrightness;

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    SamadTheme.overlayStyleFor(initialBrightness),
  );

  runApp(SamadApp(config: config, preferences: preferences));
}
