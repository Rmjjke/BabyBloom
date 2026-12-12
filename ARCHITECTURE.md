# Architecture

How this app is built and why it is built that way. The folder tree lives in
[README.md](README.md); this file covers the mechanisms you cannot infer from
it. Decisions and their reasons are in [DECISIONS.md](DECISIONS.md);
notification scheduling has its own reference in
[NOTIFICATIONS.md](NOTIFICATIONS.md).

Keep this file true. If a change here makes a paragraph below wrong, the
change is not finished until the paragraph is fixed.

---

## The product in one breath

A newborn tracker for the first two years: feeding, sleep, diapers, growth,
and a small set of events. Parents log a few taps a day; the app answers the
question underneath the logging — *is my baby all right?* — from the WHO
growth standards, and reminds them when a feed or a nap is due.

It ships as one app under three names, one per language: **Bitty** (en),
**Ночка** (ru), **Nenita** (es). Not three products — one binary whose brand
token is localized like any other string.

## Three targets, one store

| Target | What it is |
|---|---|
| `BabyBloom` | The app. iOS 17+, universal (iPhone + iPad). |
| `BabyBloomWidget` | WidgetKit extension: the home-screen widgets and the timers' Live Activity views. Reads the same store, writes nothing — the Live Activity's Stop button and the widget's Start feeding button run in the app's process. |
| `BabyBloomTests` | XCTest bundle. Also compiles parts of the app source directly. |

The three meet at the App Group `group.com.nenita.app`, which is where the
SwiftData store physically lives. That single fact explains most of the
structure below.

## Domain model

Nine `@Model` types in `BabyBloom/Core/Models/`: `Baby`, `FeedingEntry`,
`SleepEntry`, `DiaperEntry`, `GrowthEntry`, `CustomEvent`, the 1.2.0 pair
`DoctorVisit` / `DoctorQuestion` (`DoctorVisit.swift`) and the 1.3.0
`Medicine` (`Medicine.swift`). They are listed ONCE,
in `AppSchema.models`, and every container — app, widget, tests — opens the
store through `AppSchema.schema`; `AppSchemaTests` pins the list.

**A persisted enum is closed.** Enum properties (`CustomEvent.type`,
`FeedingEntry.side`, …) are stored as their raw value. A build that reads a
value it does not know — one written by a newer version, as CloudKit would
deliver it with sync on — crashes in SwiftData's decoder, on every launch.
A new kind of record is therefore a new model or a new optional attribute,
never a new case; `FrozenPersistedEnumTests` fails on a new case with that
explanation (DECISIONS 2026-11-01).

**Every stored property has a default value and every relationship is
optional.** That is not style — it is what CloudKit requires of a mirrored
SwiftData schema. The store is local only today (§ Persistence); the rule is
kept so that sync can return without a model migration. With sync on, a new
non-optional property without a default compiles and then fails at container
creation, at launch, in `fatalError`; `AppSchemaTests` pins the rule.

**The sleep schedule sits on `Baby`** as five optional fields:
`sleepWakeMinutes` and `sleepBedtimeMinutes` (minutes from local midnight),
`sleepNapCountManual` (nil is Auto), `sleepHintsOn` and
`sleepFixedNapTimes` (the parent's nap times: two slots per nap, start then
end, -1 for a time the plan fills, nil with none fixed; a slot that is not
a minute of the day reads as free). Nil means "the age's
default": `Baby.sleepSchedule` calls `SleepSchedule.resolve`
(`Core/SleepSchedule/`), which fills each unset field from the corrected age
(the usual-sleep table's default wake and bedtime for the month, the
36-month row past the table) and says which values the parent set. Beside a
time the parent set, the other time's default moves by the least that keeps
the pair inside `SleepScheduleLimits`; it is still a default. A stored count
of 0 at an age without "No naps" reads as Auto. Readers take them from
`resolve` only, through `SleepScheduleDefaultsSource`. A store written before
the fields opens with them nil, with no migration step
(`SleepScheduleModelTests` writes such a store through Core Data and opens
it). What belongs to a phone rather than to the baby (the plan reminders'
switches and lead times, up to five own reminders, the "Earlier…" times, the
day balance switch, dismissed hints) is not in the store:
`SleepPlanDeviceSettings` keeps it in the App Group defaults under the
`bb.sleepPlan.` prefix, so a store shared between two parents never carries
one phone's reminders to the other.

**A night is read, not stored.** `Core/SleepDay/` (compiled into the app and
the widget) turns sleep records into sleep days, with the time from
`AppClock`. The readers that count sleep read it
(below); the Sleep tab still lists records. `SleepDays.split` walks the pieces in start order
and joins night-typed pieces into one `SleepNight`, filed on the date of its
morning: a night begun before noon is its own date's, one begun from noon on
the next date's. A waking before the morning edge (the earlier of 06:00 and
the schedule's wake time) stays inside the night whatever its length; after
the edge a piece joins only when the gap before it is under
`SleepJoinRule.joinGap` (half the age's shortest wake window, never under 25
nor over 90 minutes) and it starts no later than the later of 07:00 and the
wake time, and never after 09:30. A nap-typed piece never joins and ends the
night it falls in, and so does a finished night-typed piece begun from noon
on and ended before 17:00 (`readsAsAfternoonNap`: it reads as a nap, the
record keeps its type; a running one stays a night piece); a night piece after it, still before the edge, opens a
second night of the same morning, and `SleepDay.night` is the one with the
most sleep. A night-typed piece at or after the edge that joins nothing,
before noon, reads as a nap. Time asleep is the union of the pieces; wakings
are the gaps between them, and a record with no length counts for neither.
`SleepDays.make` gives one `SleepDay` per date: its nights, its naps (filed
on their start's date) and `carryOverReads` (a finished night filed on the
date, a night filed on the next date, at least half the expected naps
logged), the test the plan's carry-over reads yesterday by; it is not the
full day below. The records stay as logged; nothing is written or migrated. The age's
shortest window comes from `SleepWakeWindowsSource.current` (the usual-sleep
table's shortest window for the month, the 36-month row held past it) and the wake time from `Baby.sleepSchedule`, together as
`Baby.sleepJoinRule`. That rule carries `byDate` (`Baby.sleepTerms`): each
night is joined by the rule of its own date's corrected age, so a past night
reads as it did on its day and not by today's age; a rule built by hand (and
the day plan's own) has none and joins every night alike. A reader by sleep day fetches from `SleepDays.lookBack`
(36 h) before its first midnight, so the first day has its night.

The full day (`SleepFullDay`, `SleepFullDay.swift`) is the one definition
the history readers count. Day D is full when it has D's morning wake and
D's evening night start (a night filed on D + 1), no stretch awake between
them, the first and the last included, is longer than the age's window cap
plus 90 minutes, and it has at least the plan's naps minus one (naps that
touch or overlap count as one). Today is never full, at any hour. Each
date is read by `SleepBabyTerms.terms(on:)`: the corrected age at the date's
midnight gives its join rule, its plan's naps (the parent's count when set,
else the table's, through `SleepBasePlan`) and its cap (the 36-month row past
the table). `SleepHistory.window` gives the full days among the seven dates
before today, oldest first, reading `AppClock.now` unless a caller passes
its own clock; `SleepHistory.fetchStart` is where its fetch begins. A day
with a wake and a night start carries its shape (`SleepDayShape`) and its
night start, which the fitted plan and Day rhythm read; each date's terms
carry its schedule bedtime. Nothing derived is stored.

**Day rhythm** (`Core/SleepDay/DayRhythm.swift`, pure). It reads the full
days into `DayRhythm.Day`:
- the night (the nights filed on the date, floored to the minute);
- the day sleep and the nap count (from the shape);
- the total (night plus day sleep);
- the bedtime offset (the night start's clock minutes from the date's
  midnight, so 00:30 reads 24:30, less that date's schedule bedtime).
- time awake (the sum of the day's wake windows, from the morning wake to
  the night start: naps out, night wakings not in it).

A date's reference days are the full days among the 14 dates before it, the
latest 7. Under 3 gives no figure; a date that is not full, today included,
gives none either. The figure works like this:
- for each of night, day sleep and total, a corridor: the reference days'
  median ± 1.5 × their median absolute deviation (unscaled), the half-width
  held to 20–75 min;
- points by the minutes outside the corridor: 100 inside, falling linearly
  to 60 at an hour and to 20 at two hours, then 20;
- the figure is 0.45 night + 0.30 day + 0.25 total, halves up;
- the bands are close (80 and up), a little different (60 and up) and
  noticeably different.

Readings that hang on today:
- the count of full days today still needs (3 less its reference days);
- the chronic note: the 3 dates ending yesterday, all full, each under, or
  each over, its own corrected age's range, checked for the night, then the
  total, then the day sleep;
- the pattern cards, from the last 7 full days among the 14 dates before
  today, against yesterday's row:
  - naps, when the mean is half a nap or more past the band;
  - day sleep, when the mean is under or over the row's usual day-sleep
    range (an edge itself is usual);
  - bedtime, when the median offset is 20 min or more either way.

The chronic note and the cards carry the stem of their copy keys.
`DayRhythm.read(in:baby:from:through:now:calendar:)` fetches once from
`fetchStart` and calls the pure reading. The feed, trends and the screen
take every figure from here.

**The days feed** (`Core/SleepDay/SleepDayFeed.swift`, app only: it reads
`HistoryWindow`, which the widget does not compile, so `project.yml` leaves the
file out of the widget's sources). Rhythm's Days lists today back to the date
of the first record: 15 dates unless Premium is known to be on, 120 with it.
`SleepDayFeed.read(in:baby:access:now:calendar:)` fetches the first record and
the records from `fetchStart`, then reads the whole window once: one
`SleepFullDay.days`, and a full date's figure is `DayRhythm.Day.total`, the
number Day rhythm and Trends read. A date that is not full, and today, show a
dash; their VoiceOver value says what is logged instead. Each date's strip is
its own clock 00–24: a night that crosses midnight is cut there and drawn on
both dates, and pieces are fractions of the date's real length, so a
daylight-saving date of 23 or 25 hours keeps its clock; its 06, 12 and 18 ticks
move with it (`Row.ticks`). A piece no date files
(tonight's night, filed on tomorrow) draws by its type. Nothing is stored:
`SleepDayFeedTests` holds 120 and 365 dates of records inside 250 ms. The end
of the list follows `SubscriptionManager.rhythmPremium`: false with records
older than the window, the history lock (`BBLockedHistoryFooter`); true, the
end line; nil, nothing (the free window's dates, nothing locked). A row's
"Today" and "Yesterday" are the medication schedule's day words
(`medication.day_today`, `medication.day_yesterday`), reused so two screens
never name the same day differently; any other date is its weekday and day in
the app's language. On a column of 400 pt or more, below AX1, a row is one
line; its date and figure columns are at least 120 and 104 pt and grow to the
language's longest date and figure, measured, so neither is cut, and the row
takes the phone form before its strip would fall under 200 pt. A phone row
whose date and figure do not fit one line puts the figure under the date.
The screen (`Features/Rhythm/RhythmView`) re-reads on a
save, a remote store change, foregrounding, a significant time change
(midnight, a new time zone) and an entitlement answer. Its part
picker (`BBPartPicker`, DesignSystem) takes segments when the widest word fits
one segment less 8 pt and a menu otherwise, measured, never by language; the
screen draws it only once it has two parts.

**Sleep trends** (`Core/SleepDay/SleepTrends.swift`, pure; the views
`Features/Rhythm/RhythmTrendsView` and `DesignSystem/Components/BBTrendChart`).
One history of `DayRhythm.Day` from the earliest first date of the four periods
through yesterday (one fetch, one `SleepFullDay.days`) is cut in memory into the
period's points: Week, 7 dates ending yesterday; Month, 30 dates; 6 Months, 26
Monday weeks ending with yesterday's week; Year, 12 calendar months ending with
this one. Today is never in it. Five metrics read the same `Day`: total, night,
day sleep, naps, time awake. A date that is not full is a gap, never 0; a week
shows a value from 3 full days, a month from 10, a period at all from 3
(`SleepTrends.minFullDaysPer…`), else the "not enough full days yet" card. The
card's figure is the mean over every full day of the period, including those of
a week or month under its threshold. The band is the usual range of the
corrected age each point reads: a date its own, a week or month its middle date,
held to yesterday. Time awake's usual range is 24 h less the total-sleep range of
the same row, its lower edge never under 0: a day inside the total band with no
night waking is inside the awake band too. The period is kept in `UserDefaults` (`rhythm.trends.period`, default Month).
Free parents see a locked card in Trends' place (paywall source `locked_card`);
an unknown entitlement draws nothing under the picker. The chart splits the line
at every gap, draws the band as a step area under the points, and carries an
`AXChartDescriptor` with the baby's series and the usual range's.
`SleepDay+PeriodSummary.swift` (app only) fills
`PeriodSummary.Input.sleepsOnDays`: each piece whole, filed on its sleep
day's date, so totals stay time asleep and the longest sleep stays the
longest stretch. A period that starts after its first midnight cuts the
sleep before its start, and a caller may leave running sleep out; the night
is still joined from every piece. `SleepDayTests` pins the rules.

**The Day rhythm screen** (`Features/Rhythm/DayRhythmContent`,
`RhythmDayRhythmView`, `DayRhythmReviewSheet`; the cell and swatch in
`DesignSystem/Components/BBRhythmDayCell`). One `DayRhythm.read` covers every
month shown, from the first of the oldest through today. The months run from
the first record's month, never before the month holding today − 119 (the
Premium window), through this one; with no record, this month only. The grid
uses the app's calendar (`SupportedLanguage.gregorian`: Monday first in every
language). A cell carries its band's fill and mark (close, a little different,
noticeably different) or is plain (not full, too few reference days); today is
outlined and later dates stay empty. Only a date with a figure is a button. It
opens the day review, whose band, figure and rows (night, day, total against the
baby's own range) are the engine's `Figure` unchanged
(`DayRhythmContent.review`); the figure stands nowhere else. From AX1 the grid
becomes a list of the month's dates, newest first, each with its words. The
count of full days still to log is `daysToGo + 1`: the missing reference days
plus the date that gets the figure. It fills the not-enough card (shown while no
date has a figure) and the line under the key (shown while the calendar stands
and `daysToGo` is above 0). The chronic note (no close, nothing stored) stands
on top, the pattern cards under "Last 7 days". A free parent sees the locked
card (paywall source `locked_card`); an unknown entitlement draws nothing. The
part reads when it is shown and on the screen's refresh triggers.

**Every reader of sleep counts by the same reading.** `SleepDayReading`
(`SleepDayReading+PeriodSummary.swift`, app only) is the pieces, the join
rule and `now`; it builds the adapter's input with running sleep left out and
every piece held at `now` (one begun later dropped, one ending later cut).
Home's today (`total(day:)`), the weekly summary and its chart, the doctor
report (`Input.sleepRule`), the PDF Summary card (`sleepSummary`; a night of
several pieces is one sleep), the offer cards' sleep figures and the Sleep
tab's Today tiles and weekly bars (`SleepTabCounts`; its episodes are the
day's records, `pieceCount(day:)`, so a night with one waking is two) all
take an optional reading, so a day's total cannot differ between them. The
Sleep tab's History list stays records by start time. The store
bridges fill it from the baby's join rule (`SleepDayReading.current`); with
no baby a reader gets none and counts each record on the day it starts. The report's longest sleep
is the longest piece, dated by the sleep day it is filed on
(`PeriodSummary.longestSleepDay`; without a reading, its start's day), the
CSV stays one row a record, the offer cards' bars count records, and the Live Activity reads the running record. The widget
shows a finished night as its whole time asleep (`SleepDays.lastSleep`,
built into both targets) from 36 h of sleep it fetches.
Home's sleep target with a baby is the table's usual night plus usual
day (`SleepUsualTable.dailyTargetMinutes`; the night alone with "No naps").
`SleepDayReadersTests` reads one seeded week through every reader.

**The base plan of a day is computed from the age and the schedule.**
`Core/SleepPlan/` (app and widget; no store, no UI, no clock of its own)
holds the usual-sleep table and two pure functions. `SleepUsualTable` is
`teamdocs/content/sleep-usual-table.md` typed in Swift: the anchor months
(0–4, 6, 9, 12, 18, 24, 36) and the nap steps by whole months.
`SleepUsualTable.row(month:)` gives a `SleepUsualRow` for every month 0–36,
a month between anchors on the straight line between them (the default wake
and bedtime rounded to 15 minutes, the rest to 5, halves up; the short nap
and the sane lengths keep the anchor before), and nil past 36.
`SleepPlanTests` parses the content file and fails on any number that
differs, so a table change is made in both places. `SleepBasePlan.make`
lays out wake → window → nap → … → window → bedtime in minutes from
midnight. "Auto" takes the count from the age's band whose day fits, the
one whose average window on the usual day sleep is nearest the usual
window; it never returns 0, and inside the schedule limits a later bedtime
never gives fewer naps. The
day sleep is what usual windows leave of the day, kept inside the age's day
range and between n short and n longest naps. The windows grow toward
bedtime by at most the gap between the usual and the longest usual window,
never under the shortest nor over the cap on a day that fits (a day that
does not keeps its windows past them). The naps share the day sleep by
weight — the one nearest 13:00 1.5, the last of three or more 0.6 (a bridge
to bedtime), the rest 1.0 — each inside the short and the longest nap.
Minutes are whole through `SleepBasePlan.apportion`: each share is rounded
down and the leftover minutes go to the latest shares, so a limit in whole
minutes holds and a growing run keeps growing. A parent's count is laid out
as given, with `napCountFits` false when its day cannot fit. A count of 0
("No naps", offered from 12 months), a baby past the table and a bedtime
not after the wake time all give the same night-only plan.
`SleepScheduleFit.check` asks whether the schedule can fit any count of the
band (no check at all for a night-only plan, a parent's "No naps"
included: the schedule's limits are all that applies there): nil, or a `SleepScheduleMisfit` with the day the plan needs (the
nearest end of a fitting count's day range), the day the schedule has, the
difference, the direction (the day too short or too long) and the bedtime
that fixes it, rounded to 5 minutes toward fitting; that bedtime is nil
when it is past 23:30 or leaves a night outside 7–14 h
(`SleepScheduleLimits`; the fix keeps the parent's wake). Where the wake is
the age's default, the fix counts from that default, not from where an early
bedtime had moved it: the wake goes back once the bedtime is later, so a
bedtime counted from the moved wake would not fit. So that bedtime can be
further away than the difference. `SleepBasePlan.Slot.interval(on:calendar:)` places a
slot on a calendar day by clock time, so a daylight-saving day keeps the
plan's times. The night join (`TableSleepWakeWindows`) and the schedule
defaults (`TableSleepScheduleDefaults`) read the same rows.

**Today's plan follows the naps and the morning as they happen.**
`SleepDayPlan.make(row:schedule:facts:now:)` (same module, pure, `now` in
minutes from the facts' midnight) takes `SleepDayFacts` — the real wake,
the day's naps in order (the last may run), the "Put down now" moment — and
returns every window and nap of the day, bedtime, the overdue minutes, how
far a running nap is past its plan, "seems not logged" and the changes
against the morning (short nap, long nap, nap added or removed, bedtime
earlier) for the hints. The morning plan is the base plan from the real
wake with the schedule's bedtime; a shorter day drops naps from the end,
so the last window keeps the shortest, and a longer day gains one; the
same limits as below then hold before the first nap. Each
finished nap is shown as logged and the window before it as lived; only
what follows is re-planned (`Replan`). A nap at 90 % of its plan or short
by 10 minutes or fewer is done as planned: the next window takes the
few minutes and every later nap keeps its time; one under the
age's short nap fixes the next window at 70 % of its plan (never over the
shortest) and gives the missed sleep to the next nap; after a short last
nap that window applies only to a bridge nap the re-plan adds. The re-plan aims the
naps still to come at the day sleep left, the windows taking the rest by
one even shift inside the shortest and the cap. Too little time shrinks the
naps toward the short nap and then drops the last nap; a window over the
cap moves bedtime earlier, at most 60 minutes and never before 17:00, and
then adds a bridge nap of the short-nap length (outside the day's sleep
target) when the windows around it fit at the shortest.
Where neither fits (a short nap on a one-nap day) bedtime stays at that
limit and the last window stays over the cap. A nap begun late is cut to
fit: its planned length leaves the shortest window before the day's latest
bedtime (the schedule's, less the carry-over), but is at least the short nap,
or its own plan when that is shorter. The cut length is the plan's from its
start on, so the card, the wake-up reminder and the questions at the stop all
use it. A running nap still expected to end as planned keeps the later times
as a finished one does; on the first day the usual window also counts from
its expected end. Only the early-bedtime rules wait, since they read
finished sleep, so bedtime can move earlier when the nap ends. Bedtime is
never later than the schedule's, or than the day's latest one while a nap
runs, with one exception: a nap that cannot end by the latest bedtime even at
that least length, or has run past it, puts bedtime at its expected end, or
at now once that has passed. A nap whose start has passed with nothing logged
is overdue. "Put down now" starts no sleep: its moment becomes that nap's
planned start, the rest of the day is planned from it, and the nap is overdue
again from that minute (0 minutes late in it). `napStillFits` says whether a
nap begun now still leaves the shortest window before the day's latest
bedtime (a short nap is counted); the button needs it. A tap just past that
limit would leave a last window under the shortest; one so late that a short
nap would end after that bedtime would move bedtime itself. The plan is made
as if there had been no tap when: a sleep ended after it; no nap is left; its
nap does not fit the day as it is now (the schedule or the records changed
after the tap); or the nap's planned length has passed since the tap and no
nap fits any more. Bedtime can then move up to 60 minutes earlier at once.
"Seems not logged" counts from the last logged sleep, whether or not a tap
counts. The numbers that do not change with the age sit in `SleepDayRules`;
every age-dependent length is read from the row. `SleepDayPlanTests` sweeps
every month and fitting schedule against these lines.

**The day's edges are facts too.** `SleepDayFacts` also carries yesterday
(its day sleep and whether it was a full day), last night's sleep and the
record's history (`.days`, `.firstDay`, `.noRecord`, named by the caller);
each defaults to what leaves the plan above unchanged. From 4 months, a
full day yesterday whose day sleep fell more than 60 minutes under the
row's low end moves the day's latest bedtime earlier by a quarter of the
gap (at most 30 minutes, never before 17:00; `carryOverMinutes`), while the
early limit stays 60 minutes before the schedule's bedtime. A night more
than 30 minutes under the row's low end adds 40 % of the gap to the day's
sleep target (at most 20 minutes, never past the day range's top;
`addedDaySleepMinutes`) before the morning re-plan, so the windows give
way and the sleep stays. In the evening (no real nap left to plan, or the
next nap overdue and the last one), with no nap running and no tap of "Put down
now" that still counts, four rules may end the day early, the first that holds
naming the reason: the day's sleep done, three short naps, little day sleep,
or, from 4 months, a long window, each comparing the time from the last real
sleep's end to the latest bedtime with the cap plus a margin. The early bedtime
is that end plus the cap (the shortest window after a short last nap), held
between the limits. With only bridge naps left the day is
re-planned to end there (a bridge still added where one fits) and it is
applied, unless that leaves a window over the cap the plan before it did
not have: then that plan stands and the early bedtime is only offered. An
overdue last nap is kept while a short nap and the shortest window still
fit before the latest bedtime, the early bedtime only offered, and then
dropped for it; with no rule holding (often so before 4 months) the day then
ends at its planned bedtime, so no nap that can no longer come stays overdue. `earlyBedtime` is set only when it changes the plan. A first
day takes the usual window from the last sleep; no record, and an
abandoned day (a logged wake, fewer than half the naps logged, more than
the cap plus 60 minutes since the last sleep), show the plain plan from
the schedule; the abandoned day's ends at the latest bedtime yesterday's
carry-over leaves. `nextSleep` is the first nap left or the night, nil while a
nap runs. `SleepPlanRounding` rounds what a screen shows of the plan (5
minutes, "soon" under 5); a logged time never goes through it.
`SleepNewAge.step` compares the base plan at the month of the last
new-age message with today's once an age of 3, 4, 6, 12, 18 or 24 months
has been crossed (the highest, when several), each plan with the schedule
resolved at its own age, with the fitting bedtime when today's row does not
fit the schedule. That month is kept per baby in `SleepPlanDeviceSettings`:
set at the first plan, moved only when the message was shown.
`SleepDayEdgesTests` sweeps the limits over every month.

**What the parent is told now is one reading of the records and the clock.**
`SleepToday.read` (same module, pure) holds the records at `now` — a start
after it is not there yet, an end after it still runs, of two running the
earlier was stopped, a finished one that starts and ends in the same clock
minute is left out (the plan counts whole minutes; `SleepPlanReading` skips
such a record when it looks for the oldest one too) — and builds the day's facts, the running sleep and
whether it tops up a night, and `joinsNight` (a sleep before the morning
edge, or one the night join would take; a sleep begun after the night's last
piece closes it). `SleepNow.read` makes the day's
plan from them and returns the plan, the card, the notice and the card's
memory. The card's state (`SleepCard`) is the first that holds of topping up a
night, a sleep running, no record, a night waking, early morning, the night not
logged, the day not started, night only (past the table or no naps), seems not
logged, the first day, time to sleep, just woke (under 4 minutes), soon, next
sleep. "Soon" holds from 20 % of the plan's window before the next start, at
most 30 minutes, until that start; its line is the rounded time left, none
under 5 minutes. `offersPutDown` goes with the "past the plan" line of an
overdue nap (from 5 minutes) and needs `napStillFits`, so the line can show
without the button; with only bedtime left there is no button. Under 4 months
the softer texts leave that line out on screen and keep the button. "Seems
not logged" is checked first, so it can cover a tap that still counts: the
card asks for the sleep, the plan and the reminders keep the tap.
`SleepCardFigures` adds the bar's share and the running sleep's planned end,
so the card computes nothing. The one notice, in a fixed order: the schedule
does not fit, the caller's "check your schedule", a new age, the end of
Premium (below), "add the sleeps
you missed" on an abandoned day (not while a sleep runs or the night goes on: a night timer
is filed on tomorrow, so today's plan reads abandoned under it; nor where the
card itself asks for the sleeps), then one hint (`SleepHint`, eight kinds of the day in
a fixed order: early bedtime, awake long, nap count misfit, short night, short
nap, nap added or removed, sleeping longer, bedtime moved; then the four of
the week, see "The week's hints"). Only the hint obeys
the hints switch and the dismissals; a night-only day and an abandoned day show
none. "Short night" needs an addition that is not rounded to 0. Two hints
follow a value past a threshold with a lower clear value (sleeping longer 60/45
minutes, bedtime moved 30/20), so a value hovering at the line does not
flicker; the side each is on, and the close of "add the sleeps you missed"
(closed for the day, or by a sleep added after it became due, on screen or
under another notice; counted by the records that ended today, which the
plan may join), live in `SleepCardMemory`, which the reading takes and returns.
`SleepQuestions` says whether a start is a nap, a night or has to be asked
about (only between the planned end of the last nap slot and an hour before
the schedule's bedtime, not the plan's moved one), and which questions a
saved sleep raises (below). On the phone,
`SleepPlanDeviceSettings.readNow` adds what the device keeps — the new-age
reference, whether "check your schedule" is done, the day's dismissals, the
`SleepCardMemory` kept per day in the App Group (a widget entry read for
tomorrow never overwrites today's) — and `SleepPlanReading` the last "Put down
now" (`SleepPutDown`, today's only), which the reminders read too. It is stored
with the end of the sleep that had ended last, as logged, and `SleepToday.read`
passes it on only while that end is in the same minute. A sleep that ended
last since then makes another nap the next one; a corrected end looks the same
and drops the tap too. Nothing clears a stored tap: each reading checks it
again. `readNow` is compiled into the widget as well; today only Home calls
it. "Check your schedule" is for a parent who updated: onboarding with the day
plan on marks it done, and it is not due once the parent has set a time. It
and the new-age message are shown once: each is marked when it is first on screen, and what the
mark replaced (`SleepNoticesKept`) stays in Home's model, so the message stays
until it is answered or the process ends. A caller that passes no copy stops
showing it at the mark.
`SleepCardTests` walks every seeded day minute by minute (one state, at
most one notice, no hint back within 10 minutes of leaving).

**Home's card and notice are drawn from one shared reading.** With the day
plan on, Home's day group is `HomeSleepSection`: `BBNextSleepCard` (the
state, the logging block, the state's own action), under it the next-feeding
line and at most one `BBNoticeCard`. Both draw ready texts: `SleepCardContent` and
`SleepNoticeContent` turn the reading into words and compute nothing.
The next-feeding line has no forecast of its own: the reading takes
`FeedingRhythm.forecast` (`Core/Feeding/`), the function the widget's "next
feeding" reads, over the same newest feedings (a running one included), and
`FeedingLine.read` picks the forecast's time while it is ahead, then the
newest feeding's start as a fact, nothing 12 hours after that start or
once the forecast ends at 12 months by the birth date. The feeding reminder is rebuilt on every save, stop and delete of a feeding
for that same forecast's time (`NotificationManager.forecastDelay`), so the
push comes when the line and the widget say; a time already past posts
nothing.
`HomeSleepModel.shared` holds the reading (the day, the schedule, the age and
the running sleep or the one "Continue Timer" can bring back, all of one
moment) and runs the buttons. A reading writes to
this phone's settings, so it is made on an event, never while a view is
drawn. `homeSleepUpdates` makes one on every
minute, local save, remote store change (debounced 0.5 s), significant time
change, return to the foreground and appearance of Home. One-tap logging, a
type change, "Continue Timer", "Put Down Now", "Change to Night Sleep" and the
notice's close, menu and "Move Bedtime" also make theirs at once; what a sheet saves comes with
its save. "Put Down Now" reads before it stores too, and stores nothing when
the button is no longer offered. Only the minute, a remote change and a time
change may announce a new state, and only while Home is in front. What is
open (`HomeSleepScreen`) belongs to the screen, not to the shared model: the
add sheet, the alert of a refused "Change to Night Sleep" (its "Change the
Time" opens that record with night chosen) and the push to the schedule. Its
sheets and alert are on the stack's root and count in `anySheetOpen`, and so
does the question of a Live Activity stop (`isSleepStopQuestionUp`, its sheet
is the tab view's). A notice is marked as shown when all of it, or as much as fills half of the
scroll view, is in view (`SeenOnScreen`) and nothing covers Home. "Move
Bedtime" saves the time its button names, through `SleepScheduleStore`.
VoiceOver's focus goes to the card's title after "Put Down Now", "Continue
Timer" and a saved "Change to Night Sleep", and to the next notice (the title where there is none)
after a notice's close, a menu choice or "Move Bedtime". "Open Schedule" sets
none: the new screen has it.

**The day-plan screen lists the same reading.** `DayPlanView`
(`Features/DayPlan/`) is pushed by the card's "Day Plan" row (`home.day_plan`)
and by the Sleep tab's (`sleep.day_plan`, a card under the logging block; in
`SleepQuickSheet` it pushes inside the sheet's own stack). With the rhythm switch on, the
Sleep tab's card carries a second row, "Rhythm" (`sleep.rhythm`), that pushes
`RhythmView`, and both cards' chevrons point along the reading order
(`chevron.forward`). It reads
`HomeSleepModel.shared` and computes nothing: `SleepPlanList` (`Core/SleepPlan/`,
pure) takes the same `SleepNow` as the card and says what is on top (the
running sleep, what to settle, the sleep that is due, or the stretch awake
under way), what is still planned (Next: the plan's windows and naps after the
card's next sleep, then the night) and what is logged (Done); `DayPlanContent`
turns that into words with the card's own title, line, rows and action, so the
two never say different things. Planned values carry "≈", logged ones are
exact. On a day the plan has abandoned, Done lists only the logged sleeps: a
gap may hold one nobody logged, so no stretch awake is counted, and Now shows
the last logged wake with no planned time awake. From the start
of the night to the next morning's edge (or, for a night still going, its
wake) `SleepDaySummary` reads the day that ended as the plan read it at the
night's start; the screen then shows its totals and Done lists that day,
midnight or not. The screen refreshes with Home's triggers
(`sleepPlanRefresh`) but announces nothing; after its action VoiceOver goes to
the top section's header, or to the first header left. A section's header,
Now's lines with its action and every section's rows change through
`BBInPlaceSwap` (the action inside Now's swap, so its button does not leave
before the lines fade and shorten the card under them): the old
content fades out in 0.12 s, its size settles in 0.12 s while nothing shows
(so the sections below slide), then the new one fades in in 0.12 s, never
both at once (a cross-dissolve of two texts read as a double exposure); with
Reduce Motion the swap is at once. A header and a section's rows fade on
any change of their text (a re-plan moves the times of every row after it).
Now fades only on a replacement: its swap's key is the state, the action
and the parts' titles and labels, so the minutes of "In ≈ N min" change in
place and the card does not blink at every refresh.

"Baby's Energy" (with the rhythm switch on, free for everyone) is a section
after the fit's strip or mark and before the summary. `BabyEnergy`
(`Core/SleepPlan/`, pure) reads the same `SleepNow`: in the awake states with a
planned window it cuts that window, the one "Planned time awake" shows
(`SleepCard.windowMinutes`), into zones by named shares and clamps (calm start
20 % within 10–30 min, wind down 30 % within 15–30, 15–45 before the night;
two zones when the middle would be under 20 min); a running sleep and a window
past its end are one line each; every other state shows nothing. It reads no
mode of its own: the window is the plan the reading resolved, fitted or by the
table. It has no timer either: the screen's minute re-read (`sleepPlanRefresh`,
`AppClock.now`) moves the bar's fill and tick (`BBEnergyBar`, one `Canvas`)
and changes the zone.

The day's balance comes ready from the same list: `SleepPlanList.Balance`
holds the logged day sleep (the summary's total once the night has begun,
today's naps so far before it), the age's usual range from the table
(`SleepNow.usualDaySleep`) and, only once the night has begun, which of above,
below or within holds; under 4 months the screen says the softer sentence
instead. It is nil in the states where a sleep may be missing, the record is
too short, or no naps are planned, and on an abandoned day; the card's state
alone is not enough there, since a running sleep reads "asleep" on any day,
so the plan's own flags decide it (the ended day's, kept in
`SleepDaySummary`, once the night has begun). The screen shows
it after Done only while the phone's day balance switch is on (off by
default). "How the Plan Works", the last card, opens `DayPlanHowSheet`; its
steps are `SleepPlanStep` (`Core/SleepPlan/`, beside the engine), and
`SleepPlanStep.trace` reads which of them shaped one reading from the engine's
inputs and outputs. A test walks every seeded day and requires each engine
step the sheet names to take effect somewhere; for most steps the trace
reads only whether its input exists, so the bite is in the conditional ones
(the records, an earlier bedtime, both carry-over mechanisms). The step texts
take the engine's own values (the afternoon hours of a night-typed nap, the
earliest bedtime), and tests hold the numbers they name to the engine's
constants. The sheet takes the reading's mode: the fitted one adds the fit's
step after the naps (`SleepPlanStep.fitted`, not an engine step, so the trace
never names it) and says the earlier bedtime with the fit's words.

In the fitted mode the screen also says what the fit knows, all from the
reading's `fitStatus`: the counting strip first (`BBPlanStrip`, 0 to 2 full
days, until 3 are counted), then the "fitted" mark (`BBPlanMark`) once the
plan differs from the table's; never both, and neither on a night-only day.
From noon a Premium parent sees Tomorrow after the balance
(`SleepPlanReading.tomorrow`, every value planned, nothing tappable); a parent
known to be free sees, at any hour and in its place, one `BBLockedCard`
(`dayplan.locked`) that opens the paywall as a sheet, so closing it leaves
the screen where it was scrolled, with no figure of the plan behind it.
While Premium is not known (`SubscriptionManager.rhythmPremium` nil), neither
is drawn and no room is kept. Home has no such lock. And,
behind the release flag, the last card opens the schedule with a "Sleep
Schedule" row above "How the Plan Works".

`Baby` owns the five entry types, the visits, the questions and the medicines
with `deleteRule: .cascade` and an explicit `inverse:`. Deleting the baby deletes
its history.

**An age steps at midnight.** `Baby.days` and `Baby.months` count between the
two calendar days (gregorian, `startOfDay` at both ends), so the plan's row,
the new-age card, the reminders and the age line change at 00:00 of the
birthday, whatever the hour of birth; the corrected age's cutoff counts the
same days.

**A sleep record is checked where it is saved.** Every
form saves through `TimerActions.save(_:location:lengthConfirmed:now:in:)`,
which reads the store, runs `SleepRecordCheck.problem` (`Core/SleepRecords/`,
pure) and stores the record or returns the first problem: a skipped time, a
future time, an overlap, no length (an end in the minute the sleep began), a
length over the table's sane one for the age at its start. No length is
refused only for times the parent chose (a form, which opens with both at now;
the wake time sheet; the wake-time question): a "Woke Up" tap in the sleep's
first minute and a type change that keeps the times are saved.
Only the over-long length can be confirmed. `SleepRecordMessage` writes the words
of every problem. Overlaps are compared in whole minutes, since a timer stores
seconds no form shows; `SleepRecordCheck.aligned` then stores the other
sleep's exact second where the two meet, so a record saved from a form touches
its neighbour instead of sharing its seconds (in one minute only the start is
joined, and an end it passes moves with it). A draft with no end (the "still
asleep" switch, absent while a sleep runs) is saved as a running sleep, so its
timer starts where the parent said. For a new sleep, Add Sleep's times come
from `SleepAddDefaults` (`Core/SleepRecords/`, pure): Woke up is now and Fell
asleep now minus the age's usual nap from the plan's table (the row's day
sleep over its naps, rounded down to 5 min; an age past the table takes the
oldest row that has a nap), never before the end of the last logged sleep;
with the still-asleep switch on, Fell asleep is now. A time the parent has not
touched follows the switch (both times are read again at the flip, so the
sleep never shortens while the sheet stays open); one the parent set stays.
`AddSleepSheet(editing:)` is the same form
for a finished record. Its times are `SleepFormTimes`, two `SleepWallTime`s:
the wall clock laid on GMT, shown by pickers that count in GMT
(`sleepWallClock()`) and resolved to dates on save, in the zone the form
opened in. A wall time is no date where the clocks skip it and two where they
repeat it; the form takes the pair that is in order and not ahead of now, or
an end ahead of now, which the check refuses. The sleep timer's start, stop
and changed start run the same check (below). So does a stopped sleep's type
(`setType(_:ofStopped:)`), from the question past midnight and from Home's
"Change to Night Sleep". Not checked: "Continue Timer" (`continueSleep`), the
Lock Screen's stop, which has nowhere to ask.
Undo looks for an overlap only. A stop has one exception: it does not count
another running sleep as an overlap, since 1.4.0 could leave two timers
running, and every wake time would be refused. The answers to the questions
that stop raises have it too (`answersStop`), for the same reason. For all of
them it covers only a sleep that already runs over the stored record: one
started after the stop still counts. Home's button and every other edit of
that record have no exception. Undo can put back a record that already
overlapped a running sleep. Nothing else can be saved over one, so the overlap itself comes only from that stop and its answers, or
from a record stored without the check.
`SleepRecordDeleter` is the delete of the Sleep screen and Recent activity,
and cancels the running sleep from the block on Home and the Sleep screen: it
asks about a record that ended over 5 hours ago, asks before cancelling a
running timer (`requestCancel` does nothing once the sleep has stopped), and
leaves a `BBUndoLine` in the deleted row's place (`BBHistorySlot`) until the
screen is left. The delete is real at once; Undo
writes a `SleepRecordSnapshot` back with every field, its seconds included,
unless another sleep has taken its time since. `SwipeToDeleteRow(mayKeepRow:)`
is for these rows alone; every other list that uses it keeps the default.

**A sleep is started and stopped from one block.**
`BBSleepLogBlock` is in Home's `BBNextSleepCard` and in the Sleep screen's
`SleepLogCard`; the start tiles and the timer card of 1.4.0 are gone.
`SleepLogControls` puts it in both with the same actions, and
`SleepTimerHeading`, `SleepTypeControl` and `SleepCardBox` are shared too.
Home's active timers leave the sleep out.
"Fell Asleep" and "Woke Up" save now, "Earlier…" and Change Start Time (in
"More") open `SleepLogTimeSheet`. Each save is a `SleepLogAttempt`, the
action and its time, run through `TimerActions.startSleep(at:)`,
`stopSleep(id:at:)` or `setStart(_:ofRunning:)`: they check it as a form's
save, but for a stop's one exception (above), and answer `.saved`,
`.refused(problem)` or `.gone` (the sleep was stopped or deleted elsewhere;
nothing is written).
`SleepLogSaver` keeps the refused attempt, so "Save" on the length alert saves
the time of the tap; "Change the Time" goes where `sheetToFix` says, and for a
stop refused over its start that is Change Start Time. After a save the
block's saver takes nothing more for `SleepLogSaver.holdSeconds`. The sheets
and a one-tap save's alert are on each screen's root
(`sleepLogPresentations`), a sheet shows its own alert, and "Cancel Sleep"
asks in the deleter's. After a saved "Fell Asleep", VoiceOver's focus moves
to the running sleep's title (`SleepLogModel.titleFocusDelay`); on Home,
whose card has a title while the baby is awake (`hasAwakeTitle`), also after
"Woke Up". A question the save raises comes first (below). The parent
does not choose a type: `SleepPlanReading.startType(at:)` reads the plan as it
stood at the start, and saves a nap where the plan cannot tell. The type of a
running sleep changes on its card and in the nap-or-night question
(`setType(_:ofRunning:)`). `SleepPlanReading` is the one
read of the plan from the store, shared with `SleepReminderSync`; its row,
schedule and night join are all of the age at the moment it reads. Tomorrow's
plan (`SleepPlanReading.tomorrow`) is one value for the plan screen's
"Tomorrow" (Home's reading carries it from noon) and for tomorrow's
reminders: the base plan at the age at noon tomorrow, in the reading's mode,
laid with the fit as it stands now, with nothing logged today carried over.
The "N min ago" rows come from
`SleepPlanDeviceSettings.earlierMinutes` (5 and 10 until set; an empty set
leaves only the picker). `SleepEarlier.rows` drops those at or before a
running sleep's start.

**A question comes after the save.** A saved start or
stop can raise questions, whatever the hints switch says.
`SleepPlanReading.questions(about:after:)` reads them from the store, and only
for a sleep stored as a nap. The plan is the one at the sleep's own start. At
a start that plan leaves the sleep out: "fell asleep earlier?" for a planned
nap begun late (not where the parent picked the time), and nap or night. The
bedtime shown for "nap" is the plan's with the nap in it. At a stop the plan
holds the sleep, and its length is compared with its own planned one: check
the wake time, or "is your baby awake?" after a short nap, and night or nap
past midnight. A nap that touches or overlaps the one before has no planned
length of its own, so only the age's limits count. "Change Start Time" and
the add form raise none.
`SleepQuestionSession` holds the questions of one sleep while
`BBSleepQuestionSheet` is up. After each answer, and each save made anywhere,
it reads them again and drops those that no longer apply; it never adds one,
and closes when none is left. An answered question keeps its title; the line
saying what is saved takes the place of its reason and controls. A time and a
stopped sleep's type are saved through the checked paths. A refused one
leaves the record and the question as they were, and the same minute or type
writes nothing. After an answer it takes nothing more for
`SleepLogSaver.holdSeconds`, since the next question moves up under the
finger. In the app `SleepLogModel` shows the session on the screen's root, once
the time sheet that raised it has closed. The record is counted at the save,
while the review prompt and the move of VoiceOver's focus wait for the
question to close. A stop from the Live Activity has nowhere to ask: the
intent keeps it (`SleepStopToCheck`, in `SleepPlanDeviceSettings`, replaced by
a newer one), and `sleepStopQuestion()` on `MainTabView` asks about it once,
when the app is active and nothing is presented. It drops a stop more than
2 hours old or ahead of the clock, and one whose record has since changed.

**"Continue Timer" removes the end of the newest sleep.** It is in the
questions about the wake time and a short nap, and in "More" while the baby is
awake. `SleepContinue.candidate` allows it for the sleep that ended last, up
to 2 hours ago, while none runs and none starts after it. Both places call
`TimerActions.continueSleep(id:)`, which checks that again and clears
`endTime`: the start, type and place stay, so the time since the stop counts
as sleep. No length or overlap check is made. When the sleep can no longer be
continued, the wake question loses the button and the short-nap question is
not asked. The add form's "still asleep" saves a new record, so it has no end
to remove. `SleepPlanDeviceSettings` keeps the id of the last continued sleep.
Until another one is continued, none of its stops makes the calls of a counted
one (`countsStop(of:)`), in the app or from the Live Activity's button. The
totals would stay right anyway: the review prompt counts the stored records,
and `first_entry` is sent once per kind. What this saves is a second review
request for one sleep. An activity started for it is not counted in analytics
either, even when it had none before.

**The schedule is changed through one value.** Settings → "Sleep Schedule"
(`SleepScheduleView`; it takes no baby, so any stack can
push it) works on `SleepScheduleEdit` (`Core/SleepSchedule/`): what is stored,
the times held, and the age. The type stores nothing itself, so a page that
sets a schedule before there is a baby can work on it too. Its `shown` is
`resolve` over all three; the pickers, `SleepScheduleFit.check` and the
preview's `SleepBasePlan` all read `shown`. With nothing held, the preview is
the base plan the day's plan starts from. A changed time is held until the
pair fits, then every held time is saved together (`settle`, also run when the
age changes); a pair that fits is saved at once (with a nap time fixed, once
the solver also has an answer). A held time put back where it
would be without the hold is no longer held. The fix takes the time its
button names, even where that is the default, or where the age has changed
since the button was drawn; a time that does not fit the new age is held.
Held times are the screen's state: going back drops them, another tab does
not. They count only over the stored schedule they were changed on
(`SleepScheduleEdit.Held`), so a change made elsewhere, such as Home's "Move
Bedtime", wins. The nap count is saved at once while no nap time is fixed
(with one, it waits for the solver like the times); "No naps" has no
fit check, so it saves the held times too.
**Nap times the parent fixed** come from `SleepScheduleSolver`
(`Core/SleepPlan/`). With any time fixed and the parent's count over 0,
`SleepBasePlan.make` asks it for the free times; with no answer the plan is
the table's at that count. An answer keeps every fixed time, puts every nap
edge on the 5-minute grid, and keeps each window inside the age's shortest
and cap, each nap inside its short and longest and the naps' sum inside the
day-sleep range; of those it is the one whose lengths are nearest the
table's plan at that count (its points on the grid): twice the distance of
each nap from its target plus that of each window, ties to the earliest
point, earlier first. The search is a dynamic programme over (point, minute,
day sleep so far) on the grid, each step a sliding minimum, cached by its
input. With no answer it names one time to free: after a change, the fixed
time nearest the changed one whose freeing alone solves, else the changed
one; with none changed, the first in day order that solves, else the last;
`countDoesNotFit` when even every time free has none. The day's rules run
on the solver's plan as on any other, and a morning that starts off the
schedule's wake re-solves from the real wake at the same count.
`SleepScheduleEdit` holds a change with no answer (`heldNaps`) the way it
holds a time that does not fit, and saves it with them once both have an
answer; the first fixed time makes the count in use the parent's, a lower
count drops the removed naps' times, and Back to Auto waits until every time
is free (clearing them all saves at once). The schedule screen draws them in
`SleepNapTimesSection` from `SleepNapTimesContent`, a fixed one in
`BBNapTimeField` (a 5-minute `UIDatePicker`, which SwiftUI's picker cannot
step by) or, under Keypad, in `BBTypedTimeField` over the row's own range on
the same grid (a typed time rounds to it). The row stays one VoiceOver
element: under Keypad its double tap starts the entry and its value is the
time being typed, the field itself hidden.
While any time is fixed the fit is paused: `SleepFitSource.fit` gives nil
and `SleepPlanReading` reads the table's mode, so no fitted mark, strip or
history hints; `SleepPlanMode.resolve`, its mirror and the entitlement are
untouched, so Premium keeps Tomorrow on the solver's plan.
`SleepScheduleStore.save` is the one writer of the times, the nap count and the nap times, for
this screen and Home (the hints switch is stored on its own). It writes only
the fields that changed: an untouched time stays nil and moves with the age.
Each save refreshes the widget, whose night depends on the wake time. What a
picker offers is `SleepSchedule.choices(for:)`:
only a time the parent set limits the other one, and the time shown is always
in the range. `BBScheduleTimes` and `BBScheduleFit` draw the times and the
check; `BBPlanRow` and `BBPlanAwakeRow` draw the plan. For the screens,
`SleepPlanText` writes the plan's times, lengths and ranges as a `SpokenText`,
what is shown and what VoiceOver says: planned ones are rounded and get "≈",
exact ones do not. `SleepReminderSync` writes the time in a reminder's title
itself.

**Visits and questions change only through `DoctorVisitActions`**
(`Services/`), the same idea as `TimerActions`. A visit stamps the questions
asked at it (`askedAt` + `visit`) in the same save that writes it, and
deleting a visit returns those questions to open before it goes; the
visit→questions relationship is `.nullify`, which alone would leave them
"asked" at nothing. A question is open when it has no `askedAt` OR no
`visit` — the link is the truth, so a stamp left without its visit brings the
question back instead of losing it. A visit's `date` is held at NOON of its
day (`DoctorVisitActions.visitDay`), so it reads as the same day in any time
zone the phone is taken to; readers take `startOfDay`. Every
action saves once and rolls the context back if the save fails. `DoctorPeriod` (`Core/DoctorReport/`) answers where the
report's period starts: 00:00 of the latest visit's date (same date → the one
logged last), else the birth day.

**A medicine and its doses** (`Medicine`, 1.3.0). A medicine holds a name,
the minimum interval between doses in minutes, an optional dose text, note
and 24-hour maximum, and `endedAt` once its course is ended. A dose is NOT a
model: it is a `.medication` `CustomEvent` made by `CustomEvent.dose(of:at:)`,
which links it (`CustomEvent.medicine`) and copies the medicine's name and
dose text onto it. The copy is the record of what was given: a rename leaves
past doses as logged, a deleted medicine (`.nullify`) leaves them as
medication events that keep the name, and an older version, which imports no
`Medicine` and ignores the link, still lists each dose as the medication
event it is. The medication screens, the Events rows, the events CSV (columns
Medication and Dose) and the export PDF's events table (name · dose · note in
its notes cell, `ExportGenerator.eventNote`) read the two copies, never the
medicine's current name. Events from before medicines, and free-text ones, have no link
(`CustomEvent.isDose` is false) and count for no medicine.

The rules every medicine surface reads are `MedicineSchedule`
(`Core/Medicine/`; app target only, since the widget compiles `Core/Models`
but not this folder). Only linked `.medication` events are doses, and a dose
later than now is ignored. The next allowed time is the last dose plus the
interval and, once the last `max` doses fall within 24 hours, no earlier than
the oldest of them plus 24 hours. `check(t)` flags a dose closer than the
interval on EITHER side of `t` (exactly the interval is on time). It names
the nearest close later dose first, and only without one the latest close
earlier dose with its interval's end, so the time it gives is always a true
«not before». It also flags the fullest window `[s, s + 24 h)` holding `t`
when that is over the maximum. `showsDaily` says which of the two the one
confirmation states: the maximum only when, with the dose counted, it holds
the next dose back past the interval's end. `nextAllowed(adding:)` is the
«not before» once a dose at `t` is logged too, never earlier than
`nextAllowed`. `dosesInLast24Hours` is the count shown against the
maximum. It is all elapsed time, never calendar arithmetic.
`Medicine.status(now:)` reads `.ended`, `.noDose`, `.waiting` or
`.allowed`, with every logged dose counted: the dose sheet's status box
shows it for an opened dose too, so it says what the medication's screen
says. Only `Medicine.check(_:now:editing:)` leaves the dose being edited
out. A dose deleted from the context counts for nothing even
before the save removes it from the relationship. Nothing
about a medicine is sent to analytics; a dose sits in the daily activity
count's `event` figure like every event.

**The medication screens** (`Features/Medications/`, More › Medications).
The list shows running courses sorted by name and ended ones under a collapsed
`DisclosureGroup`; the detail shows the status card, what was set, the doses
newest first, End/Resume Course, and Log Dose pinned under the scroll (an
ended course has no footer). Every word comes from `MedicationFormat`, which
builds lines A, B and C from `MedicineStatus` and the copy keys: each time
slot takes a when-string (today's clock, or yesterday / tomorrow / a date),
ages count hours and minutes up to 48 h and then days. The screens read
`AppClock.now` and redraw once a minute (`TimelineView(.everyMinute)`).
`MedicationFormInput` holds the form and its Save rule: a name, and an
interval in `Medicine.intervalMinutesRange` (15 min … 48 h) from a chip or
the Other wheels (at 48 h the minutes wheel offers only 0); the maximum field
keeps two digits and may be empty, but 0 or over 24 keeps Save off and shows
the range hint under the field. Lines the code joins with a middle dot use
`MedicationFormat.separator` (elsewhere in the app `ReportFormat.listSeparator`,
the same string), which puts a no-break space before the dot, so a wrapped
line never opens with it; a dot inside a copy key is the key's.
The name and dose fields wrap (`axis: .vertical`) but stay one paragraph
(`View.oneParagraph`): Return ends editing and a pasted line break becomes
a space, since the copies travel into every row, the alert and the export.
`DoseSheet`
logs a dose (`CustomEvent.dose(of:at:)`, the dose text as edited) or edits
one (time, dose text, note; never the copied name); its picker ends at now
and save clamps to now as well, since the picker clamps only its display. It
is a plain `.sheet` and never calls `entrySaved`. The dose list applies
`HistoryWindow` like every history list, with `BBLockedHistoryFooter(surface:
nil)`, which draws the footer without its lock event. The detail lists the
doses from a `@Query` of events, and the list reads one too: a dose linked or
deleted on the event's side does not always reach observers of
`medicine.doses`, and a stale row would open a deleted dose. Deleting is
ordered so no view reads a deleted model: the form only asks, and the detail
pops itself and deletes the medicine once it has disappeared; Delete Dose
hands the dose back and the detail deletes it in the dose sheet's
`onDismiss`. The detail and the dose sheet draw nothing for a model with no
context or `isDeleted` (one deleted under it). Nothing in the feature is
gated. The reminder is under Notifications.

**The Home card** (`MedicationHomeCard.swift`). While a course runs and its
last dose is under 24 hours old (`Medicine.onHome`), the Dashboard shows one
plain card under the running timers and above the weekly card: a line per
medication (name and line A, by name), the whole card one link, to the
detail with one medication and to the list with two or more. A course with
no dose does not show, and one nobody ends leaves Home a day after its last
dose. `MedicationHomeSection` reads its own queries (a dose saved anywhere
redraws it) and ticks each minute while the card shows. It is a plain view
that draws nothing when empty, not a `TimelineView`: an empty
`TimelineView` still takes a place in the Dashboard's stack, and the stack's
32 pt spacing with it.

**The confirmation** (`DoseConfirmation.swift`). Save in the dose sheet, and
in the Add Event form with a medication chosen, first asks
`Medicine.confirmation(for:now:editing:loggedTime:)` about the time it will
store. It reads `check` and returns the words of one variant, or nil when
the dose is on time: «before» (a close earlier dose and the next time; when
a later dose is logged too, `laterDoseLogged`, the neutral «between» words
name it a logged dose, since «last dose» names only the newest),
«after» (a close later dose and the interval), or «24 h» (the count with
this dose, the maximum and the next time), the last only when `showsDaily`
holds. The next time is `nextAllowed(adding:)`: what the screen shows once
this dose is saved, which is the answer the alert waits for. It is each
message's last line and is dropped when it is not after now (a dose logged
after the fact), so the alert never names a time that has passed. A
non-nil answer raises a system alert (`View.doseConfirmation`) and keeps a
`ConfirmedDose` (the medication's id and the time): Cancel returns to the
sheet with every field kept; Save stores exactly that dose, or nothing when
the choice has changed meanwhile. There is no alert for an ended course, or
for an edited dose saved at the time the sheet read when it opened; a
free-text event is never checked.

**Medicines on Events.** One `MedicationStatusLine` per running medication
sits above Quick input and pushes its detail. While a medication runs, the
Medication tile opens `DoseSheet(choosingFrom:)`: one running medication is
preselected, with two or more the «Medication» menu shows «Choose» and Save
waits. With none, the tile is the old one-tap entry. The Add Event form, type Medication, shows the same menu
(`MedicationMenuField`) of running medications plus «Not in the list»: a
chosen one logs a linked dose (`CustomEvent.dose(of:at:)`) with the status
box (`MedicationStatusBox`) and no name or dose fields; «Not in the list», or
no running medication, keeps the two free-text fields. The form's time
starts at `AppClock.now`; for the Medication type, linked or not, its picker
ends at now and the save clamps to now. The bound follows the type, not the
choice in the menu: a compact picker whose bound moves under its selection
redraws its date in the short style. No medication
save from any path calls `entrySaved`. A medication row's text is
`MedicationFormat.eventRow`: a dose titled by its copied name, then dose ·
note; an older one by the type word, then name · dose · note. `BBEventRow`
shows every string verbatim (its callers localize, so a typed note or name is
never looked up as a key), scales its second line and time, and moves the time
under the text at accessibility sizes, where a long word beside it broke
mid-word, and below them wherever a word of its title or subtitle misses its
column beside the time: ru «вскармливание» on a 320-pt screen at Large, en
«Breastfeeding» there at xLarge with Bold Text.

**The app is single-baby by construction.** Onboarding creates exactly one
`Baby`; every screen reads `babies.first`; no `@Query` filters entries by
owner. Entries carry a `baby` link so the cascade rules mean something, but
nothing reads that link for scoping. Multi-baby support is therefore not a
model change — it is a change to every query in the app.

**What onboarding writes, and when.** Its measurements page asks for the
weight and height AT BIRTH — the discharge-record numbers — and
`OnboardingBabyBuilder.build` turns that one answer into two things:
`Baby.birthWeightKg`, filled whenever the parent knows it, and a first
`GrowthEntry` dated at `Baby.birthDate` rather than at the moment onboarding
finished. The builder is a pure function taking no model context, so both
rules are unit-testable; `createAndFinish` only inserts and saves what it
returns. The flow is ONE-WAY and runs once:
`BabyProfileEditSheet` writes `birthWeightKg` later without touching history,
because a correction to the profile is not a new weighing. The birth DATE is
the one field that does reach history, and it is what keeps the invariant above
true: the sheet buffers every field until Save (Cancel discards the lot), then
uses `BirthDateChange` to move the entries dated on the old birth DAY onto the
new birth date, to bound its picker at the day before the earliest
non-birth-day measurement (or today, whichever is earlier), and to clamp what
it stores to that same bound.

The page carries an «I don't remember» opt-out, and it produces a THIRD
outcome rather than a default: `birthWeightKg` stays nil **and no first
`GrowthEntry` is created at all**. A slider always holds a number, so without
it every parent who cannot find the discharge record would store an invented
3.5 kg as both the baseline the 10%-loss flag is measured against and the
first point on the chart. Nil is what turns the newborn instrument off — no
`NewbornProgressCard`, no gain deferral — which is also the state of every
install from before this feature, and the state a parent reaches by clearing
the field in their profile. All three are one code path, deliberately.

`OrphanedEntryAdoption` is a one-shot migration for entries created before
that link existed. Two things about it are load-bearing: it filters in memory
rather than expressing `baby == nil` as a `#Predicate` (SwiftData does not
handle nil to-one relationships dependably), and it refuses to burn its
"done" flag when no `Baby` exists yet — a fresh install still in onboarding
is the normal case, and marking it done there would strand those entries
forever.

## Persistence

The app opens the container from `SharedStore.configuration`: the App Group
store (`groupContainer: .identifier(...)`) with `cloudKitDatabase: .none`.
The store is local to the device and no record leaves it; there is no iCloud
sync. Turning sync back on is its own piece of work, and what it takes is in
DECISIONS 2026-11-07.

Every `ModelConfiguration` names its CloudKit database, test containers
included. The initializer's default is `.automatic`, which takes the iCloud
container from the entitlements the app keeps, so a configuration that left
it out could start mirroring on a device or simulator signed into iCloud.

Builds up to 1.2.0 opened the store with `.automatic`, so an older store holds
CloudKit's mirroring tables and persistent history. It opens local only with
every row and takes writes (`StoreFromOlderVersionsTests`); the leftover
tables stay unused.

The widget opens **the same store with `cloudKitDatabase: .none`** and the
app's own `AppSchema`, so it reads the identical store with no schema
mismatch. A widget list that lacked a model would open the store as another
model version, and a lightweight migration may drop the tables it does not
know. If sync returns, the widget stays `.none`: an extension must not drive
sync.

One consequence worth knowing before you debug something:

- **The store survives an app uninstall.** It lives in the App Group
  container, not the app container. `xcrun simctl uninstall` does not give
  you a clean database; erasing the device does.

## Localization

`SupportedLanguage` (`Core/Localization/LocalizationManager.swift`) lists
every language the app knows, 15 cases with BCP-47 raw values (`pt-BR`,
`pt-PT`, `nb`, `zh-Hant`) that double as the JSON file names. A case alone
ships nothing: `SupportedLanguage.available` holds the cases whose
`<raw>.json` is in the bundle (English always), and the picker, the device
step and stored values all read only that list. A language goes live when
its file lands. All 15 ship a file: en, ru and es whole (the languages in
`Localization/complete-languages.txt`), uk, ja, ko, fr, de, sv, nb, da, fi,
pt-BR, pt-PT and zh-Hant as they are translated, starting from `brand.name`
alone. A file never holds an English copy of a value: an untranslated key is
simply absent and reads English.

**`NSLocalizedString` is never called.** Every UI string resolves through a
JSON dictionary per language and the `.l` extension. The `.lproj/
Localizable.strings` files are gone; `<lang>.lproj/InfoPlist.strings` is
still live and is what makes the app icon's caption change per language (and
what tells iOS and the App Store the app speaks that language, so iOS
Settings › the app › Language offers it). Its `CFBundleDisplayName` equals
the language's `brand.name`; a permission prompt the file does not hold yet
reads the base `Info.plist`'s English. The widget has its own
`WidgetResources/Localization/<lang>.lproj/InfoPlist.strings` per language,
the extension's name only. `LocalizationLintTests` checks both against
`brand.name`, and asks for every prompt only of a complete language.

**A missing key reads English.** The English table is always loaded; a lookup
goes language → English → the key itself. A language file may therefore hold
only part of the keys. Debug builds log each missing key once per language
(subsystem `com.nenita.app`, category `Localization`).

**A girl's form is a second key.** A language whose words agree with the
baby's gender (ru «уснула», uk «заснула») writes the girl's form as
`<key>_fem` beside `<key>`; `L.gendered(key, girl:)` reads it for a girl
from the current language's own file only, and `<key>` the usual way
otherwise (a boy, no baby known, or a language with no form). It never reads
another language's `_fem`: a form is checked against the key of the
language that wrote it, so a key the language lacks reads English's plain
`<key>`, as for every baby. `LocalizationLintTests` asks
an English `<key>` for every `_fem`, never requires one, and holds its
arguments to the same language's `<key>` (English's while the language
lacks it).
The sleep verbs read it on every surface from the first baby's
`Baby.isGirl`: the log buttons and the "Earlier" sheet (a `@Query` of the
baby), Home's just-woke title (`HomeSleepModel.Reading.girl`), the widget's
button (`BabyBloomEntry.girl`, read from the App Group store by the
provider), the Live Activity's stop (`TimerActivityAttributes.girl`, set
when the activity starts, so a profile edit mid-sleep shows from the next
activity; an activity from an older build decodes nil and shows the plain
word), "Still sleeping?" (`SleepReminderPlan.Text.gendered`, resolved when
the request is written) and onboarding's widget preview (the sex picked on
the Birth page).

**The app's name is filled in at load.** A sentence that names the app
writes `{brand}`; `LocalizationManager.branded` replaces it with the
language's `brand.name` in the language's table and in the English fallback,
once per load, so a missing key still shows the current language's name. A
language that declines the name (ru) writes those forms inline and lists each
such sentence in `Localization/brand-declined.txt` (`<language> <key>`).
`BrandTokenTests` holds every sentence English writes with `{brand}` to the
token or a declared declined form, fails a value that types any shipped
`brand.name` by hand or a declined form that lost the name's stem (so a
rename in ru fails until its forms are rewritten), and checks that the
strings pointing at iOS Settings carry the `CFBundleDisplayName` unless they
are declared declined (ru names the app there, «для Ночки», not the row). The three strings that pass the name as
`%@` (`widget.name_medium`, `onboarding.widget.howto`,
`export.generated_by_fmt`) keep it as an argument.

**A count picks its sentence by CLDR plural category.** A string that
carries a count is a plural family: one key per category the language uses,
`<family>.<category>` (`age.days.one`, `.few`, `.many`, `.other`), each a
whole template with one argument (`"%d дней"`), so the space or its absence
between number and word belongs to the language's copy (ja «7日»). The
families are `PluralFamily` (`Core/Localization/PluralRules.swift`); a view
calls `PluralFamily.ageDays.text(days)` and never builds a key. The category
comes from the CLDR operands of the number **as shown** — n, i, v, f, t —
through `SupportedLanguage.pluralCategory`, a table of the 15 languages' CLDR
rules in code: «1,0» has v = 1, so ru reads «1,0 коридора» and es «1,0»
takes `.one`. A decimal family (`trend.drop`, `age.months_decimal`) is shown with `appDecimal`'s
digits and passed as `%@`; the category is read from those same digits, so
0.96 shown as «1,0» is the 1.0 row. Lookup: the language's category → its
`.other` → English's category for the number → English's `.other` → the key.
A family may leave out a category its rule names when no count it shows
reaches it (es and fr `.many` is whole millions); `.other` is always there.

**The age in words** is `Baby.describeAge(from:to:format:)` in the parent's
`AgeFormat` (Settings › Appearance, a device setting, `Core/Models/AgeFormat.swift`
the one reader of its key): Automatic (days, then weeks, then months),
Months and Days (two families, `age.months` and `age.days`, joined by
`age.months_days_fmt`) and Months with a Decimal (`age.months_decimal`,
whole tenths of the running month rounded down). Both count months from the
first monthly birthday: before it, Months and Days reads days and Months with
a Decimal reads as Automatic. A screen that keeps an age on screen (Home's
header, Settings' baby row, Growth's corrected-age chip, percentile caption
and weight-chart readout) observes `AgeFormat.key` and passes the value, so a
change redraws it; the export and the doctor's report read `AgeFormat.current`
when they are made. `TimeEntry` (`Core/Models/TimeEntry.swift`) is the reader
of the time-entry setting: a view reads it through `TimeEntryChoice` (stored
through `@AppStorage`, so a change redraws), anything else through
`TimeEntry.current`; with the 1.6 flag off a stored Keypad reads as Wheels.
The Time Entry row in Settings holds the key itself, as its writer; no other
screen reads it (`AgeDescriptionTests` greps for it).

A family's arguments are declared in `PluralFamily.arguments`: one count for
most (`["1d"]`, `["1@"]` for a decimal), and two for the 24-hour medication
line (`["1@", "2d"]`: the dose phrase, then the prescribed count that picks
the form, «из 21 указанной» / «из 22 указанных»). Such a family is filled
from `template(_:)` with every argument, never through `text(_:)`.

**A string with two or more arguments numbers every one** (`%1$@`, `%2$d`),
so a translation can reorder them. A sentence is one template with its
arguments, never fragments glued in code: the medication status lines
(`medication.passed_primary_fmt`, `waiting_secondary_*_fmt`, `meta_fmt`), the
price per period (`premium.price_per_*_fmt`), a type with its count
(`report.type_count_fmt`), a number with its unit
(`unit.weeks_short_fmt`) and a citation line (`common.source_fmt` through
`SourceLine.text`: «出典：…», «Source : …») each carry their own separators
and no-break spaces.
A weight, mass, length or volume goes through `Units`
(`Core/Localization/Units.swift`) and its template (`unit.kg_fmt`,
`unit.g_fmt`, `unit.cm_fmt`, `unit.ml_fmt`), so a language places the unit
and the space, or none, as Japanese, Korean and Chinese write «3.4kg»; a
number before its unit stays on its line. A stat card takes its value with the unit
already inside.
Lists of separate facts (`reportDoseLine`, the PDF's event rows) stay joined
by « · » in code. Where one argument is styled apart from the rest — the
bold value of a report row on screen and in the PDF — `FormatSplit`
(`Core/Localization/FormatSplit.swift`) cuts the localized format at that
argument **by its number**, fills the others, and gives the text before and
after it, so «**+320 g** desde el 28 oct.» bolds the right value too.

The JSONs exist in **two physical locations**:

- `BabyBloom/Resources/Localization/<lang>.json` — the source of truth.
- `WidgetResources/Localization/<lang>.json` — a copy the widget target
  bundles. It must be a distinct path outside any other scanned source root,
  or XcodeGen dedupes the file references with the app target and the `.appex`
  ends up with no Resources build phase at all — the widget then renders raw
  i18n keys.

A pre-build script (`preBuildScripts` in `project.yml`) `cmp`s every JSON in
the app folder against its widget copy, fails on a widget file with no app
original, and fails the build on drift. It globs the folder, so a new
language needs no edit there. Do not disable it; sync instead:

    cp BabyBloom/Resources/Localization/$f.json WidgetResources/Localization/$f.json

**Localization lint.** `LocalizationLintTests` checks every shipped language
against `en.json`:
- Keys: no key English lacks. A `PluralFamily` key (`age.days.one`, …)
  compares by its family, so a language's own categories are not read as
  extras; a family is present when its `.other` is. A plain key that shares a
  family's name (`question.count` beside `question.count.other`) fails, as
  does a category the language's rule never selects (`.few` in English) or a
  `<x>.<category>` key with no `PluralFamily` behind it. English holds exactly
  the families the code reads.
- Plural categories: a complete language holds, per family, `.other` and
  every category its rule selects over the counts the family shows (whole
  numbers 0–999; 0.0–99.9 for a decimal family). A complete ru without
  `age.days.many` fails; es needs no `.many`.
- Arguments: every value reads the same arguments, with the same types, as
  English. A family value takes exactly one argument of its family's kind (`%d`, or `%@` for a decimal).
- Spacing (ja, zh-Hant): no space between a number and Han or Kana, nor
  between Han or Kana and Latin text (`{brand}` counts as Latin); ko: no
  space between a number and the Hangul after it (Apple's «7日», «7일»).
- Format strings (a `_fmt` key, or one whose English value formats):
  positional and plain arguments never mixed, every argument numbered when
  there are two or more, no stray `%`. A `%` in a plain
  string is text: the onboarding facts format only a text that takes a `@`
  argument (`%@` or `%1$@`).
- `{brand}` is the only `{…}` token. No value is empty.
- The widget copies are byte-equal to the app's, with no orphan.
- Each `InfoPlist.strings` has English's keys and a `CFBundleDisplayName`
  equal to the language's `brand.name`.

A missing key fails only for a language listed in
`Localization/complete-languages.txt`: a data file, one code per line, so a
language's own change adds it there. It is `.txt`, so the widget copy check
skips it. Any other shipped language falls back to English for its missing
keys, and the completeness report lists them per language, printed as
`LOCALIZATION_COMPLETENESS` and attached to the test run. The lint does not
check layout (the fit tests do) or formatting from the environment locale.

**Language resolution order.** In the app the picker's
`@AppStorage("appLanguage")` is the truth: launch argument → the app's own
`UserDefaults` → device. `BabyBloomApp.init` hands that value to
`LocalizationManager` before the first view, and every `setLanguage` mirrors
it to the App Group suite, which is what the widget reads.
`LocalizationManager.storedLanguage` serves a reader with no `@AppStorage` —
the widget, and the manager's first value: launch argument → App Group suite
→ this process's own `UserDefaults` → device. In both, the first stored value
that names an available language wins; one that does not falls through. The
launch argument must be read explicitly via `volatileDomain(forName:)`: the
argument domain's precedence applies only within `UserDefaults.standard`, and
the App Group is a separate store that would otherwise shadow it.

The device step is `SupportedLanguage.resolve(preferred:available:)` over the
whole `Locale.preferredLanguages` list: Foundation's
`Bundle.preferredLocalizations`, the matcher iOS itself uses for an app's
localizations. It maps regional variants (`pt-AO` → `pt-PT`, `no`/`nn` →
`nb`, `zh-HK` → `zh-Hant`), reads past an unshipped first language
(`[it, de]` → `de`) and never crosses scripts: a Simplified-Chinese device
gets English, as its App Store page does.

**iOS Settings › the app › Language.** iOS writes the per-app list into the
app's own defaults and relaunches it, but a stored choice outranks the
device, so on its own the change would do nothing.
`LocalizationManager.adoptPerAppLanguageChange()` runs first thing in the
app's `init`: it keeps the last per-app list it saw, and a list that changed
since becomes the stored choice. A list that went away (the app set back to
the device's language) is a change too: the device list is adopted. The first
launch that records the list adopts nothing, so an older per-app setting
never overturns a choice made in the app.

**One region per language.** `SupportedLanguage.locale` pins a region (`es`
is `es_419`, `zh-Hant` is `zh_Hant_TW`, Hong Kong included): formats follow
the language, never the phone's region. Clock times take the device's
12/24-hour cycle on top (`environmentLocale`).

**Gregorian dates.** `environmentCalendar` and `SupportedLanguage.dateFormat`
are Gregorian whatever the device calendar. Every format style the app builds
starts from `dateFormat`: `.formatted(.dateTime….locale(x))` keeps the device
calendar however the locale is pinned (a Japanese-calendar phone printed
"Oct 26, Reiwa 8"), while a `DateFormatter` takes the calendar of the locale
it is given.

**The week starts on Monday.** `SupportedLanguage.calendar` and
`environmentCalendar` set the first weekday to Monday and a week to ISO's
(4 days in the first week) in every language, an en_US phone included: the
week chart and the weekly card (`WeeklySummary.calendar`) agree on the same
seven days. The history's "week" is the last seven days, not a calendar
week. The system date pickers read the environment calendar the app root
sets, so they also start on Monday in any region (`DatePickerWeekTests`).
Month and year arithmetic (the chart ranges, the export and
report periods, `Baby`'s age) never reads `Calendar.current`, so a phone set
to a lunar calendar does not count months of 29 or 30 days; day counts and
same-day checks are the same in every calendar and may.

**A date's word order is the locale's.** Ranges, a month with its year and a
short weekday come from `LocaleDates` (`Core/Localization/LocaleDates.swift`),
which asks the locale for a template (`DateIntervalFormatter` with `MMMd` or
`MMMy`, `setLocalizedDateFormatFromTemplate("MMMMy")`, standalone `cccccc`)
and never writes a pattern or cuts a name: Japanese reads «10月19日～25日» and
«2026年10月», German «19.–25. Okt.». A title takes the locale's own
start-of-sentence form, so Russian reads «Октябрь 2026 г.» without the
«г.» turning into a capital. Only the chart axis trims: the year word after
the year (Russian «г.», Ukrainian «р.») is dropped, since four in a row
collide on a phone. A fixed `dateFormat` such as `"LLL yyyy"` is a defect:
it guesses one language's order for all. A range read later carries its year
once (`dateRange`, `yMMMd`: «Nov 2 – 20, 2026», «2—20 нояб. 2026 г.»): the
PDF's period line always, a report row (`ReportFormat.dayRange`) only when an
end is not this year's. The locale's own dash and the thin spaces around it
stay; a report range's plain spaces turn unbreakable, so a wrapped range
breaks after its dash, never inside «28 Oct». The report's ranges and the
weekly chart's month title also pass `gluingNumbersToCounters`
(`String+UnitGlue.swift`): a word joiner between a digit and the Han, kana or
Hangul counter after it, so ja «11月3日» never ends a line at «11».

**Signed numbers carry the language's sign.** `Int.appSigned` writes a change
as «+210» or «−30» with the locale's own minus: Swedish, Norwegian and Finnish
use U+2212, not the hyphen. A name list (the report's medications) sorts with
the app language's collation, not the phone's.

**Roots carry the language.** `appLanguageEnvironment(_:)` sets the locale,
the calendar and the typesetting language (which picks the Japanese or the
Traditional-Chinese forms of shared characters such as 骨 and 直). The app's
window, both widget families and every Live Activity region apply it: the
system renders those apart, so none inherits it from another. A text the app
lays out by measuring its whole words takes `wordFitTypesetting()` (same
file) on top: the undetermined language «zxx», which breaks only between
words, because the language's own typesetting hyphenates a word that fits a
line alone when the line before leaves room for a part (uk, de), and Korean's
breaks a word between two syllables. Japanese and Chinese keep the app's
typesetting, for their glyph forms and phrase breaks.

The widget process cannot see the app's `UserDefaults.standard` at all, which
is why the language travels through the App Group. It also outlives a language
change — iOS reuses the extension process — so the provider calls
`refreshFromStore()` before reading anything, and the app asks for a timeline
reload when the language changes rather than leaving the widget stale for up
to 15 minutes. The widget gallery reads each widget's name and description
from its body with no timeline involved, so both read them through
`WidgetGallery`, which refreshes the language from the App Group first.

**A span of time has one writer.** `DurationText.minutes`
(`Core/Localization/DurationText.swift`) writes whole minutes as «45 мин»,
«1 ч», «1 ч 15 мин» for every screen, the widget, the weekly card, medications
and the export. Each caller turns seconds into minutes its own way: a clock
floors, a countdown rounds up. A summary floors like the clock
(`WeeklyFormat.wholeMinutes`, after rounding to the millisecond so an average
a hair under a minute keeps it), so a feed reads the same minutes in its
history row and in the weekly card or the report. Seconds show only under a minute and on a
running timer. A count carries no unit word: a stat tile shows the figure
alone, and a progress card reads «0 из 6» (`progress.of_fmt`). Home's sleep
card is a span of time, so both sides go through the writer: «2 ч 55 мин из
14 ч» (`progress.of_duration_fmt`, `BBProgressCard.Measure.hours`), the same
total the Sleep tile shows. A sleep total goes through `DurationText.elapsed`,
which floors after rounding to the millisecond (a total carried in hours is a
hair off whole seconds): Home's tile and progress card, the Sleep tab's tile,
its chart's VoiceOver value, a history row and the widget read the same minute.
The Feeding tab's day total and Home's «… ago» floor the same way; under 48
hours «… ago» writes the span with its minutes («2 ч 55 мин назад»), from 48
hours whole days. A duration tile keeps its unit words inside the
value, drawn smaller than the figures.

**Pseudo-languages.** Two made-up languages built from `en.json` meet the
layouts before any translation does (`Core/Localization/PseudoLanguage.swift`).
en-XA lengthens every word by about 40 % (its vowels doubled, then accented)
inside `[…]`: it stands in for German or Finnish, whose long words are what
break a widest-word fit. ja-XB turns printable ASCII full-width, drops the
spaces and wraps the value in 「…」, so line breaking and the Japanese
typesetting run. Format specifiers and `{token}`s pass through byte-equal.
They are not `SupportedLanguage` cases, since a case would reach the picker,
the plural table, the widget's exhaustive switches and the lint's list of
complete languages. They are a loader override instead: a debug simulator
build reads `-BBPseudoLanguage en-XA|ja-XB` at launch, and `LocalizationManager`
then serves the pseudo table while `language` answers the base language (en,
ja) for the plural rule, the locale and typesetting. The stored `appLanguage`
never holds a pseudo code, so the window's environment reads
`LocalizationManager.environmentLanguage(for:)`. Fit tests build the same
tables with `PseudoLanguage.table(from:_:)`.

**Fit tests over every language.** The fit tests loop `FitLanguage.all`:
every language that ships a JSON plus the two pseudo ones, so a new language
file joins them by itself (`BabyBloomTests/FitLanguages.swift`). The values
pinned per language stay for en, ru and es; any other language has to meet
the view's own rule (whole words, no ellipsis, no shrunk font). A place a
language does not fit yet is a row in the file's `knownMisses` table, with
the measured width and the room in pt: a listed miss keeps the run green, a
new one fails it, and a listed one that fits now fails too, so the table only
shrinks. Beyond the SwiftUI screens they measure UIKit's tab bar hosted on a
320-pt screen, Settings' Appearance segments, the history filter, and every
PDF table head against its column: both PDF tables use
`table-layout: fixed`, where a word wider than its column runs into the next
one. The iPad floating tab bar, which pages its items when they do not fit,
is not hosted.

**The widest unbreakable piece.** Every widest-word measure (`oneWordALine`,
`BBScreenTitle`'s words) reads `String.lineBreakUnits`. Words part at plain
spaces, and a no-break space keeps its pair. A piece holding Han, kana or the
full-width forms is cut further at the Unicode line-break opportunities, with
kinsoku glue: no piece starts with a closing mark or a small kana, and none
ends with an opening bracket. The tokenizer's locale is fixed rather than the
app's, because under "ja" it segments by dictionary phrase while Core Text
wraps Japanese between characters. Scripts that write spaces never reach the
tokenizer, so their measures are exactly the old space split
(`LineBreakUnitsTests` pins this).

## Theming and typography

The palette is **entirely** in the Asset Catalog
(`Resources/Assets.xcassets/Colors/`), reached through `BBTheme.Colors`.
Never hardcode a colour in a view. Re-theming the app is: colorset edits (a
colorset the widget uses also has its copy in `WidgetResources/Colors.xcassets`,
which the pre-build check keeps byte-identical), the
two splash PNGs (a new `BBSplashBg` also means measuring its figure's box
again, `SplashLayout.figure`), and the hex constants in `ExportGenerator` and
`DoctorReportPDF` — the PDF renderer cannot read the Asset Catalog, so those
two are the only places a colour is duplicated (both mirror the LIGHT
colorsets: a PDF page is always white).

**On the growth surfaces a tier tint (`BBSuccess`, `BBAccent`, `BBAlert`) is
a mark, never text ink**: in light the green and the peach read under 2:1 on
the surface. The verdicts put their words and figures in `textPrimary`
(`textSecondary` for «not enough data» and «first weeks») and the tier on a
mark beside them: the percentile ring, the newborn card's tick, the flag
row's icon, and the dot `BBTierValue` draws before a value (within green,
below peach, none above). `StatusWord.ink` / `.dot` are the mapping for the
Nutrition rows, Home's gain row (`GrowthSummaryRow`) and the weight gain
card's band word. The dot is part of the value's text run, so it wraps with
the first word, and the value carries its words as its VoiceOver label
(DECISIONS 2026-11-04 "A growth verdict's tier is a dot, never the colour of
its words").

**A category tint (`BBFeeding`, `BBSleep`, `BBDiaper`) is a mark too**: the
running-timer cards' wash, stroke and Home's glyph disc, the week chart's
bars, the bottle slider. The words and figures beside them are text ink: the
timer's label and digits (`BBElapsedTimer.face` and `BBTimerCardHeader` take
no colour), the chart's day labels and values, and the bottle volume. As ink
in light a tint read at 1.6–2.1:1 on its wash or the surface, under the 3:1 a
large figure needs; the same digits are `textPrimary` on the Lock Screen too.
The week chart has no axis numbers: every day up to today states its value
over its bar, today's in `textPrimary`, the others in `textSecondary`, hidden
from VoiceOver, which reads each bar's day and value. Swift Charts speaks the
plotted number, right for a count; Sleep plots hours, so it passes
`voiceOverValue`, and each day up to today reads in the duration words
(«2 h 5 min»), floored to the minute like the Total tile. A future day shows
no bar and no number, and its bar is hidden from VoiceOver: it would read «0».

`textSecondary` holds 4.5:1 on every fill it sits on in light: 5.12 on the
background, 5.62 on the surface, at least 4.62 on the stat cards', timer
cards' and pickers' washes. A primary wash under `BBPrimary` words (a selected
tile, a pill or chip, the secondary button) is laid over `surface`
(`.background(selected ? primary.opacity(0.12) : .clear).background(surface)`),
so the words read 4.78 on any ground, a timer card's wash or an onboarding
blob included; over the bare background they were 4.38. Onboarding's two
primary blobs stay at 0.08 for the same reason (DECISIONS 2026-11-05).

A selected tile's or chip's 1.5 pt `BBPrimary` border lies outside its fill:
`bbSelectedBorder(_:shape:)` puts the stroke's inner edge on the fill's edge,
with corners `Radius.md + 1.5` concentric with the fill's (`.capsule` for the
feeding timer's side pills). Drawn inside, it covered the fill's outer 1.5 pt,
and with Bold Text a word that fills its tile on a 320-pt phone («Izquierdo»
with its glyph, «Смешанное») ran under it. As an overlay it takes no room: a
tile is laid out the same selected or not, and a gap beside a selected tile
reads 1.5 pt less (8 → 6.5). VoiceOver's frame of a selected tile takes the
border in, 1.5 pt a side. It goes after `bbShadow`, so the shadow keeps the
fill's outline. The Export format tiles and the plan rows draw their own
outline.

A delete draws the system red: from `role: .destructive` where the button has
a role (the sheets' Delete, the confirmations), from `Color.red` where it has
none (the delete-history button, the swipe action, remove photo). Never
`BBAlert` on a delete's label, which overrides the role: `BBAlert` means a
growth flag or a percentile tail (DECISIONS 2026-09-05 "A count above its
reference is never styled as an alarm"). Red stays on deletes and marks: the
delete-history button has a red stroke and no red wash, the purchase error's
words are `textPrimary` beside a red glyph, and no card has an over-limit red
state.

**Content stands in a readable column** (`BBReadableColumn.swift`): at
most 672 pt wide, centred, with the screen's background full-bleed behind it,
so a row's label and value stay close on an iPad or a phone in landscape. A
scroll screen applies `bbReadableColumn()` to its content stack; a `List` or
`Form` takes `bbReadableList()`, which sets the scroll content's horizontal
margins from the list's own width, so the rows narrow while the list (and its
scroll indicator) keeps the full width. Where the column leaves 24 pt or less
on a side (a phone in portrait) the margin is `nil`, the system's: a set
margin replaces the grouped list's own side inset, and 0 would put the rows
against the screen edge. Navigation bars, large titles, the
tab bar and `BBFab` (an overlay at the screen's trailing corner) stay outside
the column; sheets and the paywall are left as they are.

**The brand gradient (`BBGradientStart` → `BBGradientEnd`, `premiumGradient`
and the widget's `WidgetBackground`) has one value in light and dark**, and
every word and glyph on it is white at full strength: white reads 4.67:1 at
its lighter end and more everywhere else, so a word passes wherever it lands.
On the widget and the paywall hero the hierarchy is size and weight, never a
white at an opacity; the widget's one tap target is a `BBSurface` capsule
with `BBPrimary` words. An unselected or unchecked mark (the Export screen's
range circle and category square, the visit sheet's questions, the plan
picker) is `textSecondary` at full strength, 5.62 light and 6.11 dark on the
surface; the checked one is `BBPrimary`. The splash words are `BBSplashText`:
#4A357E in light, on the art's lavender field, the tagline at 4.61 or more
in portrait. In dark the art lies under `BBBackground` at 60 %
(`SplashView.darkVeil`) and the words are cream #F7F1E4, the tagline at 4.85
or more on every portrait screen and 5.69 beside the figure;
`BBLaunchBackground`'s dark appearance is its light value under the same
veil, so the launch frame and a wide window's faded sides are dark as well
(DECISIONS 2026-12-12 "The splash in dark").

**The splash places its words by the art's figure** (`SplashLayout`, in
`SplashView.swift`). `BBSplashBg` fills the window and the words stand centred
at 82 % of its height wherever they clear the figure's box (the crescent, the
baby, the sprout and their shadow) and the safe bottom: every portrait window,
and iPad Split View 1/2 and 1/3. In a wider window that place is on the figure
(a phone or a full iPad in landscape, iPad Split View 2/3), so there the
figure and the words stand side by side, the figure leading and 32 pt before
the words, centred as one group in the safe area and 24 pt inside it. The art
is drawn at the largest scale that fits, never above the fill, and a side of it
that ends inside the window fades into `BBLaunchBackground` on a smoothstep
that starts at the figure's edge, so the figure is never faded and no line
shows. The box is measured on the art in its pixels, so a new art means
measuring it again. In a right-to-left language the group is mirrored and the
art is not. The insets come from a `GeometryReader` inside the safe area,
wrapped around the one that ignores it for the full size: a reader under
`.ignoresSafeArea()` reports zero insets. The layout is a function of the
window and the words' size alone, so a rotation puts everything in its new
place in one pass and the reveal goes on (DECISIONS 2026-11-05 "In a wide
window the splash puts the figure and the words side by side"). The art and
the tagline's two leaves are decorative and hidden from VoiceOver, which reads
the app's name and the tagline only, in every layout.

`BBTheme.Typography` is the app's type scale (SF Pro semibold headers, SF
Rounded body, rounded monospaced digits for metrics and timers). **Every
Dynamic Type scale in the app goes through `Typography.scaledPointSize`**,
including layout metrics that
must track text size. A bare `UIFontMetrics.scaledValue(for:)` is a defect:
that form reads the *device* content size and ignores the SwiftUI environment,
so the app's ceiling walks straight past it. The ceiling itself
(`Typography.maxContentSizeCategory`, AX2) lives in exactly one constant, from
which `BabyBloomApp` derives its `.dynamicTypeSize` modifier — the two cannot
drift apart. See [DECISIONS.md](DECISIONS.md), 2026-08-28.

One view sits under a lower cap of its own: onboarding's birth calendar
(`BirthCalendar` in `BirthPage.swift`), the system graphical picker. Its header
grows with the text size from both edges and neither side gives way, so the
view caps its own `.dynamicTypeSize` at the largest size where every month
title of this year and the last, in the app's language, leaves the month
button and the previous-month button apart. The model is UIKit's header as
measured on iOS 26 (`headerMetrics`: title size, arrow and chevron widths per
size, with Bold Text) and is checked against the drawn picker by
`BirthCalendarHeaderTests` in every language on 320, 375 and 402-pt widths. A
change in the system's header shows there first.

The headers' and the caption's letter-spacing is tuned for SF's Latin. Every
`.tracking` goes through `Typography.tracking(_:)`, which returns that value
for every language except ja, ko and zh-Hant, where it is 0: their glyphs sit
on a full-width grid, and extra spacing reads as gaps between characters. The
splash tagline's 4.5 follows the same rule. Latin and Cyrillic are unchanged.

Two field layouts have one helper each in
`DesignSystem/Components/BBFieldLabels.swift`. `BBLabeledPicker` puts a date
or time picker's label above it at every size (beside the buttons it broke
mid-word as the text grew, and at Large on a 320-pt screen it had no room
beside the widest date) and hides that visible label from VoiceOver, so the
picker's own label is read once; the date-only rows (Growth's measurement
date, the visit date) use it.
Its picker sits in `BBFitsByTextSize`, which steps a control that never wraps
or shrinks down a text size, to AX1, xxxLarge and xxLarge, while it misses
the width, and keeps the user's size where it fits: a compact picker's date
neither wraps nor shrinks, and at AX2 with Bold Text the ru «10 нояб. 2026 г.»
outgrew a 320-pt sheet's card and widened the whole sheet past the screen.
A date-and-time picker (Sleep's start and end, Diaper, Events, the dose
sheet) uses `BBLabeledDateTimePicker` instead: its compact style sets the
date and time buttons side by side, and where that pair misses the width
after the steps (xxLarge below the accessibility sizes), the time goes under
the date, each button whole and stepping on its own. Below the accessibility
sizes the pair at the reader's size is offered alone first (`BBFirstFit`):
`ViewThatFits` makes a `UIDatePicker` for every shape it holds, twelve here,
on every show, and only where the pair misses does the full set take over.
The pt-BR «12 de nov. de 2026» with the time beside it outgrew the card at AX2 with Bold Text even at
xxLarge. At accessibility sizes the time always goes under the date: there
the system wraps its own pair and sets the time at the trailing edge. The
stacked buttons step with `BBFitsByTextSize(hugging: true)`, each step at the
picker's own width: handed less than its full date, a compact picker shows
the short date at the trailing end of the width it measured for the full one,
away from the label's edge. The last step is not hugged, so a date that
misses even at xxLarge shortens instead of passing the screen. For the same
reason Add Sleep's End is never rebuilt by the "still asleep" switch. While
the switch is on, End folds to no height, clear, disabled and hidden from
VoiceOver. A picker made again after the switch drew the short date at the
full one's width. The accessibility tree still read the full date, so only
pixels show it. The call site
builds the picker for the components it is handed, so the stacked buttons
are two pickers on one selection.

Under Keypad every hour-and-minute field is `BBTypedTimeField`
(`DesignSystem/Components/`), a `UITextField` on the number pad: SwiftUI's
field has no accessory bar, no Escape and no caret the app places. The digits
read through `TypedTimeReading` (`Core/TimeEntry/`) and nothing is applied
while typing. The entry ends on Done or Return, a touch-down outside the
field, Escape (the value comes back) or Save; only then is the time read,
checked by the field's `TypedTimeTarget` (`.dateTime`: a moment on its day,
the bounds read at the end, a time the zone skips wrong; `.minutes`: a
wall-clock minute with its range and step) and applied. A wrong entry keeps
the pad, draws the alert border and a line under the row naming the field's
bounds (`BBTypedTimeReason`); a touch outside then puts the value back,
except a touch on Save: every save calls `TypedTimeEntry.endForSave()` first
and saves nothing while the open entry is wrong. The box keeps its clock's
widest value at rest, so typing never moves it, and takes the system time
chip's body font (with monospaced digits) and its fixed 12 × 7 pt insets, as
measured on iOS 26.3: it matches the chip within a point from Large to AX2
(`TypedTimeFieldFitTests`). `BBLabeledDateTimePicker(time:)` puts it in the
time chip's place, in the same pair (4 pt apart, the system pair's gap) and
the same stacked shape; the schedule rows, the nap rows and the reminder
editor swap it for their wheels. The pad's bar carries AM | PM on a 12-hour
clock (a half changed alone is an entry) and Done. The log (category
`typedTime`) records the field's id and the outcome, never the time. The profile edit sheet's birth date keeps that
form's smaller caption above the picker, so it takes the same two halves without the helper: the caption
is hidden from VoiceOver and the picker carries the name. Its picker steps
through `BBFitsByTextSize` too. `bbPlaceholderLabel`
is for a vertical `TextField` whose placeholder is its only visible label (the
medication name, dose, maximum and note, the Diaper note, the event's
medication name, the doctor question): it takes the field's title and its
text, keeps two lines at accessibility sizes and takes the body size from
`Typography.scaled`. Both halves matter: on iOS 26 a placeholder wraps only into lines the field already
has, and with a text-style font such as `.body` it stays on one line and ends
in «…» however many lines the field keeps. The trap under both: a vertical
field sizes to its text, never its placeholder, which is a label clipped to
the field's height. So while the field is empty the modifier measures the
placeholder at the field's width with the same font (two hidden texts, one
line and whole, out of the accessibility tree) and sets the field's lower
line limit to that count; at the first character the limit falls back to one
line (two at accessibility sizes) and the field sizes to its text again. The
field's own placeholder stays the one drawn and read, so VoiceOver, a tap on
it and the field's identifier are the field's. At Large fr and ja cut the
new medication's dose placeholder before this; `PlaceholderWrapFitTests`
holds all seven fields whole in every language at Large and AX2.

Words that had a fixed point size grow the same way: `Typography.scaled(<size>,
relativeTo: .body, …)` keeps their size, weight and design at Large and then
follows the text size as body text does: smaller below Large, larger above
it, most at accessibility sizes. The entry sheets' tile words (with their
glyphs), the Diaper and Events quick tiles' glyphs, the Feeding quick tiles'
words and captions, the Home quick actions' words, the Feeding timer card's
labels and the Home timer card's subtitle, the Diaper screen's norm chip (word and glyph),
onboarding's gender tiles (figure and word), stool colour names, slider
ends and hints use it, and so do the stat card's title, unit and trend chip
and the Growth gain card's interval, band label and reference line.
Some screens outside the entry sheets still set fixed sizes. A glyph that
stands over or beside its word grows with it; colour samples, icon plates
(with the glyph inside them) and decoration keep their size, and the Growth
sheet leaves its ruler out at accessibility sizes. The stool warning and the
profile photo hint keep their wrapped alignment at every size, Large
included: the warning's triangle sits on its first line and the hint is
centred, because in ru both wrap at Large on a 320-pt screen.

A row of tiles keeps a column count only while its widest en, ru or es word
fits the column (the tile less its side padding) at a 320-pt width with 8 pt
to spare; the spare covers a measuring error, a later word and Bold Text.
320 pt is Display Zoom on the smaller phones and iPad Slide Over. The rule is
checked at every text size, with the row's count there: at Large, which every
smaller size follows, at xLarge, xxLarge and xxxLarge, and at AX2, where scaled
type stops growing. A row takes fewer columns from the first size where its
widest word misses, and each text size has one shape at every width; no count
follows the width, except on Home's quick actions (below). The rows below
state their counts once, in a `BBTileColumns` (beside `BBStatGrid` in
`DesignSystem/Components/BBCard.swift`): Large, which stands for every smaller
size too, xLarge, xxLarge, xxxLarge and accessibility. A row that is an
`HStack` at Large stays that `HStack` wherever its count is unchanged (a grid
sets it a third of a point lower), becomes a grid where the count drops and a
`VStack` where it reaches one; a row that is a grid at Large takes the count.
The counts, Large to accessibility:
- Diaper and Feeding screens' quick-add 3/2/2/2/1; Events quick row and `BBStatGrid` (five screens) 2/2/1/1/1.
- Stool colours 4/3/3/3/2; Feeding sheet types 3/3/3/2/2 and breast sides
  3/2/2/2/1; Diaper sheet types and Sleep sheet locations 3/3/3/3/2; Add Event
  types and moods 3/3/2/2/2; Sleep sheet types two at every size.
- Profile sheet feeding 3/2/2/2/1; profile sheet and onboarding gender
  2/2/2/2/1.

Four rows keep a count with less than the 8-pt spare, each measured with and
without Bold Text, and measured again whenever its words change in any locale.
The stool row at Large: «Коричневый» fits a quarter of 320 pt; three columns
would set the default Diaper sheet's seven swatches 3 + 3 + 1 on every phone.
The profile edit sheet's feeding row at Medium and Large: «Смешанное» fits a
third of the sheet at 320 pt, and is the same word at the same size it always
was. The Feeding screen's quick-add row at Large («Сцеженное», 5.4 pt with
Bold Text) and the Feeding sheet's breast sides at Medium and Large
(«Izquierdo», 4.0 and 0.7 pt with Bold Text) keep three, because fewer columns
would change the default screen on every phone. Side padding is what keeps
three quick tiles at Large on 320 pt: 8 pt on the Diaper tile (16 above and
below), where 16 broke «Грязный», and none on the Feeding tile, where 8 broke
«Сцеженное». The Feeding tile's caption keeps 4 pt a side of its own, so a
caption on one line keeps clear of the tile's border; es «Agregar manualmente»
on 402 pt and ru «Добавить вручную» on 375 pt set on two lines.
The breast-side chip sets its glyph 4 pt from its word, not the default 8. In
one column a quick tile keeps its shape: glyph above word, centred,
full width. The profile edit sheet's gender and feeding rows and onboarding's
gender row, measured at a 320-pt width, drop to one at accessibility sizes;
the profile feeding row already takes two from xLarge, where «Смешанное» no
longer fits a third of that width. Home's quick actions are the one
equal-column row whose count follows the width (`QuickActionsLayout` in
`DashboardView.swift`): below the accessibility sizes they stand four in a row
while every action's word fits a quarter of the card as drawn, measured live
in the app's language, at the text size and with Bold Text, else two by two;
one column at accessibility sizes. A tile is as wide as its word or its 60-pt
plate, whichever is wider. At Large that is four on 375 pt and wider; on
320 pt ru goes two by two, where «Подгузники» (71.1 pt) misses a quarter (64),
and en and es, whose widest tile is the plate, stay four.

`BBPrimaryButton` and `BBSecondaryButton` (`DesignSystem/Components/BBButton.swift`)
keep their label md 16 inside each side and sm 8 above and below, at least
56 pt tall. The label (`BBButtonLabel`) is centred and wraps between words with
no line limit, so the button grows to hold it: on a 320-pt screen at Large the
ru trial offer takes two lines. `ViewThatFits` over the label set one word a
line picks the first shape that fits: with the glyph, without it, and only for
a word wider than the whole room (ru «Экспортировать» at AX2 on 320 pt) the
AX1 size, then xxxLarge's — never cut, broken inside a word or shrunk. While
it loads, the button shows its spinner alone. `BBButtonLabelFitTests` pins the
shapes to the words' widths, Regular and Bold Text, where SwiftUI sets the
semibold label heavy (DECISIONS 2026-11-07).

A title with one trailing value is a `BBValueRow`
(`DesignSystem/Components/BBValueRow.swift`): Settings' Premium row and its
badge, the measure sliders' and the bottle volume's figure, `BBProgressCard`'s
figure, Export's category «0» and a plan row's badge.
The value keeps its one-line width and the title wraps beside it, between
words only; at accessibility sizes the value stands under the title, lined up
with the title's text: where a glyph leads the title (`BBProgressCard`), the
`bbValueRowTitle` alignment guide marks the text, so the figure starts past it.
`.byFit` keeps the value beside only while the title fits one line next to it,
else under it at any size. The paywall's plan rows take it, so a price keeps
one line with its period: at xxxLarge the savings badge
left the yearly price room for «$39.99 /» alone (en on 320 pt, ru on 375 pt),
and on 320 pt in ru the price broke inside the number; in all three the badge
now stands under the price. `.byWords` keeps the value beside while
every word of the title stays whole next to it, the title wrapping between
them, else under it: `BBProgressCard`'s figure and glyph grow with the text
(`BBProgressCard.Face`, all relative to `.body`, the figure 13 : 14 with its
title), so a size alone cannot say whether a word still fits; the title's ideal
width is its widest word (`WidestWordIdeal`), which `ViewThatFits` reads. On
320 pt the closest is es «Sueño» beside its widest sleep line at xxxLarge with
Bold Text, 2.3 pt to spare. Under its title the value is offered only the
width left past the mark (`UnderTitle`, a `Layout`): a stack aligned on the
mark shifts the value but offers it the row's whole width, and at AX2 the ru
sleep line with Bold Text then ran past the card's inner edge instead of
wrapping; now it wraps between its words. The medication menu's label stands above
its menu at every size, not beside it below the accessibility sizes: a long
running name squeezed it. The Export format tiles keep 8 pt a side inside the
outline and take the taller tile's height, so the two stay one row. The
caption under them names where the doctor's PDF is from the tab's and the
row's own keys (`ExportDoctorHint`), so it follows a rename of either.

A Settings switch with a line under its title (`SettingsSwitchRow`, in
`Features/Profile/SettingsRows.swift`) is the system switch row while every
word of its title and its line keeps whole beside the switch, else the switch
stands under the line at the title's x, sm 8 under it, and under at every
accessibility size: ru «Статистика использования» misses beside it from
xxxLarge on 320 pt. Under, the visible texts are hidden from VoiceOver and the
switch carries them as its label, so it still reads as one switch with both.
With no line (`hint: nil`, the sleep reminders' plan switches, whose names
say when they come) it is the title alone.
At the accessibility sizes the system Label in a List starts the first line
of every text it holds past its icon's column (53 pt at AX1 and 59.7 at AX2,
of a 256-pt row on 320 pt), so a first word wider than that line's room breaks
inside itself; below them the texts keep a column beside the icon, where any
word can miss. So a Settings row's icon and texts (`SettingsRowLabel`: the
switch rows under their texts) stay the system Label while every word of the
texts fits beside the icon, else set the icon on its own line above the
texts, xs 4 apart, chosen by fit at every text size the app allows (it stops
at AX2). More's rows below the first (`ListTitleRowLabel`)
do the same over their title, and a word wider than the whole row under the
icon is drawn at AX1's size, then xxxLarge's (es «Medicamentos» with Bold Text
at AX2 on 320 pt), so it breaks only if it misses the row even at xxxLarge.
A Settings switch row steps the same way under its icon: a title word wider
than the row (sv «Användningsstatistik», 295 pt at AX2 in a 256-pt row on
320 pt) sets the title at AX1's size, then xxxLarge's, and the line under it
steps only if one of its own words still misses (`SettingsRowTextSizes`, the
sizes one shape draws at).
Neither can measure the system row it draws: at those sizes a Label's ideal
width is its icon's column alone, and a switch whose label answered a custom
ideal stood its List row as tall as that label's ideal. So each draws the
plain system row and answers `ViewThatFits` from hidden copies
(`ProbedIdealWidth`): the same switch row one word a line, or the icon's
column plus the texts one word a line in the body font the Label sets on its
title. Settings' baby row (`SettingsBabyRowLabel`) goes the same way at every
text size: the avatar beside the name and the age while a hidden copy of the
row one word a line fits, else the avatar and the chevron on a line above
them, sm 8 apart; on 320 pt «Александра» goes under from xxxLarge. The age's
no-break space keeps «11 месяцев» one word in that copy, but a glued phrase
wider than its line is broken at the no-break space, so it is the row's room,
not the glue, that keeps it whole beside the 56-pt avatar.

The medication reminder switch (`MedicationReminderCard.reminderSwitch`)
stands as a Settings switch row: the system switch row while every word of its
title keeps whole beside the switch, else the switch under the title at its x,
else also the bell on a line above; one switch with the same identifier in
every shape, carrying the title for VoiceOver. The weekly chart's month title
(`BBCharts`, `monthHeader`) sits between the week buttons while the widest
word of every title the header can show that year (each month, each week
across two months, December into January) fits there, else on its own line
above them; the buttons keep their 44-pt tap zones. Its ideal width is that
probe's (`WidestWordIdeal(holdsIdeal: true)`) and its digits are even
(`monospacedDigit`), so the layout never changes from one week to the next.
`startingWeekOffset` opens the chart on a past week. The Growth insight
cards' titles (`InsightCardTitle`), the report cards' headers
(`ReportCardHeader`, `ReportRow.swift`) and the headings of the growth and
widget showcases and the notifications page are
`BBSteppedText` (`DesignSystem/Components/BBSteppedText.swift`): title3 that
wraps between words and steps to AX1's size, then down to Large's, only where
a word misses the whole width. The badge or glyph beside a title takes a line
of its own before the title steps. The insight titles measure a word that
already holds a hyphen by its parts. `RowAndHeadingWordFitTests` hosts these
views and the other switches beside a text (the feeding timer, the export
categories, the optional measure) with the app's typesetting and reads the
drawn lines back with Vision (`DrawnTextReader`) in the 15 languages at 320
and 375 pt, with and without Bold Text, at the simulator's text size.

A row of content-sized parts whose fit changes with the width or the running
time takes its shape from the fit instead, with `ViewThatFits`: the row while
it fits, else stacked. The Feeding timer's side pills stand three in a row while the row
fits the card, else one per row; in es the row is wider than the card on a
320-pt screen from Medium up. Every timer card in the app takes its shape from
`BBTimerFit` (in `DesignSystem/Components/BBElapsedTimer.swift`): the
Feeding and Sleep cards' `BBTimerCardHeader` (label over title), Home's
`ActiveTimerCard` (title over subtitle, its icon plate beside; feeding only)
and `SleepTimerHeading` (in `SleepLogCard` and
Home's `BBNextSleepCard`; the title alone, plain below the accessibility
sizes so that it is measured as a whole line) set what is
running beside the timer while the two fit one line, else above it. The
timer's width follows the elapsed time (hours past an hour of sleep on the
Sleep card and Home's sleep card, three-digit minutes past 100 minutes of
feeding), so `BBTimerFit`
draws both shapes from one `TimelineView` clock, and each fit check reads the
digits on screen. Home's card, whose title and subtitle stand in one column,
stacks at Large on a 320-pt screen whatever the time. The pills and the timer
rows stack at accessibility sizes on any width, so the running cards keep one
shape at the largest text. The Diaper
screen's Today row puts the norm chip under the title at accessibility sizes
by the text size: its words hold at 320 pt at every size below, so no width
changes the answer. The Growth gain card sets its number («+210 g/week») and
the interval («over 9 days») on one row while both fit whole, else the
interval under the number. Squeezed beside the interval, the number broke at
its slash. Alone, it still breaks there, its only break, where it outgrows
the line: at AX2 on a 320-pt screen in en and es. Home's Today feeding card
sets the time since the last feed («59 мин назад») beside its plate while
each word of it fits the room there, wrapping between words, else on its
own line under the plate. In two columns on a 320-pt screen that room is
about 32 pt of text at Large. `WordWrappingText` (in `BBCard.swift`) gives
`ViewThatFits` the widest word as the text's ideal width, so the check is
about words, not the whole line. `BBEventRow`'s title and subtitle are
measured the same way, and so is the paywall's feature card
(`PremiumFeatureList`): its texts stand beside
their 34-pt icons while every word of every row fits there, else every text
goes under its icon and check, as at every accessibility size. The card takes
one shape for all four rows, as the Nutrition card does: where the longest
word of any row misses the room beside, the whole list goes under
(`SideBySideIdealTests` pins Large on 320 pt beside). Where
even under its icon a row's widest word would not fit the line (a long
compound at an accessibility size on 320 pt), the list steps its text down
through the same sizes as the percentile label (`PercentileLabel.steps`), all
rows together and never above the reader's own size, so no word breaks
inside itself. `SideBySideIdeal` (in
`DesignSystem/Components/SideBySideIdeal.swift`) does it for a label | Spacer
| value row: its ideal width is the least at which the stack's own split (the
less flexible text offered half the room, the other the rest) leaves each
text its widest word, and a concrete width passes through untouched, so a row
that fits lays out as the plain stack. The Nutrition card's three rows take
one shape together through it: all beside while every row keeps its words
whole, else all stacked as at the accessibility sizes (ru at xxxLarge on
320 pt, and at xxLarge with Bold Text). Its hidden measuring copies take the
drawn `multilineTextAlignment`: wrapped flush right, a text reports about a
space more width. Home's growth card takes one shape for its rows the same
way (`GrowthSummaryRow`): all beside while every row keeps its words whole,
else every value under its label, as at the accessibility sizes; the line
asking for a second weighing is prose and does not count. Growth's history
row (`GrowthEntryRow`) sets its date as `BBEventRow` sets its time: beside the
values while every value and word keeps whole there, else on a line of its
own under them, and under at the accessibility sizes. The weight and the
length stand side by side while both fit whole, else one under the other; a
value is never shrunk or cut, and the row's shape makes the room for it. The
diaper norm editor's stepper card
(− digits +) keeps the column's xl inset, as Save: with xl between each
symbol and the digits and inside the card it needs 313 pt with «12», 2 more
than a 375-pt column leaves. Where that misses, the card takes the column's
width, and its four gaps, the two inner sides and the two beside the digits,
share what the symbols and the digits leave, equal and md at least: 31.4 pt
each on 375 pt and 17.7 on 320 at Large. Below md the digits shrink.
The digits are sized before the gaps (`layoutPriority`): the stack's equal
offer would shrink them above Large while the gaps still had room. The
editor scrolls once its content is taller than the sheet (above Large on a
320-pt phone) and does not bounce where it fits. The weekly card's
three value rows (feeds, sleep, gain) take one shape together: each on one
line, its delta at the row's end, while every shown row fits there at full
size, else all three with the delta under the value, as at the accessibility
sizes, where they always stack. A shape per row would break the deltas'
column, and nothing shrinks. The lines that wrap (the expanded details, the
gain line without a figure, the first-week and days lines) sit in
`WrapsToWidth`, which asks for no width when measured for its ideal width,
so only the value lines decide. At Large, with
sleep «14 h 20 min» and a delta of «1 h 45 min», the rows stack on 320 pt in
every language and take one line in en and es from 375 pt, in ru from 402;
on 375 ru takes one line while the sleep delta is under an hour.

Sheet titles follow the same rule, through `bbSheetTitle` and `BBSheetHeading`
in `DesignSystem/BBTheme.swift`, which take the same `BBSheetTitlePlacement`.
With the default, `.barUpToLarge`, used by the five add sheets, the question,
visit and medication form sheets and the profile edit sheet, the title sits in
the bar up to Large, on one line, shrinking to fit between the bar's buttons
down to 13/17 of its size (13 pt at Large, the sheets' caption size). Above
Large, where it would stay at its Large size while the sheet's text grows,
the bar shows no title; the sheet's first content line, `BBSheetHeading`,
shows it at the sheet's text size and carries the header trait, so VoiceOver
reads it once. The dose sheet passes `.content`: its title is the
medication's name, which the parent wrote and no length holds, so it heads
the content at every size and wraps. The sleep question sheet passes it too:
its titles are whole questions, and two can share the sheet, each with its
own heading. The modifier and the heading go together
with the same placement: the modifier alone leaves no title where the bar has
none, the heading alone shows it twice. The diaper norm editor, with Close
alone in its bar, does the same without the helper: above Large its bar shows
no title, and its first heading, «Норма в день», takes the header trait.

Screen titles go by fit. The eleven scrolling screens with a large title
(Feeding, Sleep, Diapers, Events, Growth, Medications, Recent activity,
Export, the report, More, Profile) set it through `bbScreenTitle(_:)` and put
`BBScreenHeading` first in their content stack
(`DesignSystem/Components/BBScreenTitle.swift`). More and Profile are Lists:
their first section is `BBScreenListHeading`, the heading in a row with no
insets, background or separator, lg above the next section; where the bar
holds the title the section has no row, so the list starts where it did. The bar sets a large title
on one line and cuts its tail, so `BBScreenTitleFit` measures the title's
line at the bar's face (largeTitle bold at the current size, capped at AX2)
against the bar's room, W − 32 below 414 pt and W − 40 from 414. The width
comes from a `GeometryReader` around the content, in the same layout pass,
so no frame shows one shape and then the other. Where the title fits, the
bar keeps its large title and the heading draws nothing, not even stack
spacing. Where it misses, the bar goes inline and the heading shows the
title: largeTitle bold, wrapping between words, stepping to title1, title2
and title3 while its widest word misses the width with sm 8 to spare
(`WidestWordIdeal`'s `spare`), then title3 capped at AX1's size and on down
to Large's (sv «Sömnpåminnelser» at AX2 on 320 pt). The system's Bold Text
sets these faces heavier than a measure can ask for (es «Medicamentos» in title2 at AX2:
about 290 pt against 288 on a 320-pt screen), so title3 is the step the
heading lands on there. `EmptyStateView`'s title steps the same way: drawn
at AX1's size, then xxxLarge's, while its widest word misses the card's line
(es «medicamentos» at AX2 with Bold Text on 320 pt); its subtitle keeps the
size. The bar's principal item then holds a 17-pt
title, hidden (opacity 0, out of VoiceOver) until the heading's last line
has passed under the bar; the heading reports that through an environment
closure, from `onGeometryChange`, comparing its bottom in window coordinates
with the bar's bottom, which the modifier's `GeometryReader` reads the same
way. Window coordinates on both sides because inside a List row a named
coordinate space of the screen's resolves as the window. A List also takes
the row out when a fast scroll carries it past the top between two frames,
with no last report, so the heading reports itself gone when it disappears
and where it is when it appears again. The principal item stays in the bar while
hidden because an empty one lets the system draw its own inline title, cut.
`navigationTitle` is set in both shapes, for the next screen's back button
and the app switcher. CoreText measures a title about 3 % wider than the
bar draws it, so a few titles leave the bar a size before the bar would cut
them, never after.

The sheet bars' buttons are glyphs, through `BBBarButton`
(`DesignSystem/Components/BBBarButton.swift`): × for Cancel and Close in the
secondary ink, ✓ for Save, a pencil for Edit (the visit sheet's, and the
pushed medication screen's, which takes the same button). The New Feeding
sheet's confirm is ▶ (`.startFeeding`) while Start Timer is on, the same act
as its bottom button «Start Feeding», and ✓ when it is off; both follow the
toggle. On iOS 26 the bar draws each glyph in a glass circle and the confirm
(✓ or ▶) is the prominent one, a primary fill with an on-primary glyph,
dimmed by the system when disabled. Before iOS 26 the glyphs stand bare, the
confirm and Edit in the primary ink and a disabled Save in the secondary one.
Each button's VoiceOver name is the app's word (`button.cancel`,
`button.save`, `button.start_feeding`, `button.close`, `button.edit`), set
explicitly: a glyph's or a role's default name is read in the device's
language. Every other icon-only button in a bar names itself the same way:
the Feeding, Sleep, Growth and Events add buttons take their add sheet's
title, the Diaper one `diaper.add`. The norm editor's × is Close, because its
− and + write the goal at once; they carry `diaper.norm.a11y_decrease` and
`diaper.norm.a11y_increase` with the goal as their value, so VoiceOver reads
the new number after a tap. With a glyph on each side the title has 174 pt at Large on a
320-pt phone in every language, so a title of at most 166 pt at 17 pt
semibold stays whole there.

An entry sheet's big Save sits under its form, outside the scroll, in
`BBSheetFooter` (`DesignSystem/Components/BBSheetFooter.swift`): it holds the
footer's insets and ground and drops its content while the keyboard is up:
gone at will-show, back at did-hide, so it is away through both slides too.
Only a keyboard standing over 100 pt on the screen counts
(`BBSheetKeyboard`): the short bar an iPad shows over a hardware keyboard
leaves the footer in place. New and Edit Medication, Log and Edit Dose,
Diaper, Event, Feeding, Sleep and the baby's profile take it. Pinned, the
button rode up on the keyboard over the next field; while typing, the bar's ✓
saves. The medication, dose and event bars' ✓ carry `medication.bar_save`,
`dose.bar_save` and `event.bar_save` for the UI flows. Growth and the diaper
goal editor keep their Save at the end of the scroll, where it cannot cover a
field.

iOS scrolls a focused field above the keyboard, but not a line that appears
under it while typing. The medication form's «Most doses in 24 hours» range hint
is such a line, the only one on a keyboard-raising field of the medication and
dose sheets.
The field, its hint and the divider under them are one block with an id; a
`ScrollViewReader` scrolls that block's bottom to the keyboard's edge when the
hint appears while the field is focused, and on `keyboardDidShow` when the field
is focused with the hint already up. That second scroll waits 0.4 s: the system
ends the keyboard's rise with its own 0.3 s scroll of the field into view, and a
scroll made during it is dropped. `MedicationFormKeyboardTests` checks it
against the simulator's real number pad, with the form presented as a sheet as
the app presents it: hosted full-screen, the form sat higher and hid the bug in
two of the three languages.

The widget extension bundles its own small catalog, `WidgetResources/Colors.xcassets`,
holding the brand colorsets it uses. It cannot share the app's catalog: that
path sits inside the tree the app target already scans, and XcodeGen then
dedupes the file references and ships an `.appex` with no Resources build
phase — the same trap the localization JSONs are laid out to avoid. The
pre-build script `cmp`s both copies and fails the build on drift.

## The growth engine

`BabyBloom/Core/Growth/` is pure domain logic — no SwiftData, no model
context, no SwiftUI. It works on `WeightMeasurement`, not on `GrowthEntry`,
which is what makes it trivially testable. Each file answers one clinical
question, and each carries its source in its header:

| File | Question |
|---|---|
| `WHOGrowthStandard` | How big is this baby? Weight-for-age percentile from published LMS coefficients (0–24 mo); length-for-age in `WHOGrowthStandard+Length` (same LMS code path, its own denser grid), read by the pediatrician report (`DoctorReportSummary`). |
| `WeightVelocity` | Is enough going on? Gain against WHO 1-month weight-velocity increments. |
| `GrowthTrend` | Is the baby holding its centile channel? Centile-space movement in EITHER direction — NICE faltering-growth thresholds for a fall, a flat two spaces for a rise. |
| `NewbornWeightLoss` | The first two weeks, measured against birth weight — where a percentile is the wrong and actively frightening instrument. |
| `FeedingAdequacy` | Is the baby getting enough food? Gain + feeds + wet nappies. |
| `StatusWord` | Which word does a parent read for one of those signals? |

`GrowthEntry` rows become `WeightMeasurement`s through one accessor,
`[GrowthEntry].weightMeasurements`, and that accessor is the engine's door:
it drops entries with no weight AND entries dated more than a day ahead of the
device clock, so a future-dated or clock-skewed row carries no verdict while
still showing in the measurement history (DECISIONS 2026-09-05).

**Which two weighings a verdict is measured over is one rule, in one place:**
`WeightVelocity.pair(in:)`. It takes the newest weighing and walks backwards
to the most recent earlier one at least `minimumIntervalDays` away, so a tail
of weighings too close together to measure is absorbed into a longer interval
instead of silencing the card. `WeightVelocity.latest` and `FeedingAdequacy
.window(for:)` call it; `consecutiveBelowReference` chains the same backwards
walk to find each interval's start. That shared walk is what keeps the three
day counts on the Growth screen describing one period
(see DECISIONS 2026-09-05). `GrowthTrend` is the exception and stays one: it
answers a months-long question and owns its own window rules.

**The newborn window outranks every gain verdict, through one predicate.**
`NewbornWeightLoss.gainDeferral(birthWeightKg:birthDate:measurements:now:)`
answers "is a gain verdict withheld, and why". A newborn's physiological dip
lands below every velocity reference, so while it returns non-nil no surface
may report a gain at all: `FeedingAdequacy.assess` returns
`Signal.deferredToNewbornWindow` (which `warrantsBreakdown` cannot fire on and
`StatusWord` renders as `.firstWeeks`), `GrowthView` hands the case itself to
`WeightGainCard`, and `NotificationManager.shouldRaiseGainSignal` refuses
`growthGainLow`. Three consult sites, one predicate — the gate lives where a
verdict is EMITTED, and deliberately not inside `WeightVelocity`, which is a
WHO increment table and knows nothing about birth weight.

It returns two cases, because they differ in what the parent can do:

- `.firstWeeksNow` — `windowActive` is true: a birth weight is on file and the
  baby is no older than `observationWindowDays`. This is also what puts
  `NewbornProgressCard` on screen (`analyse` is gated on the same predicate,
  so the card and the rule cannot disagree), and that card holds the verdict.
- `.measuredInFirstWeeks` — the window has closed, but the later endpoint of
  `WeightVelocity.pair(in:)` still lies inside it. Without this the verdict
  switched on the morning after the card vanished, off data that had not
  changed. The card says the weighings are from the first weeks and asks for a
  new one; a new weighing becomes the pair's later endpoint and ends the
  state, so it can never be permanent.

The LATER endpoint, never the earlier one. The WHO 0–4 week row is itself a
birth-to-one-month increment and already contains the dip, so a pair ending at
day 28 is the quantity that row was built from while a pair ending at day 10 is
its losing half measured against the whole. Gating on the earlier endpoint
instead would silence the gain card forever for a baby whose only two weighings
are birth and month one.

`WeightVelocity.consecutiveBelowReference` takes the window's end date as
`intervalsMustEndAfter` and stops the chain at an interval that ends inside it.
The deferral above covers only the NEWEST interval, which is all a card shows;
the notification chains further back, and an interval lying in the dip would
otherwise supply the second half of the "pattern" the count-2 rule exists to
demand independent evidence for.

With no birth weight there is no deferral: `NewbornProgressCard` is absent too,
so nothing would hold the verdict's place. That is the same state an install
from before this feature is in, and the same state «не помню точно» produces.

The medical spine of `FeedingAdequacy`: **weight gain is the only trigger.**
Feeds and nappy counts are context and never raise a concern on their own. If
gain sits within the reference the app says nothing, whatever the other two
say. Do not "improve" this into a multi-signal alarm.

That rule is why `FeedingAdequacy.Signal` has no `.above`: `assess` collapses a
gain above the reference onto `.within`, so the breakdown gate cannot fire on a
baby gaining fast. **The gate's vocabulary is not the parent's.** Every surface
that renders a `Signal` renders `StatusWord.of(signal, band:)` instead, which
takes the `WeightVelocity.Band` for the same pair of weighings and splits
`.above` back out. (`WeightGainCard` is not one of them: it renders the `Band`
directly and always did say "above the reference" — it was the surface the
build-11 contradiction was measured against.) Change the gate and the word
together only if you mean to; they are separate on purpose.

Single-value percentile cards score a weighing at the age the baby was **on the
day it was taken** (`WHOGrowthStandard.percentile(of:correctedBirthDate:isMale:)`),
never at today's age — the same rule `GrowthTrend` has always followed.

**Two kinds of weighing carry no CENTILE verdict, and both are still real data
in the history and on the chart.** `GrowthTrend` drops them from its scored set
and the per-measurement percentile entry points return nil:

- Inside `birth + NewbornWeightLoss.observationWindowDays`. The physiological
  dip is a one-to-two-space fall in centile terms, so the birth weighing
  becomes the trend's peak and ordinary catch-down reads as faltering growth.
  Same rule as the gain gate, on the other verdict over the same days —
  unconditional here, because dropping points degrades to `insufficientData`
  rather than leaving a verdict unheld. The cost is that the first trend
  verdict now lands near day 50 rather than day 28 — three scorable weighings
  spanning 28 days, starting no earlier than day 22.
- Before `correctedBirthDate`. `correctedAgeDays` clamps at zero;
  `correctedAgeDaysIfBorn` returns nil instead, because scoring a preterm
  baby's actual-birth weight against the term newborn curve is a category
  error, not a low percentile. `WeightVelocity` keeps the clamp on purpose —
  an increment table's newborn row is roughly right at catch-up rates.

`GrowthTrend.assess` therefore takes the CHRONOLOGICAL `birthDate` alongside
the corrected one; the newborn window follows delivery, not maturity.

`Baby` also carries corrected age for preterm babies, used everywhere except
newborn weight loss — the physiological drop follows delivery, so it is
counted from the actual birth.

Each verdict card on the Growth screen — first weeks, percentile (including its
out-of-range state), gain, centile trend, nutrition — carries a "?" badge and an
explainer sheet behind it. All five are one mechanism, in
`GrowthInsightCards.swift`: `GrowthExplainer` names the subject and resolves its
icon, tint and copy keys (`<card's own key family>.info_title` / `.info_body`),
and `ExplainerSheet` renders any of them. Every insight card's header is
`InsightCardHeader` (the percentile card's hand-built one too). A title wraps
at the larger text sizes on a narrow screen, and the badge stays on its first
line, as a glyph beside wrapping text does everywhere in the app: a hidden
one-line box in the title's face carries that line's baseline, and the badge
is centred in it. Beside a one-line title that is where the centred badge
always sat.

How a card opens its explainer depends on what its own tap already does:

- **Unlocked** — the card is wrapped in `ExplainerCard`, which makes the WHOLE
  card open the sheet and *injects* the badge (`InfoBadge` draws only when the
  `hasExplainer` environment value says one is wrapping it, so a card rendered
  anywhere else cannot advertise an explainer that is not there). It is a
  `contentShape` + `onTapGesture`, deliberately **not** a `Button`: a Button
  flattens its label into one accessibility element and would destroy
  `NutritionSection`'s one-stop-per-row structure. Non-visual access is a named
  action (`explainer.action`) carried by `InsightCardTitle` — the card's title,
  an element that certainly exists and the place the "?" sits — which reaches
  the sheet through the closure `ExplainerCard` puts in the environment.
  Nothing is attached to the container itself.
- **Locked** — a `BBLockedCard`'s tap sells Premium and keeps it. The badge
  is its own button there (`InfoBadgeRole.control`, a 44pt target held out of
  the layout by negative padding), and because that button is inside the sell
  Button's label it is invisible to VoiceOver, so the same named action is
  attached to the card. `sell()` refuses to run while the explainer sheet is up,
  which is what makes a double activation impossible rather than merely
  unobserved.

Every Growth-screen state held back by a missing WEIGHING names that and
offers the action that resolves it — first weeks, gain, centile trend and
nutrition through `HintWithAddWeighing` (hint + CTA), and the measurement
history's `EmptyStateView` with the same button stacked under it. States
missing feeds or nappies (the per-row "мало данных", the breakdown's no-data
line) carry no weighing CTA — their resolving action lives on other tabs. The CTA opens
the same `AddGrowthSheet` the "+" opens. The action travels the way the
explainer's does, through the environment (`\.addWeighingAction`, set once by
`GrowthView` for the whole screen), so `AddWeighingButton` draws itself ONLY
where something can answer it — a card rendered in a dump or a preview shows
the hint alone, and `HintWithAddWeighing` reads the same value so the stack
does not reserve a row for a button that will not be there. It is a real
`Button` inside `ExplainerCard`'s tap gesture: the child control answers the
tap first, so the CTA opens the sheet and the rest of the card still opens the
explainer, and unlike the "?" badge it is its own VoiceOver element. The gain
and nutrition cards take `hasWeighing` and ask for "one more weighing, N days
after the previous one" once anything is on file — phrased against the previous
weighing rather than the first, which keeps it true for two weighings taken on
the same day (nutrition's empty state covers that case too).

**The gain card's two newborn deferrals are not empty states, and only one of
them carries the CTA.** Both have plenty of data — see the gate above — so
neither reads `hasWeighing`, which the deferral outranks. `.firstWeeksNow` has
no button: `NewbornProgressCard` is on the same screen by the same condition,
it is the card holding the verdict, and its own empty state already asks for
the weighing. `.measuredInFirstWeeks` has one, through the same
`HintWithAddWeighing`, because that card is gone by then and a weighing is
literally what ends the state. No card on this screen shows two CTAs.

**The weight chart is drawn on an AGE axis, over the WHO corridor.**
`WeightChartView` (Swift Charts) takes `[WeightMeasurement]` — already through
the engine's door, so the chart plots exactly what the cards below it score —
plus `correctedBirthDate`, `birthDate` and the sex, and places each point at
its age from the corrected birth rather than at its index in the list. That is
what lets a band mean anything: the corridor is a function of age, and evenly
spaced points would sit over the wrong part of it. The time axis is LABELLED
in calendar dates (corrected birth + age, so the spacing is the same), the
weight axis in kg, and a readout above the plot states one weighing — weight,
date, chronological age at that date from `birthDate`. It shows the latest by
default; a tap selects the weighing nearest the tap in screen space, marked
with a rule, and any change to the measurements resets it to the latest
(DECISIONS 2026-09-23). `WHOCorridor.samples(fromAgeDays:toAgeDays:isMale:)` is the
shared sampler, pure and unit-tested, and it carries the two clinical clamps as
geometry: **the band starts at age 0**, never earlier — a preterm baby's
pre-due-date weighings keep their negative ages on the axis and get no band
beneath them, the drawing face of `correctedAgeDaysIfBorn` returning nil — and
**it stops at `maxAgeDays`**, past which the chart draws the line alone. The y
window spans the baby's weights *and* the band, so neither is clipped. One
weighing is enough to draw (the chart widens to a 28-day window around it),
which is what every fresh install has, and the corridor is free for everyone —
the showcase page promises it before anyone has paid. The x window — whole
days of age, widened to the first and the last weighing — is
`WeightChartWindow` (`Core/Growth/`), and the pediatrician report's chart
draws from it too, so the PDF shows the stretch of the corridor the parent
sees on the screen.

VoiceOver reads the weighings, not the marks. Each weighing has an invisible
24-pt element on its dot, placed in the chart's overlay through the
`ChartProxy` (`spokenWeighings`), that reads the readout's words: the date and
age as its label («Nov 25 · 1 week»), the weight as its value («3.45 kg»),
oldest first, two weighings on one day in the list's order. The point marks,
the band, the median, the line and the rule are all hidden: Swift Charts merges
marks that stand closer than its element width into one element it words
itself, in the device's locale («13 Nov 2023 at 00 to 20 Nov 2023 at 00»,
«3,4 to 3,18, 2 values»), and no API turns that off. With every mark hidden
the chart has no Audio Graph (DECISIONS 2026-11-06). The elements sit under the
tap layer, so a tap still selects.

`showsWHOCorridor` exists for a caller that ever reuses this shell for height
or head circumference: those are different tables, and a weight corridor under
a length is the wrong standard, not an approximation.

**The percentile card is `PercentileCard` (`Features/Growth/`), and it is
shared with onboarding.** `GrowthView` wraps it in the `ExplainerCard` above —
that wrapper is what injects the "?" — and passes two caption lines; the
onboarding showcase page renders it bare, with one caption line and
`tone: .neutralOnly`. Its figure is the percentile itself,
`PercentileReading.badge` («61», «> 97», «< 3»), in `textPrimary` under
«Weight Percentile», and the two are one VoiceOver element; there is no band
word. The label is `PercentileLabel` (same file), in a fixed column, everything
the 64-pt ring leaves with sm 8 between: it wraps between words at the
reader's size and steps to AX1's size, then xxxLarge's down to Large's, only
where a word misses that column (de «Gewichtsperzentile» at AX2 on 320 pt). The ring beside it draws the reading in its tier tint (`percentileTint`),
carries no number and is hidden from VoiceOver, because the figure states what
it pictures. The tone is the only behavioural difference: below the 3rd
centile or above the 97th the ring takes the neutral `textPrimary` instead of
`BBAlert`, while the figure is unchanged (DECISIONS 2026-09-21). It is one view
rather than two because a hand-copied card stating a clinical figure is a
drift this project has already paid for.

## Onboarding

Ten pages, and **the enum's case order is the flow**:
`OnboardingStep` — welcome, name, birth, schedule, feeding, growth, fact,
growthShowcase, notifications, widgets. `OnboardingStep.flow()` is that
list, and `next`/`previous` walk it.
The pages after welcome up to `growth` are the quiz (`isQuiz`, progress bar,
shared bottom nav; `quizProgress()` 0.18/0.40/0.62/0.82/1.0); the four info pages after
`growth` — fact, growthShowcase, notifications, widgets — are not, so
inserting or reordering among them touches neither `quizProgress` nor the nav
(DECISIONS 2026-09-01).

**The schedule page** (`SchedulePage`) asks the usual wake time
and bedtime right after Birth, whose date and weeks give the defaults. It is
`SleepScheduleEdit` with nothing stored: `OnboardingView` holds `Saved` (nil =
the age's default) and the held times in `@State`, builds the edit at the
corrected age from the birth page's answers and settles it when that age
changes, so a time the parent never touched follows a new birth date and one
they changed stays. The pickers (`BBScheduleTimes`) and the fit check
(`BBScheduleFit`, without "not saved") are the schedule screen's, ids under
`onboarding.schedule.`; Next waits while the check shows
(`OnboardingView.scheduleFits`), and the preview (naps, first nap, night)
hides while it does. The nap count is not asked. `createAndFinish` passes the
`Saved` to `OnboardingBabyBuilder.build(schedule:)`, which stores only the
parent's times, so a default keeps following the age; Home then opens on the
card's empty state, the base plan's next slot; from 5 minutes past that time
(only bedtime can be, with no record) the hero labels it as the plan's
(`nextsleep.in_plan_soft`) and the card still names no amount. The welcome
page shows the day plan's promise under the name, and the notifications
page, three facts of the pool and the last page take the `onboarding.plan.*`
texts.

Onboarding sells nothing and needs nothing from the store: no product load, no
price, no plan, no Premium page, and no `SubscriptionManager` in any of its
views (`OnboardingFlowTests` hosts every page through the flow's switch without one). The last page,
`WidgetShowcasePage`, says what is free in
`OnboardingFreeCard` (fixed strings, no icons, lock or price; nothing says
Premium) and its button is the end of onboarding: it calls
`createAndFinish()`, which tracks `onboarding_completed`, builds and saves the
profile, refreshes the widget and hands over to Home 0.4 s later; its
`isCreating` guard keeps the button disabled from the first tap, so a second
tap cannot create a second profile. `BabyBloomApp`'s `onComplete` stores when
onboarding ended (`OnboardingEnd`), which the offer rule reads. A subscriber
on a new device is Premium on Home without a step of onboarding: entitlement
is resolved by the app root (see Premium), not by any page. The step is
`@State` and never persisted, so a kill restarts the quiz at welcome, a
suspend keeps the answers, and an update from a version with more pages has no
stored step to land on (DECISIONS 2026-11-20).

A page with Back (Name, Birth, Schedule, Feeding, Growth) is built by
`onboardingBackPage(onBack:content:)`: Back stands in the readable column and
the page's scroll area starts sm 8 under it, clipped there, so scrolled text
never passes under Back or the status bar; Next stands under the scroll view,
never over it. A page with no bar clips its scroll area at the top safe-area
edge. The progress bar, the shared nav and the pinned buttons take the
column's width.

`OnboardingView` stacks one `OnboardingBackground` under the page switcher in
a `ZStack`, which lays every child out in its own bounds, so one child larger
than the screen would widen every page. The ground therefore takes exactly the
size it is offered: its blobs, larger than a small phone, are drawn in an
`.overlay` of the ground colour, never as layout children. A page with a
button of its own puts its content in `onboardingCenteredScroll` (centred
while it fits, scrolling at the accessibility sizes on a small phone) and the
button under it, outside the scroll, so the button never leaves the screen;
the name page passes `keepsFieldInView`, so where the room the keyboard
leaves cannot show its focused field whole with sm clear above Next (a
two-line title with Bold Text) it scrolls just that far, and where it can,
nothing moves;
the quiz pages scroll above the shared nav. `OnboardingPageLayoutTests` pins
the ground's size to its proposal, portrait and landscape, and, in a window
shorter than the content, the button inside the screen (DECISIONS 2026-11-06).

The welcome cards, the notifications and growth-showcase bullets and the
feeding rows are each one `ViewThatFits(in: .horizontal)` over the page's
whole set: beside their icons while every word fits there, else every text
under its icon. The beside texts are `WordWrappingText`, whose ideal width is
the widest word's, so the choice follows the language, the width and Bold Text
rather than a text size. The two bullet lists are one view,
`OnboardingBulletList` (`Features/Onboarding/OnboardingHelpers.swift`), each
page giving its tint.
Every feeding row draws the check (opacity 0 where unselected, hidden from
VoiceOver), so the shape does not follow the selection. `BBOptionalMeasureToggle`
chooses the same way between its switch beside the texts and under them, and
the feeding subtitle (`FeedingHint`) steps down from the reader's size to
AX1's, then xxxLarge's, only where one word misses its column. The setup
pages' titles (name, birth, feeding, growth) and the paywall hero's are
`BBSteppedTitle` (`DesignSystem/Components/BBScreenTitle.swift`): title1,
stepping to title2 while the widest word misses the column with sm 8 to
spare, as `BBScreenHeading` steps, then a `BBSteppedText` in title3, which
steps to AX1's size and down to Large's (fi «nukkumaanmenoajat?» at AX2 on
320 pt). Under its icon a bullet of `OnboardingBulletList` is a
`BBSteppedText` too, for a word that misses the card even there.
`OnboardingWordFitTests` pins the shapes in narrow windows at Large and, when
the simulator runs at AX1 or AX2, every word whole on 320 and 375 pt, with
each title's face (the day plan's schedule title included), the plan's
notification bullets and the percentile card's label size, on the showcase and
as the Growth screen sets the card (DECISIONS 2026-11-07, 2026-11-13).

Two of those pages show the REAL product rather than a picture of it.
`WidgetShowcasePage` renders `BabyBloomMediumWidgetView` with a constructed
entry. `GrowthShowcasePage` renders `PercentileCard` with the parent's own
answers: `OnboardingGrowthPreview.state(...)` — pure, unit-tested — scores the
birth weight at day 0 through the same
`WHOGrowthStandard.percentileReading(of:correctedBirthDate:isMale:)` the Growth
screen calls, and returns `.invitation` for the two cases with no honest
number (no birth measurement, and a preterm birth before the corrected due
date). The corridor drawing beside it samples `WHOCorridor` — the same sampler
the Growth screen's chart draws, with the same fill, the same median stroke and
the same `WHOCorridorLegend` underneath, so the parent recognises the real
chart when they reach it. Only the baby's forward line is illustrative: it is
dashed and labelled as a sketch, because it is the one thing the app cannot
know yet. Nothing on either page is seeded, saved or read back.

## Premium

StoreKit 2, three auto-renewable products in one subscription group:
`com.nenita.app.premium.{weekly,monthly,yearly}`. `Nenita.storekit` is the
local test configuration and is wired into the scheme.

**No price, saving or trial length is written into the source.** The paywall
derives all three from `Product` — `displayPrice` and
`subscriptionInfo?.introductoryOffer`. That is what keeps 175 configured
territories correct and what stops the screen advertising a discount it does
not give.

`SubscriptionManager.isEntitled` is the StoreKit truth. `isPremium` is
computed on every access as `isEntitled || override` — not stored — because
`refreshEntitlements()` assigns unconditionally and runs repeatedly (see
below), which would clobber an override written once at init.
Entitlement is resolved by `BabyBloomApp` itself: a root-level `.task` runs
`refreshEntitlements()` during the splash on every launch, and the
`scenePhase == .active` branch re-runs it on every foregrounding — a lapsed
subscription produces NO transaction (it just drops out of
`currentEntitlements`), so `Transaction.updates` can never report expiry, and
without the foreground re-ask a suspended app would serve premium to a lapsed
subscriber until the next cold launch. Screens with skin in the game
(profile, the paywall) still re-ask on appearance; all of these are
idempotent reads of the same source.
`restorePurchases` deliberately reports off `isEntitled`, so the override
cannot fake a restore. `hasResolvedEntitlements` says whether StoreKit has been
asked at all: before the first `refreshEntitlements()`, `isEntitled == false`
means "not asked", which is indistinguishable from "not subscribed". Anything
that BRANCHES on entitlement — sell or do not sell — must wait for it; anything
that merely gates a feature reads `isPremium` and lets the gate close itself
when the answer arrives.

**The paywall and its selling half.** The selling half is two views in
`PlanPickerSection.swift` over one `PlanPickerState` (the selected plan and
whether the first product load returned), which the host owns:
`PlanPickerSection` holds the plans, prices, restore and legal footer and goes
inside the host's ScrollView; `PlanPickerCTA` holds the trial promise and the
buy button and goes *below* the ScrollView, so the button is on screen at
every text size up to AX2 (DECISIONS 2026-10-28). `PaywallView`, the one
paywall, raised as a sheet from every site below, composes both. It shows
the CTA only while it is selling and the load did not fail; the section's
retry card stands alone then. The section has no
"purchased" callback: reacting to entitlement is the host's job, because
entitlement arrives from a purchase, from `restorePurchases()`, from
`Transaction.updates`, or from the user having subscribed before the screen
ever opened, and a callback on the purchase button covers only the first.
**The paywall waits for `hasResolvedEntitlements` before showing either
half** — selling on an unresolved answer is the defect. It refreshes
entitlements in its own `.task`, then shows the plans to a free parent or
swaps the section for its active badge, and navigates nowhere: a subscriber is
never sold to, and nothing waits on the purchase to move on. It shows no empty
gap while it waits.

What is gated: three cards on the Growth screen — `WeightGainCard`,
`CentileTrendCard` and `FeedingBreakdownCard` — each falling back to a
`BBLockedCard` (`DesignSystem/Components/`) built from the SAME title key,
which is why an e2e assertion on that title proves nothing without
`-BBForcePremium`. Export, gated at the navigation point in the settings list
rather than inside `ExportView`. The paid half of the Dashboard's Growth
section, which falls back to a `BBLockedCard` of its own. The weekly charts
of Feeding, Sleep and Diaper: `WeeklyChartSection` (`Features/Premium/`)
stands under each screen's «weekly chart» header and draws the chart for a
subscriber and a title-less `BBLockedCard` for everyone else — no bars, no
values, nothing for VoiceOver to read but the card's words — and nothing at
all, header included, until `hasResolvedEntitlements`, so a subscriber never
sees the lock flash before the chart nor a free user the chart before the
lock (the states are `WeeklyChartLock`, pure, in `Core/Weekly/`). An empty
week reads a neutral teaser instead of the tracker's. A purchase or a restore
while the screen is open crossfades the card into the chart; nothing
restarts. The weekly summary card on Home, its per-day bars and its Monday
notification are NOT gated. Creating an event is NOT gated:
the Dashboard quick action, `EventsView`'s toolbar button and its four
quick-add tiles open their sheets for everyone, and `EventsView.addEvent(_:)`
keeps only the Medication tile's routing to the dose sheet.
And **how far back the five activity lists read** — the free history window
below, the only gate that bounds something already recorded. The
pediatrician report's PDF is an export like any other: its share button wears
the badge and opens `PaywallView(source: .doctorReport)` for a free parent,
while the screen itself and visits stay free.

**Who raises the paywall** — the whole list; `PaywallView(source:)` has no
default, so a new site cannot slip in unnamed:

| `PaywallSource` | Raised by |
|---|---|
| `settings` | the Premium row in Settings, and Export's gated row |
| `history_lock` | `BBLockedHistoryFooter` on Feeding, Sleep, Diapers, Events, Recent activity and a medicine's doses |
| `locked_card` | the Growth cards', the Dashboard Growth section's and the day-plan screen's `BBLockedCard` |
| `weekly_chart` | the weekly chart's `BBLockedCard` on Feeding, Sleep and Diaper; the event names the tracker |
| `doctor_report` | the pediatrician report's «Share PDF» |
| `offer` | the Premium offer card on Home, once Home draws it (`OfferService` decides it today; nothing presents it yet) |
| `events` | nothing: retired when creating an event became free, kept so the token is never reused |
| `onboarding` | nothing: retired when onboarding lost its Premium page (1.4.0), kept so the token is never reused |

The three tracker screens present their paywall from one
`.sheet(item: $paywallSource)`, so the history footer and the weekly card
cannot stack two sheets, and dismissing it leaves the scroll where it was.

**The reason line on the weekly card.** An install that finished onboarding
before 1.4.0 had the weekly charts free; above the teaser its card says why
they are locked now (`premium.weekly_reason`). `WeeklyChartReasonWindow`
(beside `WeeklyChartSection`) is one window for the three screens: it is open
for `OfferCohort` `.beforeOffers` while fewer than 14 calendar days
(`OfferRule.cohortQuietDays`, the same settling-in fortnight as the offers)
have passed since the first 1.4.0 launch and no locked weekly card has been
tapped; the first tap on any of them closes it everywhere
(`weeklyChart.reasonClosedAt` in UserDefaults, the first date kept). A former
subscriber (the offer ledger's `lastSeenPremiumAt`) reads no reason: the
charts did not go from under them. The cohort is read at every render, so the
window does not depend on the app root recording it first; the Keychain-backed
ledger is read at most once per launch, and never for a new install.

That badge is one component, `LockBadge` (`DesignSystem/Components/`), drawn
identically at every gate. It is `accessibilityHidden`; the words go on the
enclosing button instead, via `View.bbLockedAccessibility(_:)`, which appends
`premium.locked_a11y` as the control's accessibility **value** so VoiceOver
reads "Export, Requires Premium" rather than losing the gate entirely.

**The free history window.** Activity lists show a free account the last 15
calendar days and offer the rest for sale. `Core/History/HistoryWindow.swift`
is the whole mechanism and it is pure Foundation: `freeDays` (15) — the copy
reads it through the `history.free_window` plural family, never a typed
number — and `cutoff()`, `startOfDay(now − 14 days)`.

`HistoryWindow.list(_:date:cutoff:cap:)` is the single derivation all five
surfaces use. Pediatrician visits never go through it: Events
(`EventsHistory`) and Recent activity merge them in AFTER the window and the
cap (`Core/History/HistoryMerge`), so they are free and always listed, the
locked footer still means "entries older than 15 days", and Events' delete-all
reaches events only (its confirm says the visits are kept). Visit rows have no
swipe. A medicine's doses go through the window and have twenty rows of their
own: `EventsHistory` lists them apart and merges them back by time, so four a
day cannot push every bath and walk out of the shared twenty, and a year of
daily drops still draws a bounded list (the medication's screen lists every
dose). Each half decides its footer the usual way; delete-all still reaches
them, as events. It returns three things: `visible` (windowed, then capped),
`showsLockedFooter`, and `deletable` — the **untouched input**, which is what
makes the no-hostage rule a property of the type instead of a discipline at
five call sites.

- **Where the boundary comes from.** Views never compute it. They forward
  `SubscriptionManager.historyCutoff`, the one place the entitlement, the
  15-day arithmetic and the unresolved-entitlement grace meet. It returns `nil`
  (unlimited) for a subscriber **and while `hasResolvedEntitlements` is
  false** — truncating on an unresolved `isEntitled == false` would hide a
  paying parent's records and sell to them, the build-9 mistake. Every failure
  in this file fails open.
- **Window before cap.** `BBHistorySection` (Feeding, Sleep, Diapers) passes no
  cap and applies the window after the range picker's own filter.
  `EventsView` and `RecentActivityView` pass `cap: 20`, applied *after* the
  window, so the footer means "older than 15 days" and not "beyond twenty
  rows".
- **The lock appears only where the window is the binding limit.**
  `windowCostsRows` compares what is drawn with the window against what would
  be drawn without it. Where a cap is what is costing rows — 45 events inside
  the window, twenty rendered — a free account and a subscriber see the same
  list, so the lock would state a falsehood and sell nothing. A fresh install
  sees no lock either.

All five render the same `BBLockedHistoryFooter`
(`DesignSystem/Components/`, its own file like `LockBadge`): calm tint, 44pt
target, whole row taps through to `PaywallView`, one accessibility element
labelled with the window and valued `premium.locked_a11y`.

What it does NOT touch: every `@Query` still reads the whole store. Statistics,
the weekly charts, `FeedingAdequacy`, `WeightVelocity`, exports, the widget and
notifications all consume the unwindowed arrays; only the arrays a list view
renders pass through `list`. **Growth measurement history is exempt** — the
weighings are the clinical spine and `GrowthView` renders all of them.

**Deleting is never gated and never windowed.** Every surface that windows a
list owes it a delete path over the *unwindowed* array, and all four that can
delete have one: `BBHistorySection` hands `onDeleteAll` the full
picker-filtered range, and `EventsView` grew a `BBDeleteHistoryButton` for
exactly this reason — its older events had no swipe to reach them and export is
itself paid. (`RecentActivityView` has none by design: it is a view
onto four lists that each have their own, and every row it can reach stays
swipe-deletable.) `BBDeleteHistoryButton` warns whenever
`deletable.count > visible.count` — deliberately broader than the footer's
test, since the confirmation must own up to rows the cap is holding back too —
and picks its wording from its `Scope`: `confirm.delete_message_hidden` ("in
the selected period") only where a `BBHistoryFilterPicker` gives that phrase a
referent, and `confirm.delete_message_all` on `EventsView`, whose button wipes
the whole event history. Recorded data is not held hostage.

One bound worth naming: "delete history" acts on the *picker's* range, so on
the three tracker screens the widest it reaches is `filter.year`. Entries older
than a year are not reachable by that button — from either tier, and for
reasons that predate the window.

## Notifications

`Services/NotificationManager.swift`, local notifications only, no APNs. The
intervals are age-scaled and the feeding interval adapts to the parent's own
logged rhythm. The full catalogue — identifiers, age tables, scheduling
triggers — is [NOTIFICATIONS.md](NOTIFICATIONS.md); it is a reference, keep it
in step with the code. The sleep reminders are the day plan's
(`SleepReminderSync`, below); the manager posts none.

Permission is requested from onboarding's own notifications page (page 9 of
10, beside the pitch that motivates the answer) — never at launch and never
over the Dashboard. A medication's reminder switch asks
through the same `requestPermission` when iOS has not been asked yet; there
is no other call site.
`onAppForegrounded()` runs on every `scenePhase == .active`, and
`onAppBackgrounded()` on every `.background`.

**A language change re-words what is pending.** A pending request holds
resolved strings, so each one also carries the keys and arguments it was
written from and the moment it fires (`NotificationWords`, in its
`userInfo`). After a change in the app or in iOS Settings, every pending
request is added again under its own id in the new language, with the time
left on its trigger (a calendar or repeating trigger as it is); the weekly
summary and medication reminders are planned again in the same pass. The
language the requests were worded in is stored (`bb.notifications.language`),
so a launch after the phone's language changed re-words them too. An id the
manager posts or cancels while a pass runs is skipped by it: the pass read
the pending list before that newer request. Re-wording in place rather than planning again: most
kinds count from a moment the store does not keep (a save, the day's first
feed). The default baby name travels as a marker, so it follows the
language too.

**Weekly summary.** Last calendar week, Monday to Sunday whatever the
locale, is `Core/Weekly/WeeklySummary` — pure, fed by
`WeeklySummary.Input` (built from the Dashboard's queries, or fetched for the
notification). Averages divide by the days that have any entry: a day with
nothing logged is a gap in the log, not a day without feeds or sleep. The
card's days line says so on every week, a full one too («Averages over the
days with entries: 7 of 7»). The gain is a rate in g/week, the
`WeightVelocity` pair whose later weighing falls in the week, so it is the
number Growth shows. Without such a pair the line says what is missing
(`WeeklySummary.missingPair`), judged on every weighing up to now and in this
order: a pair ending after the week shows next Monday, so the line offers
nothing; a pair that ended before the week, weighings with no pair, and no
weighing at all each have their own line and the «Add a weighing» button. A
pair ending after the week but inside the newborn window takes the older
pair's line and button, since next Monday's card withholds it too.
The newborn gate (`NewbornWeightLoss.gainDeferral`)
withholds it (DECISIONS 2026-09-05, «During the newborn window, no surface
reports a weight-gain verdict»). The Dashboard shows `WeeklySummaryCard` under
the running timers. It is hidden per week by × (`weekly.hiddenWeek`, the Monday as `yyyy-MM-dd`, local)
and sends `weekly_summary_viewed` once a week. × fades the card, in 0.2 s (no
fade with Reduce Motion), to `WeeklyHiddenLine` on the card's own surface: the summary is hidden until next
Monday, and «Undo», which clears the hide and brings the card back collapsed.
Each week's card opens collapsed: the open state is the Monday it was opened
in (view state), so the same card handed the next week's summary, by an app
left running across Monday 00:00, shows that week collapsed, a card hidden
while open too. The line is view state, never stored, with no timer: it lasts while the
Dashboard stays on screen and is gone after another tab, a pushed screen or
the app in the background, while the card stays hidden until Monday. When an
arrow shows, one legend line under the rows says the arrows compare with the
week before; VoiceOver skips it, since each row speaks its comparison in
words. The Monday notification is a
ONE-SHOT for the next Monday 10:00 under the old id, re-planned on every
foreground and background, and after the Lock Screen and widget intents' own
writes (no scenePhase change there), by `WeeklyNotificationPlan`, and only when the reported week has
entries and the Settings switch (`notify.weeklySummary`, on by default) is on.
Off stops the notification only; the card still shows. A repeating trigger
cannot skip an empty week. `AppClock.now` is the clock for
this path only, so `-BBNow` can move it.

**Medication reminders.** One pending request per medication,
`bb.med.<uuid>`, while this device's switch for it is on
(`notify.medication.<uuid>` in `UserDefaults`, off when absent, never
synced). `MedicationReminderPlan` (pure, `Core/Medicine`) wants it at the
schedule's `nextAllowed`, the 24-hour maximum included, only while that is
ahead and the course runs. `MedicationReminderSync` (`Services`) makes the
centre agree: it removes every `bb.med.*` the plan does not want (a switch
off, a course ended or past its time, a medication deleted) and adds each
wanted one again, which replaces it. A pass runs at once after every local
store save (`ModelContext.didSave`), so no surface that logs, moves or
deletes a dose calls it, and after every `NSPersistentStoreRemoteChange`,
debounced 0.5 s for bursts; also on every foregrounding, on backgrounding
(holding a background task until it
lands), after a switch changes, and when notifications are allowed.
Passes are serialized, so the last one, read from the freshest store, lands.
The trigger is a time interval (elapsed time, like the interval itself); the
content has the default sound, no badge and the plain interruption level.
The title is the name; the body (`MedicationFormat.reminder`) is the time
since the dose it counts from, with that dose's time and its day word
counted against the moment it fires. `NotificationPermission` holds iOS's
answer (not asked, allowed, denied; `isRead` is false until the first read)
for the switches: denied draws the
switch off and disabled with «Open Settings», like the Live Activity
switch. The switch sits in the medication form (stored on Save) and in a
card on the detail (at once); the list row shows a bell while it is on,
except on an ended course and while iOS has notifications off. With no
`willPresent` in the app's notification delegate, a reminder that comes while
the app is open is not shown; the medication's screen states the same fact.

**Sleep reminders are rebuilt from the day plan.**
`SleepReminderPlan` (pure, `Core/SleepPlan`, compiled into the widget too)
turns today's plan, tomorrow's base plan, the usual-sleep table and this
device's `SleepPlanDeviceSettings` into the requests that should be pending:
before each nap still planned and before bedtime, today and tomorrow
(`bb.sleep.plan.today.*`, `bb.sleep.plan.tomorrow.*`); while a day sleep
runs, only the one before its planned end (`bb.sleep.plan.wake`, its switch
off by default); "still sleeping?" (`bb.sleep.active`, the table's day or
night reminder length from the sleep's start — a night's from its first
piece, a top-up past that moment waits the day length — at night never
before the schedule's wake + 30 min); and the parent's own reminders
(`bb.sleep.own.<uuid>`, a calendar trigger repeating daily). A planned
moment is a calendar trigger with date and time, so a time-zone or
daylight change keeps the clock time the title names; "still sleeping?" is
a time interval. `SleepReminderSync` (`Services`) works like the medication
sync: a pass after every local store save, every remote change (debounced
0.5 s), a significant time change (midnight turns tomorrow's chain into
today's), a language change, a permission answer, every foregrounding and
backgrounding (the last and a save made in the background, such as a stop
from the Live Activity, hold a background task; `StopTimerIntent` also
starts a pass itself and awaits it, since a background launch may not
deliver the save to the observer), and every "Put down now" (`putDownNow`
stores the tap and then runs the pass, since nothing is saved to the
store); passes are serialized. A pass reads the same stored tap as the
card, so the pending reminders match the card's day. Time passing alone
starts a pass only while the app runs: each pass also asks
`SleepReminderPlan.nextChange` for the first minute at which the plan, read
with nothing new logged, moves a nap still planned or the bedtime (an
overdue last nap dropped, a day read as abandoned, an earlier bedtime), and
waits for it in a task; the scan is the pure plan read minute by minute up
to the schedule's bedtime, run off the main actor. During a night waking the
moment is the night's own morning edge (tomorrow's for a night begun this
evening). No background task does it: the next opening
plans again. With notifications refused a pass wants no sleep request, so
none stays pending, and waits for nothing. During a night
waking, before the morning edge, today's chain follows the schedule like
tomorrow's: the day plan would read the waking as the morning.
A pass removes every pending sleep-plan id it no longer wants and the
`legacyIdentifiers` (1.4.0's `bb.sleep.wake_window`, which the plan
replaces, still pending after an update from 1.4.0; its "still sleeping?"
shares the plan's `bb.sleep.active` and goes with the plan's own), and adds
each wanted one again. Its room is 64 less
`NotificationManager.reservedIdentifiers` (its fixed ids, none of them a
sleep one) less the larger of the
pending and the wanted medication reminders, so a sleep reminder never
takes a medication's place; `SleepReminderPlan.fit` drops tomorrow's from
the furthest, then the pre-wake, then today's naps from the furthest, and
never today's bedtime, the own ones or "still sleeping?".
`NotificationManager.onSleepStarted` keeps only the first sleep's
bookkeeping (the baby's name, the first diaper reminder) and posts no sleep
request.

The sleep reminders screen (`SleepRemindersView`, Settings → Notifications,
with a baby) edits those device settings: the three plan
switches with their lead times and up to five own reminders
(`SleepRemindersEdit` holds the choices, the order by time and the limit;
"Add Reminder" is gone at five). Each change saves at once and starts a pass.
`NotificationPermission.isRead` stays false until the first read, so the
screen shows no notice until it knows whether iOS was asked; it reads the
state on opening and on every return to the foreground. Refused, every
switch shows off and disabled and the lead times hide, the saved choices
kept; the plan and Home do not change.

**The notification delegate answers only the tap.** `NotificationLaunch`
(`Services/Notifications/`) is the `UNUserNotificationCenter` delegate,
installed in `BabyBloomApp.init` (a cold launch's tap reaches only a delegate
set before launching finishes). Its `didReceive` marks the visit as begun from
a notification (`isActive`), which the Premium offer reads as a hold; the
mark clears when the scene goes to the background. It has no `willPresent`, on
purpose (DECISIONS 2026-11-20). A warm tap's `didReceive` arrives a moment
after `.active`, so Home evaluates a return from the background half a second
later, when the mark is already set.

## Timers and the Live Activity

A running feeding or sleep timer is an entry with `endTime == nil`. It shows on
the Lock Screen and in the Dynamic Island as a Live Activity with a Stop button
(free, on by default, Settings › Notifications › "Timer on Lock Screen").

**One mutation path.** Every timer start, stop, continuation, delete and change
of side, type or start goes through `Services/TimerActions.swift`: Home (with the day
plan on), the Feeding and Sleep screens, Recent activity, the Stop intent and
the widget's Start feeding button (`StartFeedingIntent`, see Navigation).
Each call saves, reloads the widget,
fires the matching `NotificationManager` hook (a change or a continued sleep
has none) and then
`TimerActions.afterChange`, which reconciles the Live Activity. A sleep
record's save and Undo are here too (see the Domain
model); they fire a hook only for a sleep saved as running, because the
plan's reminders follow every save. The add-feeding sheet keeps its own insert but
calls `afterChange` too. The review prompt stays in the views: a Lock Screen
stop never asks.

**Reconciled, never pushed.** `LiveActivitySync.reconcile()` reads the running
entries and `Activity<TimerActivityAttributes>.activities`, then executes what
the pure `LiveActivityPlanner.plan` returns. `LiveActivityPlannerTests` pin the
rules:
- one activity per kind, for the newest running entry;
- update the title when the side or the sleep's type changes;
- a changed start (by `startTolerance`, 1 s, or more) ends the activity at once
  and starts another, since `startTime` is an attribute and cannot be updated.
  The entry's one start does not stop it, and it is not counted in analytics.
  The timer stays owed (`LiveActivityPlanner.owed`,
  `liveActivity.owedEntryIDs`) until an activity with its start is live, so a
  failed request is tried again. A start moved back 8 h or more gets no
  activity until it is corrected. A swiped-away activity stays away. The old
  activity can still read as live for a moment beside the new one, which is
  what covers the timer;
- a stopped entry ends with "Saved · N min" (the store's title), dismissed after 15 min;
  its content carries `relevanceScore` 0 against a running one's 100, so iOS
  keeps a running timer above a newer Saved card (design note § 2);
- a sleep continued after its stop: its "Saved" card goes at once and a new
  activity starts, not counted in analytics. Right after the stop ActivityKit
  can still report the card as running. For a timer that runs, the planner
  reads it as ended when it shows "Saved" or the sync remembers sending that
  end (`LiveActivityPlanner.withSentEnds`). The card of a sleep that does not
  run stays as reported, so its end can be sent again. A "Saved" card
  whose timer runs again also goes when no new activity can start (8 h or
  more); one swiped away before the stop comes back with the timer;
- a deleted entry, the switch off, iOS off or an iPad end it at once;
- no start for a timer aged ≥ 8 h; an activity iOS ended at ~8 h (still on the
  Lock Screen) gets the same final content once its timer stops;
- one start per entry per build (`liveActivity.startedEntryIDs`, written with
  `liveActivity.startedBuild`), so an activity the user swiped away does not
  come back. A closed gate forgets them all (`LiveActivityPlanner.remembered`),
  so the switch or iOS turning back on shows the running timer again. A launch
  under another build (or with no build recorded, as from 1.3.0 and earlier)
  forgets the starts whose activity is no longer live: an update ends the
  activities, so a timer running through it gets one fresh start with its own
  start time, and one whose activity survived is not started twice; an old
  card the update left ended on the Lock Screen is dismissed as the fresh one
  starts, so the timer never shows two. iOS toggled
  off and on while the app was not running cannot be told from a swipe: that
  timer stays without an activity.

ActivityKit calls run one at a time in a queue (`LiveActivitySync.enqueue`), so
quick side changes and a stop land in order; `settle()` waits for it. The Stop
intent awaits `settle()` before returning, since iOS may suspend a background
launch right after.

It runs after every mutation, on launch, on every foregrounding, on
`NSPersistentStoreRemoteChange` (debounced 1 s) and when the iOS permission
changes. The store is local only, so a timer on another device never reaches
this Lock Screen. With sync back on and no push (no aps-environment, no
server), a stop made on another device would reach it only when the app next
ran here; that limit was accepted in 1.1.0.

**Stop runs in the app.** `StopTimerIntent` is a `LiveActivityIntent`, compiled
into both targets because the extension's `Button(intent:)` needs the type.
Its body is compiled only into the app (`LIVE_ACTIVITY_APP`, set on the app
target in project.yml); the system runs it in the app's process, sometimes in a
background launch with no scene. That is why the store is one
`SharedStore.container` per process, and why `reconcile()` reads the iOS
permission fresh instead of trusting `start()` to have run. A stop on an entry
that is already stopped or gone writes nothing (`TimerActions.stop` returns
false) and just ends the activity.

**States.** `staleDate = start + 8 h`. When stale, or after the system's ~8 h
cut-off, the views show no digits, only the start time and "The timer goes on
in Bitty". The elapsed time is `Text(timerInterval:)`, drawn by the system, so
it never freezes. Views live in `Features/LiveActivity/` (both targets; they use
only `Color("BB…")` and system text styles, since `BBTheme` is not in the
widget). `LiveActivityRenderDump` renders every state, but only the simulator
shows the real Island (see knowledge: expanded regions and `fixedSize`). Levers:
`-BBSeedScenario runningLongFeed` / `runningBottle`, ids `settings.live_activity`,
`timer.card.feeding`; a running sleep is in Home's `home.next_sleep` and the
Sleep screen's `SleepLogCard`. Logs: subsystem
`com.nenita.app`, category `LiveActivity`.

## The review prompt

The App Store rating prompt is requested from exactly one place, and only
after an entry is saved. `ReviewPromptPolicy` (`Core/Review/`, pure) decides;
`ReviewPromptService` (`Services/`) remembers the first launch, the last
requested version and date in `UserDefaults`, and holds a per-process
"a save is waiting" flag; `ReviewPromptTrigger` is the SwiftUI side. Save
paths call `@Environment(\.reviewPrompt).entrySaved(<kind>)` and nothing more
— the same call reports a kind's `first_entry` (see Analytics). Only a stop in
the sleep timer's block makes its two halves itself: `logged` at the save, and
`askAfterSave()` once, at the save too or, when the stop raised a question, as
that question closes.
`MainTabView` installs the live trigger (`.reviewPromptHost()`), which on a
tab asks the policy at once; every sheet that can save an entry is presented
with `.entrySheet` instead of `.sheet`, which hands its content a DEFERRED
trigger and asks only from its `onDismiss` — the outermost one's, so the
Dashboard's quick sheets (whole tab screens with their own add sheets) wait
until the parent is back on a tab. A swipe down calls `onDismiss` when the
drag begins, with the sheet still on screen, so the live trigger asks only
once nothing is presented over the tabs and the app is active: with a save
waiting it looks again every 0.1 s for up to 10 s, and a drag let go of
leaves the save waiting for the sheet's real dismissal; with none it returns
at once. Onboarding sits outside `MainTabView` and gets the inert default, so
it cannot reach the prompt; nor can launch, a tab
switch or Cancel, because only a save sets the flag; `PaywallView` clears it
on appearing, so a declined upsell inside a quick sheet is not followed by a
rating prompt. A Premium card shown on Home calls `suppressForSession()`:
the waiting save is dropped and none is asked for until the process ends; the
other way round, a rating asked (`askedThisSession`) keeps Home's card away
until the process ends (DECISIONS 2026-11-20). Timer STOPS ask, because that is when the entry becomes a
finished record; timer starts do not, because nothing is finished yet. The
later stops of a sleep brought back by "Continue Timer" do not ask either: it
became a record at its first stop. Nothing
is asked in quiet hours, 22:00–07:00 on the device's local clock, whatever the
trigger; the refusal records nothing, so the next daytime save that meets the
rules asks. The thresholds — quiet hours included, all timing and counts — are
checked first; only a yes goes on to read the
store for the blockers, through the growth engine's own predicates —
`gainDeferral` + `WeightVelocity.latest` for a below-reference gain,
`NewbornWeightLoss.analyse` flags — plus
`SubscriptionManager.transactionFailedThisSession`, a flag that, unlike
`purchaseError`, the next paywall visit does not clear. A user cancel does not
set it; a restore that finds nothing does. The system
never says whether it showed anything: TestFlight builds never show it, so
"no prompt on TestFlight" is not a bug (DECISIONS 2026-09-22).

## The Premium offer

When Home may show a Premium offer card, and which one, and the card itself.
The rule, its memory and its levers stand on their own; the card only asks
and reports (**The card** below). Each offer is tied to a moment when the person's own data
has just made a paid function useful — never to a timer alone — waits out any
moment of worry or busyness, and slows down for people who keep closing it
(DECISIONS 2026-11-20 gives the why of each number).

**Pieces.** `OfferRule` (`Core/Offer/`, pure, like `ReviewPromptPolicy`)
decides, with every number a named constant. `OfferLedger` (`Core/Offer/`,
pure) is what has been shown. `OfferRule.Facts.load` (`Services/Offer/
OfferFacts+Store.swift`) reads the store. `OfferLedgerStore` keeps the ledger,
`OfferCohort` and `OnboardingEnd` hold two flags, and `OfferService` puts them
together: Home calls `evaluate(in:isPremium:entitlementsResolved:situation:)`
and reports the card's appearance, × and tap with `recordShown`,
`recordClosed`, `recordTapped`. A day is a calendar day of the device's
calendar throughout; `OfferRule.days(from:to:)` counts 23:59 → 00:01 as one.

**The moments** (`OfferMoment`, each offered at most once per install; the case
order is the priority when two are due together) and the content each shows
(`OfferContent`, whose raw value is both the analytics `content` name and the
stem of the card's copy keys):

| Moment | Due when | Content |
|---|---|---|
| `first_result` | records on 3 distinct days, or the first weighing added in the app — whichever came first picks the content | `first_result_days` \| `first_result_point` |
| `first_week` | records on 7 distinct days | `first_week` |
| `history_edge` | the oldest record is past the free 15-day window (`HistoryWindow.cutoff`) | `history_edge` |
| `month_report` | 28 days since onboarding ended, and a record in the last 7 days | `month_report` |

Days count only records dated from the end of onboarding on: a feed entered
during setup for earlier that morning is not the app at work. A weighing
counts as added in the app when its `createdAt` is after that line, which is
what keeps onboarding's birth weight out. A moment is read from the facts as
they stand, not from the day it became true, so a person who opens the app a
week after the third day still meets it.

After all four are used the offer recurs: `growth_point` on a new clean
weighing since the last offer, otherwise another `month_report` 28 days after
the last one (with a record in the last 7 days). No new data, no offer.

**Holds** (`OfferRule.Hold`) come first and spend nothing — a held moment is
offered at the next clean evaluation: entitlements not yet resolved, a
subscriber, the quiet days of an older install, the rating prompt's clinical
blockers (`ReviewPromptPolicy.clinicalBlockers`, shared, so the two never
disagree about a worrying week), a flagged weighing added today, and the
situation only Home knows (`OfferRule.Situation`): a dose due on a shown
course, a launch from a notification, an open sheet, a weekly card new today.

**Pace** (`OfferRule.Wait`). From the last offer: 7 days in the first 30 after
onboarding, 30 after them; the recurring offer is never closer than 30 days.
The gap is the one in force on the day the next offer would show: after an
offer on day 25 the next is not due on day 32, since by then the first 30 days
are over and the gap is 30; it comes on day 55 at the earliest.
After 3 closes in a row the gap is 90 days. A former subscriber waits 30 days
from the later of the last offer and the last day seen subscribed. Each limit
is checked on its own and the strictest wins.

**A shown card** stays on Home on its day and the two days after
(`stayDays = 3`), the days running while a hold hides it; then it leaves and
counts as a close (`offer_closed` with `expired: true`). A card opened before
the end of onboarding this install recorded (`OnboardingEnd.stored`, not the
baby-based stand-in) was left by an earlier install (the ledger survives a
reinstall): at the next evaluation it leaves without being drawn, with no
event, counting as shown (its moment used, the pace from its date) but not as
a close. The drop keeps the ledger's `updatedAt`, so through iCloud Keychain
it never wins the merge of the device whose card it is. × is a close; a tap
opens the paywall with `PaywallSource.offer`, counts as shown and ends the
streak — closing that paywall does not bring the card back. `recordShown` for
the card already open is a no-op, so a Home that redraws cannot restart the
stay or report a second `offer_shown`.

**The ledger** holds per moment the day it was shown or spent unshown, the
last offer, the last month report, the closes in a row, the open card, the
last day seen subscribed and the cohort spend. It lives twice: UserDefaults
(`offer.ledger`) and a synchronizable Keychain item (service
`com.nenita.app.offer`, `AfterFirstUnlock`), which survives a reinstall and
follows iCloud Keychain to a second device. `load()` merges the two and writes
the merge back to both: moment dates earliest-wins (used on either side stays
used), the dates that hold the pace back latest-wins (a merge can only slow
offers down), the streak and the open card from the copy written last, the
cohort spend an OR. An unreadable copy counts as absent; every field decodes
optionally, so a copy from an older or newer build still reads.

**The cohort** (`OfferCohort`) is one flag written once, at the app root's
first appearance with this code: onboarding already done means an install from
before offers (`pre_1_4_0`, with the date of that launch), otherwise `new`.
Such an install sees no offer for 14 days from that launch, and at its first
evaluation the moments already true then are spent unshown, once
(`OfferRule.spentAtCohortLaunch`, through the same `dueMoments` and the facts
cut at the launch by `createdAt`), so it meets the moments that become true
later and the recurring offer, not a burst of old ones.

**The end of onboarding** (`OnboardingEnd`, `onboarding.endedAt`) is written by
`OnboardingView`'s completion. An install that onboarded before the key
existed falls back to a minute after the baby's `createdAt` — onboarding's
last step creates the baby, the birth weight is saved with it, and the minute
keeps that weighing on the setup side.

`OfferService.evaluate` brings the ledger up to date before deciding: it
settles an expired card, spends the cohort's moments, notes a subscriber (at
most one write a day) and saves only when something changed. It logs each
decision (category `Offer`).

**The subscription mark** is also written from the app's root, without Home:
`BabyBloomApp` watches `hasResolvedEntitlements && isPremium` and calls
`OfferService.noteAccount`, so a subscriber who lapses before ever opening
Home still counts as a former subscriber — for the offer's 30-day wait and
for the weekly charts' reason line, which is only for people who never
subscribed (`WeeklyChartReasonWindow`).

**The card.** `OfferCardModel` (`Core/Offer/`, pure) builds what a content
shows from the parent's own records only — record counts per day as bars (at
most 7; feeds, sleeps and diapers, an event counts only as a record day), sleep totals, the Home weekly card's per-day
averages for the month report, the newest weighing on the WHO band for the
baby's sex, a day count for the history edge. Never a gain, a trend, a
percentile or a price. Fewer than two record days in the bars' window draws
`.thin`: a line of text in the chart's place and no stats. `BBOfferCard`
(`DesignSystem/Components/`) draws it: the chart, a stats line, the body, the
«What Premium adds» button and × (`BBCardCloseButton`, shared with
`BBNoticeCard`) from the first frame. Accessibility: the
container `offer.card` holds one summary element (title, what the card
shows, body), the button `offer.card.action` and × `offer.card.close`
(«Close the Premium card»).

`OfferSlotState` (`Features/Dashboard/OfferCardSlot.swift`) holds the shown
content. `DashboardView` asks it to evaluate at Home's appear, half a second
after a return from the background while Home is the shown tab (a pass through
`.inactive` alone, Control Center or a system alert, is not a new visit; the
delay lets a warm notification tap set its mark first), and when entitlements
resolve (so the launch's appear does not miss its card); nothing is evaluated
without a profile. It builds `OfferRule.Situation` from
a dose due on a shown course (`Medicine.doseDueOnHome`), `NotificationLaunch`,
any of Home's sheets open, and the weekly card new today
(`WeeklySummary.cardIsNew`: its week turnover day, not hidden). The card sits
after the weekly card, before the quick actions. It is decided at appear and
never inserted while Home stays on screen, so it has no entrance animation at
all, with or without Reduce Motion. A live hold (a sheet, a notification
visit, a dose that turns due — re-read once a minute while the card shows)
takes it away and spends nothing. × records a close and the stack closes the
gap; with Reduce Motion the card fades in place first, so nothing below it
slides. A tap records `offer_tapped` and opens `PaywallView(source: .offer,
offer:)`, whose `paywall_shown` carries the content; the purchase is the
paywall's own; the card leaves when that paywall closes. Every evaluation that
shows a card also calls `ReviewPromptService.suppressForSession()`, and none
shows one once a rating was asked in the process.

## Analytics

Product analytics go to Amplitude (US region) through one facade,
`Services/Analytics/`. It measures the onboarding and paywall funnel and
activation — never a name, a weight, a date or anything a parent typed, and
never a per-entry or intraday timeline.

**Views and services see only `Analytics.shared` and `AnalyticsEvent`.**
`AnalyticsBackend` is the protocol behind the facade, one file per backend:
`AmplitudeAnalyticsBackend` (the only file that imports `AmplitudeSwift`),
`NoopAnalyticsBackend`, and the simulator-only `LoggingAnalyticsBackend` behind
`-BBAnalyticsSpy`. Moving to another vendor is one new backend file and one line
in `Analytics.makeShared()`; no call site changes. `ReviewPromptTrigger` and
`ReviewPromptService` take their analytics injected (`live(…analytics:)`,
`init(…track:)`), so tests hand in an isolated facade.

**What keeps the payload safe, and what does not.** `AnalyticsEvent` is a
closed enum. A property value is an `AnalyticsValue`, whose only constructors
take a Bool, an Int, or a case of an `AnalyticsToken` — meant to be the app's
own String enums, whose raw values are compile-time literals, though the
protocol cannot enforce "enum". There is no initializer from a free `String`,
and `AnalyticsPayload` can only be built by `AnalyticsEvent.payload`. That keeps
typed text out by construction. It does NOT bound numbers: `.int` takes any
Int. What fixes which numbers and tokens go out is the rest of the guarantee —
the closed enum, an exhaustiveness guard in the test that stops compiling when
a case is added, and `AnalyticsEventTests`' hand-edited allow-list of names,
keys and value sets (today the only Int is `seconds_visible`).

**When it is a no-op.** `Analytics.decide` (pure, unit-tested): no API key → no-op;
simulator → no-op (or a simulator hook, below); Debug build → no-op; otherwise
Amplitude. So a fresh clone, every simulator run and every test run construct
no SDK, send nothing and write no analytics state (the test host runs the real
app, and a no-op facade leaves `UserDefaults` alone). Only Release device
builds send. Every event carries `build_channel`, detected in AmplitudeCore's
own order: simulator → `simulator`; an embedded `embedded.mobileprovision`
(development, ad-hoc, a Release build run from Xcode or handed to QA) →
`development`; a `sandboxReceipt` → `testflight`; otherwise `appstore`.

**No sessions.** `autocapture` is empty. Session start/end events would be the
one intraday timeline left — in a newborn tracker, app opens track night feeds
— and `daily_activity` already marks active days, so DAU and retention run on
it. The SDK still numbers sessions internally, so the funnel events carry a
`session_id` (the start time of the session they fell in) and their own client
time; `daily_activity` carries neither (below).

**The opt-out.** Profile › Data › «Статистика использования» / "Usage
Statistics" (`settings.analytics`; not called anonymous — a persistent
per-install id is pseudonymous), default on, stored in `UserDefaults` under
`analytics.enabled`. The facade drops every event while it is off. The
Amplitude backend is built lazily and never for an opted-out launch —
constructing the SDK's `Configuration` alone fires a remote-config request.
Turned off mid-session it sets the SDK's `optOut`, resets both storage
providers (`configuration.storageProvider` / `identifyStorageProvider`: the
unsent queue and every stored id and counter), calls `reset()` (a new random
device id), and is retired for the rest of the process — `canSend` is false
even if the setting comes back on, and the next launch builds a fresh SDK.
**The wipe is done twice.** The retired instance's session bookkeeping runs on
every foregrounding, with session events off too, and writes the old event
counter, session id and last-event time back into the storage just cleared
(verified on the simulator: `last_event_id` reappeared after a foreground). So
the opt-out also persists `analytics.amplitudeWipePending`, and `make()` resets
both storages again BEFORE `Amplitude(configuration:)` reads them, then clears
the flag: after opt-out → relaunch → opt-in the SDK starts with a new device id
and `event_id` from 1, and the two periods cannot be joined. Residuals: an
upload already in flight cannot be recalled; an event handed to the SDK in the
instant before the switch can still be written, and the retired instance's
30-second flush timer then UPLOADS it; and the retired instance can re-fetch
remote config (no event data) until the process exits.

**Once-only markers are spent on delivery.** `track` answers whether the event
reached a backend that `canSend`. `first_entry` kinds, the `daily_activity` day,
the `history_lock_shown` surface-day, the `widget_installed` flag and an Ask to
Buy marker are recorded only on a yes (and a kept day-plan day is dropped only on
a yes), so a retired backend burns none of them.
The one deliberate exception is the parent's own opt-out: a kind logged while
opted out is still marked seen (no false "first" after opting back in), and an
opted-out day is marked handled (never back-filled with data from a period the
parent declined). A day or probe marker found in the FUTURE — the clock moved
back, or the `-BBAnalyticsDayOffset` hook — is pulled back to today without
sending.

**SDK configuration** (`AmplitudeAnalyticsBackend.make`, Amplitude-Swift
1.19.0 read from source): no `setUserId`, ever; `serverZone: .US`;
`TrackingOptions` with IP address off (so the SDK no longer asks the server to
geolocate the request with `"$remote"`), city, DMA, region, **country** (with no
`"$remote"` the SDK would otherwise fill it from the locale's region code) and
carrier off, and IDFV off, so the device id is a random per-install UUID rather
than the vendor id shared with the owner's other apps; `enableCoppaControl` on
(the only public switch for the SDK's internal IDFA field — the SDK never reads
the IDFA or an ADID itself); `autocapture: []` — no sessions, screen views,
element interactions (which read on-screen text), app lifecycles or network
tracking, and this SDK has no deep-link autocapture;
`enableAutoCaptureRemoteConfig: false`, so the Amplitude dashboard cannot switch
any of those on remotely; `enableDiagnostics: false`. Still sent with every
event: app version, OS and version, device model and manufacturer, platform,
preferred language. That is what the client can prove. Whether the server still
derives a location from the connection is Amplitude's side: **owner step** —
after the first TestFlight build with the key, open one event in Amplitude's
User Look-Up and confirm Country, City and Region are empty.

**Residual, not closable from app code:** AmplitudeCore fetches remote config
from `sr-client-cfg.amplitude.com` when the SDK is constructed (and again on
new internal sessions, throttled), and it subscribes to a server-side
`diagnostics` key that can turn Amplitude's own SDK telemetry — crash capture
included — back on regardless of `enableDiagnostics`. That is why the privacy
manifest declares Crash Data and Other Diagnostic Data (below).

**The pin.** Amplitude-Swift, AmplitudeCore-Swift and analytics-connector-ios
are all `exactVersion` in `project.yml` (the latter two only to pin them;
Amplitude-Swift's own manifest asks for open `from:` ranges), and the committed
`Package.resolved` is part of the pin. Any diff to either is a privacy change:
re-read `Configuration`, `TrackingOptions`, `ContextPlugin`, `Sessions`,
`AutocaptureManager`, `PersistentStorage` and AmplitudeCore's
`RemoteConfigClient` / `DiagnosticsClient` before merging it.

**Events and where each is emitted** — one line at an existing choke point:

| Event | Properties | Emitted from |
|---|---|---|
| `onboarding_page_viewed` | `page`: `welcome` \| `name` \| `birth` \| `feeding` \| `growth` \| `fact` \| `growth_showcase` \| `notifications` \| `widgets` \| `schedule` (added with the day plan; ids, never indexes, so no page after it shifts; `generating` and `premium` are retired with the flow that ended on the paywall, kept so the ids are never reused); `flow_version` (Int: 3, the ten pages; 2 was the nine before the day plan) | `OnboardingView`, `.onChange(of: step, initial: true)` — forward and back |
| `onboarding_completed` | `birth_measurements_known`; `flow_version` (Int: 3, the ten pages; 2 was the nine before the day plan) | `OnboardingView.createAndFinish`, from the widgets page's button; its guard sends it once, and Home then replaces onboarding for good |
| `paywall_shown` | `source`: `settings` \| `history_lock` \| `locked_card` \| `weekly_chart` \| `doctor_report` \| `offer` (`events` is retired: creating an event is free and nothing raises it; `onboarding` is retired: onboarding has no paywall since 1.4.0); `content` (the offer card's name) only with `offer`; `tracker` (`feeding` \| `sleep` \| `diaper`) only with `weekly_chart` | `PaywallView`, once StoreKit has answered AND the parent is not premium — a subscriber who opens the settings row sees the badge, not an offer. `PaywallView(source:)` has no default, so every presentation site names one |
| `plan_selected` | `plan`: `weekly` \| `monthly` \| `yearly` | `PlanPickerSection`, on a CHANGE of plan |
| `purchase_result` | `plan`, `result`: `success` \| `cancelled` \| `failed` \| `pending` \| `already_subscribed` | `SubscriptionManager.purchase`, each branch once, BEFORE `refreshEntitlements()` publishes, so it precedes anything the new entitlement triggers. `already_subscribed` is StoreKit's `.userCancelled` for an Apple ID that owns a plan. An Ask to Buy approved later arrives only via `Transaction.updates`: the listener reports `success` once for a plan the facade saw go `.pending` (`analytics.pendingPurchasePlans`, plan → when), and only for the parent's own purchase (`ownershipType == .purchased`, not family-shared), dated at or after that moment, with `tx.reason == .purchase`; the next purchase attempt and any restore clear the marker |
| `restore_result` | `result`: `found` \| `not_found` \| `failed` \| `cancelled` | `SubscriptionManager.restorePurchases` |
| `paywall_closed_x` | `seconds_visible` | the X of either paywall (not a swipe-down), once per paywall shown |
| `first_entry` | `kind`: `feeding` \| `sleep` \| `diaper` \| `growth` \| `event` | `ReviewPromptTrigger.logged` (called by `entrySaved(_:)` and the sleep timer's block) and `StopTimerIntent` → `Analytics.noteEntrySaved`, once per kind per install (`analytics.firstEntryKinds`); an install already past onboarding when analytics arrives is seeded with every kind, so it reports no firsts |
| `daily_activity` | `feeding`, `sleep`, `diaper`, `growth`, `event`: Bool (logged at all); `total`: `0` \| `1-5` \| `6-15` \| `16+` | `Analytics.appBecameActive` (and `start`) at the first foregrounding of a new local day, for the PREVIOUS day only, once (`analytics.dailyActivityDay`). `DailyActivityCounter` counts that day with one `fetchCount` per kind; the facade reduces the counts to presence plus one total bucket — no per-kind count, and edges clear of the clinical 8–12 feeds a day. Sent with the event time set to NOON of the reported day (local) and `sessionId -1`, so neither the time nor a session id gives away the first open after midnight. Nothing for a store with no baby; the first launch only sets the marker. The store is local only, so this is the day logged on this install; with sync back on it would be the baby's logged day across the family's devices. A time-zone change can make two consecutive reports cover overlapping hours — acceptable noise for a bucketed aggregate. There is deliberately no per-entry event (DECISIONS 2026-09-23) |
| `notification_permission` | `granted` | `NotificationsPage`, the system dialog's answer only |
| `widget_installed` | — | `Analytics.appBecameActive` via `WidgetCenter.getCurrentConfigurations`, asked at most once a local day (`analytics.widgetProbeDay`), reported once per install |
| `history_lock_shown` | `surface`: `feeding` \| `sleep` \| `diaper` \| `events` \| `recent_activity` | `BBLockedHistoryFooter.onAppear` → `Analytics.noteHistoryLockShown`, at most once per surface per local day (`analytics.historyLockDays`) — on insertion into a (non-lazy) list, not on scroll; a footer built with no `surface` (a medicine's doses) sends none |
| `review_prompt_requested` | — | `ReviewPromptService.consumePendingSave`, when a request is made |
| `live_activity_started` | — | `LiveActivitySync.reconcile`, only when `Activity.request` succeeds (not on a reconcile that finds it running, nor for an activity that replaces one after a changed start, nor for a continued sleep) |
| `live_activity_stopped_from_lock_screen` | — | `StopTimerIntent.perform`, only when the tap actually stopped a running timer; sent from a background launch, so it may upload on a later launch |
| `widget_feeding_logged` | — | `StartFeedingIntent.perform`, only when the widget's button actually started a feed (not when one was already running); background launch, as above |
| `weekly_summary_viewed` | — | `WeeklySummaryCard.onAppear`, once per calendar week per device (`weekly.viewedWeek`, set only when the event was sent) |
| `offer_shown` | `content`: `first_result_days` \| `first_result_point` \| `first_week` \| `history_edge` \| `month_report` \| `growth_point` | `OfferService.recordShown`, once per card however often Home redraws |
| `offer_closed` | `content`, `expired`: Bool | `OfferService.recordClosed` (×, `expired: false`), or `evaluate` when a card's 3 days ran out (`expired: true`) |
| `offer_tapped` | `content` | `OfferService.recordTapped`; the paywall it opens sends its own `paywall_shown` with `source: offer` the content as the `content` property |
| `sleep_card_state_seen` | `state`: `topping_up` \| `sleep_running` \| `empty` \| `night_waking` \| `early_morning` \| `night_not_logged` \| `day_not_started` \| `night_only` \| `seems_not_logged` \| `getting_acquainted` \| `time_to_sleep` \| `just_woke` \| `soon` \| `next_sleep` | `HomeSleepSection`, from `Reading.dayPlanUses`, while Home is in front. Day plan: kept for the day, sent the next day (below) |
| `home_sleep_logged` | `action`: `fell_asleep` \| `woke_up` | `SleepLogModel.logged` on a `.saved` result, for Home's block only (`isOnHome`); not the Sleep screen's block, a changed start or Home's add-sleep sheet. Day plan |
| `sleep_question_answered` | `topic`: `start` \| `type` \| `wake` \| `early` \| `midnight`; `answer`: `time_kept` \| `time_changed` \| `nap` \| `night` | `SleepQuestionSession.answer`, when an answer was saved (never a refused one, never "Continue Timer"); the time itself never goes out. Day plan |
| `sleep_hint_dismissed` | `hint`: `early_bedtime` \| `awake_long` \| `nap_count_misfit` \| `short_night` \| `short_nap` \| `nap_count_changed` \| `sleeping_longer` \| `bedtime_moved` \| `fewer_naps` \| `week_bedtime` \| `week_wake` \| `bedtime_advice`; `how`: `today` \| `for_good` | `HomeSleepModel.hideForToday` / `turnOff`. Day plan |
| `sleep_schedule_changed` | `field`: `wake` \| `bedtime` \| `naps`; `source`: `schedule` \| `home` \| `onboarding` | `SleepScheduleStore.save(_:to:from:in:)`, one per field the save changed (`changedFields`), never the value; the onboarding's schedule page from `OnboardingView.createAndFinish` against the empty schedule. Day plan |
| `sleep_reminder_switched` | `reminder`: `before_nap` \| `before_bedtime` \| `before_wake` \| `own`; `on`: Bool | `SleepRemindersView`, the three plan switches and the switch of any own reminder. Day plan |
| `day_plan_opened` | `from`: `home` \| `sleep` | `DayPlanView(from:).onAppear`. Day plan |
| `next_feeding_shown` | `line`: `next` \| `last` | `HomeSleepSection` with the card, from `Reading.dayPlanUses`. Day plan |
| `plan_strip_seen` | `step`: `zero` \| `one` \| `two` \| `three` (the fitted plan's filled segments) | `DayPlanView`, keyed on what the screen shows (`uses(_:energy:)`). Day plan |
| `plan_fit_switched` | `on`: Bool | `SleepScheduleView`, the fit switch's setter. Day plan |
| `sleep_hint_shown` | `hint`: `fewer_naps` \| `week_bedtime` \| `week_wake` \| `bedtime_advice` (the week's hints only) | `HomeSleepModel.wasOnScreen`. Day plan |
| `sleep_hint_tapped` | `hint` (as above); `button`: `action` \| `no` | `HomeSleepSection.act` / `HomeSleepModel.decline`. Day plan |
| `plan_tomorrow_seen` | — | `DayPlanView`, while Tomorrow is on the screen. Day plan |
| `energy_seen` | `state`: `zones` \| `sleeping` \| `past` | `DayPlanView`, from `DayPlanEnergy.kind`. Day plan |
| `rhythm_part_opened` | `part`: `days` \| `trends` \| `day_rhythm` | `RhythmView`, on the part shown (the feed is `days`). Day plan |
| `sleep_trends_seen` | `period`: `week` \| `month` \| `six_months` \| `year` | `RhythmTrendsView`, the charts only (a locked card is reported by its tap). Day plan |
| `my_schedule_saved` | `action`: `fixed` \| `cleared` | `SleepScheduleStore.save` from the schedule screen when the fixed nap times changed (`napTimesChange`, by value: a new or moved time is a fix, fewer of the same a clear; a nap count edit that keeps them says nothing); never which time or how many. Day plan |
| `time_entry_chosen` | `choice`: `wheels` \| `keypad` | `ProfileView`, on a change of the setting. Day plan |
| `age_format_chosen` | `choice`: `automatic` \| `months_days` \| `months_decimal` | `ProfileView`, on a change of the setting. Day plan |
| `widget_sleep_logged` | `action`: `fell_asleep` \| `woke_up` | `WidgetSleepTap.perform` on a saved start or stop (app process). Day plan |
| `locked_card_tapped` | `entry`: `plan` \| `trends` \| `day_rhythm` | the locked card's tap in `DayPlanView` / `RhythmView`. Sent at once, as the `paywall_shown` it opens: a purchase step, not a moment of care |

**The day plan's events are sent the next day.** Each of the events
above marked "Day plan" happens at a moment of the baby's care — the card's
state at 3:00, a sleep logged, a question after a stop — so none is sent when
it happens: its own client time under the persistent id would rebuild the care
timeline `daily_activity` exists to avoid. A call site hands the use to
`DayPlanUsage.record` (a seam tests replace with a spy; the facade is a no-op
in the test host), which calls `Analytics.noteDayPlan`. The facade keeps each
DISTINCT use per local day in `analytics.dayPlanUses` — the tenth look at the
same state that day adds nothing — and `reportDayPlanIfDue`, run from `start`
and `appBecameActive`, sends every stored day before today, each use once,
stamped at noon of its own day with `sessionId -1`, like `daily_activity`.
A day's uses are kept and sent in one fixed order (sorted by their encoding),
never the order they happened in: the backend numbers events as they arrive,
so arrival order alone would replay the night's card states. A day is keyed by
its calendar date ("2026-12-02"), not an instant, so a time-zone change neither
finishes today early nor opens a second today; a day ahead of the clock is
pulled back into today, as the other day markers are. A day is dropped only
once every one of its uses reached a backend that `canSend`; a retired backend
keeps it for the next launch. Home records from a reading made today only
(`Reading.dayPlanUses(at:)`), so the card left from last night is not counted
for the morning before Home reads again. Opted out, nothing is kept, and
turning the setting off removes the stored days. So a chart reads "on how many
days was this used", never "how often" or "when". A view-level site (card seen,
a reminder, the plan opened) is checked with `-BBAnalyticsSpy` on the simulator,
not by a unit test.

Every event also carries `build_channel`. `Resources/PrivacyInfo.xcprivacy`
declares Product Interaction, Device ID and Purchase History (Analytics) and
Crash Data plus Other Diagnostic Data (App Functionality, for the remote
diagnostics residual), none linked, none tracking. Keep it, this section and
the App Store Connect answers in step.

## Navigation

`MainTabView` — five tabs: Home, Feeding, Sleep, Diapers, More. Growth,
«For the pediatrician», Recent activity, Events and Profile live under More
rather than in the bar;
`RecentActivityView` is the Dashboard's former recent-events section, moved out
whole. The Dashboard's own sections run header → activeTimers → quickActions →
stats → events → growth → progress. Its Growth header AND the data card under it are one
tap target into `GrowthView` — the second route to that screen — built as a
`contentShape` + `onTapGesture` driving a `navigationDestination`, not as a
`NavigationLink`: a link is a Button and would flatten the card's per-row
accessibility elements into one, the same trade `ExplainerCard` makes. The
named action on the header title is the way in without sight. The locked teaser
below is outside that gesture and keeps its own paywall tap. There is no
separate Settings screen: `ProfileView` carries the baby's details and settings
on one screen, deliberately merged from what used to be two More entries.
Every tab carries an `accessibilityIdentifier` (`tab_home`, `tab_feeding`, …)
because e2e flows select on them; the tab bar itself is reached as
`childOf: {text: "Tab Bar"}`. The bar's buttons are `tabbar.home` …
`tabbar.more`, set by a zero-size UIKit probe (`TabBarIdentifiers`), since
SwiftUI drops an identifier set inside `.tabItem`. On the iPhone it labels the
bar items and their private button views; on the iPad (iOS 18 on) the floating
bar draws each tab as a cell of a private collection view, which would read
the tab's symbol name (`house.fill`) and never the item's id: the probe also
labels the cells of the section with one cell per tab, by index.

**Home's back label.** Home's bar is hidden, but Home still sets
`navigationTitle("tab.home".l)`: the back button of a screen it pushes reads
that title to VoiceOver, in the app's language, as a screen pushed from More
reads "More". Each destination Home pushes (Events, Growth, the sleep
schedule, the day plan, the medicines) takes `.toolbarRole(.editor)`, so the
button draws the chevron alone and no "Home" appears in a bar Home itself
never shows.

**Where a saved event shows.** Home's Events section lists the three newest
of today's events of every type, doses included (`HomeEvents`, pure), and is
absent on a day with none. Header and rows are one tap target into
`EventsView`, built like Growth's (a gesture driving a `navigationDestination`,
the named action on the title), and that destination sits on Home's
always-drawn scroll view, not in the section, so a push survives the section
going away. A save from Home's quick action never ends in silence:
`AddEventSheet(onSaved:)` hands the saved event to Home, and once the sheet's
`onDismiss` has run (`entrySheet(isPresented:onDismiss:)`) Home asks one
question, `HomeEvents.isOnHome`, counting the saved event itself because the
`@Query` may not have caught up. On Home → Home cues the row; not on Home (an
earlier or later day, or a fourth event today) → Home pushes
`EventsView(highlight:)`, which cues it there after the push has ended. The
cue is one piece, `SavedRowCueModel` (`DesignSystem/Components/SavedRowCue`):
the least scroll (`anchor: nil`, easeInOut 0.25, none with Reduce Motion), a
2 pt primary ring outside the row for 1.5 s and a fade that stays with Reduce
Motion, and VoiceOver focus on the row. In Events, `SavedRowCue.target`
picks the row when it is drawn; for a free account whose event is older than
the window, the locked footer (scroll and focus, no ring); past the 20-row cap
with no footer, nothing, and the screen opens at its top. More › Events
passes no highlight. Recent activity lists every event too (`RecentEvent.event`),
windowed before its cap like the other kinds, with the row text Events uses
(`CustomEvent.rowText`); an event row swipes to delete and has no tap, and
the delete saves at once, so a dose's reminder is re-planned as from its
medicine's list.

**«For the pediatrician»** (`Features/DoctorReport/DoctorReportView`, 1.2.0)
comes right after Growth in More. Top to bottom: the name ①, the period line
(②, tap → the visit detail), the age ③, the questions card (④ open
questions, add, log the visit; ⑥ the questions asked at the latest visit,
«Back to the list»), the data cards ⑦ and the footnote ⑧. The numbers
come from `DoctorReportSummary` (`Core/DoctorReport/`), pure and built from
plain values through its store bridge, over `[periodStart, AppClock.now)`.
It feeds `PeriodSummary` (`Core/Summary/`), the calendar-day core the weekly
card also runs on, with the REPORT's input: running timers out and a sleep
that began before the period clipped to it — the weekly card counts a running
feed and files a sleep whole on its start day, so those rules live in what
each caller passes in, never in the core. A caller that reads sleep by sleep
day passes `sleepsOnDays` instead: pieces filed on a given date, which
`PeriodSummary` indexes by calendar date alone, so a night whose first piece
began the evening before the period still counts on its morning. Feeding, sleep and diapers each
average over their FINISHED days with entries (today stays in the counts, but
the report is opened mid-morning); with none — a period under 3 days, or a
longer one whose finished days hold nothing of that kind — the section prints
its raw counts instead. The per-day figure is nil exactly then, and the card
and the PDF branch on it (`averaged`), never on the period's length, so the
«days with entries» line, which qualifies an average, goes with it. The share button ⑩ (Premium) makes
`DoctorReportPDF`: an HTML page over the SAME `DoctorReportSummary` and the
same `ReportFormat` / `WeeklyFormat` helpers (`Core/Formatting/`, shared with
the export and the weekly card), so the PDF cannot print a number
the screen does not; the screen's period length and dates are the PDF's
`ReportFormat.periodLength` and `dayMonth`, glued by a no-break space, and the
age is `Baby.describeAge`'s, glued where it is made. `DoctorReportPDFTests`
pins that as strings, and scans
the page for a closed list of verdict words. Medications given in the
period (`summary.medications`: a medicine's doses together, older events by
their trimmed, case-insensitive name beside them, nameless ones in one line;
each line's doses grouped again by dose text in order of first use, so a
changed dose shows one caption, and in the PDF one row, per text) are a card
after Diapers and a fixed-column table after the PDF's diapers section. Both
are absent when no dose falls in the period. A dose counts as an entry
for the new-period card, and the table moves to the next page whole when
it fits on one. When the weight percentile shows a figure and two weighings
or more are known, the PDF closes with a weight-for-age section after the
questions, before the closing line. `WeightForAgeChart`
(`Core/DoctorReport/`, in `summary.growth`) is what it draws, with no drawing
in it: the screen's window, the weighings, WHO 3rd, 50th and 97th sampled
daily, a whole-kg y axis and the dates the x axis may be labelled at.
`DoctorReportPDF` writes it as an inline `<svg>`, which the formatter draws
as vectors with every label left as text in Helvetica Neue; the 523.2 pt
printable width lays out as 612 CSS px, so the svg spans it with a 523.2-wide
viewBox and one user unit is one page point. The x labels are placed by the
renderer, which knows the font: each centred on its tick and kept inside the
plot, and labels that would touch go with their ticks — first the months on
the start's label, then every second one — so every tick drawn carries its
date (DECISIONS 2026-11-06). The section is one block: a month's report takes
it and the closing line to page 2 and leaves page 1 as it was, and a short
period keeps its one page. On the screen, a weighing with a head value shows
it on a line of its own under the date and values, as the PDF's table gives
it a column, and the row stays one VoiceOver element. It renders through `PagedPDF`
(`Features/Export/`), which the export shares. `UIMarkupTextPrintFormatter`
slices its layout at the page height and ignores the CSS break rules, so a
document hands over its blocks and rows, every page is composed as its own
small HTML document with its own formatter, and the engine's page count says
what fits: rows move whole, a table prints its head on every page it reaches,
and a document that fits one page is laid out once, as it is. Each page's table
would size its own columns, so their widths are fixed in advance from all of
a table's rows, measured at the faces the page prints in (`PDFColumns`): every
column first gets its head's widest unbreakable piece plus its padding, and
the rest goes by what each would take, its head on one line or its longest
cell, capped so one long note wraps rather than squeezing the others. Heads
too wide for the table together are a copy problem: the header fit test names
the head. The report's own
`UIPrintPageRenderer` subclass draws the footer (brand · name · period, «Page
N of M») on every page. Both PDFs print in Helvetica Neue with a named fallback
list and no colour emoji, the footer included (DECISIONS 2026-11-02). Both
carry the app language in `<html lang>`, and the fallback list's Han block
starts with the language's face (`PagedPDF`): Hiragino Sans for Japanese,
Apple SD Gothic Neo for Korean, PingFang TC for Traditional Chinese. The
first family holding a character draws it, so 骨 and 直 print in that
language's forms; the footer takes the same order.
`PDFPagesTests` reads rendered files back with PDFKit to pin all of it.
The button has no `@Query` of its own: `DoctorReportSummary.Input.load`
fetches with `Input.window(periodStart:)`, the same window
`ReportDataSection`'s queries use. Every PDF prints numbers in the app
language; every CSV stays dot-decimal with units in its headers (DECISIONS
2026-11-02), comma-delimited, and starts with a UTF-8 byte-order mark
(`ExportGenerator.csvData`): without it Excel reads the file in the system's
legacy code page and Cyrillic or CJK turns to mojibake. A field holding a
comma, a quote or any line break is quoted.
A file name cleans and caps the baby's name alone
(`ExportGenerator.fileNamePart`), and `ExportGenerator.fileName(fitting:_:)`
lets that name give way, a whole character at a time, until the whole fits
the 255 UTF-8 bytes a file name may take: the day and the extension always
stay. The Export PDF is «All entries – Mia – 2026-11-05.pdf», the report
«Pediatrician report – Mia – 2026-11-05.pdf» (DECISIONS 2026-11-06). A
visit is changed in ONE place, `VisitDetailSheet`, presented everywhere
through `.visitDetailSheet(item:)` — from the period line, Events and Recent
activity. That modifier deletes in the sheet's `onDismiss`, after the sheet
is gone: deleting while a sheet still holds the model makes its body read a
deleted model ("backing data could no longer be found"). The question sheet
follows the same rule in the report screen. The doctor sheets are plain
`.sheet`, never `.entrySheet` — no rating prompt over a question for the
doctor (DECISIONS 2026-11-01).

**Deep links.** `nenita://tab/<home|feeding|sleep|diapers>`
(`Features/Widget/DeepLink.swift`, shared with the widget) selects a tab. The
`onOpenURL` sits on the app root, not on `MainTabView`: a cold launch shows the
~5 s splash first, and a URL that arrives while no view listens is dropped. The
root keeps the destination, and `MainTabView` takes it when it appears (or at
once, when it is already up). Before onboarding is done a link just opens
onboarding and is not kept. The widget's tap areas build these URLs. The
scheme is registered in Info.plist only so that `xcrun simctl openurl booted
nenita://tab/sleep` works for testing; a widget link would reach its app without it.

**The widget's tap areas, and its feeding button, which starts a feeding timer**
(`teamdocs/design/m1-live-activity.md` § 5):
- **Small:** the whole widget opens Feeding (`widgetURL`). WidgetKit ignores a `Link` in this family, so only the capsule's button is a separate target.
- **Medium:** the left column and the feed row open Feeding, the sleep row opens Sleep (each a `Link`). The feed row hides while a feed runs, since the capsule already shows its minutes. The rows are 30–40 pt: they take layout priority over the spacer, so the smallest medium widgets (SE, 10.2" iPad) shrink them rather than overflow.
- **The capsule:** with no feed running, it is `Button(intent: StartFeedingIntent())`. That is a `LiveActivityIntent`, so it runs in the app's process, where the store is writable and `TimerActions` exists, and the Live Activity may start from the background. It calls `TimerActions.startFeedingFromWidget`, a left breastfeed that does nothing while any feed runs or before onboarding has created a Baby. While a feed runs, the capsule is a `Link` to Feeding (medium) with the feed's glyph and whole minutes. With no Baby yet (`entry.hasBaby == false`) it looks idle but only opens the app.
- **The onboarding showcase** renders the same view with `isInteractive: false`, so a tap there starts nothing.

**The widget's sleep buttons** (1.6, with `ReleaseFlag.rhythm` on): "Fell
Asleep" is `Button(intent: StartSleepIntent())`, "Woke Up" is
`Button(intent: StopSleepIntent(sleepID:))` with the running sleep the entry
carried. Both are `LiveActivityIntent`s like the feeding button, their
bodies app-only, and both call `WidgetSleepTap.perform`
(`Features/Widget/WidgetSleepTap.swift`, excluded from the widget target in
project.yml). The start is the app's `TimerActions.startSleep` (the plan's
type, the record check, the Live Activity); the stop is the app's
`stopSleep` with its record check and the two-running-sleeps exception. Both
pass `lengthConfirmed: true`, because the widget has nowhere to ask about a
length. The store decides, not the timeline, which can be a minute behind:
a start while any sleep runs is refused, and a stop of a sleep ended or
deleted elsewhere is refused. With the switch off both write nothing.

A refused tap saves nothing and stores `WidgetRefusal` (reason `running`,
`overlap` or `ended`, and its time) under `bb.widget.sleepRefusal` in the
App Group. The widget shows its line for 120 s, and a saved tap clears it;
the widget only reads it, so it never removes a newer one the app has just
written. A tap within 3 s of the widget's own saved tap
(`bb.widget.sleepLastSaved`) is the second of a double tap and is dropped
silently: the reload may already have swapped the capsule, so it would stop
the sleep just started or start one just stopped. A
start whose questions are due (the plan's "another nap or the night?", or
the start time's check) stores `SleepStartToCheck` (`timer.startToCheck`, 2 h,
beside the stop's `timer.stopToCheck`). `SleepStopQuestion` asks at the next
opening: first a pending stop, then the start through
`SleepQuestionSession.afterWidgetStart`, only while that sleep still runs as
it began. The tail is the Lock Screen stop's: `afterChange`, a widget
reload, the Live Activity's settle, then the reminder chain rebuilt and
awaited (a background launch has no scene to observe the save). On the
simulator, `-BBWidgetSleepTap fellAsleep|wokeUp` runs the intent once at
launch and logs `widget.sleepTap outcome=…` under the category `Widget`.

Where the buttons draw (`WidgetSleepViews.swift`): a second widget kind,
`BabyBloomSleepWidget`, small only, shows the time awake since the last
sleep ended (or "Log the first sleep") or the running sleep's minutes, over
the one capsule. With the switch off its `supportedFamilies` is `[]`, so the
gallery offers no Sleep widget, and one already placed draws the feeding
widget. `WidgetBundleBuilder` takes only `#available` conditions, so the
kind stays in the bundle and the families carry the switch. With the switch
on, the medium (`withSleepButton`) drops the name line for a row of two
capsules, feeding and sleep, and a refusal line takes the place of the
last-feed row. With it off the medium is 1.5.0's (`releaseBefore`). The
capsule steps down from glyph and words at 14 pt to 12 pt, then to the
words alone, and never to a shorter word. A refusal line is 12 pt semibold,
two lines, scaled to 0.8 at the least. `BabyBloomEntry.timeline()` gives one
entry a minute, plus one at the refusal's `refusalUntil`, where the line
leaves. The provider reads the running sleep and the last ended sleep from
the store and the refusal from the App Group, and `at(_:)` copies every
field.

The widget writes time since an event in whole days from 48 hours, rounded
down, as Home's Today tile does (`WidgetCopy.elapsedText`): the medium's feed
row, the hero past 12 months and the overdue line («Прошло ещё 4 дня»).
«131 ч 5 мин» left the reader to divide. A duration keeps its hours and
minutes (`WidgetCopy.minutesText`): a running feed in the capsule, a running
or finished sleep, the countdown to the next feed and the Live Activity's
ended timer.

The splash plays on **every** cold launch (~5s) — it is `@State`, not
persisted, and there is no `hasShownSplash` flag.

## The release switch and the clock

**One switch per release, `ReleaseFlag`** (`Core/Runtime/`), stands over
every visible change of a release that lands over many changes: the
screens, the widget and the services that show or schedule something ask
its `isOn`; the engine modules carry no flag. Off, the app behaves as the
release before. Each flag has its own compiled default, launch argument and
App Group key, and `ReleaseFlag.all` lists the flags in force. On the
simulator `-<argument> on|off` overrides the default for one launch, and a
value that is neither calls `fatalError`. At launch `ReleaseFlag.mirrorAll()`
copies each effective value into the App Group, where the widget reads it
(an extension gets no launch arguments), and removes the keys of retired
flags (`retiredMirrorKeys`: 1.5's `bb.dayPlan.enabled`). The flag in force is
1.6's `ReleaseFlag.rhythm` (`-BBRhythm`, App Group `bb.rhythm.enabled`),
compiled off: with it off the app is 1.5.0. The day plan's switch was retired
once 1.5.0 shipped with it on.

A 1.6 setting is gated where it is read, not where it is drawn, so no screen
can forget it: `AgeFormat.inForce` turns a stored age format into
`automatic` with the flag off (`AgeFormat.current` and every screen that
observes the key go through it), and `SleepSchedule.fixedTimesInForce` reads
stored fixed nap times as none (the baby's schedule, the plan, the reminder
chain and the widget; `SleepScheduleEdit.Saved(baby)` too, so a save writes
none over them). The stored values wait for the flag. Their rows ask
`AgeFormat.isOffered` and `SleepSchedule.fixedTimesOffered`
(`SleepNapTimesContent` is nil). Unit tests get no launch argument, so they
run with every flag at its compiled default; in DEBUG `ReleaseFlag.forced`
sets one by its argument, and `forceRhythm(_:)` in the tests sets it for one
test. `FlagOffTests` pins each gate from both sides. The paywall's list is
`PremiumFeatureList.features`: 1.6's (`rhythm`, the fitted plan's line
first) with the flag on, 1.5.0's (`released`, the whole history's line)
with it off; fit and translation checks walk `everyLine`, both lists' lines.

**The plan's mode** (`Core/SleepPlan/SleepPlanMode.swift`): the day follows
the usual table's plan or, in Premium, the plan fitted to the baby. One rule,
`SleepPlanMode.resolve`, gives it: fitted only with `rhythm` on, the fit
switch on (`SleepPlanDeviceSettings.fitsPlan`, a device setting, on until
moved) and an entitlement — the store's answer in this process, or before it
the mode last resolved from an answer; a first launch is the table's.
`SleepPlanModeSource.shared` holds the answer in memory and writes each
resolved mode to the App Group (`bb.sleepPlan.mode`) on every answer, and on
the switch once an answer has come. A source that is never given an answer
reads that mirror through the same rule: a launch in the background before
the store answers, and the widget, which compiles the source but never asks
the store (it reads no plan yet). Every `SubscriptionManager.refreshEntitlements`
(launch, foregrounding, purchase, restore, each transaction update) gives it
`isPremium`; on the simulator `-BBForcePremium true` therefore resolves fitted (`false` the table's), `-BBEntitlementLapseAfter` walks a lapse through this same path, and
the mirror it leaves lasts until the next launch's answer. Whether a Premium
part is drawn is a separate, narrower question:
`SubscriptionManager.knownPremium` is the store's answer in this process,
before it the last answer this phone received (`bb.premium.lastAnswer` in the
standard defaults, written on every answer, a lapse included; never in the
App Group, never synced), nil on a first launch, and at once under
`-BBForcePremium`. `showsRhythmPremium` (`rhythm` on and known Premium) gates
only drawing: Tomorrow, the fit switch on the schedule screen and the week's
four names under the hidden hints; never the mode, the history or a
purchase. `rhythmPremium` is the same question with its three answers, for a
screen that draws a lock in the part's place: false the lock, nil neither. Rhythm's
Days takes its window from it too (nil: the free 15 dates, nothing locked);
the history lists keep `isPremium`. Tests build the store with `SubscriptionManager.forTests()`, over a
suite of their own. A change goes to
`SleepPlanModeSync.apply`, which reloads the widget, plans the reminder
chain again, so a lapse returns the chain to the table's, and posts
`SleepPlanModeSync.changed`: Home and the day-plan screen (`sleepPlanRefresh`)
and the reminders screen read the plan again, since the store's first answer
comes after Home's first reading. A lapse while the
app was closed shows at the next launch's first answer, as the mirror still
says fitted. A lapse is reported once, so `noteEntitlement` also keeps
"the end of Premium is still to tell" in the App Group defaults
(`SleepPlanDeviceSettings.isLapseNoticeDue`), cleared by a gain: Home's one
notice about it (`SleepNotice.lapse`, words and a close, no action) can come
in a later process. It is marked when on screen, as the new age is, and only
the table's plan shows it. `SleepPlanReading` carries the mode it was read in
(`SleepPlanModeSource.shared.mode` by default), and `SleepReminderSync` plans
today and tomorrow in it. `FreePlan150Tests` holds the free plan to 1.5.0's: every day-plan seed
but `remindersFull`, at nine moments of a day, against lines recorded off the
v1.5.0+33 tree.

**The fitted plan** (`Core/SleepPlan/SleepFit.swift`, `SleepFitCache.swift`).
`SleepFit.read` takes the full days of the history window (each carries its
shape: the windows and the joined naps in minutes, from the wake to the
night start) and gives the baby's figures: the recent nap counts, the
medians at each position of the days with one count, and the median day
sleep. `SleepBasePlan.make(…fit:)` lays the fitted day over the table's at
the chosen count. The count is the median of the last five full days (from
two), held to the age's band ± 1 and stepped toward the table's until the
day holds it; the parent's count always wins. Every window but the first and
every nap moves toward the baby's median at its position, held to the
table's value ± 10 min, by a weight that grows with the full days of that
count (0.30 at one, 0.80 from seven). From three full days the day sleep
moves toward the baby's median by that weight times a trust that falls with
age, inside the age's range and the hold the fixed first window leaves; the
naps and windows are then scaled to the schedule's day by the same fill and
shift the re-plan uses, so no window passes the cap. A nil fit is the
table's plan by construction. `SleepFitStatus` gives the counting strip
(0, 1, 2 full days) and the "fitted" mark (after it, when the plan differs
from the table's) from one value. `SleepFitSource.fit` is the one way to
read it: nil in the table's mode, else from `SleepFitCache`, in memory only,
keyed by the baby, the day's start, its `SleepBabyTerms` and a fingerprint
of the sleeps the fit reads (those before today's noon and before now, by
id, start, stored end and type); a few keys are kept, since the questions
read past moments of the day. `SleepPlanReading` carries `fit` and
`fitStatus`; `SleepDayPlan.make`, `SleepNow.read`, the hint at a nap's end,
`SleepDaySummary`, the reminder plan's input and its next change take the
fit with no default, so each caller states which plan it reads. Tomorrow's
chain takes today's fit. Kept on the table: the full day's plan naps, the
schedule's fit and new-age checks and Dashboard's sleep target. The schedule
editor's preview and Auto's count take the fit (`SleepScheduleEdit.fit`),
which the screen reads into its state with the fit switch, on appearing, on
each switch, on each mode change `SleepPlanModeSync` posts (a store answer
included) and after each save, since the saved times are part of what the
fit reads: the mode is not observable and a pinned clock never moves the
screen's `now`. A cold read logs its figures (full days, pieces,
milliseconds; category `SleepPlan`), nothing that names the baby.

**The week's shifts** (`Core/SleepPlan/SleepWeek.swift`, `SleepWeekShift.swift`).
`SleepWeek.read` takes the 7 dates before today and reads each date's bedtime
(the earliest night filed on the next date) and wake (the latest finished
night filed on it) on their own, in clock minutes from the date's midnight
(past 1440 after midnight), so a date that is not full still gives the event
it has; with them, the time asleep of the nights filed on each full date.
`SleepWeekShift` reads three offers from it, each a time the parent may take
with a tap and never applied by itself: the bedtime shift (the median of 3
bedtimes or more, 20 min or more from the schedule's, offered on the 5-minute
grid), the wake reading (a shift of 45 min or more moves wake and bedtime by
the same minutes; otherwise latest less earliest over 60 min is a note with no
action; 3 wakes or more), and the bedtime advice (the schedule's night more than
20 min outside the age's range, 3 full days whose median night is past the same
edge, and a trial `SleepBasePlan` in the mode in use with the night on that
edge, 20 min or more nearer, fitting the nap count in use and with every window
inside the age's limits). Both bedtime offers read the day as the schedule will
after the tap: a wake left to the age's default moves with the new bedtime
(`SleepWeekShift.wake(after:)`, as `SleepSchedule.resolve` reads it). Every
offered time is clamped to `SleepScheduleLimits`, and no bedtime offer makes a
day that fits misfit, by the age or by the parent's own nap count. The phone
keeps per baby, beside the dismissals (`SleepPlanDeviceSettings+Week.swift`),
the parent's "no" to a bedtime shift (the schedule's bedtime and the gap then:
it returns only 10 min further the same way; read against another bedtime it is
removed, so going back to the old bedtime does not revive it) and the date the
advice was first shown, kept as a calendar date so a trip across time zones
does not move it (it rests until the 7th calendar date after). The schedule is not
versioned, so after the parent edits it the week still holds the days before
the edit.

**The week's hints** (`Core/SleepPlan/SleepWeekHints.swift`). After the eight
hints of the day `SleepHint.read` offers four read from the week, in this
order: fewer naps may suit (`SleepNapTransition`: of the week's last 5 full
days at most, 3 or more, 60 % or more had fewer naps than the plan's count or a
last nap under 15 min; the lower count inside the age's range and fitting the
schedule's day; offered only, the count never moves by itself), the bedtime
shift, the wake shift or spread, the bedtime advice. They are read only when
none of the eight holds at that moment, dismissed or not, and only when the
caller gives a `SleepWeekInput` (the week and the phone's answers), which
`readNow(week:)` builds in the fitted mode only. Each has the dismissals of
the eight; those with an offer also have a "no", kept per baby in
`SleepPlanDeviceSettings+Week.swift` and never listed as a hidden hint: the
bedtime shift's keeps its gap, the others rest the date of the "no" and the 6
after (`SleepWeekMemory.rests`; a "no" to the wake shift rests the spread too).
On Home, "Hide for Today" on the bedtime shift also records its "no" (a
hint has no close of its own, and `close` also runs after a notice's action, so
it records none), and the advice's first showing is stored when it is on
screen (`HomeSleepModel.decline`, `hideForToday`, `wasOnScreen`). Home's
model reads the week through `HomeSleepModel.storedWeek`: `SleepWeek.read(in:)`
keeps it in `SleepWeekCache`, in memory, under the fit's key (two entries), and
reads it fresh while any sleep in the window is running or ends after now,
since its reading moves with the clock while the stored end does not. The
notice (`SleepNoticeContent`) gives each its words, its rows, its action
(Switch to N Naps, Move Bedtime, Move Both Times: `HomeSleepModel.setNaps`,
`moveBedtime`, `moveBoth`, each saved as a schedule change from Home) and its
"no" (`decline`, the keep button beside the action on `BBNoticeCard`, under it
when both do not fit one line and always at the accessibility sizes); the
bedtime shift's row is the week's own bedtime on the 5-minute grid, while its
button names the offered, clamped time. The wake spread has no button. The
hidden hints list the four after the eight for Premium only
(`HiddenHintsView.listed(premium:)`); without it a hidden week kind stays
stored. Simulator
levers: `-BBRhythmHintReset true` forgets every answer and the four kinds'
dismissals; `-BBRhythmHintNoDaysAgo fewerNaps=2,weekWake=7,bedtimeAdvice=0,adviceShown=6`
dates each "no" (or the advice's first showing) that many days back;
`-BBRhythmHintNoGap <minutes>` stores a "no" to a bedtime shift that many
minutes later than the schedule's bedtime (negative: earlier).

**`AppClock` is the sleep path's clock.** It moved to `Core/Runtime/`, which
the widget compiles with `Core/SleepSchedule/`, `Core/SleepDay/` and `Core/SleepPlan/`. Timers (`TimerActions`), the
Sleep tab, `SleepEntry.duration`, the elapsed timer and the history window
read `AppClock.now`, so `-BBNow` moves all of
them together; `DayPlanTestHooksTests` reads those files and fails on a bare
`Date()` outside a comment or a stored default. `Calendar.isDateInToday` reads
the real clock, so a "today" list filters through `AppClock.today(_:date:)`
(Home's counts, the Feeding and Diapers Today lists). The export takes one
moment when it starts and passes it down: the range's start, the record
counts, the generated date, the printed age and the per-day average all stand
on it. `PinnedClockReadersTests` holds these readers to the same scan. A pinned clock stands still:
`AppClock.ticking(_:)` returns the pin for every `TimelineView` tick, and the
tick itself on the real clock, so a running timer still moves once a second.
The app mirrors the pin into the App Group (`bb.clock.pinned`), or removes a
stale one, at launch; the widget reads the mirror on every call. Its entry
carries the pinned moment (`pinnedNow`) while the timeline's own dates stay
real, because WidgetKit schedules on the device clock.

**Pending notifications are counted by family.** iOS keeps at most 64
pending requests per app, shared by the fixed reminders, the medication
reminders and the sleep plan. Every sleep request's identifier starts with
`bb.sleep.`; `PendingNotificationKind` sorts identifiers into sleep,
medication and other, and the pending log ends with one line,
`total N (sleep k, medication m, other o)`.

## Build and generation

`BabyBloom.xcodeproj` is **generated** from `project.yml` by XcodeGen. Never
edit it by hand:

    xcodegen generate

XcodeGen **silently ignores unknown or misplaced keys** — no warning, no
error, no diff. After changing `project.yml`, verify the generated artifact
actually changed. This has cost the project real time more than once.

Build phases are driven purely by the `sources` scan; there is no target-level
`resources` key. That is why `WidgetResources/Localization` is declared under
`sources` with `buildPhase: resources`.

**Swift packages** are declared in `project.yml`'s top-level `packages:` and
linked per target: Amplitude-Swift reaches the APP target only (the widget
links nothing from it); its two dependencies are listed too, only to pin them.
All three are `exactVersion`, and `Package.resolved` — committed under
`BabyBloom.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`, surviving
`xcodegen generate` — is part of that pin: a diff to it needs the privacy
review in Analytics above.

**Secrets never live in the repo — it is public.** The app target's Debug and
Release configurations are based on `Config/App.xcconfig` (XcodeGen
`configFiles`), which sets `AMPLITUDE_API_KEY =` empty and then
`#include? "Secrets.xcconfig"` — the optional include, so a missing file is
not an error. `Config/Secrets.xcconfig` is gitignored; to add the key locally,
copy `Config/Secrets.example.xcconfig` to it and fill in the value. Info.plist
reads it as `AmplitudeAPIKey = $(AMPLITUDE_API_KEY)`. Do not put the key under
the target's `settings:` in `project.yml`: a target build setting outranks the
xcconfig and would silently pin it empty. A fresh clone therefore builds and
runs with an empty key, which makes analytics a no-op (below). `Config/` sits
outside every target's source path, so no xcconfig is ever bundled.

A second pre-build script, "Refuse a Release archive without the Amplitude
key", checks — without echoing it — that the key is not empty, not the
`Secrets.example.xcconfig` placeholder, and exactly 32 characters: in a Release
**archive** (`ACTION == install`) a failure is an error — the build would ship
with analytics off or rejected — and in any other Release build a warning;
Debug builds and a fresh clone are untouched. **Build logs are not shareable from a checkout that
has `Secrets.xcconfig`:** xcodebuild prints every build setting as an
`export` line for each script phase, the key included. Redact it (or build
without the file) before pasting a log anywhere.

## Test hooks — how the app is driven

iOS folds `-key value` launch arguments into `UserDefaults`' argument domain,
so every `@AppStorage` key is drivable from the command line with no product
code: `-hasCompletedOnboarding`, `-appLanguage`, `-appAppearance`.

The hooks below *are* product code, and all but `-BBSkipSplash` are gated on
`#if targetEnvironment(simulator)` — not on `DEBUG`, because a
release-optimized QA build is still a real build on a real device and no
shipped binary may carry a path that wipes data, hands out a paid
entitlement, spends a rating prompt or swaps the analytics backend:

| Argument | What it does |
|---|---|
| `-BBSkipSplash true` | Skips the splash. `@State`, so it needs a hook. |
| `-BBSeedScenario <name>` | **Simulator only.** Wipes the database (and the day's kept usage counts, `analytics.dayPlanUses`, so a seeded day starts with none counted) and seeds one deterministic fixture (`lowGain`, `healthy`, `sparseLogs`, `newbornWindow`, `newbornStalePair`, `showcase`, and two with RUNNING timers for the Live Activity: `runningLongFeed` — a left breastfeed at 7 h 58 min plus a 40 min nap, `runningBottle` — a 12 min formula feed; seven for the weekly card, built from `AppClock.now`: `weeklyNormal`, `weeklyFirstWeek`, `weeklyGaps`, `weeklyNewborn`, and three for its gain line without a pair, each `weeklyNormal` with other weighings — `weeklyOneWeighing` (one, in last week), `weeklyWeighedThisWeek` (last week's one plus one an hour before now, or at the week's end in Monday's first hour), `weeklyOlderPair` (a pair in the week before only); and five for the pediatrician screen, also from `AppClock.now`: `doctorMonth` — one visit 20 days ago with 2 asked and 3 open questions, `doctorNoVisit`, `doctorVisitToday`, `doctorTwoVisits` — two visits on one date plus an older one logged late, `doctorEventsCap` — `doctorMonth` plus 24 events (31 inside the free window) and a second visit on day 4, past the free list's 20-row cap. All five share a base of 10 weighings, 182 feeds, 41 sleeps, 140 diapers and 15 baths; the totals are pinned by `SeedScenarioDoctorTests`; and `medsTwoCourses`, also from `AppClock.now`: paracetamol every 6 h with a 24-hour maximum of 4, its latest dose two hours ago, so the next is still to come; vitamin D once a day, its latest 26 hours ago, so allowed now; and two medication events from before medicines, one named and one bare, pinned by `SeedScenarioMedicineTests`; and ten for the offer rule, also from `AppClock.now`, each putting one moment on its threshold or one short of it and writing the end of onboarding: `offerDays2`, `offerDays3`, `offerDays6`, `offerDays7` (records on that many distinct days), `offerWeighingClean` and `offerWeighingFlagged` (one weighing added today, a 3 % dip and a loss past 10 %), `offerOldest14` and `offerOldest16` (the oldest record that many days old), `offerOnboarded27` and `offerOnboarded28` (onboarding ended that many days ago), pinned at any hour by `SeedScenarioOfferTests`; and `pluralSweep`, also from `AppClock.now`, which puts one count n (`-BBCount <n>`, default 21) on every screen that can carry it so plural forms are read live: n doses of a medicine in the last 24 hours with a maximum of n, n questions asked at a visit today, and either an age of n days (n below 7, no weighings) or, from 7, weighings past the newborn window that give a gain interval of n days and a trend drop of `-BBDrop <x.y>` centile spaces (default 1.5; the birth weight is under the 9th centile, so any drop from 1.0 is flagged). The age and the gain interval cannot share one n — the age reads in days only in the first week, the growth cards ignore the first 21 days — and the age wins below 7). The day-plan seeds (`SeedScenario+DayPlan.swift`) are one table: a 6-month-old Mia with four usual days before the case's own pieces, each record placed on clock times of `AppClock.now`'s calendar day (so a daylight-saving day keeps its clock times), a record that starts after now left out and one that ends after now left running. The names are the cases: `dayOnPlan`; `napShort`, `napLong`, `napMissed`; `morningEarly0500`, `morningEarly0530`, `morningLate0930`, `morningLate1000`; `nightBroken3` (three night pieces) with `nightBroken3TopUp0700`, `nightBroken3TopUp0930`, `nightBroken3DayPiece`, `nightBroken3At0559`, `nightBroken3At0601`; `nightWaking0300`, `sleepRunning0300`; `carryOverShort`, `carryOverFull`, `bedtimeEarly`, `nightShort`; `dataThin`, `firstDay`, `dayAbandoned`, `dayNotStarted`, `nightNotLogged`; `age3m` … `age37m` (the eve of that month birthday; `age3m` to `age24m` keep finished pieces only, so no sleep is left running at any pin of that day (`FreePlan150Tests` asks for the open ones too, `leavesRunning`, as 1.5.0's seeds left them), and the seed logs today's age in months beside the fixture's age and the birthday, since under `-BBKeepSeed` a pin on the eve reads one month less); `napOrNightAsk`, `napLateStart`, `napOverlong`, `napWokeEarly`, `napCrossedMidnight`, `overlap`, `twoTimers` (two naps running from 09:30 and 09:50, as 1.4.0 could leave them); `updatedFromPrevious` (stores no schedule, as after an update), `scheduleUnfittable` (24 months, wake 07:00, bedtime 23:00: a day 45 min longer than its naps can fill, 22:15 fits) and `remindersFull` (eight medicines with their reminders on, every plan reminder on and five own reminders). The rhythm seeds (`SeedScenario+Rhythm.swift`) run on the same machinery and shape each date against the table's plan for that date's own age, computed at seed time: `rhythmDays0` … `rhythmDays7` (the last N dates fitted: windows 15 min shorter, naps 20 min longer) and `rhythmDays7Same` (the table's own week); `fullDayEdges` (one full-day edge per date); `napTransition`, `napTransitionWrongAge`, `napTransitionCap`; `bedtimeShift`, `bedtimeFewObs`, `calmAndHint1`, `wakeSpread`, `wakeShift`; `bedtimeAdvice`, `bedtimeAdviceBreaks`; `scoreRef2`, `scoreRef3` (2 and 3 reference days); `history120` and `history120Preterm` (120 dates jittered by a fixed-seed generator, so the same `-BBNow` gives the same days, with named runs of dates that are not full, short nights and a 15-date gap after which the reference days drop to 0, 1 and 2); `emptyBaby` (no records, aged `-BBAgeDays`). `SeedRhythmTests` proves each seed's full days through `SleepFullDay.days`. Where two pieces overlap now, the earlier one ends at now, so one sleep at most is running (`twoTimers` alone keeps both). `DayPlanSeedTests` pins that no seed holds a record after now and the shape of the main ones. An unrecognised name, or a `-BBCount`/`-BBDrop` that is not a positive number, logs the reason and calls `fatalError` — a typo fails the run instead of quietly testing against the previous fixture's leftovers. |
| `-BBPseudoLanguage en-XA\|ja-XB` | **Debug simulator builds only** (`DEBUG` and the simulator: a test language has no place in any shipped binary). Serves a pseudo-language's table in place of the stored language's; the plural rule, locale and typesetting follow its base (en, ja). The picker and the stored `appLanguage` are untouched, and the language reverts on a launch without the argument. See § Localization, Pseudo-languages. |
| `-BBKeepSeed true` | **Simulator only.** With `-BBSeedScenario <name>`, relaunches the store that scenario left without wiping it, so a later `-BBNow` steps the same seeded day on. A store left by another scenario, or by none, a store with no baby, or a `-BBNow` before the moment the store was seeded at calls `fatalError`. |
| `-BBSeedBirthHour <h>` | **Simulator only.** With `-BBSeedScenario <name>`, every seeded baby is born at hour h (0–23) of its birth day instead of midnight, so a seed such as `age6m` stands on the birthday of a baby born in the evening. Out of range or malformed calls `fatalError`. |
| `-BBShiftMinutes <n>` `-BBAgeDays <n>` | **Simulator only.** Read by the rhythm seeds at seed time: the week's bedtime or wake shift of `bedtimeShift`, `bedtimeFewObs`, `calmAndHint1` (default 30) and `wakeShift` (default 45), −120…120; the age in days of `emptyBaby` (default 180), 0…1500. Out of range or malformed calls `fatalError`. |
| `-BBSleepReminderFireIn <s>` | **Simulator only.** Every sleep request (`bb.sleep.` identifiers) fires N seconds from the real clock instead of at its time, keeping the words of its planned time. A plan built under a pinned `-BBNow` puts its times hours away on the real clock, so without it no delivery could be looked at. |
| `-BBNow <ISO 8601>` | **Simulator only.** Pins `AppClock.now` (e.g. `2026-10-26T00:00:00`, local time), which the weekly card, the Monday notification, the weekly, doctor, medicines and plural-sweep seeds, the pediatrician period length, the visit date's default and upper bound, the Today tile's «last feed … ago», the medication screens (status lines, a dose's default time and the picker's upper bound, a course's end date, the confirmation), the Add Event form's default time and its Medication bound, the offer rule and its seeds, the baby's age, the week charts, the sleep path (timers, the Sleep tab, a sleep's duration, the elapsed timer, the history window), the day-plan seeds, onboarding's birth date (its default and the picker's upper bound), the diaper form's time, the Today lists, the export (its range, date and averages), the growth, event and visit defaults, the growth rules' "now", the review prompt, the Live Activity sync and the widget (through the App Group copy) read. Model defaults (`createdAt`), notification fire delays and the widget's placeholders stay on the real clock. A value that does not parse calls `fatalError`. |
| `-BBNowTick true` | **Simulator only.** With `-BBNow`, the pinned clock starts at the pin when the app launches and runs in real time from there, for a check that waits for a planned moment to pass. The launch instant is mirrored to the App Group (`bb.clock.tickFrom`) beside the pin, so the widget's clock runs from the same start and each entry of a timeline stands on its own minute; a launch without it removes the key. Without `-BBNow` it does nothing; a value that is not a boolean calls `fatalError`. |
| `-BBWeeklyNotifyIn <s>` | **Simulator only.** Schedules the weekly notification N seconds out, whatever the week holds, so its banner can be looked at. |
| `-BBLogPendingNotifications true` | **Simulator only.** On every foreground, and after each medication reminder pass, logs each pending notification request with its family (`sleep`, `medication`, `other`) and its next fire date (category `Notifications`), then one line `total N (sleep k, medication m, other o)` against the 64-request ceiling, so a reminder's delivery time is read rather than waited for. |
| `-BBMedicationNotifyIn <seconds>` | **Simulator only.** Every pending medication reminder fires in N seconds instead of at its time, with the words of its real time, so the banner can be looked at. |
| `-BBForceOffer <content>` | **Simulator only.** `OfferService` decides that offer card (an `OfferContent` raw value, e.g. `month_report`) whatever the moments and the pace — never past the holds, which are the part worth seeing hold. |
| `-BBOfferLedgerReset true` | **Simulator only.** At launch, empties both copies of the offer ledger (UserDefaults and the Keychain item, which a reinstall does not clear). |
| `-BBOfferLastShownDaysAgo <n>` `-BBOfferClosesInRow <k>` `-BBOfferShownMoments <m,…>` | **Simulator only.** At launch (after a reset, if both are given), any of the three writes a preset ledger: the last offer n days ago, k closes in a row, the listed moments (`first_result`, `first_week`, `history_edge`, `month_report`) already shown. |
| `-BBOfferCohort pre\|new` `-BBOfferCohortLaunchDaysAgo <n>` | **Simulator only.** Reads the install cohort as given — `pre` with its first launch n days ago (default 0) — over the stored flag, never written into it. A fresh install launched with `-hasCompletedOnboarding true` records `pre` and holds every offer for 14 days, so a flow that wants a card passes `new`. |
| `-BBWeeklyReasonReset true` | **Simulator only.** At launch, forgets the first tap on a locked weekly card, so the reason line reads again for a `pre` cohort inside its 14 days (pair it with `-BBOfferCohort pre -BBOfferCohortLaunchDaysAgo <n>`). |
| `-BBForcePremium true\|false` | **Simulator only.** `true` renders the paid branch; `false` the free one on a simulator whose sandbox account holds a purchase. Without it, an assertion on a gated card passes whether the paid card works, throws, or renders blank — the half of the app people pay for would be structurally untestable. A value that is not a boolean calls `fatalError`. |
| `-BBEntitlementLapseAfter <s>` | **Simulator only.** Entitled at launch; s seconds later the entitlement lapses and `refreshEntitlements` runs, the path a transaction update takes, so the plan's mode, its App Group mirror and the reminder chain follow as they would on a real lapse. Together with `-BBForcePremium`, or malformed, it calls `fatalError`. |
| `-BBFitPlan on\|off` | **Simulator only.** Stands in for the stored "fit the plan" switch for one launch and never writes the switch; a tap on the switch is stored but changes no mode while the argument holds. The mode it gives is mirrored like any other, so a later launch without it starts from that mode until the store answers. The widget never reads the switch (it reads the mirrored mode), so the extension ignores it. |
| `-BBFailProductsOnce true` | **Simulator only.** The first `loadProducts` of the process fails exactly like a real load failure (so the paywall's retry card shows); the retry succeeds. Use it from Settings → Premium (onboarding loads no products, so the failure is still unspent there). |
| `-BBForceReviewPrompt true` | **Simulator only.** Skips the review prompt's thresholds (count, age, version, interval) but never its blockers, so a single save on a fresh seed reaches the system rating sheet — which development builds show on every request. |
| `-BBAnalyticsSpy true` | **Simulator only.** Swaps the no-op analytics backend for `LoggingAnalyticsBackend`, which writes every payload to the unified log (subsystem `com.nenita.app`, category `Analytics`) instead of sending it. It still requires a non-empty API key, so a spy run also proves the key reaches Info.plist; use a dummy one on the command line (`AMPLITUDE_API_KEY=dummy`). |
| `-BBAnalyticsDayOffset N` | **Simulator only.** Moves the analytics facade's clock N days ahead (nothing else sees it), so a relaunch with `1` crosses midnight on demand and sends `daily_activity` for the real today. It leaves the day markers in the future; the next launch without it pulls them back to today without sending. |
| `-BBAnalyticsLocalSDK true` | **Simulator only.** Runs the REAL `AmplitudeAnalyticsBackend` with uploads pointed at a dead local port (`http://127.0.0.1:9`), so the SDK's own queue under `Library/Application Support/amplitude` and its identity suite show exactly what it would send — device id, event id, session id, time — while no event leaves the simulator. Constructing the SDK still fetches Amplitude's remote config with the build's key: build with a dummy one. |

Widget views live in the **app's** source tree
(`Features/Widget/WidgetViews.swift`) and the widget target compiles them from
there, alongside `Core/Models`, `Core/Localization`, `Core/Runtime`,
`Core/SleepSchedule`, `Core/SleepPlan` and `Core/SleepDay` (without its
`PeriodSummary` adapter). That is what lets the
test bundle render them per locale through `@testable import BabyBloom`.
Moving the file into the widget target breaks this: it has no
`import BabyBloom`, so `.l` and `Color(hex:)` become invisible.

## Where to look next

- [DECISIONS.md](DECISIONS.md) — what was decided and why.
- [NOTIFICATIONS.md](NOTIFICATIONS.md) — the notification catalogue.
- [CLAUDE.md](CLAUDE.md) — working rules for agents in this repo.
- [docs/README.md](docs/README.md) — the docs map: every doc with its kind,
  owner and status; closed subjects sit in `docs/archive/`.
- `docs/release/` — Apple Developer and App Store Connect setup.
- `docs/naming/` — how the three brand names were chosen.
