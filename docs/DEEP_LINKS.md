# Deep Links: Android App Links & iOS Universal Links

Приложение **Samad** поддерживает открытие маршрутов `/crm`, `/lk` и корня `/` напрямую в приложении через пакет `app_links`. Все входящие ссылки дополнительно валидируются через `UrlPolicy` — внешние домены и небезопасные схемы (`javascript:`, `file:`, `intent:` и т. д.) никогда не открываются.

## 1. Android App Links

В `android/app/src/main/AndroidManifest.xml` уже добавлен `<intent-filter android:autoVerify="true">` для `https://${appLinkHost}` с путями:
- `android:pathPrefix="/crm"`
- `android:pathPrefix="/lk"`
- `android:path="/"`

Переопределить домен при сборке для staging можно флагом Gradle:
```bash
flutter build apk --release -PappLinkHost=staging.example.com --dart-define=BASE_URL=https://staging.example.com
```

### Файл `https://www.samad.tj/.well-known/assetlinks.json`

Разместите файл на сервере с заголовком `Content-Type: application/json` (без редиректов, HTTP 200):

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "tj.samad.samad_app",
      "sha256_cert_fingerprints": [
        "<REPLACE_WITH_PLAY_APP_SIGNING_SHA256>",
        "<REPLACE_WITH_UPLOAD_KEY_SHA256>"
      ]
    }
  }
]
```

Как получить SHA-256 отпечаток upload-ключа:
```bash
keytool -list -v -keystore android/app/upload-keystore.jks -alias <YOUR_ALIAS>
```

> При публикации в Google Play с Play App Signing обязательно добавьте SHA-256 из **Play Console → Setup → App integrity**, иначе автопроверка Android не сработает.

Проверка на устройстве:
```bash
adb shell pm verify-app-links --re-verify tj.samad.samad_app
adb shell pm get-app-links tj.samad.samad_app
adb shell am start -a android.intent.action.VIEW -d "https://www.samad.tj/crm"
```

## 2. iOS Universal Links

1. На macOS скопируйте `ios/Runner/Runner.entitlements.example` в `ios/Runner/Runner.entitlements`.
2. В Xcode откройте `ios/Runner.xcworkspace` (или `ios/Runner.xcodeproj` с SwiftPM) → target **Runner** → **Signing & Capabilities** → добавьте **Associated Domains** и укажите:
   ```
   applinks:www.samad.tj
   ```
3. Включите capability **Associated Domains** для App ID `tj.samad.samadApp` в Apple Developer Portal.

### Файл `https://www.samad.tj/.well-known/apple-app-site-association`

Сейчас этот адрес отвечает `404`. Universal Links не пройдут проверку, пока сайт не опубликует файл.

Разместите файл **без расширения `.json`** с заголовком `Content-Type: application/json` (без редиректов, HTTP 200):

```json
{
  "applinks": {
    "apps": [],
    "details": [
      {
        "appIDs": ["<REPLACE_WITH_APPLE_TEAM_ID>.tj.samad.samadApp"],
        "components": [
          { "/": "/crm/*" },
          { "/": "/crm" },
          { "/": "/lk/*" },
          { "/": "/lk" },
          { "/": "/" }
        ]
      }
    ]
  }
}
```

## 3. Проверочный чек-лист

- Оба `.well-known` файла отдаются по HTTPS с валидным сертификатом и кодом `200`.
- Для маркетинговых страниц (`/about`, `/developer`, `/installments`) ссылки остаются в браузере, если они не перечислены в `components` / `intent-filter`.
- Холодный старт по ссылке `https://www.samad.tj/crm/leads` ставит URI в очередь до инициализации WebView и открывает нужный экран.
