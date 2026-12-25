import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/config/app_preferences.dart';
import 'package:samad_app/core/errors/webview_error.dart';
import 'package:samad_app/core/services/download_service.dart';
import 'package:samad_app/features/webview/presentation/widgets/bottom_bar.dart';
import 'package:samad_app/features/webview/presentation/widgets/download_banner.dart';
import 'package:samad_app/features/webview/presentation/widgets/error_view.dart';
import 'package:samad_app/features/webview/presentation/widgets/loading_overlay.dart';
import 'package:samad_app/features/webview/presentation/widgets/lock_overlay.dart';
import 'package:samad_app/features/webview/presentation/widgets/menu_sheet.dart';
import 'package:samad_app/features/webview/presentation/widgets/offline_banner.dart';
import 'package:samad_app/theme/samad_theme.dart';

Widget _wrap({
  required Widget child,
  ThemeData? theme,
}) {
  return MaterialApp(
    theme: theme ?? SamadTheme.light,
    darkTheme: SamadTheme.dark,
    home: Scaffold(body: child),
  );
}

void _setNarrowPhoneViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(360, 800);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('SamadTheme tokens', () {
    test('exposes exact light and dark Samad workspace palette', () {
      expect(SamadTheme.light.brightness, Brightness.light);
      expect(SamadTheme.light.scaffoldBackgroundColor, const Color(0xFFF3F5F8));
      expect(SamadTheme.light.colorScheme.primary, const Color(0xFF0B8059));
      expect(SamadTheme.light.colorScheme.surface, const Color(0xFFFFFFFF));

      expect(SamadTheme.dark.brightness, Brightness.dark);
      expect(SamadTheme.dark.scaffoldBackgroundColor, const Color(0xFF0F1319));
      expect(SamadTheme.dark.colorScheme.primary, const Color(0xFF14B583));
      expect(SamadTheme.dark.colorScheme.surface, const Color(0xFF161B23));
    });

    test('syncs system bar overlay icon brightness', () {
      final lightOverlay = SamadTheme.overlayStyleFor(Brightness.light);
      expect(lightOverlay.statusBarIconBrightness, Brightness.dark);
      expect(lightOverlay.systemNavigationBarColor, SamadColors.light.paper2);
      expect(lightOverlay.systemNavigationBarDividerColor, SamadColors.light.rule);
      expect(lightOverlay.systemNavigationBarContrastEnforced, isFalse);

      final darkOverlay = SamadTheme.overlayStyleFor(Brightness.dark);
      expect(darkOverlay.statusBarIconBrightness, Brightness.light);
      expect(darkOverlay.systemNavigationBarColor, SamadColors.dark.paper2);
      expect(darkOverlay.systemNavigationBarDividerColor, SamadColors.dark.rule);
      expect(darkOverlay.systemNavigationBarContrastEnforced, isFalse);
    });
  });

  group('SamadErrorView (360x800)', () {
    testWidgets('renders offline error with retry/section/browser actions and no overflow', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      var retried = false;
      var openedMenu = false;
      var openedExternal = false;

      await tester.pumpWidget(
        _wrap(
          child: SamadErrorView(
            error: AppWebViewError.offline(url: 'https://samad-crm.vercel.app/crm'),
            onRetry: () => retried = true,
            onOpenExternal: () => openedExternal = true,
            onOpenMenu: () => openedMenu = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Нет подключения к интернету'), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
      expect(find.text('Сменить раздел'), findsOneWidget);
      expect(find.text('Открыть в браузере'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Повторить'));
      await tester.tap(find.text('Сменить раздел'));
      await tester.tap(find.text('Открыть в браузере'));
      expect(retried, isTrue);
      expect(openedMenu, isTrue);
      expect(openedExternal, isTrue);
    });

    testWidgets('hides retry and external browser button on SSL error in dark theme', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);

      await tester.pumpWidget(
        _wrap(
          theme: SamadTheme.dark,
          child: SamadErrorView(
            error: AppWebViewError.fromWebResourceError(
              errorCode: -1200,
              description: 'SSL',
              errorType: null,
            ),
            onRetry: () {},
            onOpenExternal: () {},
            onOpenMenu: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Небезопасное соединение'), findsOneWidget);
      expect(find.text('Повторить'), findsNothing);
      expect(find.text('Открыть в браузере'), findsNothing);
      expect(find.text('Сменить раздел'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SamadMenuSheet (360x800)', () {
    testWidgets('switches sections, sets default, changes theme, and confirms cache clear', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      AppSection? selectedSection;
      AppSection? defaultSection;
      AppThemePreference? themePref;
      var clearedCache = false;
      final openedPaths = <String>[];

      await tester.pumpWidget(
        _wrap(
          child: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () {
                  SamadMenuSheet.show(
                    context,
                    currentSection: AppSection.crm,
                    defaultSection: AppSection.crm,
                    themePreference: AppThemePreference.system,
                    currentUrl: 'https://samad-crm.vercel.app/crm',
                    appVersion: '1.0.0 (1)',
                    onSelectSection: (s) => selectedSection = s,
                    onSetDefaultSection: (s) => defaultSection = s,
                    onThemePreferenceChanged: (t) => themePref = t,
                    onReload: () {},
                    onCopyUrl: () {},
                    onOpenPath: openedPaths.add,
                    onOpenExternal: () {},
                    onClearCache: () => clearedCache = true,
                  );
                },
                child: const Text('Открыть меню'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Открыть меню'));
      await tester.pumpAndSettle();

      expect(find.text('CRM'), findsOneWidget);
      expect(find.text('Кабинет покупателя'), findsOneWidget);
      expect(find.text('Настройки CRM'), findsOneWidget);
      expect(find.text('Сайт Samad'), findsOneWidget);
      expect(find.text('Версия 1.0.0 (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Change theme to dark
      await tester.tap(find.text('Тёмная'));
      await tester.pump();
      expect(themePref, AppThemePreference.dark);

      // Star "Кабинет покупателя" as default section
      final starButtons = find.byIcon(Icons.star_outline_rounded);
      await tester.tap(starButtons.first);
      await tester.pump();
      expect(defaultSection, AppSection.lk);

      // Clear cache shows confirmation dialog
      await tester.scrollUntilVisible(
        find.text('Очистить кэш и cookies'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Очистить кэш и cookies'));
      await tester.pumpAndSettle();
      expect(find.text('Очистить кэш и cookies?'), findsOneWidget);
      await tester.tap(find.text('Очистить'));
      await tester.pumpAndSettle();
      expect(clearedCache, isTrue);

      // Legal pages required by Google Play and the App Store
      for (final label in const <String>[
        'Политика конфиденциальности',
        'Удаление аккаунта и данных',
      ]) {
        await tester.tap(find.text('Открыть меню'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(label),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(openedPaths, <String>['/privacy', '/delete-account']);

      // Reopen and switch section
      await tester.tap(find.text('Открыть меню'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Кабинет покупателя'));
      await tester.pumpAndSettle();
      expect(selectedSection, AppSection.lk);
      expect(tester.takeException(), isNull);
    });
  });

  group('SamadLoadingOverlay, banners, and bottom bar (360x800)', () {
    testWidgets('SamadLoadingOverlay renders cleanly without overflow', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(child: const SamadLoadingOverlay(visible: true)),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Samad'), findsOneWidget);
      expect(find.text('Загружаем рабочее пространство…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SamadLoadingOverlay stops ticker when hidden', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(child: const SamadLoadingOverlay(visible: true)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      await tester.pumpWidget(
        _wrap(child: const SamadLoadingOverlay(visible: false)),
      );
      // Fails if an indeterminate progress ticker keeps scheduling frames.
      await tester.pumpAndSettle();

      final opacity = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
      expect(opacity.opacity, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SamadBottomBar, SamadOfflineBanner, and SamadDownloadBanner fit 360px cleanly', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      var opened = false;
      var saved = false;
      var shared = false;
      var dismissed = false;

      await tester.pumpWidget(
        _wrap(
          child: Column(
            children: <Widget>[
              SamadOfflineBanner(onRetry: () {}),
              const Spacer(),
              SamadDownloadBanner(
                status: const DownloadStatus(
                  phase: DownloadPhase.completed,
                  fileName: 'very-long-contract-name-for-apartment-1042-samad.pdf',
                  filePath: '/tmp/contract.pdf',
                  bytesReceived: 245760,
                ),
                onOpen: () => opened = true,
                onSave: () => saved = true,
                onShare: (_) => shared = true,
                onDismiss: () => dismissed = true,
              ),
              SamadBottomBar(
                currentSection: AppSection.settings,
                canGoBack: true,
                isLoading: false,
                environmentLabel: 'STAGING',
                onBack: () {},
                onOpenSections: () {},
                onReload: () {},
                onOpenMenu: () {},
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Нет сети — показана текущая страница'), findsOneWidget);
      expect(find.text('Открыть'), findsOneWidget);
      expect(find.text('Сохранить'), findsOneWidget);
      expect(find.text('Поделиться'), findsOneWidget);
      expect(find.text('Настройки'), findsOneWidget);
      expect(find.text('STAGING'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Открыть'));
      await tester.tap(find.text('Сохранить'));
      await tester.tap(find.text('Поделиться'));
      await tester.tap(find.byTooltip('Скрыть'));
      expect(opened, isTrue);
      expect(saved, isTrue);
      expect(shared, isTrue);
      expect(dismissed, isTrue);
    });

    testWidgets('hides environment chip on prod and shows it in menu sheet on staging', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);

      await tester.pumpWidget(
        _wrap(
          child: SamadBottomBar(
            currentSection: AppSection.crm,
            canGoBack: false,
            isLoading: false,
            onBack: () {},
            onOpenSections: () {},
            onReload: () {},
            onOpenMenu: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('STAGING'), findsNothing);
      expect(find.text('LOCAL'), findsNothing);

      await tester.pumpWidget(
        _wrap(
          child: SamadMenuSheet(
            currentSection: AppSection.crm,
            defaultSection: AppSection.crm,
            themePreference: AppThemePreference.system,
            currentUrl: 'https://staging.samad.tj/crm',
            appVersion: '1.0.0 (1)',
            environmentLabel: 'STAGING',
            onSelectSection: (_) {},
            onSetDefaultSection: (_) {},
            onThemePreferenceChanged: (_) {},
            onReload: () {},
            onCopyUrl: () {},
            onOpenPath: (_) {},
            onOpenExternal: () {},
            onClearCache: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('STAGING'), findsOneWidget);
      expect(find.text('Вход по биометрии'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('SamadLockOverlay & biometric switch (360x800)', () {
    testWidgets('SamadLockOverlay renders cleanly in light and dark themes and confirms reset', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      var unlocked = false;
      var reset = false;

      await tester.pumpWidget(
        _wrap(
          theme: SamadTheme.light,
          child: SamadLockOverlay(
            onUnlock: () => unlocked = true,
            onResetSession: () => reset = true,
            errorMessage: 'Попробуйте ещё раз.',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Samad'), findsOneWidget);
      expect(find.text('Попробуйте ещё раз.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Разблокировать'));
      expect(unlocked, isTrue);

      await tester.tap(find.text('Сбросить сессию'));
      await tester.pumpAndSettle();
      expect(find.text('Сбросить сессию?'), findsOneWidget);
      await tester.tap(find.text('Сбросить'));
      await tester.pumpAndSettle();
      expect(reset, isTrue);

      await tester.pumpWidget(
        _wrap(
          theme: SamadTheme.dark,
          child: SamadLockOverlay(
            onUnlock: () {},
            onResetSession: () {},
            isAuthenticating: true,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    });

    testWidgets('SamadMenuSheet shows biometric toggle only when supported and respects callback result', (
      WidgetTester tester,
    ) async {
      _setNarrowPhoneViewport(tester);
      bool? requestedEnable;

      await tester.pumpWidget(
        _wrap(
          child: SamadMenuSheet(
            currentSection: AppSection.crm,
            defaultSection: AppSection.crm,
            themePreference: AppThemePreference.system,
            currentUrl: 'https://samad-crm.vercel.app/crm',
            appVersion: '1.0.0 (1)',
            biometricsAvailable: true,
            biometricLockEnabled: false,
            onBiometricLockChanged: (enabled) async {
              requestedEnable = enabled;
              return true;
            },
            onSelectSection: (_) {},
            onSetDefaultSection: (_) {},
            onThemePreferenceChanged: (_) {},
            onReload: () {},
            onCopyUrl: () {},
            onOpenPath: (_) {},
            onOpenExternal: () {},
            onClearCache: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggle = find.text('Вход по биометрии');
      await tester.scrollUntilVisible(
        toggle,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(toggle, findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(requestedEnable, isTrue);
      final switchWidget = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(switchWidget.value, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
