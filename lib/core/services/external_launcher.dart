import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Outcome of attempting to open a link in an external OS app.
@immutable
class ExternalLaunchResult {
  const ExternalLaunchResult({required this.success, this.errorMessage});

  const ExternalLaunchResult.ok() : success = true, errorMessage = null;

  const ExternalLaunchResult.failure(String message)
    : success = false,
      errorMessage = message;

  final bool success;
  final String? errorMessage;
}

/// Safe wrapper around `url_launcher` enforcing an explicit scheme allowlist.
class ExternalLauncher {
  const ExternalLauncher();

  static const Set<String> _allowedSchemes = <String>{
    'https',
    'http',
    'tel',
    'mailto',
    'sms',
    'smsto',
    'tg',
    'whatsapp',
  };

  /// Opens [uri] externally using the OS handler or default browser.
  Future<ExternalLaunchResult> open(Uri uri) async {
    final scheme = uri.scheme.toLowerCase();
    if (!_allowedSchemes.contains(scheme)) {
      return ExternalLaunchResult.failure(
        'Открытие ссылок со схемой «$scheme:» не поддерживается.',
      );
    }

    if ((scheme == 'http' || scheme == 'https') &&
        (uri.host.trim().isEmpty || uri.userInfo.isNotEmpty)) {
      return const ExternalLaunchResult.failure('Некорректный адрес ссылки.');
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        return ExternalLaunchResult.failure(_fallbackErrorMessage(scheme));
      }
      return const ExternalLaunchResult.ok();
    } catch (_) {
      return ExternalLaunchResult.failure(_fallbackErrorMessage(scheme));
    }
  }

  static String _fallbackErrorMessage(String scheme) {
    return switch (scheme) {
      'tel' => 'Не удалось открыть приложение для звонка.',
      'mailto' => 'На устройстве не найдено почтовое приложение.',
      'sms' || 'smsto' => 'Не удалось открыть приложение для SMS.',
      'tg' || 'whatsapp' => 'Не удалось открыть мессенджер.',
      _ => 'Не удалось открыть ссылку во внешнем браузере.',
    };
  }
}
