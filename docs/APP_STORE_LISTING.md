# App Store Connect: карточка Samad CRM

Приложение: [Samad CRM в App Store Connect](https://appstoreconnect.apple.com/apps/6852077288/distribution), Apple ID `6852077288`, аккаунт Sabt LLC.

| Поле | Значение |
| --- | --- |
| Bundle ID | `tj.samad.samadApp` |
| Team ID | `9NARDW5236` |
| SKU | `samad-app-ios` |
| Основной язык | русский |
| Версия | `1.1.0` (сборка из `pubspec.yaml`: `4`) |
| Категории | Бизнес, дополнительная: Производительность |
| Цена | бесплатно |

## Подзаголовок (до 30)

```text
Продажи и учёт для застройщика
```

## Рекламный текст (до 170)

```text
Шахматка квартир, договоры, платежи, касса и склад застройщика в телефоне. Покупатель видит свой договор и график оплат в личном кабинете.
```

## Описание (до 4000)

```text
Samad CRM — рабочее приложение для застройщиков и их покупателей. Продажи, договоры, касса, склад и стройка ведутся в одной базе.

ДЛЯ КОМАНДЫ ЗАСТРОЙЩИКА
• Шахматка: свободные, забронированные и проданные квартиры.
• Лиды и клиенты: заявки, задачи и напоминания.
• Договоры: графики рассрочки, шаблоны документов, история оплат.
• Касса: приходы, расходы, зарплата, долги.
• Склад: остатки, заявки и накладные.
• Стройка: график работ и акты подрядчиков.
• Отчёты: продажи, платежи и должники для директора.

ДЛЯ ПОКУПАТЕЛЯ
• Личный кабинет со своими договорами.
• График и история платежей.

УДОБНО НА ТЕЛЕФОНЕ
• Вход по Face ID или Touch ID при возврате в приложение.
• Сохранение, отправка и печать документов.
• Загрузка фото и сканов с камеры или из галереи.
• Светлая и тёмная темы.

ДОСТУП
Сотрудники видят разделы по правам, которые настроил директор. Покупатель видит только свои договоры и оплаты. Для работы нужны интернет и учётная запись.
```

## Ключевые слова (до 100)

```text
застройщик,новостройка,шахматка,недвижимость,квартира,договор,рассрочка,касса,склад,стройка,ЖК
```

## Ссылки и права

| Поле | Значение |
| --- | --- |
| Поддержка | `https://www.samad.tj/privacy` (на странице есть почта и телефон) |
| Маркетинг | `https://www.samad.tj` |
| Политика конфиденциальности | `https://www.samad.tj/privacy` |
| Удаление данных | `https://www.samad.tj/delete-account` |
| Авторские права | `2026 Sabt LLC` |

## Примечания для проверки

```text
Samad CRM is a business app for real estate developers (staff) and their apartment buyers. The interface is in Russian.

HOW TO TEST
1. Open the app. The CRM sign-in screen appears.
2. Sign in with the demo account from the Sign-In Information section.
3. Use the bottom bar: section switcher (CRM, buyer portal, settings, website), reload, and menu (...).

NATIVE FEATURES
- Face ID / Touch ID lock when returning to the app: menu (...) > biometric sign-in switch.
- Native AirPrint for contracts and reports.
- Downloading, saving to Files and sharing documents.
- Uploading photos and scans from the camera or photo library, only when the user chooses to.
- Offline detection with automatic retry.

ACCOUNT DELETION
In the CRM, open the left menu, tap your profile at the bottom, choose "Удалить аккаунт" and confirm with the password. Information page: https://www.samad.tj/delete-account

PAYMENTS
The app has no in-app purchases. Payments shown in the app are accounting records for real-world apartments. The company license is a contract between organizations and cannot be bought in the app.
```

## Конфиденциальность приложения

Отслеживания нет, рекламы нет. Все данные связаны с пользователем, цель: «Функциональность приложения».

| Тип данных | Откуда |
| --- | --- |
| Имя, e-mail, телефон, физический адрес | аккаунт сотрудника, карточка покупателя |
| Другая финансовая информация | договоры, графики и история оплат, зарплата |
| Фото или видео | загруженные фото и сканы |
| Другой контент пользователя | документы, задачи, записи CRM |
| Идентификатор пользователя | учётная запись |
| Взаимодействие с продуктом | журнал действий в CRM |
| Другие типы данных | дата рождения, паспорт, ИНН, IP-адрес |

## Что осталось до отправки

1. **Включить сайт.** 25.12.2026 `samad.tj` отвечал `402 DEPLOYMENT_DISABLED` (Vercel). Без сайта приложение показывает ошибку, а ссылки в карточке не открываются.
2. **Права на контент** (раздел «Информация о приложении»): приложение показывает 3D-туры и видео с YouTube, Vimeo и Matterport.
3. **Опубликовать ответы о конфиденциальности**: заполнены, но не опубликованы.
4. **Информация для проверки**: контактное лицо и демо-вход (почта и пароль).
5. **Скриншоты** iPhone и iPad. Конвертированные файлы лежат в `store/app_store/` (размеры ниже). Исходники из `store/play_store` — Android, старый домен и раздел «Админка»; для проверки Apple лучше заменить их настоящими снимками iOS.
6. **Сборка** с Mac.

## Скриншоты

PNG без альфа-канала. Исходники: `store/play_store/screenshot_01_crm.png` и `store/play_store/screenshot_02_menu.png` (оба 1080×1920). Отдельных iPad-снимков в репозитории нет: файлы iPad — те же кадры на холсте 13".

| Файл | Устройство | Размер |
| --- | --- | --- |
| `store/app_store/iphone_6.9_01_crm_1320x2868.png` | iPhone 6.9" | 1320×2868 |
| `store/app_store/iphone_6.9_02_menu_1320x2868.png` | iPhone 6.9" | 1320×2868 |
| `store/app_store/ipad_13_01_crm_2064x2752.png` | iPad 13" | 2064×2752 |
| `store/app_store/ipad_13_02_menu_2064x2752.png` | iPad 13" | 2064×2752 |

## Сборка на Mac

```bash
git pull
flutter pub get
flutter analyze && flutter test
open ios/Runner.xcworkspace
```

В Xcode: **Runner → Signing & Capabilities → Team: Sabt LLC (9NARDW5236)**, Bundle ID `tj.samad.samadApp`. Затем:

```bash
flutter build ipa --release
```

Файл `build/ios/ipa/*.ipa` загрузить через Transporter. Версия сборки должна быть `1.1.0`, как в App Store Connect. После обработки выбрать сборку в разделе «Сборка».
