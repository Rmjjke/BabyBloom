# Voice, terms and surface rules — BabyBloom copy

Canon above this file: `README.md` (scope), `NOTIFICATIONS.md` (notification
catalogue), `docs/naming/` (brand), `DECISIONS.md` (product rules).
Strings live in `BabyBloom/Resources/Localization/{en,ru,es}.json`; the widget
and the Live Activity read the byte-identical copies in
`WidgetResources/Localization/` (the pre-build script fails on drift).

## Voice

- Calm. Numbers, never verdicts: no "good / bad / better / worse / only",
  no colour words, no alarm. A count above its reference is not an
  achievement, below it is not a worry (`DECISIONS.md` 2026-09-05).
- Full plain sentences; one message, one point.
- Russian addresses the parent as «вы». The brand is declined in Russian
  («в Ночку», «Откройте Ночку»), so a Russian string that names the brand
  writes the declined form, not `%@`.
- Spanish addresses the parent as «tú». The app's Spanish is Latin American:
  es is pinned to es_419 (`DECISIONS.md` 2026-10-30), and its words follow
  iOS in that locale. The same text serves Spain, so a word that reads oddly
  there is avoided.

## Terms

| meaning | en | ru | es | note |
|---|---|---|---|---|
| add (a record, a weighing, a question, a medication) | Add | Добавить | Agregar | every form: «Agregar», «agregar», «Agrega», «agrega»; never «Añadir». iOS 26 says «Agregar» in es_419 (348 strings, no «Añadir») and «Añadir» in Spain's es; «agregar» is ordinary Spanish in Spain too |
| breastfeeding (full) | Breastfeeding | Кормление грудью | Lactancia | Lock Screen, Dynamic Island |
| breast (a feed's type) | Breast | Грудь | Pecho | `feeding.type.breast`, the one key for the word, the report's included; history titles "Left breast" / «Левая грудь» / «Pecho izquierdo»; never an abbreviation (BF / ГВ / LM) |
| pumped milk (a feed with no amount) | Pumped milk | Сцеженное молоко | Leche extraída | `feeding.title.pumped`; the type is Pumped / Сцеженное / Extraída |
| timer | timer | таймер | cronómetro | es uses «cronómetro», as `form.start_timer` |
| Lock Screen | Lock Screen | экран блокировки | pantalla bloqueada | Apple's own terms |
| height (a measurement) | Height | Рост | Talla | every es string, the doctor's report and the export included; «Talla» is WHO's Spanish term ("longitud/talla para la edad") and the pediatric word in Spain and Latin America ("peso y talla"). Before, es said «Altura» in the stats and the report and «Talla» at birth, two words for one measurement |
| stool | Stool | стул | caca / heces | two registers on purpose: «caca» where the parent reads it (`form.stool_color`, `diaper.color.warning`), «heces» in the CSV export a doctor reads (`export.csv.stool_color`) |
| Premium | Premium | Premium | Premium | Latin in every language, VoiceOver labels included (`premium.locked_a11y`) |
| stop a feeding | Stop | Завершить | Detener | `button.finish`, everywhere |
| stop a sleep | Woke Up | Проснулся | Se despertó | `button.woke_up`, everywhere |
| start a feeding | Start Feeding | Начать кормление | Iniciar toma | `button.start_feeding`, app and widget |
| report (a PDF) | report | отчёт | informe | the pediatrician's PDF only (`report.pdf.title`, `report.pdf.file_fmt`). The Export PDF is "All entries" / «Все записи» / «Todos los registros» on its first page and in its file name (`export.pdf.subtitle`, `export.file_fmt`), and its tile says "Every entry, day by day" / «Все записи по дням» / «Cada registro, día a día». When both said "report", a parent looking for the doctor's report on the Export screen took its tables. The Export screen names the way to the report in `export.pdf_doctor_hint_fmt`; a path like that is joined in code from the tab's and the row's own keys (`tab.more` › `report.title`), never typed into a value, so it cannot drift from the names it points to |

## Surface rules

- **Paywall list** (`onboarding.premium.headline`, `onboarding.premium.f*`).
  From 1.4.0 there is one paywall, the in-app sheet; onboarding has no
  Premium page. What is free and what is Premium: `free-premium.md`.
  - The list names only what Premium unlocks. Each row is a function a
    buyer can check after paying.
  - Four rows, in this order from 1.6: the fitted plan and tomorrow's plan
    (f7), weekly charts with sleep trends and Day Rhythm (f5), growth
    figures (f6), report and export (f3). History (f1) leaves the list; the
    headline still names it.
  - The list stays at four rows. A new Premium part joins the row of its
    kind (trends and Day Rhythm go into the charts row), or takes the place
    of a row whose function the headline already names.
  - A plan row promises no change on the day of purchase: "fitted to your
    baby's logged days" needs days to pass. The hints that read the sleep
    history are part of the plan row and have no row of their own.
  - A growth row names a figure (gain in grams, the centile trend), never a
    free surface (the WHO curve, the percentile).
  - No row sells a warning: the low-gain notification is Premium, but it is
    not a row.
  - A row that takes on a different function gets a new key (f6, f7). A row
    that names the same function more exactly keeps its key (f3, f5), and
    all 15 languages re-read it in the same release.
  - The headline says what Premium adds ("Charts, reports and your whole
    history"). It never implies that a parent without Premium cares less.
    It names no plan word: the plan changes only after days are logged.
- **Locked Premium part** (`dayplan.locked_*`; the Trends and Day Rhythm
  cards follow it). One named card per Premium part, which opens the
  paywall. The title names what the card holds. The teaser starts "See …",
  as the other teasers do, and promises no change on the day of purchase.
  No figure is shown blurred or made up, and no card stands on Home.
- **Lapse notice** (`notice.lapse_*`). Shown once, when Premium ends, and
  the plan goes back to the times usual at this age. It says what the plan
  uses now and that every record is kept. No "expired", "ended" or
  "locked".
- **Day Rhythm** (`rhythm.day_rhythm.*`, `rhythm.review.*`,
  `rhythm.chronic.*`, `rhythm.pattern.*`).
  - It compares the baby's day with the baby's own full days: "usual for
    your baby", never "usual at this age". "Usual" never stands bare where
    both senses could be meant. Two texts use the age's sense and say so:
    the note at the top of Day Rhythm and the "Last 7 days" cards.
  - The figure has no noun. It is never called a score, never shown as
    "/100" or points, and never a rating (ru never «оценка», «балл»,
    «очки», «рейтинг»). The band's label leads and the number follows:
    "Day Rhythm 84", in VoiceOver after the label. Only the about sheet
    says the number goes "from 0 to 100", to explain it.
  - A band's label describes the day, never the baby or the parent. No
    word ranks a day as good or bad: a different day is neither better
    nor worse.
  - A day without a figure says why: not logged in full, or not enough
    days before it to compare. Today has no figure and is never read as a
    miss. The line that counts the full days still needed reads whole on
    its own and stays true while older days show their figures ("…to see
    Day Rhythm for new days").
  - The note about several days in a row outside what is usual at this
    age states the fact against the age: one direction per text, "the last
    few full days", no figure, no cause and no doctor. The "Last 7 days"
    cards give one direction each, no cause and no advice.
  - The doctor line ("Day Rhythm is a guide and doesn't replace advice
    from your baby's doctor") stands in the about sheet only, never in the
    note or a card.
- **The Premium offer** (`offer.*`, one card on Home).
  - The body says one true sentence about the person's own records, then
    one thing Premium adds to them that the free app does not already show.
  - No count of offers, no urgency word ("last chance", "only today",
    "don't miss"), no price, saving or trial length.
  - No paid value in text or VoiceOver: no percentile, no gain figure. The
    card's visible stats are free numbers (`offer.stat.*`), and VoiceOver
    reads those same stats.
  - The words stay true when the card shows again: `month_report` and
    `growth_point` recur.
  - Nothing implies that care is incomplete without Premium.
  - The count in `offer.history_edge_title.*` is the number of calendar
    days that have at least one record, not the days since the first one.
    The body's number is the free window, 15.
  - With too few records for the chart, the card shows `offer.thin_data`
    in the chart's place, and the body becomes
    `offer.first_result_days.body_thin`, which says the same without "like
    this".
- **Locked weekly chart** (`premium.teaser_weekly_*`, `premium.weekly_reason`).
  One teaser per tracker, in the pattern of `premium.teaser_gain`; an empty
  week reads `premium.teaser_weekly_empty`, which makes no claim about the
  data. The reason line, shown for a while to people who had the chart
  before 1.4.0, says that recording stays free and no record was deleted.
  It says "recording", not "records": records older than 15 days were
  Premium before. No "expired" and no "locked" in any of these lines.
- **Live Activity.**
  - Dynamic Island compact and minimal carry no words: glyph + timer only.
  - The title (kind · side) fits 26 characters on the Lock Screen and in the
    expanded island. A formula or pumped feed can run as a timer too and has
    no side, so it has one title, `live_activity.title.bottle`.
  - The started / saved line fits 30; "goes on in the app" fits 32.
  - The started line keeps its time whole at the Lock Screen's largest
    text: the line is about as wide as «Started 03:12», and a label plus
    the time is safer than a verb phrase. French reads «Début : 03:12».
    «Commencé à 03:12» lost its time at AX2.
  - There is no frozen or stale timer: after ~8 h the activity shows
    `started_fmt` + `continues_in_app` instead of digits. Elapsed time is
    system-rendered, no string.
  - The stop action is the same key as the in-app button for that timer
    (≤ 12).
  - Limits: `teamdocs/design/m1-live-activity.md` § 7.
- **Settings switch.** Hidden on iPad. When iOS has Live Activities off for
  the app, the switch is off and disabled, and
  `settings.live_activity_off_in_ios` says where to turn them on
  (Settings → app name). Russian says «это» instead of naming the iOS
  toggle, because its Russian label is not one we control.
- **Widget.** The control starts a feeding timer: `tab.feeding` on the small
  family, `button.start_feeding` on the medium. The entry is the same record
  as one started in the app, so "a feeding" has one meaning and the widget
  needs no strings of its own. No "logged" confirmation — the widget's own
  state shows the running feed.
- **Widget: time since the last feed** (`widget.last_feed`): "Last feed",
  «С кормления», «Última toma». One key, two places: the medium widget's
  row title (10 pt, above the time since the feed) and the headline at 12+
  months (12 pt, above the same time as the hero). The row's title has
  99.5 pt on a 10.2" iPad and 107.5 pt on the iPhone SE, and about 82 pt in
  the sample widget on onboarding's widgets page at 320 pt, the narrowest;
  «Последнее кормление» (114.4 pt) was cut on both, and as a headline it
  took two lines on the medium and shrank on the small. Ukrainian follows
  Russian: «Від годування», as «Від візиту», «Від народження» elsewhere in
  the app. Every language stays under 82 pt at 10 pt medium rounded (the
  longest are fi 81.5 and sv 81.0). Not «Кормление»: above a duration
  it reads as how long the feed lasted, and the capsule below it already
  says «Кормление».
- **Time past a reminder** is told as elapsed time, never as a fault:
  «Прошло ещё 20 мин», not «Просрочено на 20 мин».
- **Time since the last feed** on Home's Today tile counts in minutes under
  an hour and in hours under 48 hours. From 48 hours it counts whole days,
  rounded down: «4 дня назад», "4 days ago", «hace 4 días». «131 ч назад»
  left the arithmetic to the parent.
  - The days form is `stats.days_ago_fmt` around a count of days from the
    plural family `duration.days.<category>` (one / few / many in Russian,
    one / other in English and Spanish), read through
    `PluralFamily.durationDays.text`. Each value of the family holds the
    number and its day word, joined by a no-break space, so the line needs
    no key per count and the code glues nothing.
  - Medications tell a dose's age the same way (`medications.md`).
- **Counts on Home and the stat tiles.** A count takes no unit word: «шт» /
  "pcs" / «uds» and «раз» / "times" / «veces» do not agree with every
  number ("1 times").
  - Home's progress cards read "N of M" (`progress.of_fmt`: "0 of 6",
    «0 из 6», «0 de 6»), and the card's title names what is counted.
  - Sleep is a duration, so its card reads today's sleep against the
    target in the duration writer's words on both sides
    (`progress.of_duration_fmt`): "2 h 55 min of 14 h", «2 ч 55 мин из
    14 ч», «2 h 55 min de 14 h». Whole hours ("2 of 14 h",
    `progress.of_unit_fmt`) dropped up to 59 minutes and disagreed with
    the Sleep tile on the same screen, which shows the same total to the
    minute. The key adds no glue of its own: each duration keeps the
    writer's glue, and the word between them is a plain space, as in
    "0 of 6". The edges read as they are: "0 min of 16 h", "45 min of
    16 h", and past the target "16 h 20 min of 16 h", with no alarm style.
    The longest line, "13 h 55 min of 16 h", stays on one line on every
    width and text size. `progress.of_unit_fmt` keeps its value until
    nothing reads it.
  - A stat tile shows the bare number above its label, and the label is a
    category name: «Кормления», «Сон», «Подгузники», «Мокрые», «Грязные»,
    «Измерения», «Эпизоды сна». Russian takes the nominative, as «Вес» and
    «Рост» on the same screens: a genitive («Кормлений») reads as the word
    the number counts.
  - In English a tile's or a progress card's label takes sentence case:
    "Sleep episodes", "Daily goal", "Wet diapers". The cards print the
    label as written. Section headings, sheet titles and buttons keep Title
    Case ("Current Measurements", "New Feeding", "Edit Goal"), and so does
    the goal editor's heading `diaper.norm.label` "Daily Goal".
  - A duration reads in hours and minutes: "42 h 10 min", "42 h", "15 min"
    (`duration.h_min`, `duration.h_only`, `duration.min_only`). Seconds
    show only under a minute (`duration.sec`, "45 sec") and on the running
    timer.
  - The code reads these keys: Home's progress cards print
    `progress.of_fmt` / `progress.of_unit_fmt`, the tiles print the bare
    number, and every duration from one minute comes from one writer, with
    no seconds. The unit words `unit.pcs`, `unit.times` and `unit.hours`,
    `duration.min_sec` and `report.type_breast` lost their last reader and
    are gone.
  - The export's summary follows the tile rule. Its feeds-a-day tile is
    labelled "Feeds a day" / «Кормления в день» / «Tomas al día»
    (`export.summary.avg`), the weekly card's words in the nominative, and
    its value is the bare figure: the label carries "a day", so the value
    takes no «/день».
  - The export's count tiles take the app's tile labels: `stat.feedings`
    "Feedings" / «Кормления» / «Tomas», `stat.sleep_episodes`,
    `stat.diapers` and `stat.measurements` "Measurements" / «Измерения» /
    «Medidas». The section names `export.cat.*` head the export's sections
    and the report's cards, where no number stands beside them. Beside a
    count they read wrong: «47 Кормление» names one feed, and «Сон» or
    «Рост» beside a number reads as an amount of sleep or a height.
- **Lengths.** Length limits live in the design notes in `teamdocs/design/`.
  Every new string is checked against them in all three locales before it is
  committed.
- **Sheet titles in the bar.** The title sits on one line between the bar's
  two glyph buttons: × for Cancel or Close, ✓ for Save, a pencil for Edit.
  It is set in SF Pro 17 pt semibold at the default text size and never
  grows past it. Through the sheet-title helper (`bbSheetTitle`) it shrinks
  to fit, down to 13 pt, the size of the sheets' captions; a plain bar title
  is cut with «…» instead. At larger text sizes the title moves into the
  sheet's content.
  - A title of at most 166 pt (CoreText width at 17 pt semibold) stays whole
    and full-size on every phone, with 8 pt to spare on a 320 pt one. The
    glyphs take the same room in every language, which leaves the title
    256 pt on a 402 pt phone, 229 on 375 and 174 on 320, so the 13 pt floor
    never acts on a title within the budget.
  - Every sheet title in en, ru and es is within it. The widest is es
    «Nuevo medicamento», 163.4 pt; none shrinks on any width.
  - The dose sheet shows no title in its bar. Its heading, the medication's
    name, sits in the content at every size: the name is the parent's own
    text, so no budget holds it, and as a heading it wraps instead of losing
    its end, which is often where two names differ. The sheet's fixed
    titles (ru «Отметить дозу», es «Registrar dosis») sit there too.
  - A Russian edit sheet may take the bare noun of what it edits: «Вопрос»
    (61.6 pt), «Лекарство» (88.1), «Профиль» (75.5). The bar's × and ✓
    already say that the sheet edits. «Профиль» is also the title of the
    screen the sheet opens from; the sheet covers that screen, so the two
    never show together.
  - Not taken for the profile: «Изменить» (82.6) reads as a button; «О
    малыше» (86.6) reads as an information page, not a form. «Изменить
    профиль» (159.6), «Правка профиля» (138.1) and «Данные малыша» (138.8)
    fit the budget, but the bare noun already names the form in fewer
    words.
- **VoiceOver names of glyph-only buttons.** A button that shows only a
  glyph takes its VoiceOver name from the app's strings. The name iOS gives
  a symbol follows the device's language, not the app's: VoiceOver would
  say «Добавить» or «Удалить» to a parent reading the app in another
  language. The + that opens a screen's entry sheet says what it adds; the
  − and + of the diaper goal editor say what they change:

  | button | key | en | ru | es |
  |---|---|---|---|---|
  | Feeding + | `sheet.new_feeding` | New Feeding | Новое кормление | Nueva toma |
  | Sleep + | `sheet.add_sleep` | Add Sleep | Добавить сон | Agregar sueño |
  | Diaper + | `diaper.add` | Add Diaper | Добавить подгузник | Agregar pañal |
  | Growth + | `sheet.new_measurement` | New Measurement | Новое измерение | Nueva medición |
  | Events + | `sheet.new_event` | New Event | Новое событие | Nuevo evento |
  | Diaper goal − | `diaper.norm.a11y_decrease` | Decrease goal | Уменьшить норму | Disminuir meta |
  | Diaper goal + | `diaper.norm.a11y_increase` | Increase goal | Увеличить норму | Aumentar meta |

  - Four of the five add buttons reuse their sheet's title, which already
    names what the sheet adds, so VoiceOver reads the same words on the
    button and as the sheet's heading.
  - The Diaper sheet's title, «Подгузник» / "Diaper" / «Pañal», names the
    thing, not the action, so its button has a key of its own, built like
    «Добавить сон» with the add verb of the Terms table.
  - The Home quick sheets for Feeding, Sleep and Diaper show the same
    screen, so their + carries the same name.
  - The goal editor's names use the editor's own noun: "goal", «норма»,
    «meta», as its heading "Daily Goal" / «Норма в день» / «Meta diaria».
    They are VoiceOver-only strings (`a11y_`), so they take sentence case,
    as `weekly.a11y_hide`.
- **A switch's line.** A switch carries a line under its title only when the
  title alone does not say what turning it on does, or when it happens. The
  line says what the title leaves out, and nothing else.
  - A switch that sends something later says when. The weekly summary's
    title and its Notifications section already say what arrives, so its
    line is the time: "It arrives on Monday mornings." / «Приходит утром по
    понедельникам.» / «Llega los lunes por la mañana.»
  - A part of the day, not a clock time: "mornings", not "10:00" or
    "10 AM". A typed hour prints the wrong clock form on a phone set the
    other way, and a part of the day stays true if the hour moves within it.
    A time the code formats, such as the medication reminder's «Уведомление:
    14:30», follows the phone's own clock.
  - No "every" / «каждый» / «cada» where an empty period sends nothing: the
    weekly summary skips a week with no entries.
  - A switch whose title names a thing says what the switch does with it.
    "Usage Statistics" alone can read as statistics the app shows the
    parent, so its line says who sees what: "We see which features are
    used." / «Мы видим, чем пользуются.» / «Vemos qué funciones se usan.» It
    names only what is sent. What is never sent (names, measurements, notes)
    takes three lines or more there. It never says "anonymous": the install
    keeps one random id.
  - A switch that shows its field at once, an optional measurement, needs
    no more than "(optional)": the field appears as the switch turns on.
  - Two lines at most at the default text size on a 320 pt screen, in every
    language. In Settings the line is set at 13 pt beside the switch, in
    about 145–155 pt there, so it holds one short sentence of about 30
    characters in English.
  - The switches today:

    | switch | title | line under it | why |
    |---|---|---|---|
    | Settings › Weekly summary | `settings.notify_weekly` | `settings.notify_weekly_hint` | it sends later: the line says when |
    | Settings › Timer on Lock Screen (not on iPad) | `settings.live_activity` | `settings.live_activity_hint`; `settings.live_activity_off_in_ios` while iOS has it off | the line says when the timer shows and what it adds: a stop from the Lock Screen |
    | Settings › Usage Statistics | `settings.analytics` | `settings.analytics_hint` | the title names a thing: the line says who sees what |
    | Feeding sheet › Start Timer | `form.start_timer` | `form.timer_hint` | the title says what; the sheet's button says when (Start Feeding) |
    | Medication › reminder (form and detail) | `medication.reminder_switch` | `medication.reminder_at_fmt` while on; `medication.reminder_footer`; `medication.reminder_off_in_settings` while iOS has it off | the title says what and when: once the interval has passed |
    | Growth sheet › Height, Head circumference | `form.height_cm`, `form.head_cm` | `form.head_optional_hint` | the switch shows the field at once |
    | Onboarding › Head circumference | `form.head_cm` | `onboarding.growth_head_optional` | the same |
    | Onboarding and Profile › Preterm birth | `form.preterm` | `form.preterm_hint`; with the day plan on, `form.preterm_plan_hint` | the line says what it changes: growth at corrected age, and the sleep plan too with the day plan on |
    | Profile › Birth weight | `form.birth_weight_kg` | `form.birth_weight_hint` | the line says what it feeds and for how long |
    | Sleep Schedule › Plan hints | `planhint.switch` | `planhint.switch_hint` | the title names a thing: the line says what hints do |
    | Sleep Schedule › Day balance | `schedule.balance_switch` | `schedule.balance_hint` | the title names a thing: the line says what is compared and where |
    | Sleep Schedule › Fit to Your Baby (Premium) | `schedule.fitted_switch` | `schedule.fitted_hint`; while the schedule has fixed times, `schedule.fitted_paused` | the title names an action: the line says what follows the last 7 full days and what stays as the parent set it. The paused line says why without naming another section |
    | Sleep reminders › Before a nap, Before bedtime, Before a nap's planned end | `sleepreminders.before_nap`, `.before_bedtime`, `.before_wake` | no line | the title says when |
    | Sleep reminders › the parent's own | the parent's text | its time | the text says what, the time says when |
    | Add sleep sheet › Baby is still asleep | `sleeprecord.still_asleep` | `sleeprecord.still_asleep_hint` | the line says what happens to the end and the timer. It sits below the switch row at the full content width, at 15 pt. By system font metrics, it takes two lines there in en and ru on a 320 pt screen |

    The export screen's categories are check boxes, not switches: each one's
    name is what it adds to the file.
- **A legend for a glyph.** A line that says once what a glyph means on
  several rows is for sight only and is hidden from VoiceOver. Each row
  speaks the glyph's meaning in words, so the legend read aloud would only
  repeat it. Its words name the same thing as the spoken ones. The weekly
  card's arrows: `weekly.legend` "Arrows show the change from the week
  before.", spoken on each row as `weekly.a11y_delta_up_fmt` /
  `_down_fmt` "… more / less than the week before".
- **The app's own option names in quotation marks.** A word that names one
  of the app's options or buttons ("Auto", "Woke Up") is quoted wherever a
  sentence or a button refers to it, in every language, each with its own
  marks: Back to “Auto”, Zurück zu „Auto“, Revenir à « Auto » (no-break
  spaces inside), «Авто», Tillbaka till ”Auto”, Tilbake til «Auto»,
  「自動」に戻す, ‘자동’으로 돌아가기. Unquoted, «Back to Auto» reads as a
  plain phrase and the parent does not find the option it points to. A
  control that is itself the option (the segment «Auto») takes no marks.
  Names of iOS features (Do Not Disturb) stay as each language writes them
  today: quoted in de, ru, uk and zh-Hant, plain in the others.
- **Ellipsis.** A line that trails off or a running state ("Sleeping now…",
  "Loading…") ends with the one character … (U+2026), never three full
  stops, in every language, as iOS writes it in its own interface.
- **Line breaks around numbers.** A number never wraps away from its unit,
  and a short word that belongs to the number stays on its line.
  - Number + unit, in every language, in the value itself: "119 g/week",
    "over 9 days", «9 días». Most views do not glue a number in code.
  - Number + short word + unit: "4.5 a day", "6 or more", «4 в сутки»,
    «4,5 al día», «8 o más». The short word gets a no-break space on both
    sides. With a plain space the line breaks inside: «reference 6 or» /
    «more.» at the default size on a 320 pt screen. The duration, weekly and
    report formats also glue every digit to the word after it in code
    (`gluingNumbersToUnits`), and there a plain space after the short word
    is where the line breaks («4 в» / «сутки»). A UI test that matches such
    a line takes `.` where the no-break space is: a plain space no longer
    matches.
  - A short Russian preposition before a number or a date: «за 7 дн.»,
    «от 6», «с 2 нояб.», «на 1,5 коридора». Russian typesetting never leaves
    the preposition at the end of a line.
  - A one-letter Russian preposition (в, к, с, у, о) or conjunction (и, а)
    before a word, in every text of the app: «в пределах ориентира»,
    «с интервалом», «О питании», «Мокрый и грязный», «а не диагноз».
    Russian typesetting never leaves a one-letter word at the end of a line.
    The verdict stands in a narrow column at the right of its row, after the
    number: «8 в сутки · в пределах ориентира». With a plain space that line
    ended on «· в» at the default size on 375 and 402 pt screens. The
    no-break space joins the one-letter word to the next word only, so the
    run stays short. Two one-letter words in a row are both glued: «и к
    10–14-му дню».
  - On a 320 pt screen at xxxL, the largest size before the accessibility
    sizes, the Nutrition card's gain row leaves its verdict about 103 pt.
    The dot and «в пределах» take 116 pt, so «пределах» breaks inside. The
    same card breaks words at that size without the glue too («Кормлени» /
    «я», «подгузни» / «ки»): the cure there is the row's layout, not the
    words.
  - The event row's title «Мокрый и грязный» (`diaper.title.both`) breaks
    inside «грязный» on a 320 pt screen at AX1. Beside the icon and the time
    the title has about 111 pt, less than «и грязный». Loose, the «и» ended
    a line in 12 of the 18 cases (three widths, six sizes from Large to
    AX2). At AX2 the row breaks both words without the glue too: the cure
    there is the row's layout, not the words.
  - A number range stays on one line. The line may break after an en dash
    («6–» / «10»), so a word joiner (U+2060, invisible, no width) follows
    the dash: `6–\u{2060}10`, and `%d–\u{2060}%d` in a format. A range in
    words glues its words with no-break spaces: "1 to 24", «от 1 до 24»,
    «del 1 al 24», «de 6 a 10», «del percentil 15 al 85».
  - A unit with a slash stays whole. The line may break after the slash
    («100–200 g/» / «week.»), so a word joiner follows it:
    `g/\u{2060}week`, `г/\u{2060}нед`, `g/\u{2060}sem`. A UI test that
    matches such a value takes `.?` after the slash.
  - The paywall's price per period (`premium.price_per_month_fmt`,
    `_year_fmt`, `_week_fmt`) has one rule in every file: the price, a
    space, a slash, a no-break space, the period word in its dictionary
    form. "$6.99 /\u{00A0}month", «549 ₽ /\u{00A0}месяц»,
    «$6.99 /\u{00A0}mes», «4,99 € /\u{00A0}Monat», «/\u{00A0}mois»,
    «/\u{00A0}mês», «/\u{00A0}månad», «/\u{00A0}måned», «/\u{00A0}kuukausi».
    The line may break only before the slash, so the price stays whole on
    one line and "/ month" whole on the next. With the no-break space
    before the slash it broke after it, leaving "$6.99 /" and "month".
    Glued as one run, the price and its period would break inside a word
    at AX2. A word form («pro Monat», «per månad») is not used: the slash
    is shorter and reads the same on every price line of the paywall.
  - Danish keeps its written form: «%1$@ pr.\u{00A0}måned», «pr.\u{00A0}år»,
    «pr.\u{00A0}uge» (decided 2026-11-12). «pr.» is how a Danish price
    states its period, in shops and on the App Store, and it is the
    glossary's Danish form. It breaks the same way as the slash: the space
    before the marker is the one break, and the no-break space after «pr.»
    keeps the marker with its period.
  - Japanese, Korean and Traditional Chinese put the period first, as a
    word before the price, with no slash: ja «月額%1$@», «年額%1$@»,
    «週額%1$@»; ko «월\u{00A0}%1$@», «연\u{00A0}%1$@», «주\u{00A0}%1$@»;
    zh-Hant «每月%1$@», «每年%1$@», «每週%1$@». That is how prices read in
    those markets, in stores and on the App Store (月額980円, 월 ₩4,400,
    每月 NT$150). A slash shape («¥980 / 月») reads as a translation.
    Japanese and Chinese break between characters, so the line may break
    after the period word, but never inside the price; Korean spaces its
    words, so the no-break space keeps 월 with the price.
  - The gain card's big number (`velocity.per_week_fmt`) keeps the plain
    slash. It stands alone beside the interval, and when it is wider than its
    room (English from xxL on a 320 pt screen, every language at AX2 on a
    375 pt one), the slash is the one place it can break. With a joiner it
    would break inside «week» instead. The same key also fills the Home
    growth row and the weekly summary's previous week, where it has room.
  - A spaced dash never starts a line. An em dash with a space before it
    takes a no-break space there, in every key and every language:
    «ВОЗ — стандарты роста детей», "NHS — helping your baby to sleep",
    "%@ — Detailed" (`widget.name_medium`). The space after the dash stays
    plain, so the line may break after the dash. The file names `export.file_fmt` and
    `report.pdf.file_fmt` keep plain spaces around their en dash: a file
    name never wraps.
  - The no-break space holds only while the word before the dash and the
    dash fit on one line. When they do not, the line breaks at it anyway
    and the dash leads the next line. The event row's feed titles had that
    case: beside the icon and the time the title has about 111 pt on a
    320 pt screen. «Сцеженное —» did not fit there at xL and xxL, nor at the
    AX sizes on 375 and 402 pt screens; «Смесь —», "Formula —", "Pumped —",
    «Fórmula —» and «Extraída —» did not fit at AX1 or AX2. A comma in the
    dash's place broke before itself at AX2. So these titles put nothing
    between the word and the amount: "Formula 120 ml" / «Смесь 120 мл» /
    «Fórmula 120 ml», "Pumped 120 ml" / «Сцеженное 120 мл» / «Extraída
    120 ml». No mark that belongs to the end of a line may start one.
  - The Export screen's PDF tile glues its last words, "day by day" /
    «día a día» (`export.format.pdf_desc`). On a 320 pt screen the line has
    108 pt and breaks at the comma: "Every entry," / "day by day".
  - Measured with the app's fonts on 320, 375 and 402 pt screens from Large
    to AX2: the dash started a line 29 / 63 / 19 times in en / ru / es, and
    now never does. No word breaks inside where it did not before, and
    6 / 28 / 2 cases take one line more. A UI test that matches such a line
    takes `.` for the no-break space.
  - The middle dot « · » that joins two parts of a line never starts a line
    either. The space before it is a no-break space and the space after it
    stays plain, in every key and every language: "Since the visit on %@ · %@",
    «С рождения · %@», «Guardado · %@». With a plain space the report's
    period line read «С приёма 2 нояб.» / «· сегодня» on a 320 pt screen at
    AX2. The keys: `report.since_visit_fmt`, `report.since_birth_fmt`,
    `question.asked_at_count_fmt`,
    `export.generated_by_fmt`, `live_activity.title.bf_left` / `_right` /
    `_both`, `live_activity.saved_fmt`, `premium.price_only_fmt` and
    `medication.ended_on_fmt`. The glued run is the word before and the dot,
    so it never has to break inside a word. The report's lists and the
    medication dose line join their parts in code with the same pair of
    spaces (`ReportFormat.listSeparator`, `MedicationFormat.separator`).
  - Finnish and Swedish open a quotation with ” (U+201D), the mark that also
    closes it, and the line may end right after it: «kohdassa ”» /
    «Aiemmin…”». An opening ” after a space takes a zero-width space
    (U+200B) before it and a word joiner (U+2060) after it:
    `Ajat kohdassa \u{200B}”\u{2060}Aiemmin…”`. The word joiner alone is not
    enough. The line may not break before ” either, so the space-mark-word
    run becomes one unit, and the title broke inside the word
    («”Aiemm» / «in…»). The zero-width space gives back the break before the
    quotation. Both characters are invisible and VoiceOver skips them. Other
    languages' opening marks (“ „ «) already stay with their word. Every fi
    and sv value carries the pair, except a mark that opens the value or
    follows «(» (no break before it to give back) and
    `dayplan.how.a11y_rounding_body`, which only VoiceOver reads.
  - In the JSON the no-break space and the word joiner are the raw
    characters U+00A0 and U+2060, not escapes. An editor and a diff show
    them as a plain space or as nothing, so a value is checked with a script
    that prints its code points.
  - A count «5 из 7» / "5 of 7" at the end of a line that wraps stays whole:
    `%1$d\u{00A0}of\u{00A0}%2$d` in `report.days_logged_fmt` and
    `%d\u{00A0}of\u{00A0}7` in `weekly.days_logged_fmt`. These lines wrap on
    a 320 pt screen, and a break inside the count («…entries: 18» / «of 20»)
    leaves 18 at a line's end, where it reads as a number of its own. The run
    is short, so it never has to break inside a word, at AX2 either.
  - Not glued:
    - the PDF page number `report.pdf.page_fmt` ("Page 2 of 3"), which
      never wraps;
    - Home's progress count `progress.of_fmt` («0 из 6»), a short value on
      one line beside the card's title;
    - the medication's count in 24 hours, `medication.count_24h.<category>`
      ("2 of the 4 you set"): the line wraps as a sentence, and a break
      before the second number reads well;
    - a date or a name after an English or Spanish preposition, where
      wrapping is normal;
    - strings that VoiceOver speaks and the screen never shows;
    - a two-word label where the glue only trades the loose letter for a
      break inside the word: «О приложении» (`settings.about`). The Settings
      row holds it on one line at every size but AX1 and AX2 on a 320 pt
      screen. There, glued, it breaks inside «приложении» at AX1, where
      loose it breaks after «О»; at AX2 the word breaks either way.
  - The rule holds in every key and every language, long texts included:
    onboarding facts, info sheets, hints, notifications, the export ranges.
    Besides a number and its unit it glues:
    - a counted word before its number: "day 14", «día 14», «день 14»,
      «percentil 50», "Day %d";
    - a duration as a whole: `duration.h_min` "%1$d h %2$d min";
    - a short Russian preposition before a number, in every key: «до 12
      раз», «от 3 дней», «К 3 месяцам».
  - A Russian ordinal (a number, the end of a range or `%d`, then a hyphen
    and its ending) takes the no-break hyphen U+2011 in place of the
    hyphen: «14‑му», «3–97‑й», «%d‑й». It draws as the hyphen,
    and the line never breaks inside the ordinal. Every ordinal in the
    Russian JSON has it: `dashboard.growth.percentile_fmt`,
    `percentile.below3`, `percentile.above97`, `newborn.flag_not_regained`,
    `newborn.info_body`, `percentile.info_body` and `chart.who_corridor`.
    Like the no-break space, it is the raw character in the JSON, and a diff
    shows it as a hyphen.
    - The word after the ordinal stays loose: «50‑й перцентиль» may
      break at the space, and a break after a whole ordinal reads well.
      Glued, «50‑й перцентиль» would be one run wider than the value
      beside «Перцентиль по весу» on the Home growth row (on a 320 pt screen
      from xL, on a 375 pt one at xxxL), and the line would break inside
      «перцентиль». On the info sheets the glue only adds lines.
    - A one-letter preposition before the ordinal is glued like any other
      («к 14‑му дню»); a longer word before it is not («выше 97‑го»).
    - Measured on 320, 375 and 402 pt screens from Large to AX2, the line
      broke at the ordinal's own hyphen 5 times on the growth info sheets:
      «к 14-» / «му» on the newborn sheet on a 320 pt screen at AX1, 375 pt
      at AX2 and 402 pt at Large, «10–14-» / «му» on the same sheet at AX2
      on 402 pt, and «97-» / «го» on the percentile sheet at AX2 on 402 pt.
      With the no-break hyphen it never does. No line breaks inside a word
      that did not before; at AX2 on a 402 pt screen each of the two sheets
      takes one line more.
    - SF and SF Rounded, the app's and the widget's faces, draw U+2011 with
      the hyphen's own glyph. Helvetica Neue, the PDF's face, draws it as a
      hyphen a little shorter than its plain one (86% of its width in
      Regular, 82% in Bold); Helvetica draws it at the same width.
    - A unit test that compares one of these strings with a literal writes
      `\u{2011}` in it; a UI test matcher takes `.` in its place.
  - Before this rule the ordinal was loose, and a glue around it only moved
    the break inside it: «3–97-» / «й перцентили», which reads worse than a
    break at the space. With the glue and without it the line broke at the
    ordinal's own hyphen in the same places, and loose, the «к» before
    «14-му» ended a line 6 times in 18 cases on the newborn sheet, so it was
    glued.
  - Left to the code: a key whose every use passes through
    `gluingNumbersToUnits` keeps its plain space in the JSON, because the
    code glues each digit to the space after it when it shows the line.
    These are `stats.min_ago` and `stats.h_ago`. A new use of one of them
    outside that function needs the no-break space in the JSON. The plural
    families `premium.cta_trial.*` and `velocity.interval.*` carry the
    no-break space in every value, like every plural family, and read the
    same with the function or without it.
  - Left loose, because glued it would break inside a word: Russian «на 6–8
    кормлений» in `onboarding.fact.infant2`. The fact page's text is 224 pt
    wide on a 320 pt screen. Glued whole, «на 6–8 кормлений» would break
    inside «кормлений» at AX1 and AX2, and «6–8 кормлений» alone at AX2.
  - Check a glued run against its place at AX2 before committing it: a run
    wider than its line breaks inside a word, which is worse than the break
    the glue prevents.

## Changes

Key names below are the ones the app ships today. A key that has since
become a plural family is named by its family (`trend.drop.*`), and a key
renamed when it took a new argument by its new name.

- 2026-10-28 — 1.1.0 Live Activity, Settings switch, widget descriptions
  (`live_activity.*`, `settings.live_activity*`, `widget.description_*`).
- 2026-10-29 — `live_activity.title.bottle` added, `live_activity.stale`
  removed (no stale state in the build), `settings.live_activity_off_in_ios`
  added.
- 2026-11-03 — 1.2.0 no-break spaces around short words next to numbers.
  ru: `nutrition.per_day_fmt`, `nutrition.window_days_fmt`,
  `breakdown.gain_days_fmt`, `breakdown.feeds_fmt`, `breakdown.nappies_fmt`,
  `velocity.interval.*`, `trend.drop.*`, `report.change_since_fmt`,
  `report.empty_*_fmt`. es: `nutrition.per_day_fmt`, `breakdown.feeds_fmt`,
  `breakdown.nappies_fmt`. Text unchanged.
- 2026-11-03 — es: one verb for "add", «agregar». Eleven values that said
  «Añadir» / «añade» now say «Agregar» / «agrega»: `dashboard.growth.empty`,
  `growth.add_weighing`, `newborn.needs_weighing`, `newborn.info_body`,
  `velocity.info_body`, `nutrition.info_body`, `notification.weigh_in_body`,
  `onboarding.showcase.invite`, `question.add`, `medication.add`,
  `medication.empty_body`. No other word changed.
- 2026-11-04 — ru `profile.edit_title` «Редактировать профиль» → «Профиль».
  The old title was 202.4 pt: it shrank to 11 pt on a 402 pt phone, smaller
  than the sheet's captions, and was cut on a 375 pt one. en "Edit Profile"
  (86.4 pt) and es «Editar perfil» (92.7) stay.
- 2026-11-04 — number ranges never split across lines. A word joiner after
  the dash in en/ru/es `diaper.norm.hint` (es: no-break spaces in «de 6 a
  10»), `newborn.info_body` (three ranges), `velocity.expected_fmt`,
  `breakdown.gain_days_fmt`, `breakdown.feeds_fmt`, `percentile.info_body`
  (es: no-break spaces in «15 al 85»), `onboarding.fact.infant2`,
  `onboarding.fact.breast1`, `onboarding.fact.formula1`, `chart.who_corridor`.
  Text unchanged.
- 2026-11-04 — the sheet-title budget is 166 pt on every width (was 96 pt
  on a 375 pt phone). The sheet bars carry glyph buttons instead of the
  words Cancel and Save, so a title has 174 pt even on a 320 pt phone, and
  the list of titles that shrank on 375 pt is empty. The dose sheet's title
  moves into its content. No text changed.
- 2026-11-04 — `diaper.add` added, the VoiceOver name of the Diaper
  screen's +: "Add Diaper", «Добавить подгузник», «Agregar pañal». The
  Feeding, Sleep and Growth + take their sheets' titles, as Events already
  does.
- 2026-11-04 — `diaper.norm.a11y_decrease` and `diaper.norm.a11y_increase`
  added, the VoiceOver names of the diaper goal editor's − and +: "Decrease
  goal" / "Increase goal", «Уменьшить норму» / «Увеличить норму», «Disminuir
  meta» / «Aumentar meta».
- 2026-11-04 — English "a day" and "or more" on the Nutrition card and in
  the feeding breakdown are glued to their number (`nutrition.per_day_fmt`,
  `breakdown.feeds_fmt`, `breakdown.nappies_fmt`), and so are the number and
  unit of `nutrition.window_days_fmt` and `breakdown.gain_days_fmt` in
  English and Spanish ("over 9 days", "119 g/week", «9 días», «119 g/sem»).
  Russian had them already.
- 2026-11-04 — Russian `widget.last_feed` «Последнее кормление» → «С
  кормления», whole in the medium widget's row on the iPhone SE and the
  10.2" iPad. English and Spanish fit as they are.
- 2026-11-04 — A word joiner after the unit's slash in `velocity.expected_fmt`,
  `weekly.gain_fmt` and `breakdown.gain_days_fmt` (en/ru/es), and a no-break
  space between `velocity.expected_fmt`'s range and its unit.
  `velocity.per_week_fmt` keeps the plain slash.
- 2026-11-04 — The rule for the time since the last feed on Home is written
  down: minutes, hours under 48, then whole days through `stats.days_ago_fmt`
  and `duration.days.*`. These words have been in the app since 2026-11-02.
- 2026-11-04 — The days-with-entries line says that the "a day" figures
  above it are averages, on the weekly card and in the doctor report
  (`weekly.days_logged_fmt`, `report.days_logged_fmt`): "Averages over the
  days with entries: 5 of 7" / «Среднее по дням с записями: 5 из 7» /
  «Promedio de los días con registros: 5 de 7». The row labels keep their
  words: with "average" in it, a label no longer fits beside the week's
  delta on a 320 pt screen. The count at the line's end is glued whole
  ("18 of 20"), since the report's line wraps on that screen.
- 2026-11-04 — The weekly card's gain line without a pair of weighings
  names what is missing: no weighing yet (`weekly.gain_needs_two`), one more
  at least 3 days after the first (`weekly.gain_needs_second`), or a weighing
  this week that shows next Monday (`weekly.gain_next_monday`). Russian «Два
  взвешивания… покажут прибавку», «Ещё одно взвешивание… покажет прибавку»,
  «Взвешивание этой недели покажет прибавку в следующий понедельник».
  Spanish «Dos pesajes…», «Un pesaje más…», «El pesaje de esta semana…».
- 2026-11-04 — `settings.notify_weekly_hint` under the weekly summary
  switch: "It arrives on Monday mornings." / «Приходит утром по
  понедельникам.» / «Llega los lunes por la mañana.» Two lines at most on a
  320 pt screen.
- 2026-11-04 — A switch carries a line under its title only where the title
  does not say what it does or when (§ Surface rules, with every switch in
  the app). New `settings.analytics_hint` under Usage Statistics: "We see
  which features are used." / «Мы видим, чем пользуются.» / «Vemos qué
  funciones se usan.» Two lines at most on a 320 pt screen.
- 2026-11-04 — A legend for a glyph is for sight only (§ Surface rules). The
  weekly card's `weekly.legend`, and its hidden line `weekly.hidden` with
  `weekly.undo`: `weekly-and-notifications.md`.
- 2026-11-04 — The no-break rule for numbers covers every key (§ Line breaks
  around numbers). This change touches 30 English, 28 Russian and 31 Spanish
  values and only their space characters:
  `dashboard.growth.percentile_fmt` (en, es), `diaper.norm.hint`,
  `duration.min_sec`, `duration.sec`, `export.range.week` / `month` /
  `three_months`, `feeding.title.formula_ml` / `pumped_ml`,
  `history.free_window.*`, `newborn.day_fmt`, `newborn.flag_loss` (ru),
  `newborn.flag_not_regained` (en, es), `newborn.info_body`,
  `notification.feeding_long_body` / `idle_body` / `measurements_body`, the
  eight `onboarding.fact.*`, `percentile.info_body` (es),
  `percentile.out_of_range`, `trend.drop.*` (en, es), `velocity.info_body`,
  `velocity.needs_two` / `needs_second` / `no_reference`. A UI test that
  matches one of these lines takes `.` where the no-break space now is.
- 2026-11-04 — The four percentile band labels are deleted:
  `percentile.3_15`, `percentile.15_50`, `percentile.50_85`,
  `percentile.85_97`. The growth card states the percentile itself ("61"),
  so no screen, widget or report reads them. Their exception under the range
  rule goes with them. `percentile.below3`, `percentile.above97` and the
  badges stay.
- 2026-11-05 — Russian one-letter prepositions before a word are glued to
  it in the growth and Nutrition texts (§ Line breaks around numbers), so
  the Nutrition rows and the Home gain row no longer end a line on «· в».
  26 no-break spaces, nothing else changed: `velocity.within`,
  `velocity.needs_two`, `velocity.first_weeks`, `velocity.info_title`,
  `velocity.info_body`, `nutrition.status_within`, `nutrition.need_weighing`,
  `nutrition.need_weighing_detail`, `nutrition.info_title`,
  `nutrition.info_body`.
- 2026-11-05 — Every Russian text now glues a one-letter preposition (в, к,
  с, у, о) or conjunction (и, а) to the next word (§ Line breaks around
  numbers): 154 no-break spaces in 105 keys, nothing else changed. They are
  in the Home cards, the empty states, onboarding and its facts, the
  notifications, the weekly summary, Premium, Settings, the export, the
  widget and the Live Activity, the doctor report, the visit questions and
  the growth sheets. In `velocity.*` and `nutrition.*` only «и» and «а» were
  still loose. Left plain: the VoiceOver-only `medication.a11y_hint`,
  `premium.locked_a11y` and `report.a11y_hint`, and `settings.about`. At
  the default size no line breaks inside a word that did not before. A UI
  test that matches one of these lines takes `.` where the no-break space
  now is. The ordinal rule now says the one-letter preposition before an
  ordinal is glued («к 14-му дню»).
- 2026-11-05 — Every Russian ordinal takes the no-break hyphen U+2011 in
  place of its hyphen (§ Line breaks around numbers), so a line no longer
  ends on «14-» with «му» on the next: 11 hyphens in
  `dashboard.growth.percentile_fmt`, `percentile.below3`,
  `percentile.above97`, `newborn.flag_not_regained`, `newborn.info_body`
  (2), `percentile.info_body` (4) and `chart.who_corridor`, nothing else
  changed. The word after the ordinal stays loose. A test that compares
  `percentile.below3` or `percentile.above97` with «< 3-й» or «> 97-го»
  takes the new hyphen.
- 2026-11-05 — A breast feed is "Breast / Грудь / Pecho", the report's word,
  wherever the app names it by type (`feeding.type.breast`,
  `feeding.title.breast`), in place of BF / ГВ / LM. The history titles read
  "Left breast / Right breast / Both breasts", «Левая грудь / Правая грудь /
  Обе груди», «Pecho izquierdo / Pecho derecho / Ambos pechos». en
  `feeding.title.pumped` is "Pumped milk", one name with the type "Pumped".
  `export.summary.total_time` names what it counts: "Total feeding time" /
  «Общее время кормлений» / «Tiempo total de tomas». New
  `progress.of_fmt` and `progress.of_unit_fmt` for Home's progress counts
  (§ Counts on Home and the stat tiles). The Russian stat labels
  `stat.feedings`, `stat.sleep_episodes`, `stat.measurements`,
  `stat.diapers`, `stat.wet` and `stat.dirty` are in the nominative.
- 2026-11-05 — English tile and card labels take sentence case:
  `stat.sleep_episodes` "Sleep episodes", `stat.daily_norm` "Daily goal".
  The goal editor's heading `diaper.norm.label` stays "Daily Goal", as
  every heading (§ Counts on Home and the stat tiles). Russian and Spanish
  labels were already in sentence case.
- 2026-11-05 — "Report" / «отчёт» / «informe» names the pediatrician's PDF
  only (§ Terms). `export.format.pdf_desc` "Every entry, day by day" / «Все
  записи по дням» / «Cada registro, día a día» and `export.pdf.subtitle`
  "All entries" / «Все записи» / «Todos los registros». New
  `export.file_fmt`, the Export PDF's file name in the form of
  `report.pdf.file_fmt` (name, then date); `export.pdf_doctor_hint_fmt`, the
  line under the format tiles that names the way to the report; and
  `report.pdf.chart_title` · `report.pdf.chart_curves`, the heading of the
  report's weight-for-age section, with no list of percentile numbers.
- 2026-11-06 — The unit words `unit.pcs`, `unit.times` and `unit.hours`,
  `duration.min_sec` and `report.type_breast` are deleted: nothing reads
  them. The report counts a breast feed by `feeding.type.breast`, and every
  duration from a minute comes from one writer, in hours and minutes. The
  export's feeds-a-day tile is "Feeds a day" / «Кормления в день» / «Tomas
  al día» (`export.summary.avg`), with the bare figure for its value
  (§ Counts on Home and the stat tiles).
- 2026-11-06 — A spaced dash never starts a line (§ Line breaks around
  numbers): a no-break space before every em dash that has a space before
  it, in 32 en, 45 ru and 18 es values, with nothing else changed in them.
  They are the onboarding pages and facts, the info sheets and their
  sources (`source.*`), the growth, Nutrition and trend texts, the birth
  weight hint and the widget's name (`widget.name_medium`); in Russian also
  two notifications, the weekly card's gain line, the history unlock line
  and the growth card's empty state. The event row's feed titles
  `feeding.title.formula_ml` and `feeding.title.pumped_ml` drop the dash:
  "Formula 120 ml", «Сцеженное 120 мл». `export.format.pdf_desc` glues "day
  by day" / «día a día». The export's count tiles take the app's tile labels
  (§ Counts on Home and the stat tiles).
- 2026-11-06 — Home's sleep card has its own line, today's sleep against
  the target in hours and minutes on both sides: "2 h 55 min of 14 h" /
  «2 ч 55 мин из 14 ч» / «2 h 55 min de 14 h» (`progress.of_duration_fmt`,
  new). Whole hours read 2 h 55 min as "2 of 14 h". `progress.of_fmt` and
  `progress.of_unit_fmt` keep their values (§ Counts on Home and the stat
  tiles).
- 2026-11-07 — The middle dot « · » never starts a line (§ Line breaks
  around numbers): a no-break space before it in 10 keys of each language,
  the report's period line and questions line, the export's footer, the
  Lock Screen's breastfeeding titles and saved line and the paywall's price
  line, with nothing else changed in them.
- 2026-11-11 — A count is a plural family, and the code glues no number to
  a word (§ Line breaks around numbers). The days since the last feed come
  from `duration.days.*` inside `stats.days_ago_fmt`; the trial button is
  `premium.cta_trial.*`, the gain interval `velocity.interval.*`, the
  history window `history.free_window.*` and the weight drop `trend.drop.*`.
  A format with two or more arguments numbers them (`%1$d`, `%2$@`), and a
  format that took a new argument has a new name: `nutrition.window_days_fmt`,
  `breakdown.gain_days_fmt`. The paywall's price per period breaks before
  the slash, not after it: "$6.99 /\u{00A0}month" in
  `premium.price_per_month_fmt`, `_year_fmt` and `_week_fmt`, en/ru/es.
  Only the space characters of these three keys changed.
- 2026-11-12 — The weekly gain unit is short in the languages whose word for
  "week" is long: Spanish «g/sem», German «g/Wo.», French «g/sem». It is the
  same in all four keys that carry it (`velocity.per_week_fmt`,
  `velocity.expected_fmt`, `weekly.gain_fmt`, `breakdown.gain_days_fmt`). On
  Home the number, its unit and the « · » are one unbreakable run beside
  «Prise de poids». With «g/semaine», the row did not fit beside at 320 pt
  from XL up. The paywall's price per week keeps the word («/ semaine»).
- 2026-11-12 — One form across the 15 languages:
  - The paywall's price per period follows one rule in every file (space,
    slash, no-break space). German moved from «pro Monat» to
    «/\u{00A0}Monat». Danish keeps «pr.\u{00A0}måned», Japanese, Korean and
    Traditional Chinese keep the period first.
  - The unit templates (`unit.kg_fmt`, `unit.g_fmt`, `unit.cm_fmt`,
    `unit.ml_fmt`) carry a no-break space between the number and the unit
    in every language that spaces them; English, Russian and Spanish had a
    plain space. Korean writes the unit right after the number («%@kg»).
    Traditional Chinese «毫升» takes word joiners, so it stays with its
    number.
  - Danish and Finnish percentile channels in `trend.drop.*` take a no-break
    space after the number, and Brazilian Portuguese
    `history.free_window.one` after «%d».
  - Japanese and Korean write a digit for counts and durations wherever
    the digit is the plain form: ja «4週間», «3回», «1日以上», «生後3週間»;
    ko «4주», «첫 3주». A number word stays where it is the plain form: ko
    «한 번», «두 가지», «세 번»; ja «一日» in a rate, «一度», «二つ». Number
    and counter stay whole (U+2060, or a no-break space between Korean
    words).
- 2026-11-12 — Fixes in the source strings every translation copies:
  - es height is «Talla» in all 8 strings that said «Altura» (Terms).
  - es stool keeps its two registers on purpose (Terms).
  - ru `premium.locked_a11y` writes "Premium" in Latin, like the rest of ru.
  - "Show all" (`report.show_all_fmt`) carries its count in brackets in
    all 15 languages: "Show all (12)", «Ver todos (12)», «Alle anzeigen
    (12)», «전체 보기 (12)», «顯示全部（12）» with the full-width brackets
    of Traditional Chinese. Russian, both Portuguese, French and Japanese
    already did.
  - Deleted from all 15 languages, because nothing reads them:
    `form.weight_placeholder`, `form.height_placeholder` and
    `form.head_placeholder` (each taught a decimal point, wrong where the
    decimal mark is a comma), and `question.asked_at_fmt`.
- 2026-11-20 — 1.4.0, en and ru: tracking is free.
  - The last onboarding screen says so: `onboarding.widget.free_title`,
    `.free_label`, `.free_list`, `.premium_label`, `.premium_list`.
  - The Premium offer card on Home (`offer.*`) and the locked weekly chart
    (`premium.teaser_weekly_*`, `premium.weekly_reason`,
    `premium.opens_a11y_hint`).
  - The paywall: the headline says what Premium adds; f3 and f5 are
    reworded; the new f6 names the growth figures; the events row leaves
    the list, because events are free.
  - `notification.measurements_body` (day 3) drops "3 days", which the offer
    says on the same day.
  - New rules above: Paywall list, The Premium offer, Locked weekly chart.
    The free / Premium reference: `free-premium.md`.
- 2026-11-20 — 1.4.0 in the other 13 languages (es, uk, de, fr, ja, ko,
  zh-Hant, pt-BR, pt-PT, sv, nb, da, fi), with the same keys and changes as
  en and ru.
  - Where a language's `section.weekly_chart` title is not a plain word for
    "charts", the sentences that name the weekly charts take that title
    (de «Wochenverlauf», sv «Veckoutveckling», nb, da, fi, uk, fr, ja
    週ごとの推移, ko 주간 추이, zh-Hant 每週變化): a second word for the
    same screen would read as a second feature. es and pt write «gráficos
    semanales / semanais», as en writes "weekly charts".
  - fi names the doctor «lastenlääkärille» in every sentence, the paywall's
    f3 row included. The short «Lääkärille» stays only in the More row and
    `report.title`, where the room is 219 pt.
  - ja and zh-Hant write the paywall's f3 as «…：PDF、CSV» with a
    full-width colon, as the events row and the old f3 did, because CJK text
    takes no space next to Latin. ko keeps its no-break space and dash, as
    its events row did.
  - ko joins a digit to 일 / 주 with U+2060, as in the rest of the file.
  - The free side names no unlimited or forever history in any language.
    «Unlimited history» stays only in the paywall's f1, which is a Premium
    row.
- 2026-11-20 — Onboarding keys nothing reads in 1.4.0 are deleted from all 15
  languages: the loader's title and steps, the old last page, the widgets
  page's old title and subtitle (the page now reads
  `onboarding.widget.free_*` and `premium_*`), the old welcome subtitle
  (unread since the onboarding redesign) and the paywall's events row.
  Their ru and uk lines leave `brand-declined.txt`.
- 2026-11-22 — Ukrainian `widget.last_feed` «Останнє годування» (97.6 pt) →
  «Від годування» (71.1 pt), whole in the widget's row title in the
  onboarding sample at 320 pt (about 82 pt), on the iPhone SE (107.5 pt)
  and the 10.2" iPad (99.5 pt). The other 14 languages fit as they are.
- 2026-11-25 — New key `dashboard.events.open` ("Open events"): the
  VoiceOver action on Home's Events header. In every language it is the
  pair of `dashboard.growth.open` (the same verb form) with that
  language's `nav.events` word: ru «Открыть раздел событий», uk
  «Відкрити розділ «Події»», fr «Voir les événements», zh-Hant «查看事件».
  Not drawn, so no width limit.
- 2026-12-01 — The day plan, in en and ru. Its word rules, terms, formats and
  glyph-button names, and the 1.4.0 texts with a new key, are in
  `day-plan.md`. The table of switches above has its switches. New rows in
  the glossary: "Undo" in § 3.2; "Fell asleep", "bedtime", "time awake",
  "sleep schedule" and "day plan" in § 5.
- 2026-12-03 — The fi and sv opening ” keeps to its word in
  `sleeplog.earlier_times` and `sleeplog.earlier_times_footer` (§ Line
  breaks around numbers). Measured from 13 to 48 pt in rooms of 100 to
  420 pt, the mark ended a line in 3323–7107 layouts per text and now
  never does. No line breaks inside a word. The title holds on 440 and
  320 pt screens at Large and AX2. The same glue is in the other day-plan
  texts with an opening ” after a space: fi and sv
  `planhint.nap_count_body`, `planhint.hidden_footer_off`,
  `dayplan.how.day_sleep_body`, `dayplan.how.rounding_body`, and fi
  `schedule.naps_back_to_auto` (sv «Tillbaka till Auto» has no quotation
  marks). There, too, the mark ended a line in 1934–11487 layouts per text
  and now never does. Left as they are:
  - `dayplan.how.a11y_rounding_body`, which only VoiceOver reads;
  - `dayplan.how.naps_body`, which opens with the mark;
  - the older fi/sv texts with the same pattern (velocity.*,
    `notification.sleep_active_body`, `report.no_visit_hint`, onboarding.*,
    `form.birth_weight_hint`, `nutrition.info_body`).
- 2026-12-03 — `sleeplog.ago.*` ("5 min ago"), the label that opens its
  row in the sleep log sheet and in the earlier-times list, starts with a
  capital in es, de, da, nb, fr and pt-BR, as it does in pt-PT: «Hace»,
  «Vor», «For», «Il y a», «Há». fr and pt-BR capitalise `.many` too.
- 2026-12-11 — The copy notes of checks 19–22, in every language:
  - `offer.stat.sleep_fmt` says total sleep ("Total sleep: %@",
    «Всего сна: %@»): the offer card shows the sum over its window, and
    "Sleep: %@" did not say so.
  - The ellipsis is the one character … in `status.feeding_active`,
    `status.sleeping_now`, `premium.loading`, `export.generating` and es
    `onboarding.fact.title`.
  - "Auto" is quoted in `planhint.nap_count_body` and
    `schedule.naps_back_to_auto` in every language; en
    `notification.sleep_active_body` takes curly marks around “Woke Up”.
  - ru: «пока малышу нет 12 месяцев» in place of «до 12 месяцев» in
    `onboarding.plan.promise_note`, `onboarding.plan.notify_b1` and
    `dayplan.how.feeding_body`, so the limit reads as the baby's age.
  - ko `settings.reminders` «알림 설정»; ja `onboarding.growth_hint` ends
    with 。; pt-BR `onboarding.notify.later` «Agora não».
  - fi/sv: the older texts with an opening ” after a space take the
    U+200B / U+2060 pair.
  - `newage.same_title` removed: the app never shows it.
- 2026-12-11 — 1.6, first wave (en, ru; the other languages follow):
  - Paywall list: f7 (the fitted plan and tomorrow's plan) replaces f1
    (history); f5 names sleep trends and Day Rhythm; the headline is kept.
  - New rules above: Locked Premium part, Lapse notice, Day Rhythm; the
    "Fit to Your Baby" switch in the switch table.
  - "How the Plan Works": "The plan uses what is usual at each age" in
    place of "A table shows…", and "Where these values come from", because
    the sheet shows no table. "fits it to your day" → "adjusts it to your
    day" (ru «подбирает»), so "fit" keeps one sense on the plan's screens.
    ru: the naps, day sleep and records steps in shorter sentences, with
    the same facts.
  - Onboarding facts: a caption under the figure says what it counts, in
    all 15 languages (`onboarding.fact.*_caption`). The three facts whose
    figure is one end of a range lose the figure.
  - VoiceOver says "Course ended" / "Course resumed" after the two course
    buttons, in all 15 languages.
