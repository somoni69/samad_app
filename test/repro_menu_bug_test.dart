import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samad_app/core/config/app_config.dart';
import 'package:samad_app/core/config/app_preferences.dart';
import 'package:samad_app/core/navigation/url_policy.dart';
import 'package:samad_app/core/services/biometric_lock_service.dart';
import 'package:samad_app/core/services/deep_link_service.dart';
import 'package:samad_app/features/webview/controller/samad_webview_controller.dart';
import 'package:samad_app/features/webview/presentation/screens/samad_webview_screen.dart';
import 'package:samad_app/theme/samad_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class _StubWebViewPlatform extends WebViewPlatform {
  @override
  PlatformWebViewCookieManager createPlatformCookieManager(
    PlatformWebViewCookieManagerCreationParams params,
  ) => _StubCookieManager(params);
}

class _StubCookieManager extends PlatformWebViewCookieManager {
  _StubCookieManager(super.params) : super.implementation();
}

class _FakeController extends SamadWebViewController {
  _FakeController({
    required super.config,
    required super.preferences,
  }) : super(
         biometricLockService: BiometricLockService(
           isDeviceSupportedFn: () async => false,
           canCheckBiometricsFn: () async => false,
         ),
         deepLinkService: DeepLinkService(
           urlPolicy: UrlPolicy(config),
           initialLinkProvider: () async => null,
           linkStream: const Stream<Uri>.empty(),
         ),
         autoInitialize: false,
       );

  @override
  Future<void> initialize({Color? backgroundColor}) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<bool> isBiometricsSupported() async => false;
}

void main() {
  setUpAll(() {
    WebViewPlatform.instance = _StubWebViewPlatform();
  });

  testWidgets('Tapping CRM pill and Menu opens SamadMenuSheet and AlertDialog under ru_RU', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(1080, 2460);
    tester.platformDispatcher.localeTestValue = const Locale('ru', 'RU');
    tester.platformDispatcher.localesTestValue = const <Locale>[
      Locale('ru', 'RU'),
    ];
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearLocaleTestValue();
      tester.platformDispatcher.clearLocalesTestValue();
    });

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await AppPreferences.create();
    final config = AppConfig(
      baseUri: Uri.parse('https://samad-crm.vercel.app'),
      isDebug: false,
    );
    final controller = _FakeController(config: config, preferences: prefs);
    addTearDown(controller.dispose);

    // Matches SamadApp's exact MaterialApp localization setup.
    await tester.pumpWidget(
      MaterialApp(
        title: 'Samad',
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('ru'), Locale('en')],
        theme: SamadTheme.light,
        darkTheme: SamadTheme.dark,
        home: SamadWebViewScreen(
          config: config,
          preferences: prefs,
          themePreference: AppThemePreference.system,
          initialBackgroundColor: SamadColors.light.paper,
          onThemePreferenceChanged: (_) {},
          onWebThemeBrightnessChanged: (_) {},
          controller: controller,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final context = tester.element(find.byType(SamadWebViewScreen));
    expect(Localizations.localeOf(context).languageCode, 'ru');
    expect(
      Localizations.of<MaterialLocalizations>(context, MaterialLocalizations),
      isA<GlobalMaterialLocalizations>(),
    );
    expect(MaterialLocalizations.of(context).closeButtonTooltip, 'Закрыть');

    // 1. Tap `•••` (Menu)
    await tester.tap(find.byTooltip('Меню'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Разделы'), findsOneWidget);
    expect(find.text('Кабинет покупателя'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Dismiss via close button
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Разделы'), findsNothing);

    // 2. Tap `• CRM ∨` (Sections pill)
    await tester.tap(find.text('CRM'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Разделы'), findsOneWidget);

    // 3. Open cache-clear confirmation AlertDialog under ru_RU
    await tester.scrollUntilVisible(
      find.text('Очистить кэш и cookies'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Очистить кэш и cookies'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Очистить кэш и cookies?'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });
}
