# Samad App

Мобильное Flutter-приложение для платформы **Samad** (CRM-система, админ-панель и кабинет покупателя).

## Веб-часть: samad-v2

Приложение открывает `https://www.samad.tj` — продакшен репозитория [samad-v2](https://github.com/MUHAMMADAMIN100/samad-v2). Экраны CRM обновляются вместе с сайтом, без новой сборки приложения.

| Раздел в приложении | Адрес |
| --- | --- |
| CRM | `/crm` |
| Кабинет покупателя | `/lk` |
| Настройки CRM | `/crm/modules` (сюда же относятся `users`, `rules`, `sms`, `audit`, `activity`) |
| Сайт Samad | `/` |

Что в оболочке зависит от кода сайта: «Скачать → PDF» (`window.print()` превращается в нативную печать таблиц страницы), `confirm()`/`alert()`, полноэкранный показ шахматки (Android), iframe с договором и 3D-турами, цвета из `apps/web/src/app/globals.css`.

## Стек и архитектура

- **Flutter 3.50.1 / Dart 3.14.0**
- **Android**: AGP 9.3.1, Gradle 9.5.0, Kotlin 2.4.20, Java 17, Android SDK 37 (`FlutterFragmentActivity` для `local_auth`)
- **iOS**: Deployment Target 15.0, Swift 5.0, `UIScene` (`FlutterImplicitEngineDelegate`), SwiftPM
- **WebView**: `webview_flutter` (`^4.14.1`) + `webview_flutter_android` (`^4.14.1`) + `webview_flutter_wkwebview` (`^3.27.2`) — стабильный официальный стек без проблем с AGP 9.3 / Kotlin 2.4.

### Нативные каналы (Android + iOS)

| Канал | Метод | Аргументы | Возврат | Назначение |
| --- | --- | --- | --- | --- |
| `tj.samad.samad_app/cookies` | `getRawCookieHeader` | `{"url": "<url>"}` | `String?` | Безопасное чтение cookie включая `HttpOnly` (сохраняет `=` в значениях, без логирования; `http` разрешён только в debug) |
| `tj.samad.samad_app/device` | `sdkInt` | — | `int` | Только Android: включает гибридную отрисовку WebView на Android 10+ (плавная прокрутка) |
| `tj.samad.samad_app/print` | `printHtml` | `{"html": "<html ≤ 4 MB>", "jobName": "<title>"}` | `bool` | Нативная печать: offscreen `WebView` (`javaScriptEnabled=false`, `blockNetworkLoads=true`) + `PrintManager` на Android; `UIPrintInteractionController` + `UIMarkupTextPrintFormatter` на iOS (с безопасным iPad popover) |

## Основные зависимости

| Пакет | Версия | Назначение |
| --- | --- | --- |
| `webview_flutter` (+ `_android`, `_wkwebview`) | `^4.14.1` / `^3.27.2` | WebView, cookie, JS-канал, file chooser |
| `local_auth` | `^3.0.4` | Биометрия (Face ID / Touch ID / Android BiometricPrompt) |
| `app_links` | `^7.2.2` | Android App Links и iOS Universal Links |
| `url_launcher` | `^6.3.3` | Внешние ссылки (`tel:`, `mailto:`, `sms:`, `wa.me`, `t.me`, сайты) |
| `connectivity_plus` | `^7.3.2` | Отслеживание онлайн/офлайн состояния |
| `shared_preferences` | `^2.5.6` | Локальные настройки (стартовый раздел, тема, биометрия) |
| `path_provider` | `^2.1.7` | Приватная директория для скачанных файлов |
| `file_picker` | `^13.6.3` | Выбор и сохранение файлов (SAF / Photo Picker без лишних разрешений) |
| `share_plus` | `^13.3.1` | Поделиться скачанным документом или ссылкой |
| `open_filex` | `^5.0.0` | Открыть PDF/DOCX/XLSX/CSV/изображения в системном приложении |
| `package_info_plus` | `^10.2.2` | Версия и номер сборки в меню приложения |
| `http` | `^1.7.0` | Скачивание документов с cookie-заголовком (только для разрешённых хостов) |

## Конфигурация окружения

```bash
# Продакшен (по умолчанию)
flutter run

# Локальная разработка на Android-эмуляторе
flutter run --dart-define=BASE_URL=http://10.0.2.2:3000 --dart-define=START_PATH=/crm

# Переопределение домена App Links при сборке под staging
flutter build apk --release -PappLinkHost=staging.example.com --dart-define=BASE_URL=https://staging.example.com
```

## Безопасность и разрешения

- **Android**:
  - `usesCleartextTraffic="false"` в `main`/release манифесте (`true` только в `src/debug/AndroidManifest.xml`).
  - `allowBackup="false"`, `fullBackupContent="false"`.
  - Разрешения: `INTERNET`, `ACCESS_NETWORK_STATE`, `USE_BIOMETRIC` (`READ_EXTERNAL_STORAGE` и `READ_MEDIA_*` от `open_filex` удалены через `tools:node="remove"`).
  - `FileProvider` у `open_filex` и `share_plus` используют разные authority.
  - Проверенные App Links (`autoVerify="true"`) для `/crm`, `/lk` и `/`.
  - `<queries>` для Android 11+ (`https`, `http`, `tel`, `mailto`, `sms`, `tg`, `whatsapp`, пакеты WhatsApp и Telegram).
- **iOS**:
  - `PrivacyInfo.xcprivacy` (Apple Privacy Manifest: `NSPrivacyTracking = false`, `CA92.1`, `C617.1`, `E174.1`).
  - ATS строгий: `NSAllowsArbitraryLoads = false`, `NSAllowsLocalNetworking = true`.
  - `CADisableMinimumFrameDurationOnPhone = true`, `LSSupportsOpeningDocumentsInPlace = false`, `UIViewControllerBasedStatusBarAppearance = true`.
  - Русские описания: `NSFaceIDUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`.
  - Шаблон Associated Domains: `ios/Runner/Runner.entitlements.example`.

## Сборка, CI и документация

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

CI (`.github/workflows/ci.yml`) запускает `flutter analyze`, `flutter test`, `flutter build apk --release` на `ubuntu-latest` и `flutter build ios --release --no-codesign` на `macos-latest`.

### Release-подпись Android (`key.properties`)

1. Скопируйте `android/key.properties.example` в `android/key.properties` (в `.gitignore`).
2. Заполните `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
3. В release включены `isMinifyEnabled = true`, `isShrinkResources = true` и правила из `android/app/proguard-rules.pro` (включая `BiometricPrompt`, `local_auth`, `app_links`, `webview_flutter`, `open_filex`, `share_plus`).
4. Без `android/key.properties` Gradle выводит предупреждение и подписывает локальный release APK debug-ключом (не для публикации в Google Play).

### Подробные руководства

- [docs/DEEP_LINKS.md](docs/DEEP_LINKS.md) — настройка `assetlinks.json` и `apple-app-site-association`.
- [docs/PUSH_SETUP.md](docs/PUSH_SETUP.md) — активация FCM / APNs и контракт backend.
- [docs/IOS_RELEASE.md](docs/IOS_RELEASE.md) — подпись, Privacy Manifest, чек-лист устройства и App Store Review.
