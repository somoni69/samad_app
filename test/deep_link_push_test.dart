import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/config/app_preferences.dart';
import 'package:samad_app/core/navigation/url_policy.dart';
import 'package:samad_app/core/services/biometric_lock_service.dart';
import 'package:samad_app/core/services/deep_link_service.dart';
import 'package:samad_app/core/services/push_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final prodConfig = AppConfig(
    baseUri: Uri.parse('https://samad-crm.vercel.app'),
    isDebug: false,
  );
  final prodPolicy = UrlPolicy(prodConfig);

  group('DeepLinkService', () {
    test('allows only trusted first-party Samad routes and filters everything else', () async {
      final controller = StreamController<Uri>();
      addTearDown(controller.close);

      final service = DeepLinkService(
        urlPolicy: prodPolicy,
        initialLinkProvider: () async =>
            Uri.parse('https://samad-crm.vercel.app/crm/leads?tab=new'),
        linkStream: controller.stream,
      );

      final initial = await service.getInitialSafeLink();
      expect(
        initial?.toString(),
        'https://samad-crm.vercel.app/crm/leads?tab=new',
      );

      final emitted = <String>[];
      final sub = service.safeLinkStream.listen((u) => emitted.add(u.toString()));
      addTearDown(sub.cancel);

      controller.add(Uri.parse('https://samad-crm.vercel.app.evil.com/crm'));
      controller.add(Uri.parse('javascript:alert(1)'));
      controller.add(Uri.parse('https://evil.example.com/phish'));
      controller.add(Uri.parse('http://samad-crm.vercel.app/crm'));
      controller.add(Uri.parse('about:blank'));
      controller.add(Uri.parse('https://samad-crm.vercel.app/lk/contracts/12'));
      await Future<void>.delayed(Duration.zero);

      expect(emitted, <String>[
        'https://samad-crm.vercel.app/lk/contracts/12',
      ]);
    });
  });

  group('PushNotificationPayload', () {
    test('accepts valid internal relative paths and full Samad URLs', () {
      final relative = PushNotificationPayload.fromMap(
        const <String, Object?>{
          'title': 'Новая заявка',
          'body': 'Клиент оставил заявку',
          'path': '/crm/leads?id=42',
        },
        urlPolicy: prodPolicy,
      );
      expect(relative.title, 'Новая заявка');
      expect(relative.path, '/crm/leads?id=42');
      expect(
        relative.resolveSafeUri(prodPolicy)?.toString(),
        'https://samad-crm.vercel.app/crm/leads?id=42',
      );

      final full = PushNotificationPayload.fromMap(
        const <String, Object?>{
          'url': 'https://samad-crm.vercel.app/lk/payments',
        },
        urlPolicy: prodPolicy,
      );
      expect(full.path, '/lk/payments');
    });

    test('drops spoofed, external, protocol-relative, and javascript paths', () {
      for (final bad in const <String>[
        '//evil.example/crm',
        'https://evil.example/crm',
        'https://samad-crm.vercel.app.evil.com/crm',
        'javascript:alert(1)',
        'http://samad-crm.vercel.app/crm',
        '   ',
      ]) {
        final payload = PushNotificationPayload.fromMap(
          <String, Object?>{'path': bad},
          urlPolicy: prodPolicy,
        );
        expect(payload.path, isNull, reason: 'Must reject path: $bad');
        expect(payload.resolveSafeUri(prodPolicy), isNull);
      }
    });

    test('NoOpPushNotificationService stays inert safely', () async {
      const service = NoOpPushNotificationService();
      await service.initialize();
      expect(await service.getToken(), isNull);
      expect(await service.onNotificationTap.toList(), isEmpty);
      await service.dispose();
    });
  });

  group('BiometricLockService & AppPreferences', () {
    test('persists and resets biometricLockEnabled preference', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await AppPreferences.create();
      expect(prefs.biometricLockEnabled, isFalse);

      await prefs.setBiometricLockEnabled(true);
      expect(prefs.biometricLockEnabled, isTrue);

      await prefs.reset();
      expect(prefs.biometricLockEnabled, isFalse);
    });

    test('maps success, cancellation, unavailable, and lockout cleanly', () async {
      final supported = BiometricLockService(
        isDeviceSupportedFn: () async => true,
        authenticateFn: (_) async => true,
      );
      expect(await supported.isSupported(), isTrue);
      expect(
        await supported.authenticate(reason: 'Вход'),
        isA<BiometricAuthenticated>(),
      );

      final cancelled = BiometricLockService(
        isDeviceSupportedFn: () async => true,
        authenticateFn: (_) async => false,
      );
      expect(
        await cancelled.authenticate(reason: 'Вход'),
        isA<BiometricCancelled>(),
      );

      final unavailable = BiometricLockService(
        isDeviceSupportedFn: () async => false,
        canCheckBiometricsFn: () async => false,
        authenticateFn: (_) async => throw const LocalAuthException(
          code: LocalAuthExceptionCode.noCredentialsSet,
        ),
      );
      expect(await unavailable.isSupported(), isFalse);
      expect(
        await unavailable.authenticate(reason: 'Вход'),
        isA<BiometricUnavailable>(),
      );

      final lockout = BiometricLockService(
        authenticateFn: (_) async => throw const LocalAuthException(
          code: LocalAuthExceptionCode.temporaryLockout,
        ),
      );
      expect(
        await lockout.authenticate(reason: 'Вход'),
        isA<BiometricAuthError>(),
      );
    });
  });
}
