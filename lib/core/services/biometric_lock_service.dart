import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Result of a biometric / device-passcode unlock attempt.
@immutable
sealed class BiometricAuthResult {
  const BiometricAuthResult();
}

final class BiometricAuthenticated extends BiometricAuthResult {
  const BiometricAuthenticated();
}

final class BiometricCancelled extends BiometricAuthResult {
  const BiometricCancelled();
}

final class BiometricUnavailable extends BiometricAuthResult {
  const BiometricUnavailable(this.reason);

  final String reason;
}

final class BiometricAuthError extends BiometricAuthResult {
  const BiometricAuthError(this.message);

  final String message;
}

/// Thin mockable wrapper around `local_auth` 3.x supporting biometric unlock
/// with OS device-passcode fallback so users are never locked out.
class BiometricLockService {
  BiometricLockService({
    LocalAuthentication? localAuth,
    this._isDeviceSupportedFn,
    this._canCheckBiometricsFn,
    this._authenticateFn,
  }) : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;
  final Future<bool> Function()? _isDeviceSupportedFn;
  final Future<bool> Function()? _canCheckBiometricsFn;
  final Future<bool> Function(String reason)? _authenticateFn;

  /// True when the device supports biometrics or secure device credentials.
  Future<bool> isSupported() async {
    try {
      final supported =
          await (_isDeviceSupportedFn?.call() ?? _localAuth.isDeviceSupported());
      if (supported) {
        return true;
      }
      return await (_canCheckBiometricsFn?.call() ??
          _localAuth.canCheckBiometrics);
    } catch (_) {
      return false;
    }
  }

  /// Prompts the user using biometrics with automatic passcode/PIN fallback.
  Future<BiometricAuthResult> authenticate({
    required String reason,
  }) async {
    try {
      final ok = await (_authenticateFn?.call(reason) ??
          _localAuth.authenticate(
            localizedReason: reason,
            biometricOnly: false,
            sensitiveTransaction: true,
            persistAcrossBackgrounding: true,
          ));
      return ok ? const BiometricAuthenticated() : const BiometricCancelled();
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback =>
          const BiometricCancelled(),
        LocalAuthExceptionCode.noCredentialsSet => const BiometricUnavailable(
          'На устройстве не задан код-пароль или биометрия.',
        ),
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          const BiometricUnavailable(
            'Биометрия не настроена в параметрах устройства.',
          ),
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          const BiometricUnavailable(
            'Биометрия сейчас недоступна на этом устройстве.',
          ),
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout => const BiometricAuthError(
          'Слишком много попыток. Разблокируйте устройство код-паролем и повторите.',
        ),
        LocalAuthExceptionCode.authInProgress => const BiometricCancelled(),
        LocalAuthExceptionCode.uiUnavailable ||
        LocalAuthExceptionCode.deviceError ||
        _ => const BiometricAuthError(
          'Не удалось подтвердить личность. Попробуйте ещё раз.',
        ),
      };
    } catch (_) {
      return const BiometricAuthError(
        'Ошибка проверки биометрии. Попробуйте ещё раз.',
      );
    }
  }
}
