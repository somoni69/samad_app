# Push Notifications (FCM / APNs) — план активации

В текущей сборке интерфейс уведомлений подготовлен через `PushNotificationService` (`NoOpPushNotificationService` по умолчанию) и строгий парсер `PushNotificationPayload`, который пропускает переходы только на внутренние маршруты Samad через `UrlPolicy`. Фейковые Firebase-файлы и ключи в репозиторий не добавлялись.

## 1. Подготовка Firebase и Apple

1. Создайте проект в Firebase Console и зарегистрируйте два приложения:
   - Android: package name `tj.samad.samad_app` → скачайте `google-services.json` в `android/app/` (рекомендуется не коммитить продакшен-конфиг в публичный репозиторий).
   - iOS: bundle ID `tj.samad.samadApp` → скачайте `GoogleService-Info.plist` в `ios/Runner/`.
2. В Apple Developer Portal создайте **APNs Auth Key (.p8)** и загрузите его в Firebase Console → Cloud Messaging → Apple app configuration (Team ID + Key ID).
3. В Xcode добавьте capabilities:
   - **Push Notifications**
   - **Background Modes → Remote notifications**

## 2. Подключение пакетов во Flutter

```bash
flutter pub add firebase_core firebase_messaging
```

- Android: добавьте разрешение `android.permission.POST_NOTIFICATIONS` (Android 13+) и канал уведомлений высокого приоритета (например `samad_crm_alerts`).
- Реализуйте `FirebasePushNotificationService implements PushNotificationService`, который:
  1. Запрашивает разрешение (мягкий prompt после логина, а не при холодном старте).
  2. Получает FCM-токен и отправляет его на backend, а также подписывается на `onTokenRefresh`.
  3. На logout / `clearCacheAndCookies()` отзывает токен на сервере.
  4. Передаёт `RemoteMessage.data` в `PushNotificationPayload.tryParse(...)` и передаёт валидированный `path` в `SamadWebViewController`.

## 3. Контракт NestJS backend (`C:\Users\Farzod\Samad\backend`)

Рекомендуемые защищённые эндпоинты (используют существующую cookie-сессию `__Host-samad_session` или Bearer JWT для `/lk`):

- `POST /api/devices/push-token`
  - Body:
    ```json
    {
      "token": "<fcm-token>",
      "platform": "android | ios",
      "appVersion": "1.0.0+1",
      "locale": "ru"
    }
    ```
  - Ответ: `204 No Content`. Хранить с уникальным индексом `(userId, tokenHash)` или upsert по `tokenHash`, обновляя `lastSeenAt`.
  - Валидировать `token` (непустая строка, разумная максимальная длина, например ≤ 512 символов) и ограничивать частоту запросов (rate limit).
- `DELETE /api/devices/push-token`
  - Body: `{ "token": "<fcm-token>" }`
  - Ответ: `204 No Content`. Вызывать при выходе сотрудника/покупателя.

### Формат data-payload от backend

```json
{
  "title": "Новая заявка",
  "body": "Клиент оставил запрос по ЖК",
  "path": "/crm/leads",
  "eventId": "evt_123"
}
```

> Передавайте только относительный внутренний `path` (например `/crm/leads`, `/crm/notifications`, `/lk`). Абсолютные внешние URL и произвольные схемы отклоняются мобильным приложением. Не передавайте персональные данные (паспорт, телефон, суммы договоров) в тексте push-уведомления на экране блокировки.
