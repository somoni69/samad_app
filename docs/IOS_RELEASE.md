# Выпуск iOS-версии в App Store / TestFlight

Windows-окружение не поддерживает сборку Xcode/CocoaPods/SwiftPM, поэтому финальная проверка `ibtool`/`actool`, подпись и архивация выполняются на **macOS** (или в CI job `ios-build` из `.github/workflows/ci.yml`).

## 1. Предварительные проверки на macOS

```bash
flutter pub get
flutter analyze
flutter test
flutter build ios --release --no-codesign
```

После сборки откройте `ios/Runner.xcodeproj` в Xcode (проект использует Swift Package Manager `FlutterGeneratedPluginSwiftPackage`; если в окружении добавятся CocoaPods-плагины, открывайте `ios/Runner.xcworkspace`).

## 2. Подпись и Capabilities

1. Выберите **Team** в target **Runner → Signing & Capabilities** (Bundle ID: `tj.samad.samadApp`, Deployment Target: `15.0`).
2. Для Universal Links:
   - Скопируйте `ios/Runner/Runner.entitlements.example` в `ios/Runner/Runner.entitlements`.
   - Подключите **Associated Domains** с записью `applinks:www.samad.tj`.
   - Убедитесь, что файл `/.well-known/apple-app-site-association` опубликован по [docs/DEEP_LINKS.md](DEEP_LINKS.md). Сейчас `https://www.samad.tj/.well-known/apple-app-site-association` отвечает `404`, поэтому Universal Links не пройдут проверку, пока сайт не опубликует этот файл.
3. Проверьте `ios/Runner/PrivacyInfo.xcprivacy` (зарегистрирован в `Runner` → **Copy Bundle Resources**):
   - `NSPrivacyTracking = false`
   - `NSPrivacyAccessedAPITypes`: `UserDefaults` (`CA92.1`), `FileTimestamp` (`C617.1`), `DiskSpace` (`E174.1`).
   - При добавлении новых SDK (например Firebase) обновите манифест согласно требованиям Apple.

## 3. Проверка `Info.plist` и ассетов

- `CFBundleDisplayName`: `Samad`
- `ITSAppUsesNonExemptEncryption`: `false`
- `CADisableMinimumFrameDurationOnPhone`: `true` (120Hz ProMotion)
- `LSSupportsOpeningDocumentsInPlace`: `false`
- `UIViewControllerBasedStatusBarAppearance`: `true`
- `NSAppTransportSecurity`: `NSAllowsArbitraryLoads = false`, `NSAllowsLocalNetworking = true`
  - Перед релизом в App Store при желании можно вынести `NSAllowsLocalNetworking` только в Debug-конфигурацию (через xcconfig/build script), если локальная отладка на проде не нужна.
- Русские описания разрешений заполнены: `NSFaceIDUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`.
- Иконки `AppIcon.appiconset` (включая `1024×1024`) без альфа-канала (`RGB`).
- `LaunchScreen.storyboard` использует динамический `LaunchBackground` colorset (`#F3F5F8` light / `#0F1319` dark) — проверить на реальном iPhone в светлой и тёмной темах.

## 4. Чек-лист реального устройства перед Archive

- Вход в `/crm`, загрузка `/crm/leads`, `/crm/chess`, `/3d/panorama.html` (WebGL), `/lk`.
- Плавная прокрутка и жест «назад» свайпом от левого края (`allowsBackForwardNavigationGestures`).
- Печать (`open-print.ts`) открывает системный диалог AirPrint (на iPhone и iPad без падения popover!).
- Скачивание PDF/DOCX/CSV с cookie (`tj.samad.samad_app/cookies` через `WKHTTPCookieStore`), сохранение в «Файлы» и отправка через Share Sheet (проверить popover на iPad).
- Загрузка фото/PDF через `<input type="file" multiple>`, включая выбор «Снять фото» (проверка `NSCameraUsageDescription`).
- Клавиатура над полноэкранными `100dvh` модалками и нижними кнопками.
- Биометрия Face ID / Touch ID + скрытие экрана в App Switcher + выход/сброс сессии.
- Универсальные ссылки `https://www.samad.tj/crm` и `/lk`.

## 5. Заметки для App Store Review

- **Guideline 4.2 (Minimum Functionality)**: явно укажите в App Store Connect, что приложение предназначено для сотрудников застройщиков и покупателей недвижимости Samad и включает нативные возможности: Face ID/Touch ID блокировку и защиту App Switcher, нативную печать AirPrint, скачивание/сохранение/шаринг договоров и актов, загрузку сканов документов, глубокие ссылки (Universal Links) и контроль сети с автоповтором.
- Предоставьте **демо-учётную запись** (только в закрытом поле App Review Information, никогда не в коде/документации) с некритичными тестовыми данными.
- Поясните `NSCameraUsageDescription`: камера вызывается исключительно по выбору пользователя в системном диалоге загрузки сканов/фото в форму, без фоновой записи.
