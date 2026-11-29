# Beauty Base (репозиторій BeautyCRM) — пам'ять проєкту для Claude

## Про проєкт
**Beauty Base** — iOS-додаток для майстрів б'юті-сфери (перукарі, колористи, лешмейкери, бровисти, манікюр/педикюр):
записи, клієнтська база з фото, послуги, вихідні дні, базова аналітика.
Ринок: Європа (мови: uk, en, de, pl, cs; валюти: EUR, USD, UAH, CZK, PLN, GBP).
Назва для користувача — тільки з `Constants.appName`; внутрішні імена (`BeautyCRM`, бандл `Kiryk.BeautyCRM`) не міняти.

Власник проєкту — Сергій. Код читає і розуміє, але сам не пише.
Тому Claude завжди:
- пояснює простими словами, що змінює і навіщо;
- дає зміни маленькими кроками, які можна зібрати й перевірити в Xcode;
- не переписує робочі частини без потреби;
- на великих задачах спершу показує план і чекає погодження.

## Стек
- SwiftUI, SwiftData (локальне сховище), Combine (`ObservableObject` + `@EnvironmentObject`)
- iOS 17.6+, Swift 5
- Одна стороння бібліотека: `supabase-swift` (Swift Package, з 24.11.2026) — сервер, вхід, сховище. Інші — лише після обговорення
- Xcode-проєкт: файли поза папкою `BeautyCRM/` додані в target вручну (не synchronized group).
  Новий файл у Auth/, Client/ тощо треба додати в target в Xcode, інакше він не скомпілюється.
  Папки `BeautyCRM/` і `BeautyCRMTests/` — synchronized groups: нові файли там потрапляють у target самі.

## Структура
- `BeautyCRM/` — точка входу (`BeautyCRMApp`), `RootView`, `AppRouter` (enum екранів), `AppState`
- `BeautyCRM/SyncTracking.swift` — протокол `SyncTrackable`, автозаповнення `updatedAt`/`workspaceID` перед кожним save, `markDeleted()`
- `BeautyCRM/SaveErrorReporter.swift` — `context.saveReportingErrors()`: збереження з показом помилки
- `BeautyCRM/MoneyField.swift` — поле суми з підсвіткою неправильного вводу
- `BeautyCRM/BrandForm.swift` — фірмовий вигляд форм (`brandForm`, `brandRows`, `FormPrimaryButton`, `formCard`) і `PasswordField` з кнопкою «показати пароль»
- `BeautyCRM/Reminders.swift` — нагадування майстру (локальні сповіщення): `ReminderPlanner` (розклад, тести), `ReminderScheduler`,
  `ReminderSyncView` (перебудовує розклад при зміні записів), `NotificationRouter` (тап відкриває запис через `AppState.openAppointmentID`);
  екран — `ReminderSettingsView.swift`
- `BeautyCRM/ClientMessage.swift` — нагадування клієнту: шаблон зі вставками `{name}` `{date}`… (`ClientMessageTemplate`) і посилання на
  Telegram/Viber/WhatsApp/SMS (`ClientMessageChannel`); вікно — `ClientReminderView.swift`; адреса, шаблон, підпис — у `UserProfile`
- `BeautyCRM/ClientVisitHistory.swift` — історія візитів клієнта (фільтр, групи за роками, «план → оплачено») і «Записати так само» (`repeatPlan`)
- `BeautyCRM/ContactLinks.swift` — посилання на телефон, Instagram, Telegram, WhatsApp, Viber, Messenger із будь-якого написання ніка чи номера
- `BeautyCRM/ContactNetwork.swift` — соцмережі клієнта (назва, значок, поле в `Client`, посилання); нова соцмережа — один `case`
- `BeautyCRM/DayTimelineView.swift` + `DayTimelineLayout.swift` — шкала дня (Головна, Календар) і розрахунок положення записів
- `BeautyCRM/OnboardingView.swift` — гід по додатку (сторіс): `OnboardingStore` (показ один раз після реєстрації), слайди й намальовані ілюстрації
- `BeautyCRM/AnalyticsEngine.swift` — усі розрахунки аналітики (екран лише показує `AnalyticsSummary`)
- `BeautyCRM/Expense.swift` — модель витрати (`ExpenseCategory`); `ExpenseAnalytics.swift` — витрати й прибуток (`expenseSummary`, `profit`);
  `ExpenseSections.swift` — вкладки «Витрати» / «Прибуток» в Аналітиці, `ExpenseFormView.swift` — форма витрати
- `BeautyCRM/SupabaseConfig.swift` — адреса й публічний ключ з `Info.plist` (туди їх підставляє `App.xcconfig` ← `Config/Secrets.xcconfig`, поза git);
  секретний ключ відкидається. `BeautyCRM/SupabaseService.swift` — єдиний `SupabaseClient` (nil, якщо ключів немає) і перевірка зв'язку
- `supabase/` — сервер: `migrations/*.sql` (схема бази, RLS, сховище фото; запускаються по черзі в SQL Editor), `README.md` — кроки для Сергія
  і «Журнал міграцій» (що вже запущено; новий файл — новий рядок, інакше падає `MigrationsJournalTests`; перед S5 запустити всі ⏳)
- `Auth/` — вхід, реєстрація (`SignUp/`, 5 кроків: акаунт, ім'я, спеціалізація, салон, валюта), сесія,
  профіль (`User/`, `UserProfileManager.update`), валюта
- `Profession/` — спеціалізації майстра (`Profession`, `ProfessionConfig`, `ProfessionManager`)
- `Client/` — моделі `Client`, `ClientPhoto`; фото — файлами в Documents/client_photos;
  `ClientManager.possibleDuplicate` — перевірка дублікатів (ім'я + телефон/Instagram/Telegram)
- `Appointment/` — модель `Appointment` (`AppointmentStatus.canChange(to:)` — дозволені переходи статусів),
  `AppointmentEngine` (конфлікти, створення, редагування зі збереженням погоджених цін, завершення,
  скасування, відновлення, приховування)
- `Services/` — модель `Service` (fixed/variable ціна), `AppointmentServiceItem`
- `Home/`, `Calendar/`, `Analytics/`, `Settings/` (+ екрани Профіль, Робочі години, Спеціалізація), `MainTabBar/`
- `Theme/` — `ThemeManager`, кольори брати тільки через `theme.colors(for:)`; фірмові кольори — `Color(light:dark:)`
- `Language/` — `LocalizationManager`, `Localizable.strings` для 5 мов
- `Utils/AppFormatting.swift` — формати дат і грошей (`parseMoney`, `moneyInput`)

## Моделі SwiftData
`UserProfile`, `Client`, `ClientPhoto`, `Appointment`, `AppointmentServiceItem`, `Service`, `DayOff`, `Expense`.
- Усі мають `id: UUID` (генерується на пристрої — добре для офлайн-синхронізації).
- Власник даних зараз — поле `userID: String`; плюс `workspaceID` (створюється при реєстрації, старим записам дописується при вході).
- Синхронізовані моделі (`SyncTrackable`): усі, крім `AppointmentServiceItem` — він їде разом зі своїм `Appointment`.
- `updatedAt` і `workspaceID` проставляє `SyncTracking` сам (через `ModelContext.willSave`) — вручну в екранах не ставити.
- Видалення тільки м'яке: `record.markDeleted()`, не `context.delete`. Кожен `@Query`/`FetchDescriptor`
  для клієнтів, фото, послуг, вихідних фільтрує `deletedAt == nil`. Записи на прийом не видаляються (статуси).
- Гроші — `Decimal` (не `Double`). Показ — тільки `CurrencyManager.format`, ввід — `MoneyField`
  або `AppFormatting.parseMoney` (суворий: «12abc» → nil, «1.234,50» → 1234,50). Невалідна сума ≠ 0.
- Зберігати тільки через `context.saveReportingErrors()` — не `try? context.save()`.
- Статус запису змінювати тільки через `AppointmentEngine` (він перевіряє `canChange`), не напряму.
- `Appointment` посилається на клієнта через `clientID: UUID` + копію `clientName`.
- Вихідні порівнювати за `DayOff.dayKey` («2026-11-07»), а не за `date`: день не залежить від часового поясу.

## Ключові архітектурні рішення (не відходити без обговорення)
1. **Бекенд: Supabase** (PostgreSQL, сервери в ЄС, Row Level Security). Той самий бекенд
   пізніше обслуговуватиме веб-версію. Android не планується.
2. **Робочий простір (workspace).** Усі бізнес-дані належать workspace, а не користувачу.
   Майстер-одинак = workspace з одним учасником, роль `owner`.
   Ролі: `owner`, `admin`, `master`. Салонні функції в UI з'являються пізніше,
   але модель даних закладається одразу.
3. **Offline-first.** SwiftData лишається локальним джерелом правди для UI.
   Синхронізація з сервером — окремий шар. Для цього кожна синхронізована модель має
   `workspaceID`, `updatedAt`, `deletedAt` (м'яке видалення замість `context.delete`).
4. **Фото клієнтів** — у Supabase Storage (приватний bucket), локально кеш.
5. **Безпека:** паролі ніколи не зберігаються на пристрої; токени сесії — тільки в Keychain;
   жодних персональних даних клієнтів у `print`/логах.
6. **App Store:** обов'язкові «Sign in with Apple» поруч з email-входом і видалення акаунта в додатку.

## Відомі проблеми (28.11.2026)
- Відкриті знахідки аудиту: #40, #54 — разом із синхронізацією (GitHub Issues, `docs/audit/REPORT.md`).
- Вхід — Supabase (`BeautyCRM/ServerAuth.swift`); локальний вхід лише для тестів і контент-симулятора:
  Debug + `-localAuth` або `defaults write Kiryk.BeautyCRM localAuth -bool YES`. Sign in with Apple ще немає.
- **Unit-тести — лише на симуляторі iOS 26.4+** (на 18.x і 26.2 падає рантайм Swift у XCTest, не додаток; #25).

## Беклог ідей
Ідеї та доробки (салони, підписки, бренд, редизайн, нагадування) — у `BACKLOG.md`.
Коли Сергій каже «додай в беклог: …» — записати в розділ «Вхідні» або одразу у відповідний розділ.

## Правила роботи
- Одна задача з Kanban = одна гілка `feature/<назва>`. Перед змінами — коміт.
- Будь-який новий текст в UI — ключем у всі 5 файлів `Localizable.strings`.
- Не редагувати `project.pbxproj` вручну, якщо можна зробити в Xcode.
- Секрети (ключі Supabase тощо) — не в коді й не в git; через xcconfig, доданий у `.gitignore`.
- Claude збирає проєкт і запускає тести сам через `xcodebuild` (Xcode встановлено) — на симуляторі iOS 26.4+.
  Щоб зібрати під iOS 18 (симулятор «Audit iPhone 16 (iOS 18.6)»), додати `IPHONEOS_DEPLOYMENT_TARGET=17.6`
  в команду: у тестового target мінімальна iOS 26.2, у додатку — 17.6. Сергій перевіряє
  поведінку руками в додатку. Після зміни типу поля в моделі (як Double → Decimal) старі дані не відкриються —
  попереджати, що треба перевстановити додаток.
- UI-тест головного шляху — `BeautyCRMUITests/AppFlowUITests` (реєстрація → вихід → вхід, близько 2 хвилин). Елементи шукати за
  `accessibilityIdentifier`, а не за текстом; кнопкам у новому дизайні ці ідентифікатори зберігати.
- Git: Сергій пушить з Xcode (Integrate → Push…, перевірити, що гілка не `main`); Claude відкриває PR через
  браузер; після Merge Claude перемикає локальну копію на оновлений `main`.

## Поточна фаза / план
Зроблено: редизайн, нагадування, Supabase S1–S4 (вхід, видалення акаунта), сайт, онбординг з демо, аналітика.
Далі — `BACKLOG.md`, «Найближча черга»: тижневий блок, «Список | Сітка» в Календарі, витрати й чистий дохід,
«Мій час», оновлення гіда, TestFlight, потім синхронізація (S5) і підписки.
