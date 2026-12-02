# Bitty — Локальные уведомления

Все уведомления — локальные (`UNUserNotificationCenter`, без сервера).
Источник истины: `BabyBloom/Services/NotificationManager.swift`
(`NotificationManager.shared`, singleton); напоминания о лекарствах —
`BabyBloom/Services/MedicationReminderSync.swift` (§ 8.1); напоминания о сне из плана
дня — `BabyBloom/Services/SleepReminderSync.swift` и `SleepReminderPlan.swift` (§ 8.2).

Этот документ описывает фактическую реализацию. Любое значение ниже прослеживается
до строки кода в `NotificationManager.swift`, а в § 8.1 — в `MedicationReminderSync.swift`
и `MedicationReminderPlan.swift`, в § 8.2 — в `SleepReminderSync.swift` и
`SleepReminderPlan.swift`.

---

## 1. Идентификаторы уведомлений

Все ID заданы в `enum NID` внутри `NotificationManager`.

| ID | Тип | Тип триггера | Time-sensitive |
|---|---|---|---|
| `bb.feeding.reminder` | Напоминание о кормлении | interval, one-shot | нет |
| `bb.feeding.active.bf` | Долгая активная сессия ГВ | interval (40 мин), one-shot | **да** |
| `bb.sleep.wake_window` | Конец «окна бодрствования» после сна (только при выключенном плане дня) | interval, one-shot | нет |
| `bb.sleep.active` | Активный таймер сна ещё идёт; при включённом плане дня его ставит `SleepReminderSync` (§ 8.2) | interval, one-shot | **да** |
| `bb.diaper.reminder` | Напоминание о подгузнике | interval, one-shot | нет |
| `bb.engage.measurements` | Разовый промпт «добавь измерения» | interval (3 дня), one-shot | нет |
| `bb.engage.weekly_summary` | Итоги прошлой недели (понедельник 10:00) | calendar, one-shot, перепланируется (§8) | нет |
| `bb.engage.idle` | Нет записей 2 дня | interval (48 ч), one-shot | нет |
| `bb.growth.weigh_in` | Пора взвесить (интервал по возрасту, от последнего взвешивания) | interval, one-shot | нет |
| `bb.growth.newborn_flag` | Сигнал первых недель (потеря веса / не вернулся к весу при рождении) | interval, one-shot | нет |
| `bb.growth.gain_low` | Прибавка ниже нормы (Premium, не чаще раза в неделю) | interval, one-shot | нет |
| `bb.sleep.plan.*` | План дня: перед сном, перед укладыванием (сегодня и завтра), перед плановым концом идущего дневного сна (§ 8.2) | calendar, one-shot, сверяется | нет |
| `bb.sleep.own.<uuid>` | Своё напоминание родителя (§ 8.2) | calendar, каждый день | нет |
| `bb.med.<uuid>` | Лекарство: настало «следующая доза не раньше» — по интервалу или максимуму за 24 ч (по одному на лекарство, если на этом устройстве включён его переключатель) | interval, one-shot, сверяется (§ 8.1) | нет |

`bb.engage.monthly_growth` больше не планируется: его заменил `bb.growth.weigh_in`, а
`scheduleWeighInReminder` отменяет старый ID, чтобы он перестал приходить у тех, у кого
он ещё стоит в очереди. ID остаётся в `enum NID` только ради этой отмены.

Каждый ID планируется через `cancel(_:)` перед `post(...)` (или `add`), поэтому в очереди
всегда не более одного экземпляра каждого ID — повторное планирование заменяет предыдущее.

Time-sensitive уведомления (`bb.feeding.active.bf`, `bb.sleep.active`) ставят
`content.interruptionLevel = .timeSensitive`, чтобы пробиваться сквозь Focus/«Не беспокоить».

---

## 2. Возрастные таблицы интервалов

Возраст (`ageMonths`) передаётся вызывающей стороной. `nil` = уведомление для этой
возрастной группы не планируется.

### 2.1 Кормление — `feedingInterval(ageMonths:)`
| Возраст (мес.) | Интервал |
|---|---|
| 0 | 2.5 ч |
| 1–2 | 3.0 ч |
| 3–5 | 3.5 ч |
| 6–8 | 4.0 ч |
| 9–11 | 4.5 ч |
| 12+ | — (не планируется, кормление ведёт родитель) |

### 2.2 Окно бодрствования после сна — `wakeWindow(ageMonths:)`
| Возраст (мес.) | Окно |
|---|---|
| 0 | 1.0 ч |
| 1–2 | 1.5 ч |
| 3–5 | 2.0 ч |
| 6–7 | 2.5 ч |
| 8–11 | 3.0 ч |
| 12–17 | 4.0 ч |
| 18+ | — |

Таблица работает только при выключенном плане дня (`DayPlanFlag`), как в 1.4.0. При
включённом напоминания об окне бодрствования нет: его заменяют напоминания плана
(§ 8.2), а каждый их проход удаляет стоящий `bb.sleep.wake_window`.

### 2.3 Подгузник — `diaperInterval(ageMonths:)`
| Возраст (мес.) | Интервал |
|---|---|
| 0 | 4 ч |
| 1–5 | 6 ч |
| 6–11 | 8 ч |
| 12+ | — |

### 2.4 Активный таймер сна — `activeSleepInterval(isNight:ageMonths:)`
| Условие | Интервал |
|---|---|
| Ночной сон (`isNight == true`) | 9 ч |
| Дневной сон, возраст ≤ 2 мес. | 2.5 ч |
| Дневной сон, возраст > 2 мес. | 2.0 ч |

Это значения при выключенном плане дня. При включённом `bb.sleep.active` ставит
`SleepReminderSync` по таблице сна (§ 8.2).

---

## 3. Умный интервал кормления

`feedingReminderInterval(ageMonths:recentFeedingTimes:)` выбирает интервал для
`bb.feeding.reminder`:

- **≥ 3 недавних кормления** переданы → используется наблюдаемое среднее:
  `calculateAverageIntervalMinutes(times:) * 60 + 10 мин` (буфер +10 минут).
- **< 3** → откат на возрастную таблицу `feedingInterval(ageMonths:)`.

`calculateAverageIntervalMinutes(times:)`:
- берёт последние 7 записей (`suffix(7)`);
- игнорирует промежутки ≤ 0 и ≥ 480 мин (8 ч) как выбросы;
- при < 2 записей или отсутствии пригодных промежутков возвращает 120 мин (2 ч) по умолчанию.

`recentFeedingTimes` — параметр `onFeedingSaved(...)` со значением по умолчанию `[]`,
поэтому без данных о недавних кормлениях поведение автоматически откатывается на таблицу.

Текст напоминания **не** подстраивается под интервал — это фиксированные строки
`notification.feeding_title` / `notification.feeding_body`; изменяется только момент срабатывания.

> При выключенном плане дня `onFeedingTimerStopped` перепланирует `bb.feeding.reminder`
> по «сырой» возрастной таблице `feedingInterval(...)`, а **не** по умному интервалу.

**При включённом плане дня** (`dayPlanOn`, по умолчанию `DayPlanFlag.isOn`; `TimerActions`
передаёт его через свой шов `TimerActions.dayPlanOn`) все три события — сохранение, остановка,
удаление — ставят `bb.feeding.reminder` на время `FeedingRhythm.forecast(...).next`: тот же
прогноз, что показывают строка «следующее кормление» на главной и виджет. Вход — до 7 новейших
начал кормлений **после** изменения (`TimerActions.recentFeedingTimes(in:)`, идущее кормление
включено), возраст — по дате рождения. Задержка = прогноз − сейчас
(`forecastDelay(newestFirst:ageMonths:now:)`); если время прогноза уже прошло или прогноза нет
(ничего не записано, 12+ месяцев) — напоминание только отменяется, новое не ставится.
Тексты, ключи и `bb.feeding.active.bf` не меняются.

---

## 4. События и планирование

### Кормление — `onFeedingSaved(ageMonths:babyName:isActiveBF:recentFeedingTimes:feedingsNow:dayPlanOn:)`
1. Сохраняет имя ребёнка (`bb.storedBabyName`).
2. Если это **первое** кормление (флаг `hasLoggedFirstFeeding` ещё не стоял):
   ставит флаг, планирует `bb.engage.measurements`, активирует напоминания о подгузнике
   (см. §5, гейт первой активации).
3. Перепланирует `bb.feeding.reminder` от «сейчас» через умный/возрастной интервал (§3);
   при включённом плане дня — на время прогноза по `feedingsNow` (§3).
4. Если `isActiveBF == true` — планирует `bb.feeding.active.bf` через 40 мин (time-sensitive).

### Остановка таймера ГВ — `onFeedingTimerStopped(ageMonths:feedingsNow:dayPlanOn:)`
Отменяет `bb.feeding.active.bf` и `bb.feeding.reminder`, затем перепланирует
`bb.feeding.reminder` по возрастной таблице; при включённом плане дня — на время прогноза,
которое считается от начала кормления и остановкой не сдвигается (§3).

### Начало сна — `onSleepStarted(ageMonths:babyName:isNight:dayPlanOn:)`
1. Сохраняет имя. 2. Первый сон → ставит `hasLoggedFirstSleep`, активирует напоминания о подгузнике.
3. При выключенном плане дня: отменяет `bb.sleep.wake_window` и `bb.sleep.active`, планирует
   `bb.sleep.active` через `activeSleepInterval` (§2.4, time-sensitive). При включённом шаг 3
   пропускается: сохранение, начавшее сон, запускает проход `SleepReminderSync` (§ 8.2).

### Конец сна — `onSleepEnded(ageMonths:endedAt:dayPlanOn:)`
При включённом плане дня — ничего (§ 8.2). При выключенном отменяет `bb.sleep.active` и `bb.sleep.wake_window`. Планирует `bb.sleep.wake_window`
относительно **`endedAt`**, а не «сейчас»:
`remaining = wakeWindow(ageMonths) − now.timeIntervalSince(endedAt)`.
Если `remaining ≤ 0` (сон внесён задним числом, окно уже прошло) — ничего не планируется.

### Подгузник — `onDiaperSaved(ageMonths:babyName:)`
Сохраняет имя и перепланирует `bb.diaper.reminder` через `diaperInterval` (§2.3).

### Первое измерение роста — `onFirstGrowthEntrySaved()`
Отменяет `bb.engage.measurements` и ставит `hasFirstGrowthEntry`. Напоминание о
взвешивании планирует `onGrowthDataChanged(...)`: оно знает возраст и дату последнего
взвешивания.

### Данные роста изменились — `onGrowthDataChanged(...)`
Пересчитывает все уведомления роста по текущим данным: `bb.growth.weigh_in` (интервал по
возрасту от последнего взвешивания; заодно отменяет старый `bb.engage.monthly_growth`),
`bb.growth.newborn_flag` (бесплатный сигнал первых недель) и `bb.growth.gain_low`
(только Premium, не чаще раза в неделю).

---

## 5. Гейты активации

- **Первое кормление / первый сон** определяются по инверсии флагов
  `hasLoggedFirstFeeding` / `hasLoggedFirstSleep` **до** их установки.
- **Напоминания о подгузнике** запускаются один раз — при первой активации кормления
  **или** сна. Флаги к моменту вызова `scheduleDiaperReminderIfNeeded(...)` уже установлены,
  поэтому «первичность» передаётся явным параметром `isFirstActivation`, а не перечитывается
  из `UserDefaults`.
- **Промпт измерений** (`bb.engage.measurements`) планируется только если
  `hasFirstGrowthEntry == false` (нет смысла просить измерения у того, кто их уже вносит).

---

## 6. Отмена при удалении записей (delete-cancellation)

Публичный API, который вызывают пути удаления (`TimerActions.delete` для кормлений и снов,
`DiaperView` и `RecentActivityView` для подгузников):

| Метод | Поведение |
|---|---|
| `onFeedingDeleted(ageMonths:remainingActive:remainingFeedingTimes:dayPlanOn:)` | Всегда отменяет `bb.feeding.reminder`; `bb.feeding.active.bf` — только если активной сессии ГВ не осталось. Затем перепривязывает `bb.feeding.reminder` к последнему оставшемуся кормлению; при включённом плане дня — ставит его на время прогноза по оставшимся кормлениям (§3). |
| `onSleepDeleted(ageMonths:remainingActive:lastRemainingSleepEnd:dayPlanOn:)` | При включённом плане дня — ничего: сохранение удаления запускает проход `SleepReminderSync` (§ 8.2). Пока идёт активный сон — ничего. Иначе отменяет `bb.sleep.active` и `bb.sleep.wake_window` и перепривязывает окно бодрствования к концу последнего оставшегося сна. |
| `onDiaperDeleted(ageMonths:babyName:lastRemainingDiaperTime:)` | Отменяет `bb.diaper.reminder` и перепривязывает его к последнему оставшемуся подгузнику. |

---

## 7. Запрос разрешения

`requestPermission(completion:)` запрашивает `[.alert, .sound, .badge]`. При выдаче
разрешения сразу планирует итоги недели (`rescheduleWeeklySummary()`, §8), сверяет напоминания
о лекарствах (§ 8.1) и пересобирает напоминания о сне (§ 8.2). Необязательный
`completion` получает ответ пользователя **на главном акторе** — он нужен странице онбординга,
которая идёт дальше при любом ответе.

| Когда | Место в коде |
|---|---|
| На странице «Уведомления» в онбординге (8-я из 9, перед последней, «Виджеты») — по тапу на CTA | `NotificationsPage.swift` → `NotificationManager.shared.requestPermission { _ in onContinue() }` |

Это единственная точка вызова во всём приложении. Раньше запрос уходил из
`BabyBloomApp.swift` по завершении онбординга, и системный диалог появлялся
поверх дашборда; этот вызов удалён.

`onAppForegrounded()` вызывается при переходе сцены в active, `onAppBackgrounded()` — при
переходе в background (`scenePhase`, `BabyBloomApp.swift`); см. §8.

---

## 8. Вовлекающие (engagement) уведомления

| ID | Расписание | Когда планируется | Разовое/повтор |
|---|---|---|---|
| `bb.engage.measurements` | через 3 дня | при первом кормлении, если `hasFirstGrowthEntry == false` | разовое |
| `bb.engage.weekly_summary` | ближайший понедельник, 10:00 (`UNCalendarNotificationTrigger`, `repeats: false`) | при выдаче разрешения, при каждом `onAppForegrounded()` и `onAppBackgrounded()`, при переключении «Недельная сводка» в Настройках | разовое, перепланируется |
| `bb.engage.idle` | через 48 ч | при `onAppForegrounded()`, если стоит `hasLoggedFirstFeeding` **или** `hasLoggedFirstSleep` | разовое |

**Итоги недели.** `rescheduleWeeklySummary()`:
1. отменяет `bb.engage.weekly_summary` — так при первом запуске новой версии заменяется
   старый повторяющийся запрос «воскресенье 20:00», а не дублируется;
2. берёт время из `AppClock.now`, решение — из `WeeklyNotificationPlan.fireDate`:
   ближайший понедельник 10:00 (днём, вне тихих часов 22:00–07:00) — но только если в
   неделе, которая заканчивается к этому понедельнику, есть записи, и только если включён
   переключатель «Недельная сводка» (`notify.weeklySummary`, по умолчанию вкл.; выключает только уведомление, карточка остаётся);
3. иначе ничего не ставит.

Почему разовый, а не повторяющийся: повторяющийся триггер не умеет пропустить пустую неделю.
Записи создаются в процессе приложения: на экране (их видит проход при уходе в фон) или
интентами Live Activity и виджета (`StartFeedingIntent`, `StopTimerIntent`), которые сами
перепланируют уведомление после записи — смены scenePhase там нет. Нажатие
открывает приложение на Дашборде, карточка недели свёрнута. Делегат
`UNUserNotificationCenter` (`NotificationLaunch`) только отмечает, что визит начат
с нажатия, — на Главной в такой визит не показывается карточка Premium; навигации
по нажатию нет (бэклог notification-tap-handling).

Рычаги L3 (только симулятор):
- `-BBNow <ISO 8601>` фиксирует `AppClock.now` для карточки, уведомления и недельных сидов;
- `-BBWeeklyNotifyIn <сек>` ставит уведомление через N секунд, независимо от недели;
- `-BBLogPendingNotifications true` при каждом возврате в приложение пишет в лог
  (category `Notifications`) все ожидающие запросы с временем срабатывания; каждое
  перепланирование итогов недели тоже пишет строку в лог.

Детали:
- **`bb.engage.idle`** использует сохранённое имя ребёнка (`storedBabyName`, дефолт `"Baby"`)
  в теле уведомления (`String(format:...)`).
- **`bb.engage.measurements`** и **`bb.engage.idle`** — форматируемые строки с именем ребёнка.

### 8.1 Напоминание о лекарстве — `MedicationReminderSync`

Один запрос `bb.med.<uuid>` на лекарство, пока на этом устройстве включён его
переключатель (`notify.medication.<uuid>`, по умолчанию выкл., не синхронизируется).
Срабатывает в «следующая доза не раньше» экрана лекарства — с учётом максимума за 24 ч —
и только если это время ещё впереди и курс не завершён (`MedicationReminderPlan`, чистая
функция). Триггер `UNTimeIntervalNotificationTrigger` (прошедшее время, как сам интервал),
звук `.default`, без бейджа, `interruptionLevel = .active`; приходит и ночью, тихие часы
22:00–07:00 его не касаются: родитель включил его ради ночной дозы.

Сверка: каждый проход удаляет все ожидающие `bb.med.*`, которых план не хочет (выключен
переключатель, курс завершён, время прошло, лекарство удалено), и заново
добавляет нужные (тот же ID заменяет прежний). Проход идёт после
каждого сохранения хранилища (`ModelContext.didSave`) и каждого
`NSPersistentStoreRemoteChange` (это — с задержкой 0,5 с: изменения идут пачками),
при каждом `onAppForegrounded()` и `onAppBackgrounded()` (там проход держит фоновую
задачу, пока не дойдёт до центра уведомлений), при переключении и при выдаче разрешения.
Пока приложение открыто, iOS напоминание не показывает (у делегата
`UNUserNotificationCenter` нет `willPresent`, как и для остальных уведомлений): экран
лекарства в этот момент сам пишет, что интервал прошёл. Переключатель — в
форме лекарства (сохраняется по Save) и на экране лекарства (сразу); если iOS
запретила уведомления, он нарисован выключенным, с «Открыть настройки». Первое включение
спрашивает разрешение через тот же `requestPermission`.

Рычаг (только симулятор): `-BBMedicationNotifyIn <сек>` — каждое напоминание через N секунд,
с текстом для его настоящего времени.

### 8.2 Напоминания о сне из плана дня — `SleepReminderSync`

Только при включённом плане дня (`DayPlanFlag`). Что должно стоять в очереди, решает чистая
функция `SleepReminderPlan.make` — по плану на сегодня (`SleepDayPlan`), базовому плану на
завтра (`SleepBasePlan`, одно расписание без записей), таблице сна (`SleepUsualTable`) и
настройкам этого устройства (`SleepPlanDeviceSettings`, App Group). `SleepReminderSync` читает
хранилище, вписывает список в лимит и приводит центр уведомлений к нему.

| ID | Когда | Триггер |
|---|---|---|
| `bb.sleep.plan.today.nap.<i>` | за `lead` минут до начала каждого ещё запланированного сна сегодня (не идущего, не пропущенного, не прошедшего) | calendar, one-shot |
| `bb.sleep.plan.today.bedtime` | за `lead` до укладывания сегодня | calendar, one-shot |
| `bb.sleep.plan.tomorrow.nap.<i>`, `bb.sleep.plan.tomorrow.bedtime` | то же на завтра, по базовому плану | calendar, one-shot |
| `bb.sleep.plan.wake` | идёт дневной сон: за `lead` до его планового конца | calendar, one-shot |
| `bb.sleep.active` | идёт сон: «Малыш ещё спит?» | interval, one-shot, time-sensitive |
| `bb.sleep.own.<uuid>` | своё напоминание родителя, каждый день в его время | calendar, повтор каждый день |

Правила:
- Пока сон не идёт — перед каждым запланированным сном и перед укладыванием, сегодня и
  завтра. Пока идёт дневной сон, из напоминаний плана стоит только `wake` — если включён
  переключатель «перед пробуждением» и у сна есть плановый конец (у лишнего сна сверх плана
  его нет); пока идёт ночной — ни одного. `bb.sleep.active` и свои напоминания — не
  напоминания плана: они стоят и во время сна.
- Срабатывание = точное плановое время − `lead`; уже прошедшее не ставится. Заголовок
  называет плановое время, округлённое до 5 минут, как его показывает план (`≈ 14:30`,
  ключ `dayplan.approx_fmt`).
- Переключатели и `lead` хранятся на устройстве: «перед сном» и «перед укладыванием» вкл.,
  20 мин; «перед пробуждением» выкл., 5 мин. Число снов 0 → напоминаний о снах нет.
- До 4 месяцев (строки таблицы со слабой доказательностью) у сегодняшних напоминаний мягкий
  текст `notification.plan_body_soft`. У завтрашних в любом возрасте
  `notification.plan_base_body`: план на завтра — из одного расписания.
- «Малыш ещё спит?» срабатывает от начала сна: днём через `dayReminder` строки таблицы
  (самый долгий обычный сон + 30 мин), ночью через `nightReminder` (верх обычной ночи +
  30 мин), но не раньше подъёма по расписанию + 30 мин. Старше 36 месяцев (строки нет) —
  2 ч днём и 9 ч ночью. Ночь считается от начала её первого куска: кусок после
  пробуждения продолжает ту же ночь. Если её момент уже прошёл (догоняющий кусок утром),
  кусок ждёт дневную длину от своего начала.
- Пробуждение ночью (ночь закончилась, утренняя граница ещё впереди) — ещё ночь: план дня
  принял бы его за утро, поэтому сегодняшние напоминания идут по расписанию, как завтрашние
  (`notification.plan_base_body`), пока ночь не закончится.
- Time-sensitive из них только `bb.sleep.active`.
- Лимит iOS — 64 ожидающих запроса. Место для сна = 64 − ID `NotificationManager`, кроме
  `wake_window` и `active` (`reservedIdentifiers`, 10) − напоминания о лекарствах (большее
  из стоящих и нужных их плану: проход лекарств мог ещё не дойти). Если список не влезает,
  `SleepReminderPlan.fit` убирает сначала завтрашние (с самого дальнего), затем `wake`, затем
  сегодняшние сны с самого дальнего. Сегодняшнее укладывание, свои и `bb.sleep.active` не
  убираются никогда; если их одних больше места, остаются все. Напоминание о лекарстве сон
  не вытесняет никогда.

Проход (`rebuild(now:)`) удаляет все стоящие ID этого плана (`bb.sleep.plan.*`,
`bb.sleep.own.*`, `bb.sleep.active`), которых список не хочет, и `bb.sleep.wake_window`, затем
заново добавляет весь список: тот же ID заменяет прежний, так переезжает время и меняется
язык. Проходы идут по очереди — каждый ждёт предыдущий, последний читает самое свежее
хранилище. Проход запускают:
- каждое сохранение хранилища (`ModelContext.didSave`): начало, остановка, правка, удаление
  сна, смена расписания. Остановка из Live Activity сохраняет в фоне — тогда проход держит
  фоновую задачу, пока не дойдёт до центра уведомлений, а сам `StopTimerIntent` запускает
  проход и ждёт его: при фоновом запуске сохранение может не дойти до наблюдателя;
- `NSPersistentStoreRemoteChange` (с задержкой 0,5 с: изменения идут пачками);
- `UIApplication.significantTimeChangeNotification` — полночь (завтрашняя цепочка становится
  сегодняшней), ручная смена часов, новый часовой пояс;
- смена языка, выдача разрешения, каждый `onAppForegrounded()` и `onAppBackgrounded()`
  (последний — с фоновой задачей).

Плановое время ставится `UNCalendarNotificationTrigger` с датой и временем: смена пояса или
переход на летнее время не сдвигает названное в заголовке время.

С выключенным планом проход только удаляет свои ID, кроме `bb.sleep.active`, который тогда
ведёт `NotificationManager`; `bb.sleep.wake_window` и `bb.sleep.active` — как в 1.4.0 (§ 4).

Рычаг (только симулятор): `-BBSleepReminderFireIn <сек>` — каждый запрос сна приходит
через N секунд, один раз, с текстом своего планового времени.

---

## 9. Ключи UserDefaults

Фактически используемые ключи (в `NotificationManager`):

| Ключ | Назначение |
|---|---|
| `hasLoggedFirstFeeding` | было ли хоть одно кормление (гейт первой активации) |
| `hasLoggedFirstSleep` | был ли хоть один сон (гейт первой активации) |
| `hasFirstGrowthEntry` | внесено ли первое измерение роста (гейт промпта измерений) |
| `bb.storedBabyName` | сохранённое имя ребёнка для форматируемых текстов |
| `bb.growth.lastGainSignalAt` | когда последний раз приходил `bb.growth.gain_low` (не чаще раза в неделю) |
| `notify.weeklySummary` | переключатель «Недельная сводка», по умолчанию вкл. |
| `notify.medication.<uuid>` | переключатель напоминания о лекарстве на этом устройстве, по умолчанию выкл. (пишут `MedicationReminderSection` на экране лекарства и `MedicationFormSheet.save()`, удаляет `MedicationDetailView` вместе с лекарством, читает `MedicationReminderSync`) |

Флаг `hasScheduledWeeklySummary` удалён: его никто не читал.

---

## 10. Тексты уведомлений (обе локали)

Все строки — через ключи в `en.json` / `ru.json` (`.l`). `%@` = имя ребёнка.

| Ключ | Русский | Английский |
|---|---|---|
| `notification.feeding_title` | Время кормления 🍼 | Feeding Time 🍼 |
| `notification.feeding_body` | Малыш давно не кормился… | Your baby hasn't fed in a while… |
| `notification.feeding_long_title` | Кормление идёт долго ⏱ | Long Feeding Session ⏱ |
| `notification.feeding_long_body` | Кормление продолжается уже 40 минут… | The feeding session has been going for 40 minutes… |
| `notification.sleep_title` | Пора поспать 😴 | Nap Time 😴 |
| `notification.sleep_body` | Малыш уже долго бодрствует… | Baby's been awake for a while… |
| `notification.sleep_active_title` | Малыш ещё спит? | Still sleeping? |
| `notification.sleep_active_body` | Не забудьте нажать «Проснулся»… | Don't forget to tap 'Woke Up'… |
| `notification.diaper_title` | Проверьте подгузник 🩲 | Diaper check 🩲 |
| `notification.diaper_body` | Давно не было записей о подгузнике. Пора проверить, как там %@? | No diaper logged in a while. Time to check on %@? |
| `notification.measurements_title` | %@ растёт 📏 | Track %@'s growth 📏 |
| `notification.measurements_body` | Уже 3 дня вы ведёте записи… | You've been logging for 3 days… |
| `notification.monthly_growth_title` | Ежемесячный контроль 📊 | Monthly check-up 📊 |
| `notification.monthly_growth_body` | Пора записать новые измерения… | Time to record new measurements… |
| `notification.weekly_title` | Прошлая неделя в цифрах 📋 | Last week in numbers 📋 |
| `notification.weekly_body` | Кормления и сон с понедельника по воскресенье, по дням. | Feeds and sleep from Monday to Sunday, day by day. |
| `notification.idle_title` | Всё в порядке? 👀 | Everything ok? 👀 |
| `notification.idle_body` | %@ — уже 2 дня без новых записей… | You haven't logged anything in 2 days… %@ |
| `notification.medication_title_fmt` | %@ (название лекарства) | %@ (the medication's name) |
| `notification.medication_body_fmt` | С последней отмеченной дозы (%2$@) прошло %1$@. | It has been %1$@ since the last logged dose (%2$@). |

В напоминании о лекарстве `%1$@` — время от названной дозы до срабатывания, `%2$@` —
время этой дозы со словом дня, посчитанным от момента срабатывания (доза в 22:00,
уведомление в 04:00 → «вчера, 22:00»). Без эмодзи.

Ключи напоминаний плана дня (§ 8.2): `notification.plan_nap_title_fmt`,
`notification.plan_bedtime_title_fmt`, `notification.plan_wake_title_fmt` (`%@` — плановое
время, `dayplan.approx_fmt`), `notification.plan_nap_body`, `notification.plan_bedtime_body`,
`notification.plan_wake_body`, `notification.plan_body_soft`, `notification.plan_base_body`.
Их строк в JSON пока нет: пока их нет, включённый план показывает ключи (по умолчанию план
выключен).

Русские тексты обращаются к родителю на «вы». Имя малыша (`%@`) в русском
стоит только в именительном падеже («как там %@», «%@ растёт»): подстановка
не склоняет имя, и «о %@» дало бы «о Маша».

---

## 11. Технические детали

- `post(id:title:body:in:timeSensitive:)` — звук `.default`, триггер
  `UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)`
  (минимум 1 с, чтобы триггер был валиден), `interruptionLevel = .timeSensitive`
  при `timeSensitive == true`.
- `cancel(_:)` — `removePendingNotificationRequests(withIdentifiers:)` по одному ID.
- Делегат `UNUserNotificationCenter` — `NotificationLaunch`, ставится в `BabyBloomApp.init`
  (нажатие, запустившее приложение, приходит только к делегату, заданному до конца запуска).
  Реализует только `didReceive`: нажатие (не смахивание) ставит отметку визита из уведомления,
  уход в фон её снимает. `willPresent` нет намеренно: уведомление при открытом приложении,
  как и раньше, не показывается (DECISIONS.md 2026-11-20).
- Повторяется только своё напоминание родителя (`bb.sleep.own.<uuid>`, § 8.2). Итоги недели
  собираются отдельно (`add(_:_:)`) — `UNCalendarNotificationTrigger(dateMatching:, repeats: false)`
  на конкретную дату.
