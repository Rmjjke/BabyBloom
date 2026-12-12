# Decisions

What was decided, and **why**. A decision without its reason cannot be safely
revisited — someone will undo it in a year, for good-looking reasons, and
rediscover the problem it solved.

Newest on top. Add an entry when a choice will outlive the task that made it:
an architecture direction, a convention, a rejected approach, a constraint
that is not visible in the code. Mechanics belong in
[ARCHITECTURE.md](ARCHITECTURE.md); this file is the reasoning.

Working-process rules (git flow, verification, task cards) are not here — they
live with the workflow, outside this repository.

---

## 2026-12-12 — Keypad's time field is the app's own UIKit field, applied at the entry's end

Under Time Entry › Keypad every hour-and-minute field is `BBTypedTimeField`,
a `UITextField` on the number pad, not SwiftUI's `TextField` and not the
system's compact picker in keyboard mode. Nothing is applied while typing:
the time is read and checked when the entry ends (Done, Return, a touch-down
outside, Save), and a wrong one never reaches the value. A touch outside
after a wrong entry puts the value back, but a touch on Save keeps the pad
and saves nothing. The box is the system time chip's size at its clock's
widest value, at rest too. Its fill is the system tertiary fill, the one
colour not taken from the Asset Catalog.

**Why.** SwiftUI's field has no accessory bar (the AM | PM halves and Done),
no Escape and no caret the app places, and the system picker's keyboard mode
cannot hold a range, the 5-minute step or the reason line. Applying digit by
digit would push half-typed times (193 on the way to 1930) into a bound that
other fields read, such as Add Sleep's End reading Start. Ending on the
touch-down, not the tap, lets Save see the entry's outcome before its own
action runs; a Save that put a wrong time back and then saved the old one
would save what the parent did not mean. The widest value at rest keeps a
row from changing its shape when typing starts; on a 12-hour clock a time
with a one-digit hour therefore sits in a box a digit wider than it needs.
The chip's insets do not scale with Dynamic Type (12 × 7 pt from Large to
AX2), so the field keeps them fixed rather than scaling them with the text.
The tertiary fill is the system chip's own and has no counterpart in the
palette.

## 2026-12-12 — The splash in dark: the art under a 60 % veil, cream words

With the dark appearance the splash art lies under `BBBackground` at 60 %,
the wordmark and the tagline are cream #F7F1E4 (a dark appearance of
`BBSplashText`), and `BBLaunchBackground` gets a dark appearance, its light
value under the same veil, so the system's launch frame and a wide window's
faded sides are dark too. Light is unchanged. This narrows "One brand gradient
for both modes" (2026-11-05) for the splash only: its one ink for both modes
held while the art was the same in both.

**Why.** The light art at full strength was a bright frame at 3 a.m. The veil
is the least that keeps the tagline, live text, at 4.5: measured on every
pixel under the words, at 60 % the tagline reads 4.85 at worst (a 320-pt
phone) and 5.69 or more beside the figure in the wide layout. Not taken: 50 %,
where no ink reaches 4.5 under the tagline (cream 3.62, the deep violet 1.86);
the violet kept in dark (under any veil it loses contrast as the field
darkens); a dark copy of the art (a new brand image for a five-second screen).
The wordmark, a logotype, reads 4.28 at worst on the 320-pt phone and needs
no ratio.

## 2026-12-12 — Content stands in a 672-pt column; lists narrow by their margins

Every scroll screen's content and every settings-style list stands in a
column at most 672 pt wide, centred, the background full-bleed. A list takes
the column through its scroll content's margins (`bbReadableList()`), not a
frame. The medicines screens' own leading 600-pt frame is gone in favour of
the shared column.

**Why.** On an iPad and a phone in landscape a row's label stood up to
1300 pt from its value and a paragraph ran ~120 characters a line. 672 pt
keeps a body line near 75 characters and is wide enough for every card the
app has. A frame on a `List` would move its scroll indicator and its swipe
area into the column; margins keep the list full-width and only move the
rows. One column for every screen, rather than a width per screen, so a
pushed screen never jumps sideways. Bars, the tab bar and the add button stay
at the screen's edges, as the system draws them; sheets keep the system's
sheet width.

## 2026-12-12 — Add Sleep opens on the age's usual nap, not two equal times

Opened with no time handed in, Add Sleep's Woke Up is now and Fell Asleep is
now minus the age's usual nap length from the plan's table (the row's day
sleep over its naps, rounded down to 5 min), never before the end of the last
logged sleep. An age whose row has no nap takes the oldest row that has one;
a nap count set in the schedule does not move it.

**Why.** Both times at now asked for two changes on every sleep logged after
it ended, the common case. The table's row is the same at every launch and
needs no history, so the default never depends on what happened to be logged;
the last sleep's end keeps the default from opening on an overlap the check
would refuse. The schedule's own nap count is left out because a parent's 0
there means "no planned naps", not "naps last zero minutes".

## 2026-12-12 — Home's back label comes from a hidden title; pushed screens show the chevron alone

Home keeps `navigationTitle` with its bar hidden, and every screen Home pushes
takes `.toolbarRole(.editor)`.

**Why.** With no title on Home the system wrote its own "Back" in the device's
language, so VoiceOver read a word the app never chose. A title gives the
button the app's word; the editor role keeps it from drawing "Home" in a bar
Home itself never shows. Not taken: a custom back button on each pushed
screen (it loses the system's swipe-back and its VoiceOver escape gesture).

## 2026-12-12 — A part replaced in place fades out, then in

On the day plan, a section's header, Now's lines and every section's rows
change through `BBInPlaceSwap`: out in 0.12 s ease-in, then in in 0.12 s
ease-out, at once with Reduce Motion.

**Why.** The 0.25 s cross-dissolve drew the old and the new text over each
other, which read as a double exposure; the total stays at a quarter second.
Not taken: a content transition on each text (still both at once), a slide
(the rows did not move, so motion would suggest they had).

## 2026-12-12 — The widget's Woke Up runs the record check; the Lock Screen's stop does not

The widget's sleep buttons save through the app's own start and stop, with
the record check: a stop that would end the sleep over another record is
refused, and a start while a sleep runs is refused. A refusal shows a line
on the widget for two minutes, and the sleep stays as it was. The Lock
Screen's `StopTimerIntent` keeps stopping without the check, as before.

**Why.** The widget reads a timeline that can be a minute behind the store
and stays on the Home Screen for days. A tap can meet a sleep that was
stopped, edited or deleted in the app, or another record logged since. The
app refuses those, and the widget has a place to say why. The Lock Screen's
activity exists only while its timer runs and ends with it, so its stop
cannot meet a stale sleep in the same way. Bringing it under the check
would change a shipped behaviour with no line to show a refusal, so it
stays as it is. The length alert is the one question the widget skips
(`lengthConfirmed: true`), as the Lock Screen does: there is nowhere to ask,
and a lost wake time is worse than a long one. The start's and the stop's
other questions wait for the next opening.

## 2026-12-12 — A 1.6 setting is gated where it is read; a test sets the flag through a DEBUG seam

With the 1.6 flag off the app must be 1.5.0's. The Nap Times section, the
Age Format row and the paywall's fitted-plan line showed with the flag off.
Each is now gated twice: its row asks whether it is offered
(`AgeFormat.isOffered`, `SleepSchedule.fixedTimesOffered`), and its stored
value is read through the flag (`AgeFormat.inForce`,
`SleepSchedule.fixedTimesInForce`). The paywall's list is chosen by the
flag, 1.5.0's with it off. Stored values are never cleared: they wait for
the flag.

**Why.** A gate on the row alone hides the setting but leaves its stored
value working: an age format chosen on a flag-on build, or fixed nap times
from a seed, would still move every age text and plan time. A gate at the
reader holds for every screen, the reminder chain and the widget without
each of them knowing about the flag. A flag-off save leaves the stored nap
times alone because the edit's saved state reads them through the same
gate, so nothing is overwritten with an empty value.

Unit tests get no launch argument, so they ran with the flag off and could
pin only one side. `ReleaseFlag.forced` (DEBUG only) sets a flag by its
argument, and `forceRhythm(_:)` clears it at the test's teardown; release
builds read the flag as before. Rejected: passing the flag into each reader
as a parameter. It would thread a test-only value through every caller of
`AgeFormat.current` and `Baby.sleepSchedule`.

## 2026-12-12 — Fixed nap times: an exact search, measured in lengths, the fit paused

A parent can fix any nap start or end on the schedule screen. The free times
come from `SleepScheduleSolver`: an exact dynamic programme over (point,
minute, day sleep so far) on the 5-minute grid, inside the age's window,
nap and day-sleep limits. Of all answers it takes the one nearest the
table's plan at the parent's count (its points on the grid), measured in
lengths: 2 × Σ |nap − its target| + Σ |window − its target|, ties to the
earliest point, earlier first. With no answer it names one time to free.
The times are stored on `Baby.sleepFixedNapTimes` as `[Int]?`, two slots per
nap, -1 for a free one. While any is fixed the fit is paused by reading the
table's mode; nothing else about the mode changes.

**Why.**
- *Exact, not greedy.* The limits couple every gap through the day-sleep sum
  and the fixed total from wake to bedtime, so a left-to-right fill misses
  answers that exist and then names a time to free for no reason. The grid
  keeps the state small: the largest day (ten naps over 15 hours) solves well
  under 50 ms with each step a sliding minimum, and a brute force over small
  days pins that it finds an answer whenever one exists.
- *Lengths, not times.* Measured on times, a start fixed 30 minutes later
  would pull its end toward the old end and shorten the nap; parents fix a
  start expecting the nap to move with it. Measured on lengths, a nap keeps
  its table length unless a fixed time or a limit forces it, and the windows
  take the difference. Naps weigh twice a window, because the nap's length
  is what the table is surest of and a window absorbs a shift with less harm.
- *The table's plan as the target*, not the fitted one: the fitted plan reads
  the same days the parent is overriding, and a target that moves with the
  fit would move the free times while nothing the parent set changed.
- *One time to free*, chosen nearest the time just changed (else in day
  order): one button the parent can understand, and the time nearest the
  change is the one they are least likely to mean to keep.
- *Storage.* An optional array is the additive rule: a 1.5.0 store opens with
  it nil and no migration. Two slots per nap keep a start and an end apart,
  and -1 keeps positions stable when a count change drops or adds naps.
- *The pause touches only the reading mode.* A fitted plan and fixed times
  answer the same question twice; showing a fitted mark over times the
  parent set would be false. Pausing in `SleepFitSource` and the reading keeps
  the Premium mode, its mirror and the entitlement untouched, so clearing the
  last fixed time brings the fit back as it was, and Premium keeps Tomorrow.

## 2026-12-12 — Day rhythm's day-sleep card reads the usual day-sleep range

The "Last 7 days" day-sleep card compares the mean of the 7 full days with the
age row's usual day-sleep range: under the lower edge it says less, over the
upper edge more, and an edge itself raises nothing. It replaces 85 % and 115 %
of the row's usual day. The nap-count card (half a nap past the band) and the
bedtime card (the median offset) are unchanged.

**Why.** 85–115 % of the usual day is a corridor inside the usual range on
every row (166 to 224 min at 6 months, where the range is 135 to 270), so a
baby sleeping 2 h 30 min a day read as usual in Trends' Day Sleep band and in
the chronic note, and as "less than is usual at this age" on the card, under
the same words on one screen. One range for all three keeps them agreeing.
The sums are compared, not the mean, so a mean a fraction of a minute past an
edge counts as past it without rounding.

## 2026-12-12 — Time awake's usual range is a day less the total-sleep range

The Time Awake card's band is 24 h less the row's total-sleep range (the lower
edge held at 0); the metric itself stays the sum of the day's wake windows.
This replaces the earlier band of the table's day length less its day-sleep
range.

**Why.** The two bands came from different columns of the table, so the same
day could sit inside the Total Sleep band and outside the Time Awake band. A
parent then read two cards that disagreed about one day. With no night wakings
logged, time awake and total sleep add up to the 24 h of the day, so
the band built from the total range agrees with the Total Sleep card by
construction. A baby with long night wakings reads a little under
the band, which is true: those wakings are time awake. The window sum stays as the metric because it is the figure the
plan reasons in.

## 2026-12-12 — Day rhythm: one reading for the calendar, and the count includes the day that gets the figure

The calendar reads every month it can show in one pass of the engine, and the
day review shows the engine's figure and corridors as they are, with nothing
recomputed in the view. The "log N more full days" count is the missing
reference days plus one. The line under the key is absent once nothing is
missing.

**Why.** One reading gives every date the same reference days the feed and
Trends use, so a date never shows two figures on two screens. Paging months
through separate reads would cut the look-back at each month's edge. The count
without the plus one promised a figure a day too early: with 2 reference days,
"1 more" meant one logged day, and that day only made tomorrow's reference
days 3. The figure arrives on the day after, so the honest count includes it.
At no missing days the count would read 1 every day forever, so the line goes.

## 2026-12-12 — Sleep trends: time awake, the period's mean and the band's age

Time awake is the sum of a full day's wake windows from the morning wake to the
night start; its usual range is the table's day length (default bedtime less
default wake) less the day-sleep range, the lower edge held at 0. A card's
figure is the mean over every full day of the period, a week or month under its
own threshold included. A week or month point's band reads the corrected age of
its middle date, held to yesterday.

**Why.** Night wakings are not logged reliably enough to count, and the window
sum is the figure the plan already reasons in; the range comes from the same
table row as the other bands, so the five cards never disagree on an age. The
mean over all full days keeps the figure honest when one sparse week hides its
point: dropping those days would move the average on the presentation, not the
data. The middle date makes a week that spans a month birthday read the age
most of its days had, and holding it to yesterday keeps the current week or
month from reading an age the baby has not reached yet.

## 2026-12-12 — Baby's Energy: a short window keeps calm start and gives the rest to wind down

When the middle zone would be under 20 minutes there are two zones: calm start
keeps its clamped length (at most 40 % of the window) and time to wind down
runs from its end to the window's end, so it may pass its own 30-minute clamp
by a few minutes (34 at a 44-minute window).

**Why.** Calm start then keeps the same edge on both sides of the boundary
(10 minutes at 44 and at 45), where splitting the window 2 : 3 would jump it
from 18 to 10 minutes; and in a short window the advice nearest the sleep is
the one that matters. The 40 % cap leaves room to wind down in a very short
window.

## 2026-12-12 — Rhythm's Days takes its window from the known Premium answer

While the store has not answered, Days shows the free 15 dates with no lock
row and no older dates; the history lists keep reading `isPremium`.

**Why.** An unresolved answer must fail open without promising anything: a
paying parent never meets a lock before the store answers, and a free parent
never sees 120 days that vanish a second later. The history lists predate the
known answer and their window is settled; changing them is its own decision.

## 2026-12-12 — The Rhythm screen draws its part picker only once it has two parts

The picker is built and tested with the first part, but Days alone draws no
picker; it appears with the second part.

**Why.** A picker with one choice is noise, and a choice that opens an empty
part promises what is not there. Building it now means the next part adds a
case to the list, not a component and its fit rules.

## 2026-12-12 — The paywall list names the fitted plan and Tomorrow in place of the whole history

It stays at four rows: the first row is now the plan fitted to the baby with
tomorrow's plan, and sleep trends and Day Rhythm join the charts row.

**Why.** The history window is still paid, but a parent meets it in the app,
at the lock on older records; the fitted plan and Tomorrow are met nowhere
before they are bought, so the list spends its first line on them.

## 2026-12-12 — The end of Premium is told once, from a flag the lapse leaves

When a subscription ends, Home says once that the plan is back to the age's
table, then never again for that lapse. The store reports a lapse once (the
mode's mirror moves from fitted to the table's), so the lapse leaves a flag in
the App Group defaults beside the mirror; Home's notice reads it and clears it
when it is on screen or closed, and Premium back before that clears it too.
Only the table's plan shows it.

**Why.** The answer that reports the lapse can come in a process that never
draws Home (a background launch) or just before the process ends, and a lapse
while the app was closed is reported at the next launch's first answer. A
change held in memory would be lost there; reading "was fitted, now is not"
again would tell it at every launch. The flag sits where the mirror is, so the
two cannot disagree about which lapse it is.

## 2026-12-12 — A Premium part is drawn from the last known answer, and gates nothing else

Tomorrow, the fit switch and the week's four hidden-hint names are drawn only
once Premium is known: the store's answer in this process, or before it the
last answer this phone received, kept in the standard defaults on every
answer, a lapse included. A first launch knows nothing and draws neither the
part nor a lock. This mirror decides drawing only; the plan's mode keeps its
own mirror and rule, and the history window, a purchase and the reminders
never read this one.

**Why.** StoreKit answers a moment after the first screen is drawn. Without a
mirror, a Premium parent on every launch would see the free screen flash and
change; with the mode's mirror alone, a Premium parent who switched the fit
off would lose Tomorrow and the switch until the answer. The last answer is
right on almost every launch and corrects itself within a second when it is
not. It stays on the phone (not the App Group, not synced) because only this
process draws these parts, and a stale answer on another device would be
wrong for longer. Keeping it out of the mode, the history and the purchase
means a wrong guess can show or hide a part for a moment, but never changes
what is planned, stored or sold.

## 2026-12-11 — The week's hints wait for a calm moment and rest after a "no"

The four hints read from the history (fewer naps may suit, the week's bedtime,
the week's wakes, the bedtime advice) come after the eight hints of the day,
and only at a moment when none of the eight holds, whether or not the parent
dismissed it. They are read in the fitted mode only. "Fewer naps may suit"
reads the last 5 full days at most, needs 3, and holds when 60 % of them or
more had fewer naps than the plan's count or a last nap under 15 minutes; the
lower count has to be inside the age's range and carry the schedule's day.
A "no" to a hint with an offer is kept per baby apart from the dismissals: the
bedtime shift keeps its gap; the others rest for the date of the "no" and the
6 after it; a "no" to the wake shift rests the wake's kind, spread included.

**Why.** The eight answer the day the parent is living; the four are advice
about the week, and advice given on a day that went off course reads as blame
and is acted on at the worst moment. A dismissed hint of the day still means
the day moved, so dismissing it does not open the way. The fitted mode is
where the history is read; the table's plan, free or switched off, promises
nothing about the baby's own days. Five days match the window the plan's own
nap count reads, so the hint and the automatic count look at the same days;
the lower count's fit keeps a tap from bringing the "doesn't fit" notice. A
"no" is an answer, not a dismissal: it is not listed under the hidden hints,
and it rests the hint long enough not to ask again tomorrow while the next
week can bring it back. The spread is the same mornings told without an
action, so showing it right after a "no" to the shift would repeat the
question.

## 2026-12-11 — The week's shifts are offers inside the schedule's limits, read from each event on its own

The bedtime shift, the wake shift or spread and the bedtime advice
(`SleepWeekShift`) each offer one time and change nothing until the parent
taps it. Each bedtime and wake of the last 7 dates counts on its own, full day
or not; every offered time is clamped to the one set of schedule limits; a
bedtime offer never makes a fitting day misfit; the advice's trial moves the
night only to the nearest edge of the age's range.

**Why.** The bedtime is never learned from history by itself: a drifting
evening is the parent's to accept. A missed nap log should not hide a bedtime
that was logged, so the shifts do not wait for full days; only the advice,
which compares whole days, needs them. One set of limits keeps the schedule
screen, its fix and these offers from contradicting each other (an older
design capped the advice at 23:00 against 23:30 elsewhere). An offer that
brought the "doesn't fit" notice after the tap would trade one hint for
another. The nearest edge is the smallest move that ends the mismatch, the
same rule as the schedule's own fix. The parent's "no" is kept with the gap it
answered, so the hint returns only when the drift has grown, not every week,
and a new bedtime makes it void because the gap was measured against the old
one. The advice's 7-day rest is its own rule, apart from the dismissals: it
keeps the advice from returning every day, while "don't show such" stays a
choice the parent makes and can undo, not a long timer.

## 2026-12-11 — "Tomorrow" is tomorrow's reminder plan, with nothing of today carried over

The plan screen's "Tomorrow" and tomorrow's reminders read one value,
`SleepPlanReading.tomorrow`: the base plan at tomorrow's age, in the mode in
use, laid with the fit as it stands now. Home's reading carries it from noon.

**Why.** The reminders for tomorrow are scheduled tonight, before tomorrow's
wake, its carry-over from today or any of its records exist, so they can only
wait for the base plan. A "Tomorrow" that guessed a carry-over would name times
no reminder keeps; one value keeps the screen and the chain equal whenever
the chain is laid (no chain is laid while a sleep runs). The next morning's
real plan may still differ from it: the real wake, the carry-over and later
records lay it again.

## 2026-12-11 — Day rhythm compares a day with the baby's own days, read strictly

**What.** The rhythm figure's corridor is the median ± 1.5 × the median
absolute deviation, unscaled, the half-width held to 20–75 min. The
chronic note needs the 3 dates ending yesterday, all full. Pattern cards
need 7 full days among the 14 dates before today. The nap-count card needs
the mean half a nap past the age's band. The bedtime card reads the median
of each date's night start less that date's schedule bedtime.

**Why.**
- The product logic names the MAD. A scaled one (× 1.4826) would widen
  every corridor by half, and the clamps would hide most of that.
- A note about "the last three days" that outlived a day the parent did
  not log would describe days nobody saw.
- The cards' copy says "over the last 7 full days", so fewer would make it
  false.
- With a strict comparison, one odd day in seven (six days of 3 naps and
  one of 4, against a band up to 3) raised "More naps".
- A median of differences, each against its own date's schedule, keeps an
  after-midnight bedtime on its own evening (24:30, not 00:30). It also
  means an earlier bedtime can never read as later.

## 2026-12-11 — The fitted plan is laid over the table's, and every reader states its fit

**What.** The plan fitted to the baby is the table's plan at the chosen
count with targets moved toward the baby's medians, then scaled to the
schedule's day by the same fill and shift as the re-plan; the first window
after the wake stays the table's. A position's weight counts only the full
days with the same nap count. The day-sleep target moves by that weight
times an age trust, held so the n later windows can absorb the rest of the
day without passing the cap. The plan's makers take the fit with no default
argument, except `SleepBasePlan.make`, whose default keeps the table for the
rules about the schedule or the age. The fit lives in a process cache keyed
by what it reads; it is never stored.

**Why.** Laying over the table's plan makes "no fit, or weight 0, gives the
1.5 plan" true by construction, which the free plan's guard relies on.
Days of another count have another shape, so mixing them would move a
position by a day unlike it. Holding the day sleep against `(n + 1)` capped
windows let a short day sleep through on a long day, and the n later
windows then went over the cap (4 months, 06:30–23:30, four 45-minute
naps): the first window is fixed, so only the n later ones absorb the rest. A default `fit: nil` let a caller silently read the table
while the card read the fit, which is how reminders and the card would
disagree. A stored fit would outlive the records it came from.

---

## 2026-12-11 — A figure keeps the precision its screen is read for; platform patterns stay

**What.** «… ago» on Home keeps its minutes under 48 hours («2 h 55 min
ago»), as the medication status already did; days from 48 hours are
unchanged. A growth history row writes its length with one decimal, as the
cards and the report do. A measure slider tells VoiceOver the figure as
shown, unit included. The "a little earlier" summary writes each time with
its unit on the list dot. A citation line is one template per language
(`common.source_fmt`), not a label glued to «: » in code. Kept as they are:
the interval patterns of a date range («31 de oct – 3 de nov» beside «30
oct» in Spanish, the long month in a Finnish range), «1 h» among minute
leads, and the CSV's numeric columns on a decimal point in every language.

**Why.** Floored to whole hours, 2 h 55 min read «2 h ago» on the line a
parent times the next feed by; whole centimetres hid a saved 50.5 under the
card's 50.5; the system reads a slider as a bare number in the device's
region («3,5» under «3.50 kg»), or as a percentage; a bare «5, 10» named no
unit and put a Latin comma into Japanese; a colon glued in code put a Latin
one before the title's full-width colon in Japanese and lost French's space
before it. The range patterns are the language's own (CLDR, as the system's
apps write them): rewriting one language's patterns in code is a fork of the
locale data the app would then own. «1 h» is the one duration form every screen writes. The CSV columns
are for software (2026-11-02); a dose is the parent's own text and is
written as logged.

## 2026-12-11 — An age steps at midnight, not at the hour of birth

**What.** A baby's age in days and months counts calendar days: the six
months begin at 00:00 of the birthday.

**Why.** Counted from the instant of birth, a baby born at 20:00 stayed five
months old until 20:00 of its birthday, so the plan, its reminders and the
bedtime set that morning stood on the old row all day and changed in the
evening. A parent counts an age by the date. The corrected age of a preterm
baby counts the same way, so its cutoff day cannot disagree with the age line.

## 2026-12-11 — A sleep with no length is refused from a form only

**What.** A sleep that ends in the minute it began cannot be saved with times
the parent chose (Add Sleep, an edit, a picked wake time); the message asks for
other times and offers no "save anyway". A "Woke Up" tap in the sleep's first
minute, and a change of type that keeps a record's times, still save.

**Why.** The form opens with Start and End both at now, so one tap on Save
stored a "0 min" sleep that the plan then read as a nap. A timer stopped at
once is a real event the parent caused (and can delete); refusing that tap
would leave the timer running with no way to stop it.

## 2026-12-11 — Every sleep total floors to the minute the same way

**What.** Totals of sleep (Home's tile and progress card, the Sleep tab's tile
and chart, a history row, the widget) go through one function that rounds to
the millisecond and then floors to the minute.

**Why.** Home rounded seconds while the Sleep tab floored, so 119.8 s read
"2 min" on Home beside "1 min" on the Sleep tab. Flooring matches a running
clock; the millisecond rounding keeps a total carried in hours from losing a
minute to floating point.

## 2026-12-11 — Before the store answers, the plan keeps the mode last resolved

**What.** Whether the plan is fitted to the baby depends on a subscription,
and StoreKit answers that asynchronously, after launch. Until it answers,
the app, a launch in the background and the widget take the mode the app
last resolved from an answer, mirrored in the App Group; only a first launch,
with no answer ever, takes the table's plan.

**Why.** Reading "not answered yet" as "not subscribed" would flip a
subscriber's plan to the table's and back at every launch: the Lock Screen
and the widget would show the table's times for a moment, and a launch in the
background (a reminder's action, a Live Activity button) would plan the
reminder chain by the table and leave it so until the next foreground pass.
Keeping the last mode can be wrong only after a lapse, and only until the
first answer, which reports the lapse and plans the chain again. The widget
reads the same mirror because it cannot ask the store at all.

## 2026-12-11 — The day plan's switch is retired; a release flag is a generic type with a key per release

**The 1.4.0 paths went with the switch.** 1.5.0 shipped with the day plan on
for everyone, so the off side (1.4.0's sleep card, add form, onboarding
pages, wake-window notifications and counts by start time) was code that no
parent could reach and every change had to keep compiling and testing. It
was removed whole, with its tests, rather than left behind a constant `true`.
One piece stays on purpose: the removal of 1.4.0's pending sleep requests on
every reminder pass, because a parent can still update from 1.4.0 straight
to this version, and those requests would otherwise fire once at the old
wake-window times.

**The mechanism stays, as `ReleaseFlag`.** The next release lands over many
changes too, and the reasons of 2026-12-01 hold: a compiled default keeps
every intermediate build shippable, a simulator launch argument lets a check
see either side of one build, and the widget reads the app's App Group copy.
Each release gets its own argument and key instead of reusing the old ones:
a reused key would let a copy written by an older build be read as the new
release's value. Retired keys are removed at launch for the same reason.

## 2026-12-02 — The day plan's events report which uses a day had, the next day

**What.** Eight events show whether the day plan is used: the Home card's
state seen, a sleep logged from Home, a logging question answered, a hint
dismissed and how, the schedule changed, a reminder switched, the plan screen
opened, the next-feeding line shown. Each carries tokens or a Bool only. None
is sent when it happens. The app keeps each distinct use per local day and
sends it the next day, stamped at noon of that day and outside any session,
like `daily_activity`.

**Why not one event per action, sent at once.** Every one of these actions is
tied to a moment of care: the card's state at 3:00 says the baby woke then, a
sleep logged from Home is a sleep's start or end, a question follows a stop.
An event with its own client time under a persistent id would rebuild the care
timeline that 2026-09-23 (no care timeline) and 2026-11-01 (no visit event)
closed. Times rounded or delayed by hours would still order a day's events,
and so would the order events arrive in: a day's uses are therefore sent in a
fixed order, never the order they happened in. What remains is per day: a
`night_waking` or `early_morning` state seen says the baby had such a night,
not when.

**Why distinct uses, not counts.** A count per day ("the card was seen 14
times") is an activity measure of its own, and a high count at night says
something about the night. "Used on this day" answers the product question
— is the plan part of the day — without it. The cost: no frequency within a
day, and two uses of the same kind on one day are one.

**Why older days are still sent.** An app not opened for a week sends the
week's days at its next start, each at its own noon. A day kept until a
backend can send loses nothing to a retired SDK; an opted-out day is never
kept, so nothing from a period the parent declined goes out later.

## 2026-12-02 — A late nap is planned to fit, and a running nap shows the plan it will end with

**A late nap is cut to the time left.** A nap keeps its planned length
wherever it starts, so one begun in the evening used to push bedtime past the
schedule's while it ran. In a day with most naps missing, an evening nap could
even get a midday nap's length. Now a planned nap leaves the shortest window
before the day's latest bedtime, but is never cut under the short nap, or
under its own plan when that is shorter. The latest bedtime comes before the
shortest window: near it the last window can be shorter than the age's.

**A running nap keeps the later times while it is expected to end as
planned.** It used to re-plan them, so they jumped when the nap ended exactly
as planned. The early-bedtime rules are the exception: they read finished
sleep only, so bedtime can still move earlier when the nap ends. Running them
during the nap would treat a guess as sleep. For a nap begun after all the
planned ones, the kind the question is about, a sweep test of the default
schedules finds no such move: the plan keeps the bedtime shown under "Nap". A
bedtime set by the parent can still bring one: in a one-time count of some
25,000 asked starts, 5 had one, all with the bedtime 45 minutes off the
default.

**Only a nap that cannot end in time moves bedtime.** When even the least
length ends after the latest bedtime, or the nap has run past it, bedtime is
the nap's expected end, or now once that has passed. The baby is asleep, and
a bedtime before the end of that sleep could not be kept.

**The questions at a stop compare with the cut length.** That is the plan the
parent was shown, and a second length kept only for the questions could
disagree with it. The cost: a cut nap that lasts its old length is asked about
sooner. The cut changes times only. No text tells the parent to wake the baby.

## 2026-12-01 — A sleep is saved before anything is asked about it, and "Continue Timer" removes its end

**The record is saved, then questioned.** A question before the save would
lose the sleep whenever the parent puts the phone down, which is what they do
with a sleeping baby. So every question is about a stored record, and closing
its sheet keeps that record. Closing nap or night keeps a nap: turning a late
nap into the night without being told to would end the day's plan.

**The last hour counts from the schedule's bedtime, not the plan's.** The
plan often moves bedtime earlier because sleep is missing, and the nap being
started may be exactly that sleep. Counted from the moved bedtime, it would be saved as
a night with no question. For the same reason the bedtime shown for "nap" is
read with the nap in the plan.

**A last nap keeps its slot to its planned end.** A baby who woke early from
it and falls asleep again before that end is still napping, so nothing is
asked. The last hour before the schedule's bedtime comes first: a start in it
is a night even before that end. The parent can change the type.

**The questions still open are read again after every save.** An answer, or a
change made elsewhere, can make another question pointless. Reading them again
needs no rules between questions. Only the list first asked and its answers
are kept, and the list can only get shorter: a sheet that grew a new question
after an answer would feel endless.

**The answers to a stop's questions keep its exception, and no more.** A stop
leaves out another running sleep, because no wake time could be saved
otherwise. The questions come one sheet later, where the answers would meet
the same dead end. The exception covers only a sleep that already ran over the
stored record. One started after the stop still refuses a wake time inside it,
and that overlap would be new. The sheet's "Change to Night Sleep" and Home's
run the same check, so one text does one thing. Home's has no exception: it
follows no stop.

**"Continue Timer" clears the end instead of starting a second record.** A
second record would split one sleep in two, with a gap the parent never saw,
and the plan would count an extra nap. The cost: the time since the stop
counts as sleep, up to the 2-hour limit. Only the newest sleep is offered,
with nothing after it. It ran like this before its stop and no sleep came
after it, so nothing is checked as it continues. Its next stop in the app
checks it.

**"Is your baby awake?" is not asked when the timer cannot be continued.** Its
only other answer is "Continue Timer". The wake time can still be changed, so
that question stays.

**A continued sleep is counted once.** Its first stop counted it, so until
another sleep is continued none of its later stops makes those calls again.
The totals would be right anyway: the review prompt counts the stored records,
and `first_entry` is sent once per kind. Skipping the calls avoids a second
review request for one sleep and, rarely, gives up a retry of a `first_entry`
that could not be sent. One id is enough: another sleep can be continued only
once the first has stopped, and continuing the first again stores its id
again. The cost: a sleep first stopped on the Lock Screen, which never asks
for a review, and then continued asks for none at its later stops either. A
Live Activity started after "Continue Timer" is not counted even when it is
the sleep's first, since whether it had one is not kept. A tap on the Lock
Screen's button is still counted as a tap each time.

**A stop from the Live Activity is asked about at the next opening.** The Lock
Screen has nowhere to ask. What is kept is the stopped record as it was, so a
record that was changed, continued or deleted since then is recognised and
left alone. After 2 hours the parent no longer remembers the minute, and
nothing is asked. It waits for any sheet already up, and it is not asked twice.

**The review prompt waits for the question.** Noting the save at once would
let the closing time sheet bring up the rating request over the question.

## 2026-12-01 — "Put down now" makes its moment the nap's planned start, and is offered only while a nap fits

**The nap is late again from the tap.** The tap starts no sleep, so with
nothing logged the nap is still to come. Were it not overdue again, the card
would stay on the tapped time however late it got, and the parent could not
tap a second time. The older clause on the button (2026-12-01, the card's
check order) speaks only of the early-bedtime rules, which read the last real
sleep; it does not say what the nap is after a tap. That is settled here. The
cost: a baby who takes 20 minutes to fall asleep after a tap reads as about
20 minutes past the planned time.

**The button needs a nap that still fits before the day's latest bedtime.**
A nap put down later leaves less than the shortest window before bedtime.
Later still, when not even a short nap ends by bedtime, the plan would move
bedtime itself, and bedtime is never later than the schedule's. One limit
keeps both. The engine's result carries the yes or no, so every screen
that offers the button agrees. When a nap does not fit, the "past the plan"
line stays and the button goes: the line is a fact, the button would be a
wrong offer. The button starts with that line's 5 minutes, not before: a tap
within 5 minutes of the planned start would move the day by minutes. With
only bedtime left there is nothing to re-plan, so there is no button.

**A tap stops counting once its nap's time has passed and no nap fits.** By
then the planned sleep did not happen, and a plan still built on it would
hold bedtime for a nap that cannot come. The day is planned as if there had
been no tap. The cost: bedtime can move up to 60 minutes earlier at once.

**It also stops as soon as its nap no longer fits the day as it is now.** The
schedule or the records can change after the tap. A limit checked only at the
tap would hold only until then, and the tap would still put bedtime later than
the schedule set after it. The cost: the card goes back to the nap's original
start, or to bedtime.

**A tap belongs to the nap it was made for.** A sleep added or corrected after
the tap can make another nap the next one, and the tap would move that nap to
a moment the parent never meant for it. So the end of the last sleep is stored
with the tap, and another end drops it. The end stands for "which nap" without
storing one: a planned nap has no identity, and its number changes when the
plan gains or loses a nap. The cost: correcting that end by one minute also
drops the tap; the parent can tap again while the button is offered. A sleep
added before the one that ended last leaves that end as it was: the tap still
counts, for the nap that is next now. While its nap is logged the tap counts
for nothing, the abandoned-day check included.

**A dropped tap is not deleted.** Each reading checks it against the records
and the schedule as they are, as the whole plan is made, and storing the drop
would make a reading's result depend on which readings came before it. So
undoing the change (the nap deleted, bedtime set back) makes the tap count
again, on its own day only.

**"Seems not logged" comes before a tap.** It counts from the last logged
sleep: a tap is not a sleep, and the question is whether the record is
complete. A tap made just before that state starts is soon covered by it. The
card then asks for the missing sleep and has no button, while the plan and
the reminders keep the tap.

**The offer is checked again at the tap.** The button on screen can be up to a
minute old. If it is no longer offered at the tap, nothing is stored.

**Known limits.** At 0 to 3 months the plan can keep an overdue nap past
bedtime with no tap; the button's rule does not change that. The pending
bedtime reminder is not rebuilt when only time passes.

## 2026-12-01 — A notice shown once is marked when seen and stays until it is answered; only an update asks to check the schedule

**The mark is made when the notice is on screen, not when it is due.** A
notice can be due below the fold or under a sheet. Marked when due, it would
be gone at the next launch without having been seen.

**It stays in this launch after its mark.** A message that disappears as soon
as it has been seen cannot be read or answered. What the mark replaced is kept
in memory, in one model for the app, so that a change of language, which
builds Home again, does not take the message away. The next launch does not
show it.

**"Add the sleeps you missed" is the exception.** It goes when a sleep is added
after it became due, seen or not. It asks for one thing, and the parent has
done it; shown after that, it would ask again for what is already there. So
the count of sleeps is kept whenever it is due, under another notice too. It
is the count of the records that ended that day: the plan joins naps that
touch, and a sleep added next to another would not show in its count. A
running sleep is not counted until it ends, because it can be cancelled.

**"Check your schedule" is not due after onboarding or once a time is set.**
It is for a parent who updated and has a default schedule they never saw.
Nothing says directly that the app was updated, so onboarding with the day
plan on marks the question as answered, and a time set by the parent shows
that they know the schedule.

**The reading is made on events, never in a view's body.** It stores the
card's memory and the new-age reference, and a body can run any number of
times. One reading for the card, the notice and the running sleep also keeps
them from describing two different moments.

## 2026-12-01 — A default time gives way to the one the parent sets, and the schedule's fix counts from it

**A default does not limit the other picker.** Only a time the parent set
does. If a default did, a valid pair could be picked in one order and not in
the other: a 5:00 wake at birth needs the 22:30 default bedtime out of the
way first. The cost: an early bedtime can move a default wake a long way,
shown on the screen with no note.

**The move is in the one resolver, and is never stored.** Every reader sees
the same pair, and the time stays a default: it moves with the age, and goes
back when the parent's own time leaves it room. Storing it would make it the
parent's, and it would stop doing both.

**The fix counts from the default, not from where it had moved.** The fix
changes the bedtime only. With a later bedtime the default wake goes back, so
a bedtime counted from the moved wake could give a day that still did not
fit, and a second tap was often not enough either. The cost: the named
bedtime can be more than two hours further than the difference in the rows
above it. Storing the moved wake with the fix would keep the two the same, but
would make a time the parent never chose theirs.

**The fix is a choice; a picker put back is not.** The button names the time,
so the bedtime it sets becomes the parent's even when it is the default. A
held time put back where it would be without the hold is let go: holding it
would turn a default into the parent's, which no longer moves with the age.

**Times that do not fit are held, not saved or refused.** Both may have to
change, and the first change alone can be the one that does not fit. Refusing
it could leave a pair that fits out of reach. Saving it would put a plan that
does not fit on Home and in the reminders.

**A stored "No naps" under 12 months reads as Auto, and is kept.** That
choice starts at 12 months, so a stored 0 at a younger age is left by a
corrected birth date. The parent's number also has a top, two over the age's
usual counts: without one the stepper never stops.

## 2026-12-01 — The sleep button pauses after a save, a start takes the type of its own time, and a changed start restarts the Live Activity

**The block takes no second save for 0.6 s.** "Fell Asleep" becomes "Woke Up"
under the same finger, so the second tap of a double tap would end the sleep
the first one began and leave a record with no length. It is longer than a
double tap and too short to wait for. A refused save does not pause it:
nothing has changed there.

**The type is read from the plan as it stood at the start.** Read at the time
of logging, a start before this morning's edge is always the night, so a nap
from yesterday afternoon logged after midnight would be stored as a night.
Where the plan cannot tell (the evening, between the last nap and an hour
before bedtime), the sleep is a nap: a nap stored as a night would begin the
night there, and the day's plan is built on when the night began. The type can
be changed on the card while the sleep runs. A changed start keeps the type:
by then the parent has seen it there, and may have chosen it.

**A sleep stopped elsewhere is left as it is.** A sheet can be open while the
Lock Screen stops the sleep. A save from the sheet then writes nothing and
closes it: the sheet was opened for a running sleep, and its time would
replace a wake that is already saved, unseen. A finished sleep is edited from
its history row, which shows both its times.

**A stop refused over its start opens Change Start Time.** The sleep began
inside another record, so no wake time can be saved, and "Change the Time"
opening the wake picker would lead nowhere.

**A stop does not count another running sleep as an overlap.** 1.4.0's start
had no guard, so a store can hold two running timers. Every wake time of one
overlaps the other, which has no end, so the parent could not record that the
baby woke. The stop did not make that overlap. Until the other timer is
cancelled, or ended before the saved sleep, the store holds a finished sleep
that overlaps a running one, like the overlapping pairs 1.4.0 could store. A
finished record still refuses a stop, and starts, changed starts and the
forms still count every sleep.

**A changed start ends the activity and requests a new one.** The start is an
attribute, fixed when the activity is requested. Moving it into the content
would change what is drawn for activities already on the Lock Screen when the
app is updated. The replacement ignores the rule of one start per timer,
because that rule is there for an activity the parent swiped away, and a
swiped-away one still stays away. What the timer is owed is saved, not read
from the activities: by the next reconcile the old one is gone and looks
like a swiped-away one, and a request that failed, or waited while the start
was 8 h back, would never be made again.

## 2026-12-01 — A sleep's times are wall-clock values, compared in whole minutes, and Undo follows a real delete

**The form holds a wall time, not a `Date`.** A `Date` cannot be 02:30 on the
night the clocks skip it: a picker in the local zone has moved it to 03:30
before the form reads it, so a save could never refuse it and would store a
time the parent did not choose. The value is laid on GMT, which skips nothing,
and resolved on save. A time nobody touched stays the stored date: the wall
clock cannot tell its seconds, or which pass of a repeated hour it was, and
reading it back must change neither (the save can still join its seconds,
below). A touched time in a repeated hour stays in the stored date's pass
where the end still follows the start and neither is ahead of now. `Calendar`
always takes the first pass: five minutes added to an end in the second would
take 55 off it. Only the sleep form works this way: every other form still
binds a `Date`.

**Overlaps are compared in whole minutes.** Timers store seconds and forms
show none. To the second, a sleep added from 13:20 after a timer stopped at
13:20:40 would be refused for an overlap nobody can see. A form's times are
then joined at the other record's second, so readers that add records up do
not count those seconds twice. Undo joins nothing: it brings back every field
as it was, and may share seconds with a record saved since.

**The check sits in the save, not in the screens.** A sleep is saved from
several screens, and one that had to remember the check would be the one to
forget it.

**There is no "save anyway" for an overlap, and records that already overlap
are left alone.** Two sleeps at one time are never right, but stopping or
shortening the other record by itself would change something the parent
logged. An overlap stored by an earlier version stays until it is edited.

**The delete is immediate and Undo writes the record back.** Holding the
delete until the screen closes would leave a record that the list hides and
that the plan, the widget and the reminders still count, and an app closed
in between would have deleted nothing. Records that already overlapped the
deleted one do not block Undo, unless an edit has made them take more: they
did not take its time since.

**A sleep row opens by a tap gesture, not a `Button`.** A `Button` still
fires on release after a drag, so the row's swipe never won; the dose list
does the same. The row keeps the button trait for VoiceOver.

## 2026-12-01 — Sleep reminders are one pass from the store, on calendar triggers, inside a fixed budget

**One pass rebuilds them all, run by the store's saves.** Every surface that
changes the plan (a sleep logged, stopped from the Live Activity, edited or
deleted, a schedule changed, a new day) would otherwise need its own call,
and the one it forgets leaves a stale chain — a bedtime reminder missing
after an edit was the defect that started this. Listening to
`ModelContext.didSave`, the remote change and the significant time change
covers them all without a call site, the way the medication sync already
does; serializing passes makes the last one, read from the freshest store,
the one that lands.

**Planned moments use calendar triggers, "still sleeping?" a time
interval.** A plan reminder names a clock time ("≈ 14:30"); a time interval
would drift from it across a time-zone or daylight change. "Still sleeping?"
counts elapsed time from the sleep's start, so it stays an interval.

**The budget gives medication first claim.** iOS keeps 64 pending requests.
A missed dose matters more than a missed nap reminder, so the sleep room is
what is left after the fixed ids and the larger of pending and wanted
medication reminders (a medication pass may not have run yet). What drops
first is what is least sure and furthest away: tomorrow's chain (rebuilt
anyway at midnight), then the pre-wake, then today's naps from the
furthest. Today's bedtime, the parent's own reminders and "still sleeping?"
are never dropped: the parent asked for them or a sleep is running.

**The wake-window notification is replaced, not kept beside the plan.** With
the plan on, the reminders before each nap say the same thing at the planned
time; two notifications for one moment from two rules would disagree.

## 2026-12-01 — The card's state is a check order over pure readings; only hints obey the switch

**The states are checked in a fixed order, the first that holds wins.** Each
state's condition alone can overlap another (a running sleep at night is
both "sleep running" and "topping up"; a first day can be overdue), so the
order, not ever-finer conditions, makes exactly one state per minute. A
running sleep comes before any reading of the plan, and the night states
before the day ones, because the plan of a day not yet begun has nothing
true to say.

**"Soon" comes from the plan's window, not the records ahead.** The time
left is read against the next planned start the engine computes from what
is logged by now; a record that starts later does not exist yet at that
minute. Reading it from later records would make the card disagree with
the plan on the same screen.

**Only the hints obey the hints switch.** The schedule misfit, "check your
schedule", the new age, "add the sleeps you missed" and the entry's
questions are about the record being right or the plan being possible; a
parent who turned the tips off still needs them.

**A new age with the plan unchanged is still told when the bedtime must
move (2026-12-11).** The step is skipped quietly only when nothing changed
and the parent's bedtime fits the new age; with a bedtime past the new age's
limits (say 24 months, three naps set by hand, 07:00 to 23:00) the message
is shown titled "The plan stays the same" with the move. The title's key
was once removed as unreachable and the raw key reached the screen; a test
from that schedule now fails when any table lacks it.

**Threshold hints keep their side in a per-day memory, carried by the
reading.** The readings stay pure and testable minute by minute; the phone
stores the memory in the App Group so the widget and Home agree, and a new
day starts clean so yesterday's state never holds a hint up.

**No fit check runs with "No naps".** A night-only day has no day to fit;
the schedule's own limits are the only rule, so no misfit is shown there.

## 2026-12-01 — The day's edges: yesterday shortens the evening, the night feeds the naps, early bedtime is an evening rule

**"Too little" is measured against the low end of the age's range, not the
usual value.** A day or a night just under the usual is an ordinary day; the
texts say "less than usual at this age", and only a day below the range is
one a parent should be told about. Measuring against the usual value would
fire the carry-over and the extra day sleep on most days.

**Yesterday's missed day sleep moves only the latest bedtime.** The early
limit stays 60 minutes before the schedule's bedtime and not before 17:00,
so the carry-over and the four early-bedtime rules together never go past
the limit the re-plan already keeps. Starting the limit from the shortened
bedtime would let two rules stack to 90 minutes early. The carry-over
starts at 4 months, where a day's sleep is regular enough to carry.

**A short night adds to the day's sleep target before the re-plan.** The
windows give way, not the sleep: adding the minutes after the windows were
fixed would let the fit cut them again, which is the failure this order
prevents.

**Early bedtime is an evening rule.** It runs when no real nap is left to
plan or the last one is overdue. Earlier in the day a long window is the
re-plan's (an even shift, a bridge nap); ending the day after one long
morning window would throw away the afternoon.

**An overdue last nap is kept while a short nap and the shortest window
still fit before the latest bedtime.** Testing against the early bedtime
instead would drop a nap that still fits and leave a window far over the
cap; once it no longer fits, the early bedtime wins and is applied. With no
rule holding, as often before 4 months, the day ends at its planned bedtime
all the same (2026-12-11): an overdue nap kept hours past the point where it
could come made "Time to sleep" point at a nap after bedtime. A day with more
than one nap missed is left to the abandoned-day rule.

**An early bedtime that would leave a window over the cap is offered, not
applied.** At the 60-minute limit the evening can still be longer than the
cap, and after a short nap the window before a bridge stays short, so a
bridge may no longer fit. The plan as it stands (its bridges inside the
cap) then holds and the early bedtime is only offered; a long evening with
no nap is worse than a bridge the parent can skip. Once only bridges are
left, the early re-plan runs whatever the time, so a bridge of the plan
before it passing its start never brings the later bedtime back.

**The engine does not guess a first day or an empty record.** An empty
morning looks the same whether nothing was logged yet or there is nothing
to log; the caller knows the record, so it names the history. An abandoned
day shows the morning plan as planned; its naps stay in the record. Its
bedtime is the latest one yesterday's carry-over leaves, not the schedule's
(2026-12-11): the plain plan otherwise promised a later bedtime than the
same day shows once a sleep is logged.

**The new-age message names the highest age crossed and compares with the
plan at the last message's month.** Several ages crossed at once (a phone
away for months) give one message. Its month lives on the phone, like the
dismissed hints: a second phone shows the message once on its own, which
costs less than a store field shared by two parents. It moves only when
the message was shown, so a message never seen is never skipped.

---

## 2026-12-01 — An afternoon piece typed night reads as a nap

A finished sleep typed night that began from noon on and ended before 17:00
is read as a nap when sleep days are built; the record keeps its type and
nothing is rewritten. A running one stays a night piece.

**Why.** A parent who logs the afternoon nap with the night button would
otherwise open a night at 13:00 that every later piece of the evening joins:
bedtime moves to the afternoon and the day loses its nap. No night begins
and ends inside the afternoon, so the reading is safe; a running piece is
left alone because its end is not known yet, and it may well be the night.
Rewriting the type was rejected: the record is the parent's, and an export
or a later reading rule should see what was logged.

**Also decided here.** With the day plan on, every reader of a sleep total
takes the same reading (pieces, rule, now), so Home, the weekly card, the
report, the PDF and the offer cards cannot disagree on a day; with it off,
each counts as 1.4.0 did. The report's longest sleep stays the longest
piece (a doctor reads it as the longest stretch), and the CSV stays raw.

---

## 2026-12-01 — Today's plan re-plans only the future, inside hard limits that come before the cap

**A logged nap never moves.** The parent's record is the fact; the plan
lays the rest of the day out from its end. Moving a finished sleep to make
the day look tidy would show the parent a day that did not happen.

**One short-nap threshold: the age's short-nap length.** A second rule seen
in other apps (under 60 % of the plan and under 45 minutes at six months)
was left out: two thresholds give two answers for the same nap, and the
age table already names the length. The "woke early" question keeps its
own 60 % line; it asks, it does not re-plan.

**An earlier bedtime stays within 60 minutes of the schedule's and not
before 17:00.** These are the same limits the early-bedtime rules use, so
the plan never offers a bedtime those rules would refuse.

**The limits and the shortest window come before the cap.** After a short
nap on a one-nap day, bedtime at its limit can still leave the last window
over the cap, and a bridge nap would need two windows at the shortest plus
the nap, more than is left. The plan then keeps bedtime at the limit, adds
no bridge and lets that window run over the cap: a window under the
shortest or a bedtime past the limit is worse for the baby than a long last
stretch, and the "awake longer than usual" hint covers it as on any day.
The sweep over the real table meets this only on one-nap days.

**A bridge nap is the age's short nap, on top of the day's sleep target.**
It exists so the baby is not awake past the cap before bed, not to make up
sleep; the missed minutes go to the next planned nap. Sizing it from the
target would turn a rescue nap into a long one late in the afternoon.

**After a long last nap the last window may fall under the shortest.**
Bedtime holds after a long nap; with no nap left to shrink, the last window
is what remains. The shortest-window rule for the morning speaks of a plan
being made, not of a day already slept.

**"Put down now" starts no sleep.** It moves the plan, not the record: the
early-bedtime rules read the end of the last real sleep, never a planned
one, so a tap that is not followed by sleep cannot hide a missed nap.

## 2026-12-01 — The base plan is computed from the table each time; the table is Swift checked against its content file

**The table is typed in Swift, not read from a file at run time.** The
widget compiles the same rows, a typo fails the build or a test rather than
a launch, and there is no parse step on the sleep path. The content file
stays the source: `SleepPlanTests` parses it and fails on any number that
differs, so the two cannot drift silently.

**The schedule check reads the age's band, not the parent's count.** The
first place it blocks is onboarding, where no count is asked; a count the
parent chose that cannot fit is a hint of its own, and the plan still lays
it out as asked. Only "Auto" promises every window inside the age's limits.

**"Auto" measures the usual window on the usual day sleep.** That is how
the content file defines the usual count, and inside the schedule limits it
keeps the count from dropping as bedtime moves later; a count that fits
beats one that does not,
so a baby's default day never warns.

**The windows grow by the gap between the usual and the longest usual
window, cut by the hard limits.** The longest usual is the evening window
the sources describe, so it bounds the spread; it triggers nothing itself.

**Whole minutes come from rounding down and handing out the rest at the
end.** Rounding the running sum, the first way, could make a later window a
minute shorter than the one before and a nap a minute past its limit. Each
share rounded down with the leftover minutes on the latest shares moves no
value by a whole minute, keeps a growing run growing and still sums exactly.

**Past 36 months the providers hold the last row.** The night join and the
schedule defaults need a value at every age; the plan itself is night-only
there, the same plan as "No naps".

## 2026-12-01 — A night is joined when sleep is read, and belongs to its morning

**Read, not stored.** A night with two wakings is logged as three records, and
each used to be filed on the day it started. The join is computed every time
sleep is read; the records stay as the parent logged them. A stored night id
or a merged record would need a migration of every existing store and a
second write path that can drift from the records; a rule change would mean
rewriting history. Reading costs nothing at this size (a week is a few dozen
records), and a change to the rule re-reads all history at once.

**Noon decides a night's date.** A night begun after midnight (a late
bedtime, 00:30) belongs to that morning, an evening night to the next date.
No night starts in the late morning, so noon splits the two cases cleanly.

**A morning piece that joins nothing reads as a nap.** After the morning
edge a night-typed piece that fails the gap or the latest-start test does not
belong to the night; leaving it as a night of its own would give the morning
two nights, and a 40-minute "night" would be the one the day's plan reads.
It is a top-up after waking, so it counts as one.

**The parent's nap type wins, inside the night too.** A piece typed nap never
joins and ends the night it falls in; the night is not rejoined across it.
A night piece after it, still before the morning edge, opens a second night
of the same morning, and the longer of the two is the day's night. Rejoining across a nap would overrule
the type the parent chose.

**Summaries keep the pieces.** The adapter for the weekly card and the report
passes each piece whole, filed on its sleep day's date, rather than the
joined night: their totals stay time asleep (the wakings are not sleep) and their longest sleep
stays the longest single stretch, the figure a pediatrician asks about. Only
the date a piece is counted on changes.

**The thresholds are parameters.** The join gap and the morning times come
from the age's shortest wake window and the schedule's wake time through one
provider (`SleepWakeWindowsSource`), so the age table replaces the
provisional values in one place and the widget reads the same values as the
app.

## 2026-12-01 — The day plan ships behind one switch; its levers drive the clock, not the Mac

**One compiled switch, with a simulator override and an App Group copy.**
The day plan touches Home, the Sleep tab, the widget and the notifications,
and it lands over many changes. A compiled default (off until the release)
keeps every intermediate build shippable as 1.4.0; the `-BBDayPlan` launch
argument lets a check see either side on the same build; the widget reads
the app's copy because an extension never sees launch arguments. A remote
flag was rejected: there is no server, and a switch that can change under a
running app would need every screen to handle the flip.

**The sleep path reads `AppClock`, and the seeds sit on clock times.** The
plan is a function of the time of day, so a check must stand at 05:59, at
03:00 during a night or on a daylight-saving Sunday without touching the
Mac's clock (which would move every other session on the machine). Seeds
place records with clock times of the pinned day rather than offsets from
now, so a seed reads the same at any pin and a DST day keeps 19:30 at 19:30.
A record that would start after now is left out: a future record would show
the plan a day that has not happened. `-BBKeepSeed` relaunches a seeded
store unchanged, so a later pin steps the same day on instead of re-seeding
it; it refuses a store another scenario left, so a check never reads stale
data as its own. Notifications cannot follow a pinned clock (iOS fires on
the real one), so `-BBSleepReminderFireIn` moves the sleep requests instead.

**The schedule's settings live where they belong.** Wake time, bedtime, the
nap count and the hints switch describe the baby, so they are optional
fields on `Baby` and travel with the store; nil means the age's default, so
an older store needs no step and a changed default reaches every baby that
never set one. Reminder switches, lead times, own reminders and dismissed
hints describe one parent's phone, so they live in the App Group defaults:
with a shared store, a second parent must not inherit the first one's
reminders.

## 2026-11-25 — A save from Home is shown where it went; events are on Home and in Recent activity

**An entry is found from where it was created.** Events were listed only
under More › Events, and a parent who added a bath from Home's quick action
saw it nowhere on Home or in Recent activity. Creating events is free since
1.4.0, so every new user would meet that. Home now lists today's three newest
events, and Recent activity lists every event, which ends the 1.3.0 choice to
keep events out of it.

**The save never ends in silence.** When the new row is on Home, Home scrolls
to it, rings it and moves VoiceOver focus there. When it is not (another day,
or a fourth event today), Home pushes Events and cues the row in its history.
Pushed alone, the parent would still hunt a column of look-alike rows and
VoiceOver would start at the top. A note on Home ("Saved to Events · 24 Nov")
was rejected: it needs a new string and a new component, where the ring and
the focus are the cue Home already uses. Events and not Recent activity,
because Events is the event's own list and the screen Home's section opens,
while Recent activity shares its twenty rows with feeds, sleeps and diapers.
A ring outside the row, not a tint, leaves the text's contrast alone. The
test runs after the sheet has closed, not at the save: a scroll or a push
under a sheet that is still sliding away is lost.

**Three rows, today only, nothing when empty.** Three rows at Large stay
shorter than the stat grid above them and still show a busy morning; an
empty "No events today" block would lengthen Home for every parent and push
Growth further down on a 320 pt screen.

## 2026-11-25 — A ViewThatFits over UIKit-backed controls tries the likely shape alone first

**`ViewThatFits` builds every child it may choose, on every show.** A
compact `DatePicker` is a `UIDatePicker`, and each one is made, updated and
laid out in full even where its shape is never drawn. The date-and-time row
offered twelve pickers (the pair at the reader's size and at xxLarge, the
date and the time apart at five text-size steps each), so a sheet built
twelve. The New Event sheet's time row cost about a second on a
cold open in a Release build (1.3 to 3.9 s from the tap to its first frame,
against 0.35 to 1.4 s for Feeding, Sleep and Diapers). A Time Profiler
trace put the difference under `ViewThatFits`'s size fitting: `UIDatePicker`
creation, update and its compact view's `_updateUI`. With the change, and
with no UI-test driver attached (its accessibility queries grow with the
form and add to the open), the sheet's first frame came 281 ms after the tap
on a cold open and 143 ms on a warm one, against 201 and 116 ms for the
slowest of the other three (597 and 463 ms before).

`BBFirstFit` offers the pair at the reader's size alone. A stand-in of no
size takes its place where it misses, and from the next pass the full set
does. At the default text sizes the pair fits, so the row holds one
picker; where it misses (a narrow phone at the largest sizes below the
accessibility ones, a long date, Bold Text) that sheet keeps the full set
from then on, as before. The rejected way was caching the measured shape per text
size and width: the cache would also have to follow the locale and the
date, since the widest date changes by month. At accessibility sizes the
date and the time still stand apart through `BBFitsByTextSize`, ten
pickers: those sizes are rare and the fit there is the point. A
`ViewThatFits` over plain text stays as it is, since a `Text` is cheap to
measure.

---

## 2026-11-21 — The birth calendar keeps the system picker and caps its own text size

**Onboarding's birth date stays the system graphical `DatePicker`, under a
text-size cap of its own** (`BirthCalendar`): the largest size at which every
month title of the app's language leaves the header's month button and
previous-month button apart. On a 320-pt phone at AX2 that is Large for most
languages, Medium for Ukrainian, Small for Spanish and Portuguese; on 375 and
402 pt it is xLarge to xxxLarge (the system draws the picker no larger than
accessibility1 anyway).

**Why.** At AX2 on a 320-pt phone the system header put the month's chevron
1.5 pt from the previous-month arrow, their hit areas overlapping; the picker
has no API to shorten its title or move its arrows. A custom calendar would
fix it at any size but trades the system's VoiceOver, locale calendars and
first-weekday handling for code of our own on the one page every parent fills
in. The days stay large (17 pt and up at the cap, Bold Text included), so the cap costs no
readability where it matters.

**Rejected:** a fixed cap for every width and language. Spanish needs Small on
320 pt, while Japanese holds xxxLarge, and a 402-pt phone holds xxxLarge in
English; one number would either keep the overlap or shrink everyone.

## 2026-11-20 — The app's notification delegate answers only the tap; a Premium card silences the rating for the process

**The delegate implements `didReceive` and nothing else.** The offer must not
show over a visit that began with a tap on one of our notifications (a feed
reminder, a dose), and only a `UNUserNotificationCenter` delegate can tell a
tap from an ordinary launch. `NotificationLaunch` is that delegate, installed
in the app's `init` because the tap that cold-launches the app reaches only a
delegate set before launching finishes. It deliberately has no `willPresent`.

**Why no `willPresent`.** Without it, a notification that fires while the app
is open stays silent — exactly the behaviour the app had before any delegate
existed, which the medication screen's own "the interval has passed" line and
NOTIFICATIONS.md are written around. Adding foreground banners is a product
change of its own (which ones, with what sound, over which screen), not a side
effect of wiring a hold. Whoever adds `willPresent` decides that on purpose and
updates both documents.

**After a Premium card shows on Home, no rating is asked until the process
ends.** `ReviewPromptService.suppressForSession()` drops a save waiting for its
sheet and refuses later ones. **Why.** One ask of the parent per visit: a
rating sheet right after a card that asked for money reads as a second
request, and both answers get worse. The process is the visit's natural
boundary; the next launch asks again under the rating's own rules. The card's
appearance is the trigger, not its close, so a card closed at once still
counts. It holds the other way too: once a rating was asked, Home shows no
Premium card until the process ends, and that moment waits for a later visit
like under any hold.

## 2026-11-20 — Onboarding is nine pages, sells nothing and ends on the widgets page, whose button creates the profile

Welcome → Name → Birth → Feeding → Growth → Fact → Growth showcase →
Notifications → Widgets, then Home. The setup loader (`GeneratingPage`) and
onboarding's Premium page (`PremiumPage`) are deleted; nothing in onboarding
loads products, shows a price or a plan, or reads `SubscriptionManager`. The
widgets page says what is free and what Premium adds, in fixed words, with no
lock, icon or price, and its button runs `createAndFinish()` with its guard and
its order unchanged (event, profile, widget refresh, Home 0.4 s later),
disabled from the first tap. `onboarding_page_viewed` and
`onboarding_completed` carry `flow_version` = 2; the 1.3 flow sent none, so
the two funnels never mix. The `generating` and `premium` page ids and the
`onboarding` paywall source are retired, not reused.

**Why.** Basic tracking is free from 1.4.0, and the app stops putting payment
in front of a person before they have tracked anything. A paywall reached by
everyone in the first minute sells to someone with no reason yet to pay; it is
raised now where a paid function is tapped and by the offer after a first
result. The loader existed to hand a crescendo to that paywall; with no paywall
behind it, it is five seconds of waiting that do nothing, so it goes rather
than staying as decoration. The widgets page was already the commitment page
(«Build My Tracker»), so the profile is created where the person committed.
A version on the events, not a new event name, because page ids alone cannot
tell the 1.3 `widgets` view (two pages before the end) from the 1.4 one (the
end).

**Supersedes.**
- 2026-09-02, *Advancing on entitlement belongs to the paywall's host*: no
  host in onboarding advances on entitlement any more, so
  `mayAdvanceOnEntitlement`, its tests and the restore-span flag it needed are
  removed. The entry's other rule stands for `PaywallView`: it waits for
  `hasResolvedEntitlements` and never sells on an unresolved answer. A
  subscriber on a new device is Premium on Home because the app root resolves
  entitlement on every launch, not because a page waited for it.
- 2026-09-22, *The onboarding paywall says whether the loader handed off to
  it*: both of its lines, the `onboarding.premium.afterGenerating` marker and
  the rejected loader-stretching flag, go with the loader and the paywall. The
  e2e walks assert the widgets page and Home instead.
- 2026-09-01, *The onboarding loader runs after the permission ask*: the lines
  where the loader runs last and its "your tracker is ready" lands on the
  paywall. What stands: notifications before the widgets page, the commitment
  button on the widgets page, and the info pages after Growth outside the quiz.
- 2026-11-06, the feature card's "one list for the paywall sheet and
  onboarding's Premium page, the same offer at two moments": there is one
  paywall, so one moment. `PremiumFeatureList` stays the single list of what is
  paid.
- 2026-11-07, *The onboarding setup page shows the step in progress alone*:
  moot, the page is gone.

**Rejected.** Keeping the loader without the paywall (a wait that informs
nothing); a skippable Premium page (still a price in the first minute); moving
the 5-second close rule to the paywall sheet (it existed for onboarding's exit
and dies with it).

---

## 2026-11-20 — The weekly charts of Feeding, Sleep and Diaper are Premium for everyone; the Home summary stays free

**The weekly charts are Premium, for every install.** On Feeding, Sleep and
Diaper the chart under «weekly chart» is drawn for a subscriber; everyone
else finds a calm locked card in its place, under the same header, that names
what the chart would show and opens the paywall. People who used the charts
free before 1.4.0 are not grandfathered.

**Why.** Recording is the free part of the app and reading the data is the
paid part (2026-11-20, *Creating an event is free*): a chart of each day of a
week is a reading of the records, of the same kind as the Growth figures and
the report. Grandfathering would split the app into two products for good and
leave the paywall list promising long-time users something they already have.

**This supersedes, for these charts, a sentence of 2026-09-22**: «the last 15
days stay free forever, so nothing ever vanishes from under a parent who was
looking at it». A parent who looked at the weekly chart yesterday finds a lock
today. The answer is the card itself, not a hidden section: it stands exactly
where the chart stood, nothing else on the screen moves, and for an install
from before 1.4.0 it opens with one line of why — «Weekly charts are now part
of Premium. Recording stays free, and no record was deleted.» — for 14 days
or until the first tap on any locked weekly card, whichever comes first. The
14 days are the same settling-in fortnight that holds the first offer for
those installs. A former subscriber does not read the line: the charts did not
go from under them.

**What stands.**
- **The weekly summary on Home stays free**, with its per-day bars and its
  Monday notification: it is the week told in one card, and it is what brings
  a parent back on Monday. The chart that sells is the per-tracker one.
- **The 15-day history window stands.** It no longer rests on "nothing ever
  vanishes"; it rests on who meets it: the lock on older records is met only by
  someone who has used the app for a while, has seen what it does, and is
  asked for money for the part that grows with their own data.
- **Nothing is deleted or windowed.** The charts read the same unwindowed
  records; subscribing draws them at once, without a restart.

**The paywall list names exactly what is paid**, in this order: unlimited
history, the weekly charts, the weekly gain and centile trend, the
pediatrician report and export. The events line is gone with the gate it sold.

---

## 2026-11-20 — When the Premium offer is shown: moments in the person's data, holds, a slowing pace

**The offer follows the person's data, not the calendar.** Four moments, each
once per install: the first result (records on 3 days, or the first weighing
added in the app), the first week (records on 7 days), the edge of the free
history (the oldest record past 15 days) and the month report (28 days after
onboarding, with a record in the last week). After them, an offer recurs only
on new data: a new clean weighing, or another month report 28 days on.

**Why.** A Premium offer works when it names something the person can see is
worth having — their own three days drawn as a chart, a weighing on the curve,
records about to slide out of the free window. A timer-driven offer asks for
money at a random moment and teaches people to close it unread. One offer
after the first days and nothing after is the opposite failure: the person who
was not ready on day 3 never hears of it again while their data keeps growing.

**It waits out worry and busyness.** A clinical flag (the same blockers that
stop the rating prompt), a flagged weighing that day, a dose due, a launch
from a notification, an open sheet, the weekly card on its first day — each
holds the offer, and a hold spends nothing: the moment comes back at the next
calm look. A parent worried about a weight loss is not a sales lead.

**It slows down for people who say no.** 7 days between offers in the first
month, 30 after it, never closer than 30 for the recurring one; after 3 closes
in a row, 90 days. A former subscriber waits 30 days. A card stays 3 days (its
day and the two after), then leaves as a close: one tap of × is enough, and a
card nobody touched does not stand on Home for good.

**Installs from before offers get 14 quiet days, and their old moments are
spent unshown.** The weekly charts become paid in the same version and need
that fortnight to explain themselves. Without the spend, a long-time user would
meet four "your first result" offers about data from months ago.

**The memory survives a reinstall.** The ledger is kept in UserDefaults and in
a synchronizable Keychain item; deleting the app to reset the offers, or a
second device, merges back with dates that can only make offers rarer (moment
dates earliest-wins, pace dates latest-wins). The synchronizable item follows
the Apple ID, so a second device signed in to it shares the memory: an offer is
made to a person, not to a phone. The ledger holds no baby data, only offer
dates, so this does not reopen the store's local-only line.

**The numbers are constants in one place** (`OfferRule`), each changeable
without touching the logic; what each one is for is written beside it.

---

## 2026-11-20 — Creating an event is free; the Growth teaser, free deletion and the dose routing stand

**Bath, walk, mood, medication and free-text events are created free.** The
toolbar plus on Events, its four quick-add tiles and the Home Events tile wear
no padlock, carry no "Requires Premium" in their accessibility value and open
no paywall. `PaywallSource.events` stays in the enum, raised by nothing, so the
token is never reused for another surface in the analytics history.

**Why.** Logging is the app's basic tracking, and basic tracking is free: a
parent who cannot write down a bath has no reason to trust the rest of the
log. What stays paid is the reading of the data — the Growth figures, export,
the report's PDF and history older than 15 days — where the value grows with
what was logged. A gate on the act of logging sold the one thing that should
cost nothing.

**What stands.**
- Deleting is free and total (2026-09-01): a paywall in front of it would hold
  a person's own records hostage.
- The permanent Growth teaser (2026-09-01): the calm word and the latest
  weight stay free, the figures behind a `LockedInsightCard` that never goes
  away.
- The dose routing (2026-11-03): while a medication runs, the Medication tile
  opens the dose sheet; with none it saves a one-tap entry. A nameless dose
  cannot be linked, so it would time no interval. Only its exemption from the
  padlock is gone, because there is no padlock left to be exempt from.
- The 15-day history window (2026-09-22) on Events and every activity list:
  creating is free, reading further back is not.

Supersedes the events half of 2026-09-01 (*A permanent Growth teaser, and a
gate on creating events only*) and the second paragraph of 2026-11-03 (*On
Events a dose is free, outside the cap, and titled by its medicine*).

---

## 2026-11-14 — A line that appears under a field while typing scrolls into view with the field

On New and Edit Medication, a «Most doses in 24 hours» of 0, 25 or 41 turns Save
off and adds a range hint under the field. iOS keeps the focused field above
the keyboard but not that hint, so the number pad covered the one line that says
why Save went off. In ru no line of it showed. The number pad has no key to put
it away.

**Rule.** A hint or error that appears under a field while its keyboard is up
sits in one id'd block with the field, and the form scrolls that block's bottom
to the keyboard's edge. It does so when the line appears and again when the
keyboard rises over a field whose line is already showing. The second scroll
runs after the system's own scroll of the field into view, which drops any
scroll made while it runs. The words stay as written: the fix is the scroll,
never a shorter string.

**Rejected: moving the hint above the field.** It would sit between the label
and the field, away from the number it explains. And it would still need a
scroll at accessibility sizes, where the hint takes two or three lines.

## 2026-11-14 — A date's own period is not doubled where a sentence or a spoken join puts one after it

- **A localized sentence that takes a date goes through
  `ReportFormat.sentence(_:value:)`**, which drops the sentence's period
  right after a date that already ends in one. The report's new-period line
  and the empty-section lines (screen and PDF) use it.
- **`MedicationFormat.spoken` joins with ". " only after a line that does not
  already end in a period.** The dose row's label and the other medication
  labels go through it.

**Why.** Russian's short month ends in a period («2 нояб.», «1 нояб.»), as
German's does («2. Nov.»), so «начался %@. Новые…» showed «2 нояб.. Новые».
Whether a month's short form ends in a period is up to CLDR, varies by month
(«нояб.» but «мая») and can change between iOS releases. So the fix is made
where the date and the period meet, not by rewording the 11 translations that
end on the date or by switching to another date format. A new sentence that
ends on a date takes the same helper, and so does one that ends on a time or a
length («2:20 p. m.», «5 Min.»): the sleep record alerts.

## 2026-11-13 — Texts laid out by whole words draw with no hyphenation; switch rows, the chart's month title and card headings keep every word whole

- **A text the app lays out by measuring its words draws with no hyphenation
  (`wordFitTypesetting`).** `WordWrappingText`, the stepped texts
  (`BBSteppedText`, `BBSteppedTitle`, `PercentileLabel`), the Settings switch
  rows, the medication reminder switch, the optional-measure switch and the
  chart's month title set the undetermined typesetting language «zxx», which
  breaks only between words. Why: under its own language's typesetting the
  system hyphenates a word that fits a line alone whenever the line before
  leaves room for a part of it. uk «користу-ються» broke in the 256-pt column
  of a Settings row at AX2 on 320 pt, at every width from 236 to 300 pt, and de
  hints at 300; a layout chosen because every word fits still drew a broken
  word. Rejected: zxx on every root, because a view with no fit then breaks a
  word wider than its line between letters instead of at a hyphen (sv), and no
  stop at all, because the fits then cannot hold what they measure. Korean
  takes zxx too: its words are spaced, and its own typesetting broke the
  usage-statistics hint inside «쓰이는지» at AX2 on 320 pt, and a switch-row
  word between two syllables at most widths from 150 to 300 pt; zxx breaks it
  only at spaces and draws a Hangul line that fits unchanged. A Han character
  in such a text (李 in a baby's name) takes another CJK glyph form under zxx,
  about 3 pt wider at footnote size; the word measure uses the same
  typesetting, so the fit still holds. Korean running text
  outside these views keeps the system's syllable breaks. Japanese
  and Chinese keep the app's typesetting: it picks their glyph forms (骨, 直)
  and breaks their lines at phrases, which zxx would trade for breaks at any
  character. The tests host the views with the app's typesetting, as the app
  draws them: hosted under English typesetting they could not see the hyphen.
- **A Settings switch row steps a word down only where it misses the whole
  row.** With the switch already under, a title word wider than the row under
  the icon sets the title at AX1's size, then xxxLarge's; the line under it
  steps only if one of its own words still misses. Why: sv
  «Användningsstatistik» takes 295 pt at AX2 in a 256-pt row on 320 pt, and no
  layout gives it more room. A smaller title is a smaller loss than a broken
  word, and a text whose words fit keeps the reader's size.
- **The medication reminder switch stands as a Settings switch row stands.**
  Beside its title while every word keeps whole there, else under the title at
  its x, and with no room beside the bell either, the bell above. Why: uk
  «Сповіщати» broke beside the switch at AX2 on 320 pt. One switch, with the
  same identifier and the title for VoiceOver, in every shape.
- **The weekly chart's month title picks one layout for the whole year.**
  Between the week buttons while the widest word of every title the header
  can show (each month and each week across two months, December into January
  included) fits there, else on its own line above the buttons, which keep
  their 44-pt tap zones. Its digits are even (`monospacedDigit`), so the probe
  of one year holds for all. Why: fi «Marraskuu 2026» broke at AX2 on 320 pt;
  measured per title the header changed layout from one week to the next (en
  with Bold Text: September and a December–January week above, the rest
  beside), and a header that jumps under the reader's finger is worse than one
  that sits above all year.
- **Card and page headings step down by sizes, after a neighbour moves.**
  The Growth insight cards' titles, the report cards' headers and the headings
  of four onboarding pages (the growth and widget showcases, notifications,
  generating) are `BBSteppedText`: title3 at the reader's size, stepping to
  AX1's size and down to Large's only where a word is wider than the whole
  width. A badge or a glyph beside the title takes a line of its own first.
  Why: de «WHO-Perzentilen» broke inside «Perzentilen» at AX2 on 320 pt (and
  with Bold Text in da, nb, sv and en-XA), pt-BR and es «Medicamentos» in the
  report. Moving the
  badge costs nothing, stepping costs size, so the cheaper fix goes first. A
  word that already holds a hyphen (de «WHO-Perzentilen») is measured by its
  parts in the insight titles: the design system allows a break after it.
- **A number keeps its counter in Japanese, Korean and Chinese text the app
  builds.** `gluingNumbersToCounters` puts a word joiner between a digit and a
  Han, kana or Hangul counter after it; the report's day ranges and the
  chart's month title use it. Why: Japanese and Chinese break between any two
  ideographs, and Korean's typesetting between syllables, so a formatter's
  «11月3日» could end a line at «11». Breaks after
  a counter, after a range's dash and between 年 and the month stay. Applying
  it twice changes nothing. The localized strings carry the same joiner.
- **The word-fit tests read the drawn text back with the system's text
  recognition.** A text renderer or a layout-key reader attached to the text
  changes its line breaks inside a Label at the accessibility sizes, so it
  measured a layout the app never draws. Recognition on the plain render reads
  what a person sees: a line that starts inside a word is a break, a word
  joined back across lines is not.

## 2026-11-13 — Onboarding's page titles step down where a word misses; the percentile card's label steps down in a fixed column

- **The four setup pages' titles (name, birth, feeding, growth) are
  `BBSteppedTitle`.** title1, stepping to title2 and title3 while the widest
  word misses the column with sm 8 to spare, the rule `BBScreenHeading` and the
  paywall title already follow. Why: the titles were a plain title1, and at AX2
  on a 320-pt screen de «Geburtsdatum» and sv «Födelsedatum» broke inside the
  word. A smaller face is a smaller loss than a broken word, and where every
  word fits title1 the page draws as before. One view, not a copy per page: the
  paywall hero's private step-down was the same code and now uses it.
- **The percentile card's label has a fixed column and steps through sizes.**
  The label takes everything the 64-pt ring leaves, sm 8 from it, instead of
  sitting beside a `Spacer`; a word wider than that column at the reader's size
  sets the label at AX1's size, then xxxLarge's, xxLarge's, xLarge's and
  Large's, as the feeding hint steps. Why: beside a `Spacer` the label's width
  was whatever the stack gave it, so no size could be chosen against it, and
  de «Gewichtsperzentile» and fi «Painopersentiili» broke at AX2 on 320 pt,
  where the column is 168 pt on the onboarding showcase and 184 on the Growth
  screen. The column is narrow enough that one or two steps still leave such a
  word broken, hence the steps down to Large. The figure under the label keeps
  its size. Existing strings only.

## 2026-11-13 — The report falls back to raw counts per section; minutes are floored on every surface

- **No finished day with entries: raw counts and no days line.** A section of
  the pediatrician report (feeding, sleep, diapers) averages over its finished
  days with entries, and today never averages. In a period of 3 or more days
  whose finished days hold nothing of that kind, the section prints its counts
  (feeds, sleep in total, wet and dirty), exactly as a period under 3 days does.
  Why: the counts hung on the period's length and the averages on finished
  days, so that case got neither. The diapers card showed no row at all, and a
  line «Averages over the days with entries: 0 of 3» sat under no average. The
  card and the PDF now branch on whether the section has an average, not on
  the length, so the days line, which only qualifies an average, cannot
  outlive it. Existing count keys only: no new string.
- **Minutes are floored on every surface.** `WeeklyFormat.duration`, behind the
  weekly card and the report's `ReportFormat.duration`, rounded minutes; every
  history row, timer total and the export floor them. One 1 min 40 s feed read
  «1 min» in history and «2 min» as the report's typical breastfeed. Floor is
  the majority and what a clock shows, so the summary moved, not the history.
  The weekly sleep arrow compares the two floored values it shows. The seconds
  are rounded to the millisecond first: an average of doubles can land a hair
  under a whole minute and would lose it.

## 2026-11-11 — More and Profile take the screen-title rule; a List's heading is its own first section; the paywall title steps down

More and Profile set their titles through `bbScreenTitle` like the other
scrolling screens. In their Lists the heading is a section of its own, a row
with no insets, background or separator, lg above the next section. The
paywall hero's title steps from title1 to title2 and title3 while its widest
word misses the line, and its gradient is the stack's background, not a layer
beside it.

**Why.** A plain `navigationTitle` cut «Profile» in ja-XB at AX2 on 320 pt.
The heading as the first section's header would take the header's own
style and insets; as a
row in the first section it would draw that section's card behind it. A row
of its own is flush with the cards' edge, where the bar's large title stands,
and where the bar holds the title the section is empty, so the list is as it
was. The paywall's cut in en-XA at AX2 was not a word wider than the line
(the widest, «Préémííüüm]», is 246 pt in 272): in the hero's `ZStack` the
gradient layer left the text stack less than its ideal height and the title
fell to one cut line; as a background it sets two whole lines. The step-down
then covers a word that would miss the line, as `BBScreenHeading` does.

## 2026-11-11 — A PDF column is measured, never counted in characters

Both PDFs give every table column at least its head's widest unbreakable
piece, measured with the face the page prints in, and share the rest by what
each column would take (`PDFColumns`).

**Why not characters.** A character count says nothing about width across
the languages the app ships: a Han or kana character is about twice a Latin
one, a bold Cyrillic head is wider than its count suggests, a German head can
be one long word. Proportional character shares gave a 26-pt column to a
Russian head that needs 30, which broke inside the word.

**Why not a wider page or smaller type.** The page is Letter at the report's
type size; the text is what changes per language, so the table follows it.
When the heads together do not fit, the shorter word is the fix.

## 2026-11-11 — Pending notifications are re-worded in place after a language change

A switch of language rewrites every pending request in the new language
under its own id, keeping its fire moment, instead of cancelling and
planning everything again.

**Why in place.** Most reminders count from a moment the store does not keep:
the save that started a feeding countdown, the day's first feed. Planning
again would have to guess them, and a guessed moment fires a reminder at the
wrong time, which is worse than one in the old language. The request
therefore carries its own keys, arguments and fire moment. The kinds that
are planned from the store (the weekly summary, medication reminders) are
planned again in the same pass.

## 2026-11-11 — Fifteen languages ship their files before their copy; a missing key reads English, never an English copy

uk, ja, ko, fr, de, sv, nb, da, fi, pt-BR, pt-PT and zh-Hant join en, ru and
es. Each ships its JSON (app and widget) and an `.lproj` in the app and the
widget before any of its copy exists; the JSON starts with `brand.name`
alone (Ukrainian «Нічка», the rest «Bitty»), and every key it lacks reads
English at run time.

**Why no English copies in the file.** A key present in a language's file is
a key that language has translated. Copying English in would hide what is
left to translate from the lint and from the translator, and would freeze
stale English into the file when the English changes.

**Why the lint asks for every permission prompt only of a complete
language.** The same rule as the JSON parity: a language in
`complete-languages.txt` must hold every key; one still being translated
holds the display name and nothing English lacks. A prompt its
`InfoPlist.strings` does not hold reads the base `Info.plist`'s English.

**What a phone in one of these languages sees meanwhile.** iOS resolves to
the language as soon as its `.lproj` ships, so the app's locale follows it:
English sentences carry that language's dates, weekdays and decimal commas,
and system controls speak the language. iOS Settings › Bitty › Language and
the App Store listing name every shipped language. A build released before
a language's copy lands presents that language as supported while its text
reads English.

**Brand.** This extends the per-language brand below: Ukrainian declines
«Нічка» as Russian declines «Ночка»; the other new languages keep «Bitty»
for now.

## 2026-11-11 — The week starts on Monday in every language; date forms come from the locale's templates

**Monday first, everywhere.** The week chart used the phone's first weekday
while the weekly card always counted Monday to Sunday, so an en_US phone
showed a Sunday-to-Saturday chart beside a card about "last week" that meant
other days. The app's calendar now starts
every week on Monday (ISO weeks). The region's own first weekday was
rejected: a language is pinned to one region already, so the first weekday
would differ between, say, English and Russian on the same phone, and the
weekly card and its Monday notification could not follow it without changing
what "last week" means.

**Templates, never patterns.** Fixed patterns (`"LLLL yyyy"`, a range glued
as `"d MMM – d"`) put the month before the year and the day before the month
for every language, which reads wrong in Japanese, Korean and Chinese
(«10月 2026» instead of «2026年10月») and in German («19 Okt – 25»). The
locale knows its own order, separators and abbreviations, so `LocaleDates`
asks for a template. Weekday names are the locale's short form, never the
first two letters of a longer name: «週一» or «lun.» cut to two characters is
not how either language abbreviates.

---

## 2026-11-11 — Two or more arguments are always numbered; a styled value is cut out by its number; sentences are whole templates

**Every string with two or more arguments numbers them.** Word order is the
language's: a translation may put the change before its date («+320 g desde
el 28 oct.»), and Russian places words around the values differently. With plain `%@`
a translator cannot reorder without swapping the values. The lint enforces
it, so a new string cannot slip back.

**The bold value is found by its number, not by the first `%@`.** The report
row and the PDF used to split the format at its first specifier, which bolds
the date once a translation swaps the order. `FormatSplit` keeps the copy
plain text: markup in the JSON (`**%2$@**`) was rejected, because every
language would have to repeat it correctly and the PDF's HTML and the
screen's `Text` read it differently.

**A sentence is one template; code glues nothing.** Fragments joined in code
fix the order, the separator and the space for every language: «%d wk» needs
no space in Japanese, and «the 4 h interval has passed» reads «интервал 4 ч
прошёл» in Russian, the verb after the value. Only
lists of independent facts stay joined by « · » in code. A count inside a
longer sentence that needs its own form («из 21 указанной») makes the
sentence a plural family with two arguments, chosen by that count.

## 2026-11-11 — Pseudo-languages are a debug loader override, not languages; the widest piece follows the screen's line breaking

**en-XA and ja-XB are a DEBUG-and-simulator override in the loader, never
`SupportedLanguage` cases.** As cases they would reach the release picker, the
plural table, the widget's exhaustive switches and the lint's list of complete
languages. Every one of those would then need an exception, and a missed
exception would ship a test language. As an override they exist only in debug
simulator builds and in the tests, which build the same tables from `en.json`.
Each one borrows a real language's rule and typesetting (en, ja), so
plurals and the Japanese glyph forms run as they will in production.

**A Chinese or Japanese piece is measured per line-break opportunity, with a
fixed tokenizer locale.** Splitting on spaces measured a whole Japanese
sentence as one word, so every fit would fail or be waived. The tokenizer under
the "ja" locale segments by dictionary phrase («今日» / «赤ちゃん», and a
full-width Latin run as one word), while Core Text wraps Japanese between any
two characters the kinsoku rules allow. That held under ja, en and no language
attribute. A measured piece wider than anything the screen keeps together
would fail fits that are not misses, so the locale is fixed. Scripts that write
spaces skip the tokenizer: it would also cut "e-mail" at the hyphen, and their
measures are pinned.

**Letter-spacing is 0 in ja, ko and zh-Hant.** The type scale's tracking was
tuned for SF's Latin. On a full-width grid it opens gaps between characters,
and on the splash tagline (4.5) it spreads a short Japanese phrase across the
screen.

---

## 2026-11-11 — Plurals: our own CLDR table in code, no `.stringsdict`, the JSON stays the one source

A count selects its sentence by CLDR category from the operands of the number
as shown (n, i, v, f, t), through a rule table for the 15 languages in
`PluralRules.swift`. Each category is a whole template in the language's JSON
(`age.days.few`: `"%d дня"`). A family may leave out a category no count it
shows reaches; the lookup falls back to `.other`, which every family holds.

**Why.** The two hand-written rules covered en/es and ru only: French and
Portuguese (0 is singular), Ukrainian and the one-form languages (ja, ko,
zh-Hant) could not be written, and the code glued the number to its word, so
the space before a counter was the code's, not the language's. Not taken:
`.stringsdict` / String Catalogs, which would split every string between two
formats, take plurals out of the JSON the widget copies, the lint and the
review read, and give back the `NSLocalizedString` path the app dropped.
`Foundation`'s inflection (`^[…](inflect: true)`) covers a few languages and
no count shown with decimals. The table is one switch of eight rules copied
from CLDR, tested row by row against its samples; it changes only when CLDR
changes a rule. Reading the category from the shown digits, not the Double,
is what makes «1,0» and «0,96 → 1,0» read as the copy says. `.many` is
optional where it means millions (es, fr, pt): no count in the app reaches
it, and requiring it would make translators write a sentence nobody sees.

## 2026-11-11 — Sentences name the app with `{brand}`; declined forms stay inline

Every sentence that names the app writes `{brand}`, filled from the
language's `brand.name` when the table loads. A language whose grammar changes
the name's ending (ru «в Ночку», «для Ночки») writes those forms inline and
lists the sentence in `Localization/brand-declined.txt`; its nominative uses
the token like every other language.

**Why.** The name was typed into 16 sentences per language, and the copies
drift: a Spanish fact said "Bitty" for a release. Renaming the app in a
language is now one value, and a test fails any sentence that types a shipped
name by hand. A declining language still rewrites its declined forms by hand
on a rename; the test fails until it does. Not taken: case tokens (`{brand.gen}`, `{brand.acc}`), which
need a case table per language and put grammar into the engine for the few
languages that decline a name (ru, uk); filling at each lookup instead of at
load (a replace on every view render). The English fallback is filled with the
current language's name too, so a key a language lacks never shows another
language's name.

## 2026-11-11 — The device language is matched by Foundation; each language pins one region; a Simplified-Chinese device gets English

The app grows from three languages to fifteen, with regional pairs
(`pt-BR`/`pt-PT`) and a script variant (`zh-Hant`). Matching only the primary
subtag of the first preferred language made the pairs collide, mapped `no` and
`nn` to nothing and never read a second preferred language.

**Rule.** The device list is matched with `Bundle.preferredLocalizations`
over the languages whose file ships, English first. Each language pins one
region for its formats (`es_419`, `zh_Hant_TW` for Hong Kong and Macau too);
the phone's region does not change them. Dates are always Gregorian. A
missing key reads English. A device on Simplified Chinese only gets English.

**Why.** Foundation's matcher is the one iOS uses to pick an app's
localization and its App Store page, so the app agrees with the system on
every device; a hand-written subtag table would re-derive `pt-AO` → `pt-PT`
or `zh-MO` → `zh-Hant` and drift from it. One region per language gives one
format per language, which a translator and a reviewer can check once.
Simplified Chinese is not shipped, and Traditional reads as foreign to a
mainland reader; English matches what iOS and the store already show that
user, and 繁體中文 stays one tap away in the picker. A doctor reading a report
needs a Gregorian year whatever calendar the parent's phone uses.

**Rejected.** Following the device region (a Spanish app on a US phone would
mix formats per phone); falling back to Traditional for `zh-Hans`; showing raw
keys for an incomplete file (a half-translated file would be unusable).

## 2026-11-08 — A sheet's pinned Save leaves while the keyboard is up; the bar's ✓ saves meanwhile

Pinned under the form (2026-10-28), an entry sheet's big Save rode up on the
keyboard and lay over the field below the one being typed in. On New
Medication, with the name typed and an interval picked, it covered Dose, and a
tap aimed at Dose saved the form with no dose in it.

**Rule.** A sheet's pinned footer (`BBSheetFooter`) leaves as the keyboard
starts to rise and comes back only once it is all the way down: through either
slide the form is as short as with the keyboard up. The bar's ✓ stays and
saves while typing. The big Save is kept for the keyboard-down state, where it
is the easy target. A keyboard counts only when it stands over 100 pt on the
screen: the bar an iPad shows over a hardware keyboard leaves the form its
room, and taking the big Save away there would cost it for nothing.

**Rejected: scrolling the next field clear of the footer.** The footer would
still take 56 pt or more of the little room above the keyboard on a half-height
sheet, and every field would need its own focus-and-scroll wiring, so the next
field added would bring the bug back. The keyboard's notifications cover every
field a sheet has or gains, with nothing to wire per field.

## 2026-11-07 — iCloud sync is off: the store is local only, and the way back is kept small

The app opens the store from `SharedStore.configuration` with `cloudKitDatabase: .none`, as the widget always did, and every test container names `.none` too: the initializer's default is `.automatic`, which takes the container from the entitlements. The one exception is the test that writes an old mirrored store, which opens it with `.private` on purpose and only on a simulator signed out of iCloud. Settings has no iCloud Sync row, and the account-status check behind it is gone. Three things stay: the iCloud entitlement with the container `iCloud.com.nenita.app`, the push capability on the App ID, and the models' CloudKit rules (every attribute optional or defaulted, every relationship optional with an inverse, no unique constraint, persisted enums closed).

**Why.** Sync never ran for users. The container's Production schema was never deployed: Development and Production hold only the system Users type. So since 1.0 no record left a device, while from 1.1.0 Settings said "iCloud Sync: On" from the account status alone. Deploying the schema would switch sync on at once for every installed 1.0–1.2 copy, and two things are not ready for that:
- **Duplicates.** The app is single-baby: it reads the oldest `Baby`, and its entry queries are unfiltered. Two devices on one Apple Account would merge their histories and keep a second baby.
- **No background delivery.** With no `aps-environment` and no `remote-notification` background mode, another device's changes would arrive only while the app runs.

Turning sync off makes the app say what it does. Sync comes back as its own piece of work.

**Old stores.** A store written by a build up to 1.2.0 holds CloudKit's mirroring tables and persistent history. It opens local only with every row and takes writes (`StoreFromOlderVersionsTests`). Those tables stay in the file, unused.

**Guards kept.** Code that copes with a change made on another device stays, and so do its comments that say so: a row deleted, moved or ended under an open sheet, a row dated by a phone whose clock was wrong, a reminder that names the dose it counts from. Each guard also covers this device (a save that already ran, a clock set wrong when the row was written, a backup restored onto a new phone), and sync's return needs them as they are.

**The way back.**
1. Set `SharedStore.configuration` to `.automatic` (or `.private("iCloud.com.nenita.app")`). The widget and the test containers stay `.none`.
2. Fill the Development schema, which holds only Users today: run a Debug build signed into iCloud with a DEBUG-only call to `initializeCloudKitSchema` (Apple's SwiftData recipe), which creates every record type with every field.
3. Deploy the schema to Production (CloudKit Console → Deploy Schema Changes) before that build ships, with every record type, `Medicine` included. TestFlight and App Store builds use Production only, and a type missing there never syncs, with no error. From then on, every new model or attribute is deployed before the build that carries it ships.
4. Gate that deploy on the old installs. Builds 1.0 to 1.2 open the store with `.automatic`, so the deploy switches sync on for them too, and they have no merge: an account with one device on such a build would show two babies there. Deploy only once those builds are a negligible share, or make the merge run on every import, so a baby an old build uploads is folded in as well.
5. Add `aps-environment` to the app's entitlements in `project.yml` (XcodeGen rewrites the entitlements file from it) and `remote-notification` to `UIBackgroundModes` in `BabyBloom/Resources/Info.plist`, so changes arrive in the background.
6. Handle the merge on first sync: one `Baby` per account, with the other baby's entries moved to it.
7. Bring the Settings row back from history, showing a real sync state rather than the account status.
8. Remember that the seed hooks wipe the store: once sync is on, run them only on a simulator signed out of iCloud.

**Rejected.**
- **Deploying the schema for 1.2.0 or 1.3.0.** It switches sync on for every installed copy before the merge and the push are handled.
- **Keeping `.automatic` and removing only the row.** The app would keep trying to upload, and sync would switch on by itself the day anyone deployed the schema, with nothing ready for it.
- **Removing the entitlement.** An unused entitlement changes nothing for users or review, keeping it keeps the return small, and the upgrade test builds its CloudKit-shaped store with it.
- **Dropping the CloudKit model rules.** The return would then need a model migration.

## 2026-11-07 — An onboarding page's card texts go under their icons where a word misses beside them, chosen by fit for the whole page

The welcome page's feature cards, the notifications page's bullets and the feeding page's type rows each go by one `ViewThatFits(in: .horizontal)` over the page's whole set: every text beside its icon while every word of every text fits there (the beside texts are `WordWrappingText`, whose ideal width is the widest word's), else every text under its icon at the card's leading edge, the icon (and on a feeding row the check) on a line of its own above. One shape for a page's cards, as the Nutrition card's rows keep one. The feeding rows keep the check's room in every row: the unselected rows draw it at opacity 0 and out of VoiceOver. `BBOptionalMeasureToggle` — the head-circumference and preterm switches on onboarding, Growth and the profile sheet — stands beside its title and hint while their words fit beside it, else under them at the title's x, sm 8 apart, as a Settings switch does. The feeding page's subtitle wraps between words at the reader's size; only where one word is wider than the whole column does it step down to the AX1 size, then xxxLarge's, as a primary button's label does.

**Why.** Since the onboarding pages take the screen's width (2026-11-06), on a 320-pt screen at AX1 and AX2 the ru welcome titles had 123 pt beside the badge and «Подгузники», 157 pt at AX2, broke inside itself; so did «подстраивается» in a notifications bullet (192 in 160), «Смешанное» in a feeding row (176 in 142), «Окружность» beside the switch, and en «Circumference» there at AX2. By fit, not by a text size: en keeps the welcome cards and the bullets beside at AX2 on 320 pt and every language keeps every card beside on 375 pt, so a threshold at AX1, as the paywall's feature list has, would move pages whose words hold. The check is kept in every row so that picking a type never changes the shape. The subtitle has no icon to leave: «персонализированного» is 271.7 pt at AX2 in a 272-pt column and 287 under Bold Text, so only there does it take a smaller size.

**Rejected.** `minimumScaleFactor` or a smaller size for every card (both set the reader's size smaller); a line limit (it cuts); a hyphen; a text-size threshold; the check's room on the selected row alone (picking another type would flip the shape); the subtitle smaller at every accessibility size.

## 2026-11-07 — A primary or secondary button keeps md 16 inside each side; its glyph goes before a word breaks

`BBPrimaryButton` and `BBSecondaryButton` set their label md 16 inside each side and sm 8 above and below, at least 56 pt tall. The label is centred and wraps between words with no line limit, so the button grows to hold it. Its shape is the first of these that fits the room, read by `ViewThatFits` over the label set one word a line (`WordWrappingText`): with the glyph, without it, at the AX1 size, at xxxLarge's.

**Why.** The buttons set no side padding and no line alignment. On a 320-pt screen at Large the ru trial offer with its arrow, «Попробовать 7 дн. бесплатно», measured 270.7 pt in the 272-pt button and drew from 3 to 269 pt, on both paywalls; a label wider than its button wrapped flush to the leading edge (at AX2 the widget page's «Создать / мой трекер»). A surface's words keep md 16 from its edge. md 16 rather than sm 8: at sm 8 a two-line label's ends sit 1.9 pt clear of the radius-lg corner's curve, 9.9 at md 16; lg 24 would take 16 pt more from every label for corners already clear. The glyph goes before a word breaks: a mark beside words that already say the action is the smaller loss. The size is the reader's, so only a word wider than the whole room steps down — ru «Экспортировать» at AX2 on 320 pt, 243.5 pt in 240 — to the AX1 size, then xxxLarge's, as `BBScreenHeading` steps down. The fit is measured live rather than read from a table of widths: under Bold Text SwiftUI sets the semibold label and glyph heavy, not bold («Экспортировать» at Large: 140.5 pt bold, 146.4 heavy, drawn 146.7).

**Rejected.** A smaller size for every long label, `minimumScaleFactor` (both set the reader's size smaller); a line limit (it cuts); a shorter ru trial line (the wrap holds any length).

## 2026-11-07 — The onboarding setup page shows the step in progress alone where its five rows miss the page, chosen by fit

`GeneratingPage`'s five step rows wrap between words (`WordWrappingText`). `ViewThatFits(in: .vertical)` keeps them while their column fits the page's height and every word fits its row beside the disc (the rows' ideal width, their widest word, within the width they are offered); else the step in progress stands alone under the title, centred, with no card and no disc. All five are set in one box, the one in progress shown and the others at opacity 0 and out of VoiceOver, so the box is as tall as the tallest step and the ring and the title stand still from step to step; the next step takes the place by opacity (`easeInOut(0.25)`), which Reduce Motion keeps. The one-step column sits in `onboardingCenteredScroll` as the net (in landscape it may miss too).

**Why.** The rows set no vertical `fixedSize` and the page does not scroll, so at AX2 on a 320-pt screen the column squeezed each step to one cut line («Персонализ…»). Wrapped alone, the rows are half again the page's height at AX2 (825 pt in ru against 548) and ru «Персонализируем» breaks inside the word beside its disc from AX1. No scroll: the page moves on by itself in 4.65 s, and steps below the fold would go by unseen. By fit, not by a text size: where the rows miss depends on the language, the width and Bold Text — on 320 pt the edge falls at xxLarge in es (549 pt in 548), and on 375 pt at AX2 en keeps its rows (ending at 613 of 647) where ru and es take the one step. The discs are not kept beside the one step: the ring's trim already counts.

**Rejected.** A scroll; the rows wrapping alone; the height alone (a narrow, tall window, an iPad's Slide Over at 320 pt, holds the rows at AX2 with «Персонализируем», 236 pt, broken in its 186-pt row); a text-size threshold; shorter steps (at AX2 they would still need the fit). A long hyphenated name counts as one word, so it may take the one step where its halves would have fitted.

## 2026-11-06 — Onboarding's ground never sizes the flow; a page with its own button scrolls its content above the button

`OnboardingBackground` draws its blobs in an `.overlay` of the ground colour, so the ground takes exactly the size it is offered. The fact and widget pages put their content in `onboardingCenteredScroll` and keep the button under it, outside the scroll, as Notifications and Premium keep theirs.

**Why.** As layout children, the largest blob (380 pt) made the flow's `ZStack` 380 wide, and the stack laid every page out at that width: on a 320-pt screen each page ran from −30 to 350 pt, its full-width button 332 pt wide from x −6; on a 375-pt screen the page still overhung each side by 2.5 pt. Nothing showed on the 402-pt phones the flow was usually looked at on, and every page was affected at once. A decoration larger than the screen must never be a layout child of a container the content shares. Separately, a `Spacer` / content / `Spacer` / button column with no scroll pushed the button off a 568-pt screen at AX1 and AX2, and squeezed the one text without a vertical `fixedSize` — the source link — to a single truncated line at AX2 on 375 pt; in a scroll the content keeps its full height and the button stays put.

**Rejected.** Pinning the ground with a `.frame` or `.clipped()` — the first freezes a size the stack should give, the second only hides the overflow while the blob still sizes the stack.

## 2026-11-06 — The progress card's figure and glyph grow with its title; the figure stands beside while every word of the title fits

`BBProgressCard`'s figure (13 pt, medium) and glyph (14 pt, semibold) scale relative to `.body` as its 14-pt title does, capped at AX2 with the rest of the type scale. Below the accessibility sizes the figure stands beside the title while every word of the title keeps whole next to it (`BBValueRow`'s `.byWords`), else under the title's text, as at the accessibility sizes.

**Why.** A fixed figure stayed 13 pt under a title of 25 pt at AX2: the one number the card exists for was the only text that did not follow the user's size. Once the figure grows, a size alone cannot say whether the title's words still fit beside it, so the fit is measured: the title's widest word plus the figure's one line, which keeps its width as every `BBValueRow` value does. On 320 pt the closest case in today's copy is es «Sueño» beside its widest sleep line at xxxLarge with Bold Text, 2.3 pt to spare, so nothing goes under below the accessibility sizes yet; the measure keeps that true when the copy or the figure grows. Under the title the figure starts at the title's text and gets only the width left from there: a stack aligned on that text shifted the figure but offered it the whole row, so at AX2 the widest sleep line in ru with Bold Text ran past the card's inner edge on one line; now it wraps between its words. The platform scales each size on its own curve, so the faces at AX2 are about 1.8 × Large, not the body style's 33 : 17. Not taken: `SideBySideIdeal`, which splits a row between two wrapping sides, where here one side is a line of its own width; `minimumScaleFactor` on the figure (it sets the user's chosen size smaller).

## 2026-11-06 — Growth's weighings speak from overlay elements, not from Swift Charts' marks; a future day in the week chart says nothing

Each weighing on Growth's weight chart is read by VoiceOver from an invisible element the chart's overlay places on its dot, with the readout's date, age and weight; every mark in the chart is hidden. The week chart's future days, which show no bar and no number, are hidden too.

**Why.** Swift Charts merges marks that stand closer than its element width into one element and words it itself: two newborn weighings four days apart, or two on one day, read «13 Nov 2023 at 00 to 20 Nov 2023 at 00» with «3,4 to 3,18, 2 values», in the device's locale whatever the app's language, and no public API turns that merge off. An element of our own per weighing reads each one in the app's words however close the dots stand. Hiding every mark also takes away the chart's Audio Graph (the Chart Details rotor). The one Swift Charts made was titled «Chart» in English in every language, and its weight axis had no unit and no dates at its ends, so it said nothing the elements do not say better. A future day's bar plots 0 and Swift Charts read it as «0», a fact that is not true yet.

Not taken: a custom `accessibilityChartDescriptor` (it describes the Audio Graph only and leaves the merged element as it is); a wider chart or bigger dots (the merge follows the element width, and the newborn weeks would still merge); one combined element for the whole chart (the parent could no longer step through the weighings).

## 2026-11-06 — A number keeps its unit or word on its line; an age is glued where it is made; Settings' baby row sets the avatar above where a word misses beside it

A number and the unit or word after it are joined by a no-break space, on screen and in the PDFs: `ReportFormat` glues units and dates, `gluingNumbersToUnits` glues each part of a duration, and `Baby.describeAge` joins the age's number and its word («11 месяцев», «3 weeks», «2 meses»), so every caller gets the glue from there and none glues it again. The report screen's period length and dates take the PDF's own `ReportFormat.periodLength` and `dayMonth`. The spaces a format string puts around a glued phrase stay breakable. At the accessibility sizes Settings' baby row keeps the avatar beside the name and the age while every word keeps whole there; else the avatar and the chevron take a line of their own above them, sm 8 apart.

**Why.** A line that starts with «месяцев» or «kg» alone reads as a second fact. The age came out of `describeAge` with a plain space into Home's pill, Settings, Growth, onboarding and both reports, and the report screen left «20 дней» and «13 окт.» breakable where the PDF glued them; one source leaves no caller to forget. Glue alone does not hold a phrase wider than its line: the text engine then breaks at the no-break space. On 320 pt at AX2 in ru with Bold Text «11 месяцев» missed the column beside the 56-pt avatar, so «месяцев» still started a line, and «Александра» split inside itself. The row has to give the words room, and it measures the fit as Settings' other rows do, from a hidden copy one word a line. The chevron goes up with the avatar: beside the texts it still split a bold «Александра».

Not taken: a smaller name or age at the accessibility sizes (the words would stop growing with the text size); the avatar above at every accessibility size (rows whose words hold would leave the usual look); gluing a date that stands as a whole line, such as a visit's (wider than its line at the largest sizes, it would break inside a word instead of between words).

## 2026-11-06 — A Settings switch goes under its texts where a word misses beside it; at the accessibility sizes a Settings icon goes above where a first word misses beside it

A Settings switch with a line under its title stands beside its texts, as the system draws it, while every word of the title and the line keeps whole there; else it stands under the line at the title's x, sm 8 apart, and under at every accessibility size. VoiceOver reads one switch with the title and the line either way. At the accessibility sizes a Settings row whose text's first word misses its room beside the icon sets the icon on a line of its own above the texts, xs 4 apart; every other row keeps the system Label. Home's growth card and Growth's history rows go by fit as the Nutrition card and `BBEventRow` do, and Growth's «Current Measurements» header has no «All».

**Why.** Beside the switch the List gives the texts what the switch leaves, and ru «использования» broke inside itself from xxxLarge on 320 pt; a branch on the text size sees neither the width nor the language, and the en rows hold beside there. At the accessibility sizes the system Label in a List starts the first line of every text it holds past its icon's column, so a long first word has less room than the row shows: «Синхронизация» broke at AX2 on 320 pt in ru and es, and at AX1 with Bold Text. The fit cannot ask the drawn row: at those sizes a Label's ideal width is its icon's column alone, which every row fits, and a switch whose label answered a custom ideal stood its List row as tall as that label's ideal, cutting the texts or stretching the row. So the drawn row stays the system's and hidden copies answer the width: the same switch row one word a line, or the icon's column plus each text's first word. The copies take the body font the Label sets on its title; on the default font the first word measured without Bold Text, and the iCloud row stayed beside, broken. Under its texts the switch carries them as its own label and the visible copies are hidden from VoiceOver: merged by the List, the row read the line alone. The header's «All» opened the add sheet, not every measurement, and the bar's + and «Add a weighing» add one already.

Not taken: the switch under at every size from xxxLarge (it would move rows that hold); the icon above in every row at the accessibility sizes (rows whose words hold would leave the system's look); a custom label inside the switch that measures itself (the row's height followed it); shorter titles (they hold at one size, not as the text grows).

## 2026-11-06 — The report's weight chart is an inline SVG; its x axis keeps a tick only under a label that fits

The pediatrician report's weight-for-age chart is an `<svg>` inside the report's HTML, which `UIMarkupTextPrintFormatter` draws as vectors and whose labels stay text. Its frame is in page points: the formatter lays the 523.2 pt printable width out as 612 CSS px, so the svg takes the whole width with a 523.2-wide viewBox and a CSS height scaled by 612 / 523.2, and a label's size is the heading's 10 px in those units. The x axis may be labelled at the window's start and at whole months of corrected age; a month nearer the start than 15 % of the axis is never a candidate, and past six months every second one goes, until six are left. The renderer centres each label on its tick and keeps it inside the plot; labels that would touch go with their ticks, first the months that would sit on the start's label, then every second one, until the rest stand 4 pt apart. The y axis is whole kilograms, a step of 1 kg up to a 6 kg range, else 2 kg, with one more kilogram on top when the range is odd, so both ends of the axis carry a label.

**Why.** An svg keeps the chart in the one document `PagedPDF` already composes and moves whole, and its text is searchable and prints in the report's font; drawing in Core Graphics would need a second drawing path into a reserved box, with the labels set by hand to match the HTML text beside them. The px-to-point factor is the formatter's own layout, measured on a rendered page, not a guess at CSS's 96 dpi. A tick without its date makes the doctor count gridlines to read a month, so a label that does not fit takes its tick instead of being cut or overprinted: on a 473 pt axis, ru and es dates with a year are twice as wide as the month-day dates, and two years of weighings no longer fit six labels. Halving keeps the remaining months evenly spaced. A month within 15 % of the start would sit on the start's own label at any language's width.

Not taken: a label moved off its tick to make room — a date under the wrong point is a misreading, not a layout trade. A filled band for the 3rd–97th corridor — it prints as a grey slab in black and white, and its edges are what the doctor reads. Fewer than two weighings drawn — one point says nothing a percentile row does not.

## 2026-11-06 — An exported file's name gives way in the baby's name only; the Export PDF reads «All entries»

The two PDFs and the CSV files are named by a pattern around the baby's name and the day. The name is cleaned and cut to 60 characters; where the whole would pass the 255 UTF-8 bytes a file name may take, the name gives way from its end, a whole character at a time, and the day and the extension always stay. The Export PDF is «All entries – Mia – 2026-11-05.pdf» beside the report's «Pediatrician report – Mia – 2026-11-05.pdf»; the CSV files keep «Mia_2026-11-05_feeding.csv».

**Why.** The report's name was cut to 60 characters as a whole, so in English a name over about 25 characters lost the day and then «.pdf», and a file without its extension opens nowhere. A cap in characters does not bound the bytes: 60 family emoji are 1,500 bytes, a file that long is never written, and Export then has nothing to share. The Export PDF was «<app name>_Mia_2026-11-05.pdf» beside a report named in words: in Files and Mail a parent could not tell which one the doctor wants. Not taken: shortening the pattern's words (they are what tells the two files apart); a byte cap on the name alone (the pattern's length differs per language).

## 2026-11-06 — A screen's large title leaves the bar where it misses the bar's one line; Growth has no floating +

The nine scrolling screens with a large title keep it in the bar while its one line fits the bar's room, measured at the bar's face and the current text size. Where it misses, the bar goes inline, the title is the content's first lines (`BBScreenHeading`), wrapping between words, and the bar shows a 17-pt title once the heading has scrolled under it. Growth has no floating +: a weighing is added from the bar's + and «Add a weighing».

**Why.** The bar never wraps a large title; it cuts the tail: «For the pediatri…» at AX2 on a 402-pt phone, «For the pediatr…» at Large on 320. A branch on the text size sees neither the width nor the language, and an inline title from AX1 leaves Large on 320 pt cut and sets a 17-pt title over 48-pt content. The fit is measured, not observed: the bar gives no signal that it cut, and its room is fixed by the platform's margins (16 pt a side below 414 pt, 20 from). CoreText measures a title about 3 % wider than the bar draws it; the fit takes that width, so in a few cells a title leaves the bar a size early rather than staying cut. The width comes from a `GeometryReader` in the same pass, because a width read after the first frame flips the bar's shape in sight. The hidden principal item stays in the bar at opacity 0: with no principal content the system draws the navigation title there, inline and cut. The heading steps down to title1 and title2 where even its widest word misses at largeTitle (es «Medicamentos» on 320 pt from AX1), with sm 8 to spare so a measuring error or Bold Text does not break the word. On Growth the + sat at rest over the chart's trailing end and its tap layer, the Nutrition card's «?» and, at AX2, the Measurements tile's chevron; a weighing is added a few times a month, not one-handed at night. Not taken: an empty bar once the heading has scrolled away, as the sheets have (a screen with no name beside screens that keep theirs); shorter titles (the names are decided, and es «Medicamentos» alone misses at AX1 on 320 pt); a bar title that shrinks (`minimumScaleFactor` sets the user's chosen size smaller); for Growth, an inset or hiding the + while scrolling (at rest it still covers).

## 2026-11-06 — A row whose texts share a line with a trailing part goes by fit at its widest word

`BBEventRow` keeps its time beside the title and subtitle while each of their words fits its column there, else sets it under them, as at the accessibility sizes. The Nutrition card's three rows stand all beside while every row keeps its words whole, else all three stack; the paywalls' four feature rows do the same beside their icons. All of them decide with `ViewThatFits` on an ideal width that is the least width at which the stack's own split leaves every word whole (`WidestWordIdeal`, `SideBySideIdeal`), not the texts' one-line width.

**Why.** Beside a trailing part SwiftUI offers each text its share of the row, and a share narrower than a word breaks inside the word: ru «вскарм/ливание» in the feeding history on a 320-pt screen at Large, «сутк/и» and «в предел/ах» in the Nutrition card there at xxxLarge, and at xxLarge with Bold Text. A branch on the text size sees neither the width nor the language: moved down to xLarge it would stack rows on 375 pt that hold today. The one-line width as the ideal would stack every row that only wraps between words, which reads well. A concrete width passes through untouched, so where the rows fit they are pixel-identical to before: at Large on 375 and 402 pt, and at every accessibility size. The Nutrition rows take one shape because three rows of one shape read as a table and a mix does not (the weekly card's rows, 2026-11-04); the feature rows likewise, as one list: on a 320-pt screen in ru «Неограниченная» misses its room beside from xLarge, and by xxxLarge «Расширенная» too, and rows under their icons beside rows beside read as a broken card. The measuring copies take the drawn alignment: wrapped flush right, a text reports about a space more width, and measured flush left the check let rows through that then broke. Not taken: `minimumScaleFactor` (it sets the user's chosen text smaller); shorter copy (it holds at one size, not as the text grows); a width threshold in points (wrong in the next language or font).

## 2026-11-06 — A row's trailing value keeps its width; at accessibility sizes it stands under the title

Every row with a title and one trailing value is a `BBValueRow`. The value keeps its one-line width and the title wraps beside it, between words only; at accessibility sizes the value stands under the title. Settings' iCloud Sync row takes its shape from the fit instead: beside while the title and the value share one line, else under, at any size. The medication menu's label stands above its menu at every size.

**Why.** The value is the fact the row is for, short and bounded: given its width first, any break falls in the title, and there only between words. Below the accessibility sizes the other rows hold their words on a 320-pt screen, so a branch on the text size changes nothing where nothing is broken, and it cannot flip under the finger while a slider's figure grows (9,9 → 10,0 kg). The iCloud Sync title misses one line beside its value at Large on 320 pt in ru and es; its value changes only with the account, so the row does what the system's value cell beside it does. The medication menu's value is a name of any length, picked right there: beside, a one-word name breaks from xxLarge on 320 pt, and a fit would move the label under the user's pick. Not taken: one fit for every row (the sliders would need their widest figure measured, and the rows that hold would stack from xLarge on 320 pt, where today their title wraps between words); shorter titles («iCloud» alone holds at Large, not as the text grows); a title that shrinks (`minimumScaleFactor` sets the user's chosen text smaller in the one row that lacks room); for the menu, the label whole beside it and the name wrapping (a name whose one word is wider than the room still breaks inside itself).

## 2026-11-05 — In a wide window the splash puts the figure and the words side by side

Where the words' place at 82 % of the height would lie on the art's figure (a phone or a full iPad in landscape, iPad Split View 2/3), the figure and the words stand side by side, centred as one group in the safe area, and the art's sides inside the window fade into the launch colour. Every other window keeps the splash as it was. The art is not mirrored in a right-to-left language; the group is.

**Why.** It is the one layout with the art as it is that gives the words a place of their own in every window, and on a phone it shows the whole figure, which the landscape crop cut at the top and the bottom. The words keep their type, size and lockup, and the fade leaves no line where the art meets the field. Not taken: the art moved up with the words under the figure (at the fill scale the figure, its shadow and the words are taller than the safe height on every phone and on the full iPads); the words beside the figure at the fill scale (on an iPhone 17 in landscape the safe area leaves 135–140 pt beside it, for a 220–262 pt lockup); a plate behind the words where they are (a panel over the baby's face, and the words still on the subject); a landscape crop of the art (a new brand image, and not needed). The figure's box is a constant measured on the art, not derived from it, so a new `BBSplashBg` needs it measured again.

## 2026-11-05 — One brand gradient for both modes, with white words at full strength; the splash words are deep violet

`BBGradientStart` #5D4893 and `BBGradientEnd` #7B68B6 hold one value for light and dark, in the app and the widget. Every word and glyph on the gradient, on the widget and the paywall hero, is white at full strength. `BBSplashText` moves from cream #F7F1E4 to #4A357E in both modes, and the tagline drops its 0.85. The Export screen's unselected range circle and unchecked category square are the secondary text colour at full strength.

**Why the gradient.** White read 2.64:1 at the light gradient's lighter end and 3.05 at the dark one's, whose pair was lighter than light's, and the widget's smaller words stood at 0.7–0.9 white on top of that: 16 of its words and glyphs failed in dark and all but one in light. The new pair is one step deeper in the same hue, and white reads 4.67 at its lightest point, so every point of the plate passes, not only the points where today's words sit: a longer word, another locale or a new state cannot land on a failing corner. One pair serves both modes because it is dimmer than the old dark plate, so the widget is quieter on a night home screen, and its words keep one ink. The hierarchy stays with size and weight, which differ in every pair. Not taken: the old lavender in dark with near-black words (the widget would be brighter in dark than in light, and the ink of one plate would flip by mode on the widget and the hero); a pale plate in light with dark words (the widget's light face would stop being the brand's violet).

**Why the splash ink.** The splash art is the same in both modes, and cream over its lavender field and white clouds read 1.0–1.2 under the tagline, which is live text and needs 4.5. #4A357E is the lightest ink in the brand hue that reads 4.6 on every pixel under the tagline on every portrait screen (4.61 at worst, en on a 320-pt phone). The wordmark is a logotype and needs no ratio, but it takes the same ink so the lockup stays one piece. Not taken: a cream wordmark over a violet tagline (one lockup in two inks); everything kept cream as a brand moment (the tagline would stay unreadable on purpose). In landscape the cropped art puts the words on its figure; that is a layout question, not an ink.

**Why the marks.** At 0.3 and 0.4 the Export marks read 1.48–2.10, under the 3:1 a mark needs, and the row's words name the category or the range, not whether it is in the export, so the mark is the only sign of the state. At full strength they read 5.62 (6.11 in dark), as the visit sheet's and the plan picker's already did. Not taken: the secondary colour at 0.70, the least alpha at 3:1, which would be a second grey for marks and renders a few hundredths under 3 live.

## 2026-11-05 — Secondary text is #6B647C in light; the week chart states each day's value instead of axis numbers

`BBTextSecondary` in light moves from #746D85 to #6B647C, in the app, the widget and both PDFs; dark #A29BB5 is unchanged. The week chart (Feeding, Sleep, Diapers) puts a value over every bar up to today, «0» included, today's in the text colour and the others in the secondary one, and drops its leading axis numbers; the grid lines stay. A selected tile's or a pill's primary wash is laid over the surface. Onboarding's two primary blobs go to 0.08.

**Why.** #746D85 read 4.48:1 on the background and 4.05–4.36 on the washes it sits on in twelve places (stat cards, the timer cards, the filter picker, the start tiles), under the 4.5 that 11–14 pt text needs. #6B647C reads 5.12 on the background, 5.62 on the surface and at least 4.62 on every one of those washes. It is a step darker in the same hue, so primary over secondary still reads as two levels (14.28 against 5.62 on the surface). Not taken: the words on washes in the primary text colour (a stat card's value, unit and title would become one ink, and a picker's unselected words as loud as a heading); lighter washes (the bare background was already under 4.5). The chart's axis numbers were secondary text and only the tallest bar had a value, so a parent read every other day off the grid; a value over each bar says it, and VoiceOver still reads each bar's day and value once, since the labels are hidden from it. A selected wash over the background left `BBPrimary` words at 4.38 (3.61 over an onboarding blob); over the surface they read 4.78, and the 1.5 pt edge still marks the choice. The blobs at 0.12–0.16 took the onboarding hints under 4.5 at their centre.

**Reds.** Red stays on deletes and on marks. Remove photo takes the full system red (at 0.8 it read 2.76:1); the delete-history button loses its red wash, which took its red words from 3.25 to 3.01; the purchase error is not a delete, so its words are the text colour beside a red glyph; the stat and progress cards lose their over-limit red state, which no caller set and which a count above its reference must never show (2026-09-05).

## 2026-11-04 — A growth verdict's tier is a dot, never the colour of its words

On the Growth screen and Home's growth card every verdict word and figure is in the text colour: the gain card's figure and band word, the newborn card's figure, the Nutrition rows' values and Home's gain value. The tier tint moves to a mark beside them: a dot before the value, `BBSuccess` for within, `BBAccent` for below, none for above. «Not enough data» and «first weeks» stay in the secondary text colour, without a dot. The newborn card keeps its green tick and the percentile card its tinted ring, the same rule.

**Why.** In light the tints are under every floor as ink: `BBSuccess` 1.98 and `BBAccent` 1.84 on the surface, where a figure needs 3 and a 13–14 pt word 4.5. The text colour reads 14.28 in light and 14.05 in dark. A mark beside words that say the verdict needs no ratio of its own, and the verdict stays in words, so no colour carries it. It is the rule the percentile card took the same day; a neutral figure there and a green one two cards below would read as two designs. Not taken: darker ink tokens of the same hues (#357D5E, #94654E reach 4.5, but they are a forest green and a brown the palette does not have, the verdict word would become the loudest line on the card, and «below» in brown reads close to a warning); the text colour with no mark (the gain card has no ring or tick to carry the tier).

**How.** `BBTierValue` draws the dot inside the value's own run of text, so it stays on the first line when the value wraps, sits beside the first word under a trailing alignment, and a word joiner keeps it from ending a line alone. It scales with the value's text style. VoiceOver reads the value's words, not the dot. At Large the dot adds about 12 pt beside a 13 pt value, which costs a status line in 5 of 108 measured row × width × language cases (none on 320).

## 2026-11-04 — The weekly card's × leaves a line with an undo; one legend says what the arrows compare

× still hides the weekly card until next Monday. For the rest of that Dashboard visit the card's surface stays in its place with one line, «The weekly summary is hidden until next Monday.», and «Undo», which brings the card back. The line has no timer and is not stored; another tab, a pushed screen or the app in the background ends it. Under the rows, when an arrow shows, one caption says the arrows show the change from the week before. VoiceOver skips it, since each row already speaks its comparison in words.

**Why.** The card used to fade out with nothing said, so a parent did not learn where it went or when it comes back, and a mistaken tap could not be taken back. A confirmation before hiding would cost a step every week for an act an undo already covers; a toast with an undo leaves on a timer, which a slow reader or VoiceOver can miss (WCAG 2.2.1), and the app has no toasts. The line stays on the card's surface because on the bare background the secondary text is 4.48:1, under AA. The legend exists because no word fits beside an arrow at Large on a 320-pt phone (the shortest, "↓ 25 min vs the week before", takes 168.6 pt with 44 pt left), so the comparison is said once for all rows.

## 2026-11-04 — The Growth percentile card states the percentile; the band label goes

The WHO percentile card's figure is the percentile itself, «61», or «> 97» / «< 3» past the chart's edge, in the text colour under «Weight Percentile», as the report prints it. The band label («50–85») is gone. The ring keeps the tier tint as a picture of where the reading sits, without a number, and VoiceOver skips it: the figure is read once, with its caption.

**Why.** The card set the coarse fact big (the band, 28 pt) and the precise one small (the ring's number, 16 pt), so a first-time reader could not tell which number was the percentile; the report's plain «61» was clear. Both were drawn in the tier tint, too faint on the light surface: the label missed 3:1 in the middle and edge tints (1.98 and 1.84), and the ring's number missed 4.5:1 in all three (3.63 at most, in the alert tint). In the text colour the figure has 14.28:1. The ring needs no 3:1 of its own because the figure beside it states what it shows. It is also the report's rule (2026-11-02 below): a percentile is a position on the chart, and a band word turns it into a judgement. Not taken: keeping the label (the confusion and the contrast stay); words in the big line, «61-й перцентиль» (229.7 pt, so it wraps beside the ring on a 320-pt phone); the number in both places (one figure twice, 100 pt apart).

## 2026-11-04 — The weekly card's rows take one shape together, by fit

The weekly card's three value rows stand on one line each, the delta at the row's end, while all of them fit there at full size. Otherwise all three stack with the delta under the value, as they already did at the accessibility sizes. The text no longer shrinks.

**Why.** On one line with a 0.85 shrink floor, the sleep row did not fit a 320-pt phone at Large: 23.8 to 57.7 pt short, so it shrank past the floor and was cut («14 h 2…»). The deltas read down as one column; a fit per row would set one delta at the row's end and the next under its value. The fit is measured live, so no width table goes stale: at Large the rows stack on 320 pt in en, ru and es, and take one line in en and es from 375 pt and in ru from 402 (on 375 while the sleep delta is under an hour). Where the rows fitted before, the card is the same to the pixel; where they stack, it is about 35 pt taller. Not taken: the delta under the value on every phone (a line more per row where one fits); shorter labels or units (words stay whole, and the days line already says what the rows average over).

## 2026-11-04 — A sheet bar's confirm shows ▶ while the sheet starts a timer

With Start Timer on, the New Feeding sheet's bar confirm shows `play.fill` in Save's style, and VoiceOver names it «Start Feeding», the bottom button's word. With the toggle off it is ✓ «Save» again. Both buttons follow the toggle in the same frame. It is the app's one sheet that starts a timer.

**Why.** One act should carry one sign. With the timer on the tap saves a feed that has only begun, so a ✓ said "done" in the bar while the bottom button said «Start Feeding» with ▶, and VoiceOver read «Save» for both acts. Not taken: hiding the bar's confirm while the timer is on, because every entry sheet confirms in both places and the bar would lose a button under a toggle; and a ✓ named «Start Feeding», because the sighted parent would still see two signs for one act.

## 2026-11-04 — The weekly gain line without a number says what is missing, and asks for a weighing only where one helps

When no weighing pair ends in the week, the gain line has four cases, judged on every weighing logged up to now, not only up to the week's end, and taken in this order. A pair whose later weighing is after the week: «This week's weighing will show the gain here next Monday», with no button. A pair that ended before the week: «Weigh your baby, and the gain will show here next week», with «Add a weighing». Weighings with no two at least 3 days apart: «One more weighing, at least 3 days after the first, …», with the button. No weighing at all: «Two weighings at least 3 days apart …», with the button. The newborn window still comes first. A pair that ends after the week but inside the newborn window (the window closed this week, the weighing came before it did) takes the older pair's line and button: next Monday's card withholds that pair as well, so «next Monday» would be a promise it cannot keep, and the weighing that ends the window is the next step.

**Why.** One line for all four asked every parent to weigh, including one who had weighed that week; a weighing then changes nothing until Monday, so the button sent them to repeat it. «Weigh, and the gain shows next week» is true only where an earlier weighing exists to pair with, so it keeps that case alone. With one weighing, the next one helps only 3 days or more after it, so the line says «after the first»: a parent who weighed yesterday learns that a weighing today gives nothing. Judging up to the week's end would miss the weighing made this week, which is the one the parent remembers.

## 2026-11-04 — The weekly card's days line shows on every week, a full one too

The weekly card's rows («Feeds a day», «Sleep a day») are averages over the days with entries. The line under them names that basis on every week: «Averages over the days with entries: 7 of 7» on a full week, «5 of 7» with gaps. It used to show only when a day was missing.

**Why.** A label with «average» in it does not fit beside the row's delta on a 320-pt phone: measured in en, ru and es, 11 of the 12 rows are over their room. Abbreviations would break the rule that words are whole. A caption under the rows wraps, so it fits every width and every text size. Hidden on a full week, it left the rows reading «a day» with nothing to say what they average over, and a full week is the common case. The pediatrician report keeps showing its days line only when a day of its period is missing: its words are the same, but when it shows was not changed.

## 2026-11-04 — Home's quick actions stand four in a row while their words fit; the Feeding quick caption keeps 4 pt a side; Home's sleep card reads hours

**Home's quick actions follow the fit.** Two by two on every phone (the entry below) moved everything under the card 94.7 pt down on the default Home of every phone to save a 320-pt one. That is the trade turned down for the Diaper, profile and Feeding rows, and Home is the screen every parent opens. No padding or shorter word reaches 320 pt: a quarter of the card less the spare is 56 pt, ru «Кормление» is 67.1 and «Подгузники» 71.1, and they are the names of the screens the tiles open. So the row stands four in a row while every action's word fits a quarter of the card as drawn, else two by two, and one column at accessibility sizes. The check is live, in the app's language, at the text size and with Bold Text, so there is no width table to go stale and no measuring error: at Large that is four on 375 pt (ru «Подгузники» 6.7 pt to spare, 2.8 with Bold Text) and 402 pt; on 320 pt ru goes two by two, and en and es stay four, because their widest tile is its 60-pt icon plate, which fits the 64-pt quarter. It is the one equal-column row with two shapes at one size; every other row keeps one count per size, because its words would set some phones' default screens in two shapes for the price of none.

**The Feeding quick caption keeps 4 pt a side.** With no padding on the tile (the entry of the same day below), a caption on one line ran onto the border: es «Agregar manualmente» 0.0 and 1.0 pt from it on 402 pt, ru «Добавить вручную» 1.7 and 2.7 on 375. 8 pt would break es «manualmente» on 320 pt with Bold Text; 4 holds it. The price: es on 402 pt and ru on 375 pt go back to two caption lines, as before the tile lost its padding.

**Home's sleep card reads hours.** It showed «101:02» where the Sleep screen it opens shows «01:41:02»: one fact in two formats a tap apart. The digits are wider («01:41:02» 98.0 pt at 22 pt against 77.4), so past an hour the card stacks on en 375 pt and es 402 pt, where before it stacked past 100 minutes. Feeding keeps minutes past 59 on both screens.

## 2026-11-04 — Sheet bars carry glyphs, not words; a sheet title fits 166 pt with a 13-pt floor; a medication's name heads its dose sheet

**Glyphs.** At Large on a 320-pt phone (an iPhone SE with Display Zoom) the words Cancel and Save left a title 49 pt in ru, 67.5 in es and 108.1 in en, so every ru sheet title was cut, and no shorter title reaches that: the shortest ru one, «Вопрос», is 61.6 pt. × and ✓ leave 174 pt in every language, and every title is whole at 17 pt except ru «Редактировать профиль» (202 pt), which shrinks to about 14 pt. Save stays a word at the bottom of the sheets that have that button; on the question sheet, the visit sheet and the visit detail's edit mode the ✓ is the only Save. Each glyph speaks the app's word, set explicitly, because a glyph's or a role's default name follows the device's language, which the parent may not use in the app.

**Budget and floor.** A sheet title is at most 166 pt at 17 pt semibold: whole at Large on a 320-pt phone with 8 pt to spare. Past it the title shrinks to 13/17 of its size, 13 pt at Large, the sheets' caption size, instead of to 0.6 (10.2 pt), which read smaller than the captions under it.

**The dose sheet.** Its title is the medication's name, the parent's own text, which no budget holds: «Нурофен для детей 100 мг/5 мл» is 262.6 pt, 11.3 pt in the bar on a 320-pt phone, and past the floor its end would be cut, often where two medications' names differ. So it heads the content at every size and wraps, and that bar shows no title.

Not taken: shorter words (about 15 new titles, and 320 pt still cut in ru); the title in the content on every sheet (every sheet's content 45 pt lower, and the bar loses the title the platform keeps there).

## 2026-11-04 — Above Large a sheet's title moves into its content, a date picker's label sits above it at every size, and two notes that wrap keep their wrapped alignment at Large

**Sheet titles.** The bar never grows, so its title keeps its Large size while Cancel and Save grow with the text. From xLarge four ru titles were cut on a 375-pt phone («Новое кормление», «Новое измерение», «Приём у педиатра» and the profile title), and at xxxLarge on a 402-pt phone four shrank to 10–11 pt, smaller than the sheet's captions. So above Large the title is the content's first line at the sheet's text size, as it already was at accessibility sizes. The diaper norm editor, with Cancel alone in its bar, follows: its system title grows with the text, but at AX2 on a 320-pt screen it reaches the screen's edge, and with it every sheet keeps its title in one place at each size. Its first heading takes the header trait there, so VoiceOver hears one heading per sheet at every size. At Large the bars stay as they were.

**Date picker labels.** Beside the date and time buttons the label broke inside its word («Врем / я» at xxxLarge on a 402-pt phone), and at Large on a 320-pt screen ru «Время», «Начало», «Конец» and en «Time» had no room beside the widest date. The label sits above its picker at every size, as the sheets' other captions do; each date row is one line taller. Not a fit with `ViewThatFits`: a row whose shape follows the date would jump while the parent picks one.

**Wrapped alignment.** The ru stool warning and the ru profile photo hint wrap at Large on a 320-pt screen, so the warning's triangle sits on its first line and the hint is centred at every size, Large included. The price: with a warning colour picked, the warning and the fields below sit a pixel lower at Large.

## 2026-11-04 — Home's quick actions stand two by two below the accessibility sizes

Superseded the same day: the row now follows the fit (see «Home's quick actions stand four in a row while their words fit» above).

Four in a row give each word a quarter of the quick-actions card: 64 pt on a 320-pt screen. ru «Подгузники» is 71.1 pt at Large, so it broke in the middle on every 320-pt screen, from Medium up. On 375 pt it keeps 6.7 pt, under the 8-pt spare (2.8 with Bold Text). No padding saves it: without the card's padding a quarter is 72 pt, and Bold Text still breaks the word. So the row takes two columns at every size below the accessibility sizes, one shape on every phone, and one column at accessibility sizes, where half a card keeps 5.9 pt and Bold Text breaks the word. Three would hold at Large, but they would set the four actions 3 + 1, one alone under the first; two by two keeps them in one block. The price: the default Home's quick-actions card is two rows tall on every phone.

## 2026-11-04 — A row whose fit changes with the width or the clock takes its shape from the fit; other rows keep one shape per size

**A row whose fit depends on the width or the clock follows the fit.** The Feeding timer's side pills and the Feeding and Sleep timer cards' header (label and title beside the timer) stand in a row while it fits and stack when it does not, through `ViewThatFits`. The objection to `ViewThatFits` for tile rows was that it compares a row's whole width, not its narrowest column. Here the row's whole width is the right measure, because these rows have no columns. A count per text size would have to assume the widest content. In es the three pills are wider than the card on a 320-pt screen from Medium up (264 pt in 240 at Large), so they would stack on every phone at every size from there. The timer's width follows the elapsed time, not only the text size: hours after an hour of sleep, three-digit minutes after 100 minutes of feeding. So the Sleep card would stack at every size on every phone. Beside those digits on a 320-pt screen the title's column broke «Дневной» at Large, and at AX2 it broke even at 402 pt. The header draws both shapes from one clock, so the fit is checked on the digits that are shown. Home's running-timer card takes the same fit: beside three-digit minutes «Кормление» broke at Large on a 320-pt screen, and there its title and subtitle do not fit one line beside even two-digit minutes, so the card stacks at any time. The pills and the timer rows stack at accessibility sizes on any width, as the Feeding card did before: there the fit would set a short title beside its timer and a long one above it, and at the largest text the running cards keep one shape. Equal-column rows keep one shape per size and their counts in `BBTileColumns`, all but Home's quick actions, which follow their words' fit (the entry above). So does a content-sized row whose words are fixed and hold at 320 pt at every size below the accessibility sizes, because no wider window changes the answer: the Diaper screen's Today row (title and norm chip, 56.8 pt to spare at xxxLarge, 19.5 pt short at AX2) stacks at accessibility sizes by the text size, as `BBEventRow` does.

**The Feeding quick tile has no side padding; the breast-side chip sets its glyph 4 pt from its word.** Both rows broke at Large on a 320-pt screen: «Сцеженное» 75.1 pt in 69.3, and «Izquierdo» with Bold Text 67.6 in 64.3. Taken literally, the rule would set the default Feeding screen's three tiles, and the default sheet's three chips, 2 + 1 on every phone. Without the padding, three tiles hold at Large with 10.2 pt to spare (5.4 with Bold Text); with the 4-pt gap, three chips hold with 5.0 (0.7). Both are measured in both weights, so they keep their count under the spare, as the stool row does. The price at 402 pt: «Добавить вручную» and «Agregar manualmente» now set on one line instead of two, and the chip's glyph and word sit 4 pt closer. The caption has since taken 4 pt a side of its own (the entry above), and es sets on two lines there again.

## 2026-11-03 — A word set at a fixed size grows with the text size, and a tile row gives up columns for its widest word

**The word scales from the size it had.** `Typography.scaled(<size>, relativeTo: .body)`, with the same weight and design. Below the accessibility sizes the factor is the one the body text gets, so at Large every screen stays as it was.

**Why grow.** At AX2 the tile, stool and stat-card words stayed at 10–13 pt beside 31 pt body text: the smallest text on screen, for the people who asked for the largest. They also carry meaning. A tile's word is its name. A stool colour's word is the cue that does not depend on seeing the colour, next to the warning colours. A stat card's title and unit say what the number is. Colour samples, icon plates and decoration keep their size: the sample is the information, and a plate is not read.

**Columns by the widest word, at 320 pt, at every text size, with 8 pt to spare.** 320 pt is Display Zoom on the smaller phones and iPad Slide Over. Display Zoom is often turned on together with large text, and a word that never breaks has no width exception, so the narrowest width sets the count; the first version checked 375 pt and left 320 pt uncovered. A scaled word grows from xLarge on, not only at accessibility sizes, so the rule is checked at xLarge, xxLarge and xxxLarge with the row's count there and at AX2, and a row gives up columns from the first size where its widest word misses. The spare keeps a measuring error, a later word or Bold Text from landing a break. A row that keeps its columns (Diaper type and Sleep location up to xxxLarge, Sleep type at every size) does so because its widest word fits, not by exemption.

**One shape per text size, at every width,** for a row of equal columns (a row whose fit changes with the width or the clock follows the fit, 2026-11-04, and so do Home's quick actions, measured by a layout of their own, 2026-11-04). Not a count that follows the width: `ViewThatFits` compares a row's whole width, not its narrowest column, so it would need a measuring layout of its own, and one sheet would take two shapes at one text size. Each row states its counts once, in `BBTileColumns`.

**The stool row keeps four columns at Large, under the spare.** «Коричневый» fits a quarter of 320 pt by 3.6 pt, and by 0.2 with Bold Text, both measured. The spare covers an unmeasured word or weight, and here both are measured; the colour names are measured again whenever they change in any locale. Three columns would set the default Diaper sheet's seven swatches 3 + 3 + 1 on every phone. From xLarge four break, and the row takes three. The profile edit sheet's feeding row keeps three at Medium and Large the same way: «Смешанное» fits a third of the sheet at 320 pt by 7.9 and 4.5 pt (4.5 and 0.9 with Bold Text), the same word at the same size as before the words grew, and from xLarge it breaks and the row takes two.

**The Diaper quick tile takes 8 pt of side padding, not 16.** With 16 the row broke at Large on 320 pt: «Грязный» is 58.5 pt in 53.3. Taken literally, the rule would then set two columns from Large, and the default Diaper screen's three tiles would become 2 + 1 on every phone. With 8 the three hold at Large with 10.8 pt to spare. The padding sits inside the tile's fill and the word is centred, so Large on wider screens draws as before.

## 2026-11-03 — Every clock time takes the device's 12/24-hour cycle, in the app's language

**One locale for formatted times and pickers.** `Date.appTimeOfDay` formats with the environment locale the root gives every `DatePicker`: the app language's region, with the device's hour cycle on top. Formatted with the pinned region instead, a dose sheet on a 24-hour phone in English or Spanish showed its picker at 09:43 and the last dose in its status line at "3:43 AM": two clocks side by side. Medication times are compared at night, so two clocks on one sheet invite a misread.

**Everywhere a time is printed for a person:** rows and status lines, the Live Activity's start time, the medication reminder's body, the widget's formatting pin, and the export PDF. The export is the parent's own record, shared from the screen they read it on, so it takes the same clock, on the screen's own hour-and-minute skeleton: a date formatter's short time style keeps Russian at 14:30 on a 12-hour phone. The CSV keeps `HH:mm` in `en_US_POSIX`: its columns are for machines, not for reading.

## 2026-11-03 — The report lists medications given, and nothing about whether they were on time

**Name and dose as written, the dose count, the first and last day.** The doctor asks what was given and how often. No interval, no maximum and no mark on a dose given inside the interval: in a document for the doctor such a mark would be a verdict on the parent.

**Older events by their typed name, beside the medicines, never merged into them.** A typed "Paracetamol" and a medicine called Paracetamol may not be the same thing, and merging by guesswork would print a count nobody logged. Names match trimmed and case-insensitive; events with no name share one line.

**A changed dose is stated per dose text.** When a line's doses carry more than one text, each text gets its own count and days, in order of first use: one caption each on the screen, one row each in the PDF with the name repeated. The latest text beside the whole count would turn 10 × 2.5 ml and 3 × 5 ml into 13 × 5 ml, and the change of dose is the fact the doctor most needs. Doses logged without a text, beside texted ones, are named as such rather than left blank.

**A dose is an entry for the new-period card.** The card says new entries will show there, so a dose given after a same-day visit keeps the card away and shows that day, on the screen and in a PDF shared that day.

**The table moves to the next page whole when it fits on one**, as the questions do. A row left alone under a repeated head reads as an afterthought to a list that is read as one piece. A longer table breaks between rows with its head repeated.

**No section when nothing was given.** The absence of medicine is not a missing record, so there is no "none" line, and a report without medicines prints the same pages as before.

## 2026-11-03 — Home shows medications for a day after their last dose, in one plain card

**While a course runs and its last dose is under a day old.** That covers the night and the day after a fever without a course nobody ended staying on Home for weeks. A course with no dose has nothing to state yet.

**A plain card, not the running timer's tinted one, and one target.** A timer says something is running; this card states a standing fact, and it looks the same inside the interval and after it, so nothing on Home counts down or changes colour when a dose would be allowed. One medication opens its detail, two or more the list, so the card never asks which line was meant.

## 2026-11-03 — A medication reminder is one local notification per medication, switched on per device

**Per device, off by default, never synced.** A local notification is a fact of one phone. A synced switch would ring the partner's phone at night unasked, counting from doses that phone may not have received yet. Each medication's own switch is its off; there is no app-wide one.

**One request, at the screen's «not before», only while it is ahead.** The time includes the 24-hour maximum, so the notification never comes at a moment the screen still says to wait. A time already passed wants nothing: the screen says the interval is over. An ended course has none.

**The body names the dose it counts from, and its day word is counted against the moment it fires.** Nothing pushes between phones, so a phone that has not synced a later dose counts from the one it has; naming that dose keeps the text true. Counted at scheduling time, a 22:00 dose read at 04:00 would say "today".

**It comes at night, plainly.** The parent turned it on for the night dose, so it ignores the quiet hours the app's own nudges keep. The default sound, no badge and the plain interruption level: a fact to read, not one that breaks through a Focus.

**Reconciled after every store save, not called from each surface.** Doses are logged, moved and deleted from the detail, the dose sheet, Events and its form, and a delete-all; a pass on `ModelContext.didSave` covers all of them and any surface added later. The pass removes any `bb.med.*` request the plan does not want, which also takes down one for a medication deleted on another device.

**A time-interval trigger.** The interval is elapsed time; a calendar trigger would fire an hour off on the night the clocks change.

## 2026-11-03 — The dose confirmation is a system alert that never blocks, and asks only about a time the parent set

**A system alert, with Save and no "anyway".** The system scales it at large text, reads it to VoiceOver and colours nothing, so it cannot turn into a red warning. Cancel has the cancel role because it keeps things as they were (iOS 26 draws both buttons alike, so the role carries the meaning); Save has no role, since keeping a dose the parent gave is neither destructive nor wrong. The app states the time since a dose and never says whether to give one.

**One alert per save, naming the limit that ends later once the dose is saved.** Its time is then the «not before» the medication's screen shows after Save; the interval variant cannot explain a time the maximum set. On a tie, the interval. A dose that brings the 24-hour count to the maximum without passing it breaks the interval only, so it gets the interval variant with the time the maximum sets. A dose put between two logged doses names the earlier one "a logged dose", not "the last dose": the last dose is the newest, and the screen shows a later one.

**The «not before» is the time after Save, never earlier than before it.** The alert asks before the dose is saved, and Save is the answer it waits for. A time from before this dose is earlier than the one the screen shows after Save, so a parent who saves and follows the alert would give the next dose early: last dose 08:00, this one 10:00, every 6 hours, the old time said 14:00 where the screen then says 16:00.

**No alert for an edited dose saved at its logged time, or for an ended course.** An edit that changes only the dose text or the note would otherwise ask about a time the parent did not touch, which reads as a verdict on the edit. An ended course shows no next time, so the alert would name one for a course that is over. A dose moved to a new time asks like a new one.

**A «not before» that has passed is left out of the alert.** For a dose logged after the fact the time after Save can lie in the past. Read as current advice, «next dose not before 2:00 PM» at 5 PM would say a dose is fine; the alert then states the dose it is close to and stops.

**The alert's Save stores exactly what it asked about, or nothing.** A medication can end or go on another device while the alert is up; saving whatever the menu then holds would file a dose nobody gave under another medication, unchecked.

**A medication's name and dose stay one paragraph.** The fields wrap at large text, so Return would start a new line; the copies travel into every row, the alert's first line and the export, so Return ends editing instead.

## 2026-11-03 — On Events a dose is free, outside the cap, and titled by its medicine

> **Partly superseded 2026-11-20** (*Creating an event is free*): the second
> paragraph's padlocks are gone — every tile creates free. The dose routing it
> describes stands.

**Doses have twenty rows of their own on Events, and keep the 15-day window.** In the shared twenty, four a day would fill the list in five days and push every bath and walk off it. Uncapped like a visit, a year of daily drops on a subscriber's list would draw hundreds of rows in one stack. The medication's own screen lists every dose, so Events shows the latest. The window stays because it is the rule for every history list. Each half decides its own locked footer: a free account's footer under old doses sells rows a subscriber does see. Older and free-text medication events are not doses and count in the shared twenty as before.

**The Medication tile logs a dose free while a medication runs.** Creating events stays Premium, so the toolbar plus and the Bath, Walk and Mood tiles keep their padlock on a free account. The Medication tile opens the dose sheet instead, with no padlock. With no running medication it stays the one-tap entry behind the gate: a nameless dose cannot be linked, so it would time no interval.

**With two or more running medications nothing is preselected,** in the dose sheet and in the Add Event form, and Save waits for the choice. A wrong preselection would file the dose under another medication and time the wrong interval.

**A medication row reads the name and dose copied onto the event,** never the medicine's current name, so a rename leaves the record as it was given. The events CSV carries the same two fields as columns.

**`BBEventRow` shows its text verbatim.** Its callers pass text already localized; looking a typed note or a medication name up as a copy key could translate it.

## 2026-11-03 — The medication screens are free, state facts, and preset nothing

**Free, with no padlock anywhere in the feature.** Adding, ending and deleting a medication, and logging, editing and deleting a dose, never meet a gate. The night dose of a feverish baby is the moment the app is for, and a paywall in front of it would charge for safety. The dose list still keeps the app's 15-day history window with its usual footer: that window is the rule for every history list, and the status reads every dose whatever the list shows.

**The footer under the dose list sends no lock event.** Medicines send no analytics; a `history_lock_shown` from that list would say the baby had a medicine.

**Nothing is preset.** No interval chip is selected, no placeholder holds a number or a drug name, and Save stays off until a name and an interval are set. At night a preset reads as a prescription and a sample value as a suggestion.

**The interval is above zero and at most 48 hours** (15-minute steps on the Other wheels). Zero is not an interval: every dose would be on time and the status line would mean nothing. 48 hours is the wheels' last value; the model had allowed half an hour to a week before any screen used it.

**The look never changes with the state.** "Next dose not before" and "the interval has passed" share one style; only the words change, with no tick, colour or animation. A visual that completes reads as an instruction to give.

**An age counts days from 48 hours** ("3 days ago"), because "73 h ago" leaves the arithmetic to the parent.

**No rating prompt after a dose**, from any path: the dose sheet is a plain sheet and never calls `entrySaved`. A dose is given to a sick baby (2026-11-01).

**A dose is the first event that can be edited**, and only its time, dose text and note. The copied name stays as logged, so the record keeps what was given. Other event types stay without an edit path.

**An ended course takes no new dose but keeps its doses editable**, and can be resumed as the same medication: one name, one dose list, one report row instead of duplicates.

**No count line before the first dose.** "Last 24 hours: 0 doses of the 4 you set" says nothing that "No doses logged yet" does not, and a figure next to the maximum before any dose reads as a target.

**The dose list reads a query of events, not `medicine.doses`.** A dose linked or deleted on the event's side does not reliably reach SwiftUI observers of the relationship. A swiped-away row then stays on screen, and tapping it opens a deleted dose, which traps. A `@Query` refreshes on every change to the store, synced ones included. For the same reason a model is deleted only after the screen or sheet that holds it has gone.

## 2026-11-03 — A medicine is its own model; a dose stays a medication event that copies the name and links to it

`Medicine` holds the name, the minimum interval, an optional dose text, note and 24-hour maximum, and the course end. A dose is a `.medication` `CustomEvent` linked to its medicine, carrying the name and dose text as they were when it was logged. Deleting a medicine nullifies the link and keeps every dose.

**Why a model and not fields on each event.** The interval, the course end and, later, the reminder switch belong to the medicine, not to a dose. A list of medicines built from typed names would split «Paracetamol» from «paracetamol » on the first typo, and it would have no place to say a course is over.

**Why doses stay medication events, and not a dose model.** One record kind for every reader: Events, the export and a device on an older version list a dose as the medication event it already is. A dose model would be missing from all of them, and the Events form and the medicine screen would write two different records for the same act. The persisted-enum trap of 2026-11-01 does not apply: `.medication` is an existing case, and the link is a new optional attribute, which an older build ignores.

**Why the name and dose are copied.** A dose is a record of what was given. A later rename, or a deleted medicine, must not rewrite it. These are the fields the Events form has always written, so an older version stores them too. Until 1.3.0, though, no screen and no export shows them: the Events rows and the CSV start reading them with the medicines screens.

**The rules** (`MedicineSchedule`):
- **Elapsed time, never calendar arithmetic.** «Every 6 h» after 01:00 on the night the clocks go back is 06:00 of real time, which is what the leaflet means.
- **A dose later than now is ignored at the read**, as a future weighing is (2026-09-05): a skewed clock on another phone would otherwise hold every later dose back from a time that never came.
- **Too close counts in both directions.** A dose back-dated to 14:00 when 16:00 is logged sits inside the 16:00 dose's interval just as much. Exactly the interval apart is on time.
- **Only linked `.medication` events count.** A free-text event that happens to carry the same name is not matched: guessing would make the confirmation fire, or stay silent, on a coincidence of spelling.
- **The confirmation names a true time.** A close later dose is named first. Only without one is the latest earlier dose named, with the end of its interval. A dose put between two logged ones has no free time between them, so the earlier dose's end would name a time inside the later dose's interval.
- **One confirmation per save names the limit that sets the screen's «not before».** That is the maximum only when it holds the next dose back past the interval's end. A tie names the interval. A dose put before a logged one is measured the same way (2026-11-12): the interval then ends after the latest dose, and a maximum that ends later still is the one the parent must hear, since the after-variant names no maximum and no time and let a dose over the maximum be saved unannounced.
- **24 hours means any window `[s, s + 24 h)` that holds the dose**, not only the 24 hours before it, because a back-dated dose can overfill a window that ends after it.
- **The next allowed time includes the maximum.** Once the last `max` doses fall within 24 hours, the next waits until the oldest of them is a day old. Otherwise «allowed now» could show while logging a dose raised the confirmation.

**Rejected:** matching older medication events to a medicine by name, for the coincidence of spelling above. Parsing the dose text into a number is rejected too: the app counts time and never reads a dose as an amount.

**Analytics:** a medicine sends no event and no name, as with visits (2026-11-01). A dose stays in the daily activity count's `event` figure, like every medication event before it. The count carries no type and no name.

## 2026-11-03 — Code comments give their reason in product words, with no tracker ids

- **No decision numbers, bug ids, requirement labels, task names or workflow paths in Swift comments.** They resolve only in notes that live outside this repository, so a clone reads a bare number or label in brackets and cannot follow it. A comment states the reason itself, and cites this file by date when the reason is long («DECISIONS 2026-10-30»). A pointer to a tracked document by its path stays («teamdocs/design/m1-live-activity.md §§ 2–4», «NOTIFICATIONS.md §3»): a clone can open it. The 1.2.0 sweep rewrote about 250 such comments. Where the id was the only content, the rule is now spelled out («the newborn gate», «Monday weeks»).
- **Export is enabled only when a ticked category has records in the range.** A category with no records draws an empty box but stays selected underneath, and its row takes no tap, so «anything selected» left the button on with nothing to write, and a tap ended in «No data». The button also dims when off: the shared primary button does not dim itself, so every caller that disables it sets the opacity. `ExportSelection.exportable` is the one rule for the button and for what the file holds.

## 2026-11-03 — An end before its start reads as 0 min; stored rows are not repaired

- **Add Sleep's End follows Start.** `DatePicker(in: startTime...)` limits what the End picker shows, not the value it is bound to: with Start moved past End, the form showed End equal to Start and saved the earlier end, a negative sleep. Now moving Start past End moves End to it, and `SleepEntry.manual` stores the later of the two, so what is saved is what the form showed.
- **A stored end before its start reads as 0 min.** The guard sits in `SleepEntry.duration` and `FeedingEntry.duration` (Today, History, the Sleep chart, the export, the widget) and in the pure cores, `PeriodSummary` and the report's clipping (the weekly card, the report). The store loaders map rows as they are, because rules belong to the cores. Such rows exist: earlier versions saved them, and a timer stopped on a phone whose clock runs behind the starting phone's still can. The row still counts as an entry, as History lists it.
- **No repair of stored rows.** Rewriting them is a write on users' data that CloudKit syncs to every device, for the same 0 min the read already shows. Rejected for that reason.

## 2026-11-02 — PDFs compose their own pages, print in Helvetica Neue with a named fallback list, and carry no emoji in the body

All of this comes from one engine, `UIMarkupTextPrintFormatter`, and all of it was seen on rendered files read back, not in its documentation.

**We compose the pages.** The engine slices its layout at the page height and ignores `page-break-*` and repeated `thead`: a table row printed half on each page, and page 2 had no head. `PagedPDF` gives every page its own small document and formatter and asks the engine what fits. A row taller than a page is the one thing that still slices.
- Rejected, `WKWebView`'s print path: rows stayed whole, but the head did not repeat, the text layer kept the defect below, every caller would turn async, and the first render took 1.87 s against 0.36 s on the simulator.
- Rejected for now, a Core Text redraw of both layouts: 0.06 s, it keeps the system font and draws real emoji, but it rewrites both layouts and their tests. It is the way to go if the PDF ever needs real emoji.
- The cost is about one layout per page, about 25 ms on the simulator. Cold, before this change against after, medians of 3: a one-page report 0.27 → 0.29 s, two pages 0.33 → 0.52 s, an export of 5 pages 0.41 → 0.50 s, of 630 rows 0.49 → 1.56 s, of 1890 rows 1.02 → 2.16 s, of 3780 rows (about 130 pages) 1.56 → 3.19 s; 7560 rows, a year, 3.40 s after this change, 3.1 to 4.3 s over three runs. Laying the whole document out first and looking for one more row on every page took about 11.7 s at 3780 rows: that is why a long document skips the first and a settled page the second, and why the layout that proved a page fits also draws it.
- Accepted for now: a long export holds the main thread for those seconds, behind the button's spinner. Yielding between pages would keep the screen alive without shortening the render, and add an async path to share. The task waits 100 ms before the render, or the spinner never reaches the screen: a main-queue task can run before the button's new state commits, and the screen then stays still until the share sheet.

**Helvetica Neue, not the system font, in both PDFs and every language.** The system font draws Cyrillic «к» and Latin «ĸ» with one glyph, and the text layer then spells every «к» U+0138. The page looks right, so nobody sees it, but a search for «кг» finds nothing and a copied value pastes as «5,32 ĸг». Restoring the system font would look harmless and bring this back. Every language, because a Russian question in an English report breaks the same way. PDFs only: the app keeps the system font. Ligatures are off for the same reason: «ﬁ» is one character in the text layer, and a search for «fine» misses it.

**A named fallback list.** The engine has no system fallback: a glyph no named family holds prints a boxed «?», so a Chinese, Arabic or Thai name was a row of boxes. The CSS names a family per script, following the system's cascade list. Apple Color Emoji must stay off it: with that family named, the whole text prints boxed. The report's footer, which UIKit draws, takes the same list as a cascade: UIKit's own fallback sends a sign like ❤ to the colour font, and a PDF prints that as a box and a gap.

**No emoji in the PDF body or the report's footer.** The engine can print a colour emoji only as a box, whichever way it is offered (a font, an image), and UIKit drawing the footer line into the same PDF prints one too. `PagedPDF.withoutEmoji` removes them at render only: the store, the screens, the CSV and file names keep what the parent typed.
- A clean line on a doctor's paper beats a box, and this is the one exception to printing questions verbatim. A question of emoji alone leaves the list, and a name of emoji alone leaves no empty line.
- Unicode also tags digits, «#», «*», «©», «®» and «™» as emoji-capable, so that tag alone must never filter: a lost digit in a question about a dose is worse than any box. They stay as text and lose only the request for the emoji form: «1️⃣» prints 1, «❤️» prints ❤.
- A closed list becomes text instead of leaving, because a sentence must not survive with its answer gone: «Iron ❌, Vit D ✅» would print «Iron , Vit D ». ✅→✓, ❌ ❎→✗, ➕→+, ➖→−, ➗→÷, ❓ ❔→?, ❗ ❕→!, and «🔟» prints 10. The list stays closed: any other emoji leaves, and growing it is a new decision.
- An emoji between two words or numbers leaves a space, or «5🍼10 мл» would read 510.

## 2026-11-02 — Dates follow the app language at the root; the typical breastfeed is a median; the Today tile counts days past 48 h

- **One `.environment(\.locale)` at the app root**, from the same `appLanguage` that rebuilds the tree. Every `DatePicker` and every date SwiftUI formats itself then speaks the app language, and sheets inherit it. A ru app on an en_US phone showed «2 Nov 2026» in five pickers. Rejected: a modifier per picker, because the next picker would forget it.
- **The report's breastfeed figure is the median** of finished breastfeeds; an even count takes the mean of the two middle ones. One forgotten 3-hour timer moved a mean by tens of minutes, and the doctor asks about the typical feed (design review, 2026-11-02). The label says «typical», not «average».
- **«N days ago» from 48 h**, floored, with the age plurals. «131 h ago» was a number to work out, not an answer. Under 48 h, hours stay: «30 h ago» still reads at a glance.
- **A weighing does not carry a height unless the parent turns it on.** The required slider saved the last height again with every weighing, a measurement nobody made. The Height and Head cards therefore read the newest entry that HAS the figure, and the first weighing starts from the birth weight.
- **The environment locale keeps the user's hour cycle.** Only the language is the app's; a fixed `ru_RU` / `en_US` would have turned a 24-hour phone's time pickers to AM/PM.

## 2026-11-02 — The report prints the WHO percentile as a number; PDFs speak the app language, CSV stays invariant

**The percentile number is a measurement.** The pediatrician report (screen and PDF) prints «Weight percentile (WHO): 42» and the same for length. It prints no band word, no tint, no ⚠, and no trend or adequacy verdict; a closed list of verdict words that must not appear is a test (`DoctorReportPDFTests`).
- Past the chart's edge it prints «> 97» / «< 3» (`PercentileReading.badge`), never a clamped 99 or 1.
- The number comes from `WHOGrowthStandard`, the same functions the Growth screen uses.

**Why.** A percentile is a position on the WHO chart, which is what a doctor plots anyway. A band word turns that position into a judgement, and that is where the 2026-09-05 line sits. A second implementation in the exporter was the risk that entry named; the report reads the one in `Core/Growth`.

**Numbers: PDFs in the app language, CSV invariant.** Every PDF the app makes, the report and the existing export, prints numbers in the app language («4,25 кг» in ru), with localized units glued by a no-break space. The CSV keeps a dot decimal (en_US_POSIX) and puts the units in the column headers.

**Why.** A PDF is read by a person, possibly a doctor in Russia or Spain. A CSV is read by spreadsheets and scripts, where a comma decimal inside a comma-separated file breaks every column after it.

The export's «a day» figures use the report's rule: `PeriodSummary` over finished days, divided by days with entries. A week or month range starts mid-day («now minus 7 days»), so its cut first day is left out too and the span starts at the next midnight. So the export and the report never print two different averages for the same days.

---

## 2026-11-01 — The pediatrician report counts its period its own way, on the weekly card's day core

`PeriodSummary` buckets any `[start, end)` into calendar days. The weekly card is a 7-day instance of it, and the report is "since the last visit". Each caller decides what goes in. The report differs from the weekly card in four places:
- **Running timers are left out.** The weekly card counts a running feed.
- **A sleep that began before the period counts only its part inside.** The weekly card files a sleep whole on its start day.
- **Averages are per section, over that section's own days.** Feeds a day is over days with feeds, and so on; the weekly card divides by days with any entry.
- **Averages and «Days with entries: N of M» use the FINISHED days only.** Today stays in every count, but it does not average: the report is opened at the visit, mid-morning. Under 3 finished days, raw counts replace the averages. This amends the first rule, which let today join the count once it had an entry. The final review showed that 2 morning feeds after three days of 8 read as «6.5 a day», and «wet a day», the hydration number, dropped with it.

**Why.** The report is a doctor's record of what happened, so an unfinished timer has no number yet. A night that began before the visit is half the previous period's. A per-day average divided by days with no entry of that kind would read as less feeding or sleep than there was (the weekly card's reason for dividing by days with entries, applied per section). A half-lived today is not a day: dividing by it understates every rate, and counting it in the days line printed «20 of 21» every morning. The weekly card's rules stay byte-for-byte (`WeeklySummaryTests` unchanged), because they answer a different question: how last week went.

**Rejected:** a second, separate day-bucketing for the report. Two calendars of midnight arithmetic would drift, and the DST bug class would have to be fixed twice.

---

## 2026-11-01 — Pediatrician visits send no analytics, and bypass the free history window and the row cap

**No analytics event for a visit or a question.** There is no event when one is logged, edited or deleted, and no "doctor" flag in `daily_activity`.

**Why.** It follows from 2026-09-23 (no care timeline). Each event carries its own client time under a persistent id, so a `doctor_visit_logged` event would tell the backend the day this baby saw a pediatrician. In the Flo Health sense, that is health information revealed by an event. A presence flag in the daily aggregate would leak the same day. An event shaped for privacy, such as a once-per-install marker, buys nothing a product question needs today. If report usage ever matters, that is its own reviewed decision, not an extension of this one. The question and note texts could never reach a payload anyway, because the payload is typed.

**Visit rows in Events and Recent activity are free.** They sit outside the 15-day window and the 20-row cap, and they are read-only: a visit changes only in its detail. The locked footer and «Delete History» keep counting events only. The Events confirm text says the visits are kept.

**Why.** Logging a visit is free (plan v2, decision 4), and the visit is where the report's period starts. A visit hidden behind the lock would hide the record the free report is measured from. Deleting visits from a list would split the "questions go back to open" rule across three screens.

**The doctor sheets never ask for a rating.** They use plain `.sheet`, never `.entrySheet` (2026-09-22). A question for the pediatrician is often a worry.

---

## 2026-11-01 — A persisted enum is closed while older versions sync; visits and questions are new models

No case is ever added to an enum that a `@Model` stores: `FeedingEntry.FeedingType`/`BreastSide`, `DiaperEntry.DiaperType`/`StoolColor`, `CustomEvent.EventType`/`MoodLevel`, `Baby.Gender`/`FeedingType`, `SleepEntry.SleepType`/`SleepLocation`.
- A new kind of record is a new `@Model`. A new property of a record is a new optional attribute.
- `FrozenPersistedEnumTests` pins every case.
- Hence the pediatrician visit (1.2.0) is `DoctorVisit` plus `DoctorQuestion`, not a `CustomEvent.EventType.doctorVisit`, even though the parent sees it as an event.

**Why.** A spike for the visits feature wrote a `CustomEvent` whose stored `type` was a value the current build does not know. That is what CloudKit delivers to a 1.1 device from a newer one. Reading it crashed the app: "SwiftData/DefaultStore.swift:1890: Fatal error: Failed to decode a composite attribute … valueType: EventType".
- The value is a plain VARCHAR raw value, and SwiftData does not skip the record: it traps on every read.
- The Events tab, the weekly summary and the export all read every event, so a parent with an iPad still on the old version would have a crashing iPad.
- Unknown record types and unknown attributes are what an older build CAN handle: `NSPersistentCloudKitContainer` imports only the record types its model knows.

**A visit's date is stored at noon of its day.** It is not stored at midnight. The format is fixed once 1.2 ships, so the reason is recorded here: a visit stored at 00:00 Moscow time reads as the previous day on a device in New York (the second parent's iPad, a trip). That would move the report's period start. Noon survives any offset up to ±11 h.

**Rejected:** a tolerant decoder (a String attribute plus a computed enum with a fallback case). It would protect only the builds that ship it. Every 1.1 device already installed keeps the trapping decoder.

---

## 2026-11-01 — Length-for-age is WHO's table, generated and cross-checked, on its own denser grid

`WHOGrowthStandard+Length.swift` holds WHO length-for-age LMS rows for
0–730 days, generated from WHO's expanded tables
(`lhfa-{boys,girls}-percentiles-expanded-tables.xlsx`,
who.int/tools/child-growth-standards/standards/length-height-for-age), never
typed. The generator checked every row against WHO's anthro package
(`data-raw/growthstandards/lenanthro.txt`): identical for both sexes, `l` = 1
throughout, all rows recumbent length. `GrowthEntry.heightCm` is scored as
length, with no lying/standing adjustment, because WHO switches to height only
after 24 months.

**Why.** The pediatrician report shows a length percentile next to weight's,
and a transcription slip in a reference table is
invisible in review. Generating from WHO's file and cross-checking against a
second WHO source removes the slip. Tests pin WHO's published P3/P50/P97
lengths to ±0.1 percentile.

**Rejected: reusing the weight table's day grid.** The z error of an
interpolated median is about δM / (M·S), and length's S is about a quarter of
weight's, so the same relative error in M costs four times as much z. At the median, where one z moves the percentile most,
that reached 0.31 of a percentile and failed the ±0.1 test at day 45. The
length grid is daily to 30 days, every third day to 182, then weekly (161 nodes
per sex): under 0.022 of a percentile anywhere in −3…+3 z.

---

## 2026-10-30 — On-screen numbers go through the app language's locale; es keeps the es_419 period

Measurements and rates on screen are formatted by `Double.appDecimal(_:)` /
`appRate` with `LocalizationManager.language.locale`, never `String(format:
"%.Nf")`, which always prints a period. Format keys that carry a number take
`%@` (e.g. `growth.head_fmt`). Russian shows "4,29"; Spanish shows "4.29",
because es is pinned to es_419.

**Why.** A period in Russian numbers was reported as a defect. One rule for every
number, following the region the app already pins: a comma only in
measurements would put two separators on one screen, and moving es to Spain is
a product change, not a bug fix. Export
columns stay `en_US_POSIX` (machine-readable); whether the PDF report follows
the app language is open.

---

## 2026-10-29 — Timers change only through TimerActions; the Live Activity is reconciled, never pushed

Every timer start, stop, side change and delete goes through `TimerActions`, and
the Live Activity follows the store through one idempotent `reconcile()`.
Nothing tells the activity directly what happened.

Why one mutation layer: the timer now has more writers than one screen. The
Feeding and Sleep screens, Recent activity, the Lock Screen's Stop intent and
the coming widget start button all write it. Before this, each view carried its
own copy of the side effects, and one of them (Recent activity) had already
dropped the widget reload. A rule applied in five places drifts; in one place
it holds.

Why reconcile instead of event-by-event updates: the activity must never
disagree with the app, and the events that can make it wrong are many and
partly invisible: an app kill, a CloudKit change from another phone, iOS
revoking the permission, a timer crossing 8 h while nobody looks. A pure
planner that compares "what is running" with "what is shown" fixes all of them
the same way, any missed call is repaired by the next one, and the rules are
unit-tested without ActivityKit.

Why no push: updating an activity from another device needs aps-environment, a
server and push tokens. For 1.1.0 it was accepted that a stop made elsewhere
reaches this Lock Screen when the app next runs (2026-10-29).

Rejected: calling `Activity.update` / `end` from each screen's button. It is
simpler on day one, but leaves exactly the drift above.

One start per entry, per build: an activity the user swiped away stays away,
but an app update ends the activities too, and the app cannot tell the two
apart. So the starts are remembered with the build that wrote them; at a launch
under another build (or with none recorded, as from 1.3.0 and earlier) a
running timer whose activity is gone gets one fresh start, and one whose
activity survived is not started twice (an ended card the update left behind
is replaced, never doubled). Why: updates often install at night, while a baby
sleeps, and the nap would otherwise lose its Lock Screen card until it ends; a
second appearance once per update is the smaller cost (2026-11-22).

## 2026-10-29 — The StoreKitTest money tests stay skipped; coverage stays with guard tests and live walks

The 10 `SubscriptionPurchaseTests` cases skip on this machine with
`notEntitled`. A timeboxed spike found
where the refusal comes from: storekitd logs **"com.nenita.app is not installed
for development"** for every purchase-side `SKTestSession` call
(`buyProduct`, `deleteAllTransactions`). The session's configuration calls
(`saveConfigurationData`, `clearOverrides`) succeed in the same run.

Ruled out, with evidence: the config missing from the test bundle (it is in
`BabyBloomTests.xctest`); the session lacking the testing service (its other
calls pass); `get-task-allow` (re-signing the app with it changes nothing);
device state and the scheme's TestAction reference (both ruled out on
2026-09-02, when the skip probe was added). The likely cause, not yet proven, is a
development-install flag that only Xcode's own installer sets. The
xctestrun from `build-for-testing` carries no StoreKit key, even with the test
plan's `storeKitConfigurationFileReference`.

**Decision:** keep the tests and the honest skip; do not chase the
development-install flag further now. Why: the purchase logic is covered by
the pure guard tests and the live entitled walks, and every remaining path to
the flag runs through Xcode's private installer, which no CLI or project.yml
setting reaches. The skip message no longer sends anyone to "launch from
Xcode": that repair was tried and disproved. Revisit when Xcode changes, or
before a release that touches `SubscriptionManager`'s purchase code.

## 2026-10-28 — A screen's primary action is pinned below its scroll, never inside it

The paywall's buy button lived at the end of a ScrollView. With the compact
hero, iPhone 17 + Russian already ended at the fold at default text size, and
at AX2, the app's declared ceiling, the button sat well below it. A buy button
that needs a scroll is one most parents never see. NotificationsPage hit the
same wall earlier, and worse: an overflowing VStack pushed both of its buttons
off a page with no back button.

**Rule.** When a screen's content can outgrow the display at AX2, its primary
action goes in a footer *under* the ScrollView (`VStack { ScrollView; footer }`),
not inside it and not as an overlay. Secondary actions (restore, legal links,
"later") may stay in the scroll if they remain reachable by it.

**On the paywall** the footer holds the trial line and the buy button. The
trial line carries the price, so what is charged stays next to the button.
Plans, restore, the auto-renew text and the legal links scroll. Pinning the
whole plan picker was rejected: at AX2 three plan rows plus the button fill
most of the screen and leave a sliver to scroll.

## 2026-09-23 — The weight chart has labelled axes and a readout; its time axis is labelled in dates

The owner's report (build 21): the chart showed a line and a band and said
nothing. The only text under it — the baby's lightest and heaviest weight at
the two ends — sat exactly where an x-axis's first and last labels sit, so it
read as "from 3.50 to 7.70" along a time axis that had no labels at all, and
two same-day weighings stood on one vertical that no number explained. The
chart is now Swift Charts with a kg axis and a date axis, the min/max row is
gone, and a readout above the plot states one weighing: weight, date, age at
that date.

**Dates on the axis, age in the readout.** The geometry is unchanged — a point
still sits at its age from the corrected birth, which the corridor needs
(2026-09-21) — so the only question was the labels. Dates, because "when did
the weight jump" is asked in dates, and because an age axis for a preterm baby
is CORRECTED age, which a parent would have to decode off the tick labels
(and a pre-due-date weighing would sit at "−6 weeks"). The readout gives the
chronological age at the weighing, the same age the app's header prints.

**A readout plus tap, not a callout and not a drag-scrub.** The chart sits in
the Growth screen's vertical ScrollView: a scrub gesture fights the scroll, and
a callout at a point near the edge clips at the card. A line of text above the
plot has neither problem and — since it shows the latest weighing by default —
says something before anyone finds the tap. The tap picks the nearest weighing
in SCREEN space, not by date alone, because two weighings on one day stand on
one vertical and only the tap's height separates them.

**A tick label too close to the right edge is dropped, not shortened.** Swift
Charts starts a date label at its tick and truncates it at the plot's end
("25 д…"); the readout already states the latest date, so losing that one
label costs nothing.

**An age is never printed as "0 months".** Rendering the readout surfaced it:
`describeAge` switched to calendar months at day 30, and day 30 of a 31-day
month is not yet a month, so the app header read "0 месяцев" on that day. The
percentile card under the chart had the same defect for the whole first
month — it printed whole corrected months ("для ребёнка 0 месяцев") right
under a readout saying "4 недели" about the same weighing. Both now go through
`Baby.describeAge(from:to:)`: days, then weeks until a calendar month has
actually elapsed, then months. Age 0 has its own words: the readout says "при
рождении" (chronological), and the percentile card says "для новорождённого"
(corrected) — not "0 дней", which is what every fresh install's only weighing
would otherwise print, and not "at birth", which a preterm baby scored on its
due date was not.

## 2026-09-23 — Usage statistics are on by default everywhere, EU included (opt-out, not opt-in)

The «Статистика использования» toggle defaults to ON for every region; a parent
turns it off in More → Profile → Data. The privacy policy states the legal
basis as legitimate interest with a right to object via that toggle.

**Why, and what it costs.** The owner chose this knowingly (2026-09-23) over
two alternatives: a one-time consent card on the Dashboard for EU/EEA/UK/CH
devices, and defaulting the toggle OFF for those regions. Read strictly,
ePrivacy/GDPR want PRIOR consent for a persistent per-install identifier used
for analytics, so for EU users this is not the conservative reading. It was
accepted because the practical risk for a small app is low (enforcement
follows complaints and scale), App Review checks label-vs-behaviour
consistency — which holds — rather than EU consent, and an opt-in default
would leave the EU audience almost entirely uncounted.

**Revisit when** a complaint arrives, or the EU becomes a meaningful share of
the audience. The fallback is small and already worked out: at first launch,
read the device region and default the toggle OFF for EU/EEA/UK/CH (switching
the policy sentence to the consent variant). Do not add a consent card without
re-reading this entry: the owner preferred no extra UI on the main screen.

---

## 2026-09-23 — Product analytics on Amplitude, made privacy-safe by configuration, a typed payload and a daily aggregate — with no timeline in it

**Amplitude, not TelemetryDeck.** Backlog #8 approved TelemetryDeck on
2026-09-05 for its optics — privacy-first by positioning, no ATT prompt. The
owner switched to Amplitude (US region) before the task started: he already
runs it on another project, so there is one account, one set of habits, and its
funnels, cohorts and retention charts are stronger than TelemetryDeck's for the
questions this task exists to answer (where onboarding loses people, which
paywall surface converts, whether parents come back). The optics TelemetryDeck
bought by positioning are bought here by design instead:

- **A typed payload, and a test that pins it.** Every event is a case of a
  closed `AnalyticsEvent` enum; a property value can only be a Bool, an Int or a
  case of one of our own token enums, so there is no path from a `String` a
  parent typed — a name, a note — into a payload. That part is by construction.
  The rest is not: `.int` takes any Int, so which numbers go out is fixed by the
  closed enum, a test that stops compiling when a case is added, and a
  hand-kept allow-list the test walks every case against. Today the one Int is
  `seconds_visible`. Anyone adding an Int property is adding a number to the
  privacy surface and should read this first.
- **No care timeline — a daily aggregate instead.** The first draft sent
  `entry_logged(kind)` on every save. Each such event carries its own client
  time under a persistent id, so the backend could rebuild a baby's care
  timeline — feeds every three hours, a night of waking. That is the pattern
  the FTC treated as disclosure of health data in the Flo Health case: an app
  sharing "events" that, in context, reveal health information, with
  third-party analytics. So there is none. `daily_activity` goes out once, at
  the first foregrounding of a new local day, for the PREVIOUS day only, and
  says per kind only whether it was logged at all, plus ONE bucketed total
  (0 / 1-5 / 6-15 / 16+). A second draft bucketed each kind (…4-7 | 8+); its
  feeding edge sat exactly on the clinical 8-12 feeds a day guideline, which
  made the bucket a verdict. It is sent with its time set to noon of the day
  it reports and outside any session (`sessionId -1`): the moment of sending
  is the first open after midnight, which in this product is often the first
  night feed. The store syncs over CloudKit, so it describes the baby's logged
  day across the family's devices, not this install's own usage — which is
  still the product question (is the tracker being used, how heavily) and
  nothing finer. `first_entry(kind)` stays: one per kind per install is
  activation, not a timeline.
- **No sessions.** With per-entry events gone, the SDK's session start/end
  events were the one intraday timeline left — app opens, which in a newborn
  tracker follow the night feeds. `autocapture` is empty; DAU and retention
  run on `daily_activity`, which marks active days. The SDK still numbers
  sessions internally, so funnel events (paywall, onboarding) keep a session id
  and their own time — one-off moments, not a daily rhythm.
- **Configuration, read from the SDK source rather than from memory.** No user
  id, ever. IP address off, so the SDK no longer asks the server to geolocate
  the request; city, DMA and region off for intent; **country off too** — with
  no IP, Amplitude-Swift fills `country` itself from the locale's region code,
  which the first draft missed. Carrier off; IDFA unreachable. IDFV off as well
  — the IDFV is shared by every app from the same developer account, and the
  owner's other Amplitude project is exactly the dataset it would join with; a
  random per-install id costs only continuity across a reinstall. Autocapture
  is off entirely (element interactions would read on-screen text, names
  included), and remote autocapture config is off so the dashboard cannot
  re-enable any of it. No ATT: nothing here is tracking in Apple's sense. What
  the client cannot prove is what the server does with the connection's IP; the
  owner checks one TestFlight event in User Look-Up for empty Country, City and
  Region.
- **Off where it should be.** A no-op — no SDK constructed, no state written —
  with no key, on the simulator and in Debug builds, so tests and development
  never pollute the data. Sending builds say where they came from in
  `build_channel`, detected the way AmplitudeCore does it (provisioning profile
  → `development`, sandbox receipt → `testflight`), so a Release build run from
  Xcode or handed to QA never reads as `appstore`.
- **An opt-out that breaks the link.** «Статистика использования», default on,
  honoured at launch; an opted-out launch never constructs the SDK, because
  constructing it alone reaches Amplitude's config endpoint. Turning it off
  mid-session wipes the SDK's queue and stored ids and mints a new device id,
  and retires that instance until the next launch — the live SDK keeps a
  session id and an event counter no public API resets. That alone was not
  enough: the retired instance's session bookkeeping keeps running on every
  foregrounding and writes the old event counter back into the storage just
  cleared, so the next SDK would have continued it. The wipe is therefore owed
  forward too — a persisted flag makes the next `make()` reset storage before
  the SDK reads it — and after opt-out → relaunch → opt-in the device id is new
  and `event_id` starts at 1 (both verified on the simulator against the real
  SDK's own queue). A retired backend spends no once-only marker; the parent's
  own opt-out does (no false firsts, no back-filled day from a declined
  period). The label says "usage statistics", not "anonymous": a persistent
  per-install id is pseudonymous, and the label must not promise more than the
  code does.

**The App Store privacy label must declare Device ID, Product Interaction and
Purchase History** — all for Analytics, not linked to the user's identity, not
used for tracking. A random install id is still a device-level identifier in
Apple's taxonomy, and `purchase_result`, `restore_result` and `plan_selected`
are purchase history; under-declaring is the failure that costs a review.

**Crash Data and Other Diagnostic Data are declared too (App Functionality, not
linked, not tracking), conservatively.** AmplitudeCore subscribes to a
server-side diagnostics switch that can turn Amplitude's own SDK telemetry —
crash capture included — back on; `enableDiagnostics: false` is only the
starting value and no public API holds it there. Drop these two declarations
only with Amplitude's WRITTEN confirmation that diagnostics and crash capture
stay off for this project; a verbal "it is disabled" is exactly the assumption
the server switch makes false. The app's `PrivacyInfo.xcprivacy` matches all
five. (The SDK's own bundled manifest declares Linked = true and Coarse
Location, because it is written for customers who set user ids and keep IP
geolocation; ours sets neither.)

**Everything is pinned exactly, and `Package.resolved` is part of the pin.**
Amplitude-Swift asks for its two dependencies with open `from:` ranges, and
AmplitudeCore is the package that owns remote config and diagnostics, so both
are pinned `exactVersion` in `project.yml` alongside it. Any diff to those pins
or to `Package.resolved` is a privacy change and gets the source re-read.

**App lifecycle events stay off,** for the same reason as sessions and one more:
install/update/open/background would add an open-time stamp per foreground,
for information we already have — `daily_activity` gives active days, every
event carries the app version, `onboarding_page_viewed(welcome)` marks a new
install inside the funnel, and App Store Connect counts installs
authoritatively. It also keeps the full vocabulary auditable: our typed list
and nothing the SDK adds.

**The backend stays swappable.** Mixpanel was deferred (not rejected) on
2026-09-05 with the condition that a move changes one file, not the call sites;
that holds for any vendor. Call sites know `Analytics.shared` and
`AnalyticsEvent`; only `AmplitudeAnalyticsBackend.swift` imports the SDK.

**The API key never enters the repository — the repo is public.** It lives in
a gitignored `Config/Secrets.xcconfig`, optionally included by the committed
`Config/App.xcconfig`, so a clone without it builds and runs with analytics as
a no-op. A client key ships inside the binary anyway; keeping it out of a
public repo stops it being scraped and fed junk events. The flip side — an
archive made where the file is missing ships with analytics silently off — is
closed by a build phase that fails a Release archive with an empty key.

Smaller calls made on the way: `restore_result` has a fourth outcome,
`cancelled`, and `purchase_result` a fifth, `already_subscribed` — a parent
backing out, or an owner told "you are already subscribed", is not a failure.
`purchase_result` is reported before entitlement is published, so it precedes
`onboarding_completed` in the funnel. `paywall_shown` waits until StoreKit has
answered and skips subscribers, who see the badge rather than an offer.
`first_entry` is remembered in UserDefaults rather than read from the store,
because onboarding's birth-dated weighing would otherwise make every parent's
first real weighing a second; an install already past onboarding when
analytics arrives reports no firsts at all rather than false ones.
`plan_selected` counts changes only, since yearly is preselected.

---

## 2026-09-22 — The rating prompt is asked for at a moment of success, never over a worry, and never seen on TestFlight

`requestReview` is a request, not a dialog we own: iOS decides whether to show
anything, allows three prompts per app per 365 days, and reports nothing back.
So the only thing we control is WHEN we spend one, and that is what was decided.

**The moment is right after an entry is saved and its sheet has gone.** A
parent who has just logged a feed has just had the app do its job — the one
moment in this product that is reliably a small success. Every alternative was
a moment of friction or of nothing: on launch the parent came to do something
and we would be standing in the way; on a tab switch they are mid-task; inside
the sheet the prompt lands on a form animating away; in onboarding they have
not used the app at all. **Timer stops ask; timer starts do not.** A feed or a
nap that has only begun is not a finished record, and a parent who just laid a
baby down wants the phone gone; stopping the timer is what turns the entry into
a record, the same moment as a manual save — and without it a parent who logs
by timer would almost never reach the prompt. A paywall seen inside the same
quick sheet cancels the pending save: a declined upsell is friction, and the
rating prompt must not follow it. The thresholds keep it from being early: 20
logged entries, 3 days since the first launch, once per version and 90 days
apart. The 90 days spaces requests across versions so a quick follow-up release
does not earn a second ask; it does NOT keep us under Apple's cap — once per
version plus 90 days still allows up to five requests in a rolling year, and
Apple's three per 365 days is what actually binds.

**The calm rule blocks it.** Not while the latest gain verdict reads below the
reference, not while a first-weeks flag (>10% loss, not regained by day 14) is
up, and not in a session where a purchase or restore failed. An anxious or
annoyed parent is not the moment, and a one-star review written for the wrong
reason costs more than a missed prompt. The newborn DEFERRAL itself does not
block: the ordinary first fortnight is, by this app's own words, not a
finding, and treating it as one here would contradict what every card says.
The gain blocker reads the gain card's source (`gainDeferral` +
`WeightVelocity.latest`), not `FeedingAdequacy`, because the card speaks for
the whole first year and `assess` stops at six months; it applies to free and
paid alike, since blocking more is the safe side. The failed-transaction
signal is a new sticky flag, because `purchaseError` and `restoreState` are
cleared the next time the paywall opens and would have made the rule a no-op.
A user CANCEL does not set it (`SKError.paymentCancelled` from a purchase,
`StoreKitError.userCancelled` from `AppStore.sync()`): backing out is a choice,
not an annoyance. A restore that finds NOTHING does set it: a parent who
expected a purchase and was told there is none is exactly the annoyed parent
the rule is for.

**No prompt on TestFlight is by design, not a bug.** Development builds show
the sheet on every request, TestFlight builds never show it, and only App Store
builds throttle. Verification therefore happens on the simulator through
`-BBForceReviewPrompt`, gated on `targetEnvironment(simulator)` like the other
hooks (2026-08-26); it bypasses the thresholds and deliberately NOT the
blockers, which are the part worth watching hold.

**Quiet hours, 22:00–07:00 local time (owner, 2026-09-23).** A night timer
stop or save is when a parent wants the phone gone, so a prompt then earns one
star or a blind dismissal and burns this version's attempt. It applies to every
trigger, and a night refusal records nothing: the attempt is not consumed, and
the next daytime save that meets the rules asks. It is a timing threshold, not
a calm-rule blocker, so `-BBForceReviewPrompt` bypasses it — a developer
checking at 23:00 still sees the sheet — while the blockers still hold.

Considered and dropped: "not the first session of the day". It has no reason
we could state that the 3-day and 20-entry rules do not already cover, and it
would need a session-start clock of its own. The analytics event
`review_prompt_requested` waited for the analytics task (a TODO marked the
spot); it shipped with Amplitude on 2026-09-23 — see that entry.

---

## 2026-09-22 — The onboarding paywall says whether the loader handed off to it

`OnboardingView` tags the paywall `onboarding.premium.afterGenerating` when it
was reached through `GeneratingPage`'s own completion, and plain
`onboarding.premium` otherwise. It is test-shaped state in product code, kept
on purpose so the e2e walks can prove the loader ran without racing it.
Maestro's tap does not return for ~4.5–5.7 s (a fixed 3 s static-screen wait
that never succeeds over the drifting backdrop, plus hierarchy reads) and the
loader lives ~5.5 s, so any assertion aimed inside the loader's life is a coin
flip. Both such assertions were measured: the old `assertNotVisible` on the
paywall failed three batch runs in four, and a positive wait for an identifier
on the loader failed two runs in three. Do not "simplify" it back into either.
The other race-free option was rejected: a simulator-only flag that stretches
the loader would avoid the race, but it would test a timing that never ships.
The marker is invisible to users: it adds no label or trait changes — one
`@State` bool, and identifiers on two `.contain` wrappers (paywall and loader).

---

## 2026-09-22 — The paywall's history promise becomes true: 15 free days, and the multi-profile line goes

Two halves of one problem — the paywall was selling things that did not exist.

**«Несколько профилей детей» / "Multiple children profiles" is deleted**
(`onboarding.premium.f4`, from both `PaywallView` and `PremiumPage` and from
all six JSONs). The app has one `Baby` and no way to add a second. Nothing was
put in its place: a paywall with four true lines sells better than one with
five where the fifth is a lie a buyer discovers after paying. The key numbering
keeps its gap — resequencing f5 to f4 would silently change what three
translations of those keys say.

**«Неограниченная история» stays, and is made true.** Free accounts now see the
last 15 calendar days of activity history; older rows collapse into one locked
row that opens the paywall. The alternative was to delete that line too, and it
was rejected: unlimited history is the one thing a tracking app can honestly
charge for, and the fix that keeps a promise is worth more than the fix that
withdraws it.

**This supersedes the viewing half of 2026-09-01** («A permanent Growth teaser,
and a gate on creating events only»), which recorded that "viewing and deleting
existing events stay free". Viewing is now bounded. The reasoning that entry
gave is not contradicted, because the part it was actually protecting is
untouched:

- **Nothing is deleted or migrated.** Every row stays in the store, every
  `@Query` still reads all of it, and subscribing restores the full list
  instantly. This is a view filter, not a retention policy.
- **Deleting stays free and stays total.** "Delete history" acts on the whole
  filtered range including the rows behind the lock, and the confirmation says
  so (`confirm.delete_message_hidden`). A paywall may decline to show a parent
  their own records; it must never hold them hostage, and a delete button that
  quietly spared what the reader could not see would be the worse betrayal —
  a parent who deletes and then subscribes would find the old rows back.
- **The last 15 days stay free forever**, so nothing ever vanishes from under a
  parent who was looking at it — the same rule that produced the permanent
  Growth teaser instead of a free-first-days window. A row ages out one day at
  a time, on a boundary the parent can name, rather than a section disappearing.
- **Growth weighings are exempt.** They are the clinical spine: the chart, the
  percentile, the velocity and the newborn red flags all read the full curve,
  and a two-week view of a weight history is medically useless. The same
  instinct that keeps the newborn red flags free keeps the weighings visible.

Why 15 days and not 7 or 30: a fortnight plus today covers the whole of the
`BBWeeklyBarChart`'s current and previous week (a parent comparing "this week
against last" never hits the lock), and it is long enough that the lock is met
by someone who has been using the app for a while rather than on day eight.

The boundary is `startOfDay(now − 14 days)`, not `now − 15 × 86400`: a parent
counts days, not seconds, and the anchored form also means the window does not
slide under a row while the screen is open and that a 23- or 25-hour DST day
still counts as one day. `HistoryWindow` is pure Foundation so all of that is
pinned in unit tests rather than on a simulator.

On `EventsView` and `RecentActivityView` the window is applied **before** their
existing twenty-row caps. Capping first would fold "beyond twenty rows" into
the hidden count, and the footer would then be offering to sell rows that a
subscriber does not get either — the exact species of false promise this task
exists to remove.

**The lock is shown only where the WINDOW, not a cap, is what costs the reader
rows** (`HistoryWindow.windowCostsRows`). The first cut showed it whenever
anything sat outside the window, and on a well-filled store that made it a
liar on the two capped screens: 45 events inside the window, twenty rendered,
so a free account and a subscriber were looking at the same twenty rows under
a badge reading «Показаны последние 15 дней» — false about the list, and
selling a subscription that changed nothing on that screen. A paywall that
mislabels what it is gating is the same defect as one that invents a feature,
which is what this entry is about. The confirmation on "delete all" asks a
deliberately *broader* question (`deletesRowsNotShown`) because its subject is
different: it must own up to every row it is about to remove that the reader
cannot see, whatever is holding it back.

**Truncation waits for StoreKit.** It is a branch on entitlement, not a plain
feature gate, so it reads `SubscriptionManager.historyCutoff` — which returns
`nil` until `hasResolvedEntitlements`. Hiding a paying parent's own records and
putting a "buy this" row under them, for the second or two before the local
entitlement scan returns, is the build-9 mistake in a new place. Failing open
costs a free user an untruncated list for a frame; failing closed charges
someone twice for what they own. Every failure path in `HistoryWindow` leans
the same way — even the unreachable one where the calendar cannot do the
arithmetic returns `nil` (unlimited) rather than narrowing the window to today.

**Deleting had to follow the window onto `EventsView`.** That screen has no
range picker and so had never had a "delete history" button; with a window in
front of it, its older events had no swipe to reach them, no button, and no
export (which is itself paid) — unreachable, which is the hostage case the
2026-09-01 entry forbids, and a regression against a screen where every event
used to be swipe-deletable. The general rule this leaves behind: **a surface
may not hide a record it does not also offer a way to delete.** Anything that
windows a list owes it a delete path over the unwindowed array.

**The footer keeps its own copy rather than reusing `premium.locked_hint`**
(«Доступно в Premium»). That string is a card-level hint that sits beside a
teaser already naming its subject; the footer stands at the end of a list with
no teaser above it, so it has to name what is behind the lock itself — «Вся
история — в Premium». Reusing the generic hint would have produced a padlock
that says something is paid without saying what.

## 2026-09-21 — Onboarding shows the ONE real number it has, and labels everything else a sketch

A `growthShowcase` page sits between Fact and Notifications (eleven pages now).
It renders `PercentileCard` — the Growth screen's own card, extracted, not
copied — fed by the parent's own answers: the birth weight scored at day 0
through `WHOGrowthStandard.percentileReading`, via the pure, unit-tested
`OnboardingGrowthPreview`. Beside it, a WHO corridor drawn from the real LMS
tables, the baby's real point on it, and a DASHED forward line captioned
«Набросок — настоящая кривая появится по вашим взвешиваниям». Three bullets
name only capabilities that exist today.

**Why show rather than tell.** The growth engine is the product's strongest
claim and the one a parent cannot evaluate from a sentence. `WidgetShowcasePage`
already established the form — render the real view with constructed data — and
this page is the same move with data that is not constructed at all. The parent
recognises their own baby's weight in it, which no mock-up can buy.

**Why the card is extracted and not duplicated.** A second hand-kept copy of a
card that states a clinical figure would drift, and this project has paid for
that class of drift before (the build-11 contradiction between two surfaces
reading one number). One view, one call site each. Proved pixel-equivalent at
the extraction: the pre-split private markup and the shared view rendered
byte-identical PNGs across three locales, both schemes and both tails.

**Why extremes are neutral HERE and red on the Growth screen.** Below the 3rd
or above the 97th, `tone: .neutralOnly` swaps `BBAlert` for the neutral
`textPrimary`. Nothing is withheld — the band label still reads «< 3-й» in
full, and the ring's badge still names the side of the chart; only the alarm
is. (Since 2026-11-04 the card's figure is the percentile itself, «2» or «< 3»
past the chart's edge, and the ring carries the tint alone.) On the Growth
screen a red reading arrives with its explainer, the chart, the history and
the copy telling the parent to ask someone qualified. Three
minutes into onboarding there is none of that, and a parent who has just typed
their newborn's discharge weight is the last person who should meet a red
number they cannot act on. This is the 2026-09-05 rule about colour one step
further: the word carries the finding, the colour only ever carries urgency,
and there is no urgency the app can serve on this page.

**Why a forward line at all, and why dashed.** A flat corridor with one dot
does not read as a growth chart, and the page has to show what the screen
becomes. Drawing invented weighings would be the one unforgivable version — the
parent would recognise it later as a promise the app never made — so the line
follows the baby's own centile, is dashed, and is captioned as a sketch. The
corridor underneath is genuinely the WHO standard, which is why
`WHOGrowthStandard.weight(atZ:ageDays:isMale:)` was added rather than a
plausible curve drawn in the view.

**The showcase may only draw what the app draws — so the weight chart gained
the corridor.** The first cut of this page shipped a WHO corridor that existed
nowhere else: `WeightChartView` was an index-axis polyline of the baby's own
weights, and `weight(atZ:)` had exactly one caller, the sketch. The dashed line
was honestly labelled and the corridor was not — a caption saying "the real
curve appears from your weighings" is a promise about the CHART, and the chart
had no bands. The picture is the promise. Rather than delete the corridor from
the preview, the chart was made to match it: an age axis (which the band
requires, and which fixes the old chart's own distortion of unevenly spaced
weighings), the shared `WHOCorridor` sampler, and one legend wording in both
places. The rule this leaves behind: **a showcase page may render the real view
with real data, or a clearly labelled sketch of a view that exists — never a
picture of a feature.**

**Consequence, deliberate: the baby's line now looks flat over short
windows.** The y-axis is the union of the baby's weights and the corridor, so
a fortnight's 150 g gain spans a few percent of the chart's height where the
old self-normalising chart stretched it across most of it. That is what every
paper growth chart does — the corridor only means something on its own scale
— and the gain verdict is stated in words on the card below. Do not rescale y
to the baby's own range for "readability": it silently deletes the corridor.

**Why «не помню точно» and a pre-due-date preterm birth get the SAME
invitation.** They are different causes with one honest answer: there is no
number yet. Splitting them would mean explaining prematurity and the WHO
tables' starting point on an onboarding page, to a parent whose baby may be in
intensive care. The invitation names the action that produces a number and says
nothing else; the sketch stays, so the page still shows what it is for.

## 2026-09-20 — The birth-day measurement follows the birth date

Correcting the birth date in `BabyProfileEditSheet` moves every growth entry
dated on the OLD birth DAY to the new birth date, and nothing else. The picker
is bounded at the day BEFORE the earliest non-birth-day measurement (or today,
whichever is earlier), and `BirthDateChange.commit` clamps the stored value to
that same bound. The rules live in `BirthDateChange`, pure and pinned by tests.

**Every field on that sheet is now buffered until Save.** Name, birth date,
gender, feeding type and the photo were written to the model as the parent
touched them, so Cancel discarded nothing but the sliders, and Return in the
name field committed a rename. Nothing on this sheet is an action in its own
right — it is one form with one commit point — so there is no field left
deliberately write-through.

**Why history moves at all, when the 2026-09-05 one-way rule says profile
corrections never touch it.** It is not the same kind of edit. Those entries
ARE the birth measurement — `OnboardingBabyBuilder` creates the first entry
dated AT `birthDate`, so the entry and the field are two recordings of one
fact, and correcting one without the other makes them disagree. Moving the
birth date forward used to strand that entry BEFORE the birth, where
`NewbornWeightLoss.analyse` drops it as bad data and a preterm baby's
`correctedBirthDate` can strand it further still: the parent fixes a typo and
silently loses the first point on the chart and the anchor the whole newborn
window is measured against. Every other weighing happened when it happened and
is left alone, which is the one-way rule still holding for the rest.

**By calendar DAY, not by instant.** Onboarding's own entry matches the birth
instant exactly, but a parent who typed the discharge numbers in by hand
picked the day and got the sheet's clock. A measurement recorded on the birth
day is a birth measurement whatever its time. The day is the DEVICE's, so far
enough travel can move an entry off the birth day; `BirthDateChange` documents
why that is accepted rather than fixed with a stored day key.

**Why the picker is bounded, and why it is also clamped on Save.** A birth
date later than a real weighing dates that weighing before the birth, and
re-dating cannot repair it — a day-3 weighing is not a birth measurement and
must not be moved. The bound refuses that state; the clamp is needed because
the range is enforced in days while the value is an instant, so a selection on
the bound's own day keeps the old time of day and could otherwise land past the
bound. Same two-guard shape as the future-dated weighing (2026-09-05), and the
reason both live in `commit` rather than in the view: a rule the view owns
privately is a rule no test can reach.

**Why the first weighing's whole DAY is out, so "born the day of the first
weighing" is not selectable.** Membership is by calendar day — that is what
makes a hand-entered birth measurement follow the date — so a birth date
landing on the first weighing's day would reclassify that weighing as a birth
measurement, and the NEXT edit would silently drag a weighing the parent never
touched. Refusing the day closes that class instead of leaving it one edit
away. The cost is real but small and recoverable: a parent whose baby really
was weighed again on the day of birth re-dates or deletes that row explicitly
— an edit they can see, on the row they mean — and the birth date then follows.

**No migration, again deliberately** — this changes nothing already stored.
Existing installs keep their dates until a parent edits the birth date, which
is the only moment the app learns the old one was wrong.

## 2026-09-05 — Onboarding asks for the measurements AT BIRTH, and dates the first entry there

The measurements page is titled "Height and weight at birth" and its answer
does two jobs: it fills `Baby.birthWeightKg` and becomes a `GrowthEntry` dated
at `Baby.birthDate`. The separate optional birth-weight toggle on the birth
page is gone; the gestational-weeks toggle stays. The page carries an
«I don't remember» opt-out, which leaves the field nil and creates no entry.

**Why one question instead of two.** The toggle was optional and off by
default, so most parents walked past it — and a nil birth weight silently
switches off `NewbornProgressCard`, the free safety card, AND the newborn
window gate below. The app was asking the same number twice and usually
getting it once. Asking for the birth measurements outright is also the
question a parent can actually answer in week one: the numbers are on the
discharge record, whereas "weight today" needs scales they may not own.

**Why the entry is dated at the birth.** It is what the number IS. Dating it
today stamps a birth weight onto day 5 and makes the physiological dip look
like a week of no gain measured from a point the baby had already left. It
also gives every baby a real first point on the chart from day one.

**Why prematurity stays optional.** It is a fact some parents genuinely do not
have, and nil means "unknown" everywhere downstream.

**Why the birth weight kept an opt-out too — the reversal of the reversal.**
Removing the toggle removed a real protection along with the duplicate
question: the deleted comment on it said a parent who does not know must be
able to walk past without a made-up number being stored, and that is still
true. A slider cannot express "I don't know"; it always holds a number, and
the default is 3.5 kg. So a mandatory slider does not collect an answer from
the parent who has no discharge record — it invents one, and stores the
invention twice: as the profile baseline the 10%-loss flag is measured
against, and as the first point on the chart, which every verdict measured
over a pair reaching back to it then inherits.

What changed is only WHERE the question is asked and how it reads. The old
toggle was an off-by-default aside on a page about dates and gender, so the
common answer was silence. The page now asks the question outright and the
opt-out is a deliberate second answer, so nil means "this parent told us they
do not know" rather than "this parent did not notice the question".

That also makes the profile editor's optional toggle consistent rather than
contradictory: nil is a legitimate answered state on both surfaces, and
`BabyProfileEditSheet` is left exactly as it was.

**Clearing the birth weight in the profile turns the newborn instrument off,
and that is deliberate.** No `NewbornProgressCard`, and no gain deferral —
the same state as never having known it, and the same state as an install
from before this feature. Deferring a gain verdict with nothing put in its
place would be worse than the ordinary rules, so the gate requires a birth
weight for exactly the reason the card does.

**No migration, deliberately.** Existing installs keep their first entry's
original date and whatever `birthWeightKg` they have. A migration would have
to guess that an old first entry "meant" the birth — and for a parent who
installed at four months it plainly did not, so re-dating it would move a real
weighing to a date it never happened on and change every verdict computed from
it. The one-way rule has the same shape: `BabyProfileEditSheet` writes
`birthWeightKg` without touching history, because a correction to the profile
is not a new weighing.

## 2026-09-05 — During the newborn window, no surface reports a weight-gain verdict

`NewbornWeightLoss.gainDeferral(birthWeightKg:birthDate:measurements:now:)` is
the single gate. While it returns non-nil, `FeedingAdequacy.assess` returns
`Signal.deferredToNewbornWindow` instead of a band-derived verdict, the gain
card prints a deferral, the Dashboard's free line prints the calm word, and
`growthGainLow` cannot fire. The first-weeks card is the verdict for this
period.

**The word a parent reads names the period, it does not point at a card.** It
started as «см. «Первые недели»», which is true only on the Growth screen
while the window is open — the Dashboard has no such card, and neither does
the Growth screen once the window has closed on a stale pair. A one-line
status has no room to say which; the gain card, which has room for a sentence,
is the surface that says where the verdict lives.

**Why.** A newborn loses 5–10% of its birth weight over the first days. Every
WHO velocity reference starts well above zero, so a gain measured across that
dip is below the reference by construction — the app would tell a parent their
baby is gaining too slowly for doing exactly the normal thing, in the fortnight
they are least able to hear it calmly. `NewbornWeightLoss` exists because a
growth curve is the wrong instrument here; the gate is that same judgement
applied to gain. The hole was already open for anyone who weighed early;
dating the first entry at the birth made it universal, which is what forced it.

**This does not weaken the 2026-08-25 rule.** Gain is still the only trigger,
and no new trigger was added. `warrantsBreakdown` still reads `gain == .below`
and simply cannot see that case during the window. The one safety signal for
this period, `NewbornWeightLoss.Flag`, is untouched and still free.

**Two conditions, and neither alone is enough.** The gate defers when the baby
is inside the window NOW, *or* when the later endpoint of the measured pair
still lies inside it.

The second condition is not a refinement, it is the day-22 cliff. With only
the first, a baby weighed at birth and on day 10 and not since is silent on
day 21 and prints "below the reference" everywhere on day 22 — and fires
`growthGainLow` — off data that has not changed, the morning after
`NewbornProgressCard` disappeared. The reading is a reading about the dip
whatever the calendar says.

**Rejected: gating on the pair's EARLIER endpoint.** It reads more natural,
since the dip is at the start of the interval, and it is the one variant that
can silence the card permanently: a baby whose only two weighings are birth
and month one has a pair that reaches back into the window and never stops.
The later endpoint cannot do that — any new weighing becomes the newest one
and moves the endpoint out — which is why the post-window state is the one
that carries an add-weighing button. A pair that spans the window and ENDS
outside it is measured honestly, and the reason is stronger than the midpoint
rule: **the WHO 0–4 week row is itself a birth-to-one-month increment, so it
already CONTAINS the dip.** A pair ending at day 28 is the very quantity that
row was built from and is comparable to it; a pair ending at day 10 is a
fragment of it — the losing half — measured against the whole. That is the
line that survives re-litigation, because it is a fact about the reference
table rather than a judgement about which age to compare at.

**Why the deferral has two cases rather than one.** They differ in what the
parent can do about it. Inside the window the first-weeks card is on screen and
already asks for weighings — through the same `HintWithAddWeighing` the entry
below this one describes — so a second ask would be the same request twice.
Outside it that card is gone and nothing else is asking, so the gain card says
so itself and offers the weighing that ends the state, on that one shared CTA
mechanism rather than a button of its own.

A deferral is NOT one of the "held back by a missing weighing" states that
entry is about: there is data, it is simply the wrong data to read a current
gain from, which is why the deferral outranks `hasWeighing` and why the
in-window case carries no CTA despite being a hint.

**Why `deferredToNewbornWindow` is a case and not `notEnoughData`.** The data
is there; it is being read by the right instrument. Reusing `notEnoughData`
would print "not enough data" beside three weighings, and would have silently
compiled at every switch instead of forcing each surface to decide what to
say.

**Why the notification is gated at its call site, not inside
`consecutiveBelowReference`.** That function belongs to `WeightVelocity`, a
transcribed WHO table with a walk over it. Putting a newborn-period policy
inside it would make the two `Core/Growth` modules depend on each other and
bury a clinical rule in arithmetic. The gate belongs where a verdict is
emitted.

## 2026-09-05 — The newborn window is excluded from the centile trend, and a preterm baby is not scored before its due date

Two exclusions in `GrowthTrend`'s scored set, and a matching nil from
`WHOGrowthStandard`'s two per-measurement entry points.

**Weighings inside `birth + observationWindowDays` are dropped.** The
physiological dip is a fall of one to two centile spaces — NICE's own
thresholds — so a birth weighing becomes the trend's peak and ordinary
month-one catch-down reads as sustained faltering growth. A baby born on the
90th centile settling onto the low 30s by two months scored a 2.6-space drop
against its own 2-space threshold: `sustainedDrop`, on a healthy baby, on the
card whose whole job is to name faltering growth. It is the rule the gain gate
encodes, applied to the other verdict computed over the same days.

Unlike the gain gate this one is unconditional rather than requiring a birth
weight: dropping points leaves `insufficientData`, an honest state that needs
nothing put in its place, whereas deferring a gain verdict with no first-weeks
card to hold it would be worse than the ordinary rules.

**The cost, stated so it does not come back as a bug report: the first trend
verdict now arrives around day 50 rather than day 28.** The card needs three
scorable weighings spanning 28 days, and the earliest scorable one is day 22,
so the earliest span ends near day 50. That is honest degradation rather than
a regression — the verdicts it used to give before then were computed across
the dip, which is what this entry removes — and `insufficientData` already
says "not enough yet" in exactly the calm way this screen needs.

**A weighing dated before `correctedBirthDate` is not percentile-scored at
all.** `correctedAgeDays` clamps at zero, which is right for an increment table
and wrong for weight-for-age: a 1.4 kg baby born ten weeks early, weighed on
its actual birth day, scores the 0.4th percentile against the TERM newborn
curve — a comparison with babies that spent ten more weeks growing. It was
arithmetically fine and the first thing the Growth screen showed a parent whose
baby was in intensive care. `percentile(of:)` and `percentileReading(of:)`
return nil, `GrowthTrend` skips the point, and the percentile card says the
tables start at the due date rather than borrowing the "past 24 months"
sentence, which is true and about a different baby.

The entry itself is still created and still appears in the history and on the
chart — it is real data, and only the *verdicts* are withheld.

**`WeightVelocity` keeps its clamp**, deliberately. It reads an increment
table, whose newborn row is roughly right for a preterm baby growing at
catch-up rates, and gain is the signal a parent most needs during that period.

**Consequence, and it is correct rather than a bug:
`thresholdSpaces(birthPercentile:)` now applies more often.** That mapping IS
NICE's rule — one space for a baby born below the 9th centile, two between,
three above — and it was previously reached only by the minority who had
recorded a birth weight. Onboarding now asks for one, so most babies get the
threshold their birth centile actually calls for instead of the middle default.

## 2026-09-05 — An empty state names the missing thing AND offers the action that resolves it

Every Growth-screen state where a missing WEIGHING is what holds a card back
carries a button that adds one — first weeks, gain, centile trend, nutrition
and the measurement history. States missing something else (per-row "мало
данных" for unlogged feeds/nappies, the breakdown's no-data line) correctly
carry no weighing CTA: their resolving action lives on other tabs. The button is not decoration on the copy: the copy is
written as an instruction ("one more weighing, three days after the previous
one"), and the button performs it. Where a card's state depends on how much is
already on file, the sentence follows (`hasWeighing`), so a parent is never
asked for something they have already done.

**Why.** Build 14, fresh install: the owner logged feedings and nappies for
days and the Growth screen kept saying "not enough data". Every hint on it was
true and none of them was usable — they named a requirement in the passive
("two weighings are needed") without saying that only WEIGHINGS advance these
cards, and the only way to add one was a "+" in the navigation bar two hundred
points away. A parent reading "not enough data" while logging diligently does
not conclude they are logging the wrong thing; they conclude the app is broken,
and they stop logging. The nutrition hint therefore also says what the feeding
and nappy counts are measured over, which is the sentence that answers the
actual confusion.

**The action is injected, never wired per card.** `GrowthView` puts it in the
environment once (`\.addWeighingAction`), and the button draws itself only when
something is there to answer it — the same rule `InfoBadge` follows, for the
same reason: a card rendered in a dump, a preview or a future screen must not
advertise an affordance that does nothing. One sheet presentation serves the
whole screen.

**The Dashboard's growth section is a gesture, not a `NavigationLink`** (the
link shipped briefly within this branch and was reverted in review).
Header and card are one tap target now, but a `NavigationLink` is a `Button`
and flattens its label into a single accessibility element, which would undo
the per-row VoiceOver structure the Dashboard and `NutritionSection` were
deliberately built with. This is the trade `ExplainerCard` already made; making
it again here rather than taking the convenient link is the point of recording
it.

## 2026-09-05 — Adding a weighing never makes the app show less: one pairing rule, and it widens

The gain reading is measured over `WeightVelocity.pair(in:)` — the newest
weighing paired with the most recent EARLIER one that clears
`minimumIntervalDays`, found by walking backwards. Only when no such partner
exists does the "two measurements needed" hint appear. `FeedingAdequacy
.window(for:)` and `consecutiveBelowReference` both go through that same
walk; the last-two rule survives only as `window(for:)`'s fallback for the
case where no gain can be measured at all.

**Why.** A parent on build 13 weighed on day 0 and day 7 and had a verdict,
weighed again on day 8, and the gain card demanded "2 measurements" while
holding three — deleting the new weighing brought the verdict back. More data
showing less reads as the app breaking, and it teaches a parent not to log.
The short noisy tail is absorbed into a longer interval rather than allowed to
silence the verdict; `minimumIntervalDays` still holds, because the interval
that gets measured is the widened one and it clears the floor on its own.

**The newest weighing always stays in the pair.** The card claims to describe
the CURRENT trajectory, so a measurable older pair (day 0 → day 7, with day 8
on file) is a statement about the past wearing the present's clothes.

**Three surfaces, one pair.** The nutrition window follows the gain's pair
rather than the last two weighings, because one Growth screen prints three day
counts of the same window — section header, gain card, breakdown card — and
`FeedingAdequacy.Assessment.windowDays` documents the whole-day rule that
exists to keep those three identical. A
header reading "over 1 day" above a card reading "over 8 days" is the same
defect that rule was written for, arriving through the pairing instead of
through the arithmetic. The last-two fallback stays for a gap under three
days: there is no gain to contradict there, and feeds and nappies over two
days are still countable.

**The notification moved too, and that was the point of checking.**
`consecutiveBelowReference` walks the same chain, so a curious re-weigh the
morning after cannot break a run of two below-reference intervals. What moved
is which weighing an interval starts from; the count and the per-interval
floor did not, so two intervals are still required and each still clears
`minimumIntervalDays` on its own — two weighings a day apart cannot raise an
alarm between them. Noise in the MIDDLE of a history is absorbed the same way:
weighings on days 0, 14, 15 and 29 now chain 0→15 and 15→29 and can report a
pattern, where the raw-pair walk hit the one-day 14→15 step and reported
nothing. Left on raw consecutive pairs, a single extra weighing would suppress
the `growthGainLow` signal entirely, which is the same defect in the surface
where it costs most: a notification that does not fire says nothing at all.

`GrowthTrend` is deliberately NOT part of this. Its window rules answer a
different question — where a baby is heading over months — and it already
refuses to widen backwards to reach a span (see its `referenceWindowStart`
doc, which records what that cost).

## 2026-09-05 — A future-dated weighing is refused at the picker AND ignored at the read

Two guards, deliberately not one. `AddGrowthSheet`'s date picker is bounded to
`birthDate...today` (clamping the lower bound with `min(birthDate, now)`, so a
drifted birth date cannot form an inverted range and trap). And the
`weightMeasurements` accessor — the single door every growth analysis reads
through — drops any entry dated more than 24 hours ahead of this device's
clock.

**Why.** The build-13 report started with a weighing dated September 17 in
early September. A future date is not a typo the growth engine can absorb: the
entry sorts to the end of the history and becomes the newest half of every
pair, and the interval it defines has not elapsed, so the measured gain is
divided by days that are still to come. That UNDERSTATES the rate — the one
direction `WeightVelocity.measure` documents as unsafe, because it can turn a
healthy `.within` into `.below` and fire `growthGainLow` off arithmetic about
the future.

**The picker alone would not have been enough**, and the pair fallback above
is why it matters more now than it did: rows entered before the bound existed,
and rows synced from a phone with a wrong clock, still arrive. Under the old
last-two rule such a row often produced no reading at all; under the fallback
it produces a confident wrong one. Filtering at the read boundary rather than
on save also covers the rows already in people's databases, which a save-time
validation never could.

**24 hours, not zero.** The picker legitimately stamps the chosen DAY with the
clock at the moment the sheet opened, and cross-device clock skew is real, so a
genuine row can sit a little ahead of `now`. **The row is not deleted and not
hidden** — the measurement history still shows it, which is how a parent
notices the wrong date, and it starts counting by itself once its date
arrives.

The birth-date pickers (`BabyProfileEditSheet`, onboarding's `BirthPage`) were
already bounded `...Date()` — the profile one has since been tightened further,
see 2026-09-20; the event-time pickers (sleep, nappies, events)
are deliberately left alone — a future event time is a scheduling mistake with
no clinical reading downstream.

## 2026-09-05 — One explainer pattern, and it never eats a sell tap

Every verdict card on the Growth screen opens the same `ExplainerSheet`,
parameterized by a `GrowthExplainer` case. On an unlocked card the whole card
is the control and the "?" is only the affordance; on a `LockedInsightCard`
the "?" is its own button and the card around it still opens the paywall.
Explainer copy lives under the card's OWN key family (`velocity.info_body`,
not `growth.info.gain.body`).

**Why.** Build-12 feedback was that three cards say a couple of words a parent
cannot decode — the same complaint the percentile explainer already answered,
so the answer had to be the same thing five times rather than five things.
Which tap opens it is not a style choice: a locked card exists to sell, and an
explainer laid over its tap would trade the paywall for a help sheet, so the
badge stays the smaller target there and the sell keeps the card. The key
prefixes follow the card because a `growth.info.*` family would scatter one
card's strings over two places in six JSON files.

**The unlocked card is a tap gesture, not a Button, and that is not a style
choice either.** A SwiftUI Button flattens its label into a single
accessibility element: wrapping the cards in one silently collapsed
`NutritionSection`'s three rows — built to read as one VoiceOver stop each, a
label and its status as one statement — into a wall of text. A `contentShape`
plus `onTapGesture` leaves the children as the card built them, and the
explainer stays reachable without sight through a named action on the card's
TITLE, not on the card: a container is not an accessibility element, and
whether an action attached to one reaches the elements inside it is a promise
this project has no way to verify — an accessibility feature nobody can check
is one nobody knows they have. A title is an element with certainty, and it is
where the "?" already is. The price is the
press bounce: animating a press would take a `DragGesture(minimumDistance: 0)`,
which fights the enclosing `ScrollView`. A card is not a button-shaped control,
so it does not need to bounce like one; a locked card, which IS a control, keeps
its Button and its bounce.

The badge is injected by `ExplainerCard` rather than drawn by each card,
because a card that draws its own "?" advertises an explanation nothing opens
the moment it is rendered anywhere else — which is exactly what the test render
dumps showed.

The nutrition copy says outright that **gain is the main signal and feeds and
nappies are context** — the 2026-08-25 rule, finally stated to the parent
rather than only enforced in `FeedingAdequacy`. A parent who reads "8 feeds a
day" beside a reference and is not told which line decides will invent the
multi-signal alarm in their own head, which is the exact fear that rule exists
to prevent.

## 2026-09-05 — The word a parent reads is split from the gate that fires

`FeedingAdequacy.Signal` keeps its three cases and its collapse of an
above-reference gain onto `.within`. Every parent-facing surface renders
`StatusWord`, which has four.

**Why.** The collapse is the breakdown gate and must not change (2026-08-25);
it is also the wrong vocabulary, and build 11 showed what that costs: the
Dashboard printed a +10267 g/week gain as "within the reference" in green
while the Growth screen, on the same data, said "above" it. A parent who sees
two verdicts on one number stops trusting both. Widening `Signal` would have
been the smaller diff and would have put the gate one `case` away from firing
on a thriving baby. Keep them separate.

## 2026-09-05 — Growth verdicts are measured against RECENT history, and against the weighing's own date

Three rules settled together, all of them about which moment a number
describes:

- `WeightVelocity` divides by real elapsed duration; whole days stay a label.
  Truncation only ever rounds the denominator down, so it only ever overstates
  gain — the one direction that can suppress the low-gain signal the feature
  exists for.
- `GrowthTrend` bounds its REFERENCES — peak and starting point — to the last
  180 days, and never its evidence gates, which read the whole scorable
  history. Unbounded, ordinary regression to the mean becomes a flag that no
  later weighing can ever clear; bounded the other way, a toddler weighed twice
  a year would have a card reading "not enough data" forever. One floor keeps
  the window usable — it always admits at least the two most recent weighings,
  however far apart, because those two are the current trajectory by definition
  — and beyond that **nothing reaches past the bound to find a reference**.
  That last rule is what keeps the displacement property true: every reference
  is inside the window or among the two newest readings, so the next weighing
  displaces it, which is precisely what the unclearable flag was not.
  A verdict also has to describe four weeks, and when the readings inside the
  bound cannot span that — a parent whose only recent weighings are days apart
  — the answer is `insufficientData`. Widening backwards to reach the span was
  tried and reverted: it let a tight recent cluster pull in a peak from a year
  earlier and flag an ordinary catch-down, unclearably, until the cluster grew
  four weeks wide.
  The remaining cost is narrower than "180 days": because of the
  two-most-recent floor the effective window is longer than the bound whenever
  weighings are sparse, so a fall between two readings 200 days apart IS
  reported. What escapes is a fall spread across three or more weighings, each
  step small enough that no eligible peak inside the window is a full threshold
  above the latest — where the threshold is `thresholdSpaces`, 1, 2 or 3 spaces
  by birth centile, not a flat two. That shape is outside NICE's scope, whose
  thresholds describe weeks to months. The bound is a judgement, not a
  published threshold — retune it knowingly.
- A single-value percentile is scored at the age on the WEIGHING date. Scored
  at today's age it drifts downward every morning the app is opened, which is
  movement the parent did not cause and cannot undo.

**Why record it.** Each of these is a place where the obvious implementation is
subtly wrong in the reassuring direction, and each was written the obvious way
first.

## 2026-09-05 — An upward centile crossing is reported, on a flat threshold, measured from the start

`GrowthTrend.crossingUp(spaces:)` fires at a rise of two centile spaces or
more, with `upwardCrossingSpaces` a flat 2 rather than `thresholdSpaces`, and
the rise measured from the first reading in the window rather than from its
lowest.

**Why report it at all.** The detector is downward-only by clinical design and
stays that way — a fast climb raises no flag. But its `.stable` case was
returned for ANY non-fall, and the card renders that as "Holding its centile
channel" behind a green tick. A baby that went from the 50th centile to the
99th was told it was holding its channel. Downward-only scope is defensible;
the wording claiming a bidirectional check was not.

**Why a flat two.** NICE scales the fall threshold by birth centile because a
baby born small has less room to fall before it matters. That argument has no
upward counterpart — nothing about being born on the 95th centile makes a rise
more or less worth naming — so borrowing the scaling would have been symmetry
for its own sake, and would have made a baby born small announce every ordinary
catch-up week.

**Why from the start, not the trough.** A dip that has climbed back to its
opening centile has crossed nothing, and measuring from the trough would
announce a recovery as a rocket — it would also have contradicted the existing
"a recovered dip is stable" rule one case away. There is deliberately no mirror
of the fall's "latest is the extreme" guard either: the from-start measurement
already collapses a recovered dip to about zero, while requiring the latest
reading to be the highest handed the green tick back to any baby whose final
weighing wobbled a little below the one before it.

## 2026-09-05 — The doctor-facing export carries measurements, not verdicts

> **Amended 2026-11-02**: the pediatrician report and
> its PDF print the WHO percentile NUMBER for weight and length. See the entry
> of that date. Everything else here stands.

`ExportGenerator` writes raw growth rows — date, weight, height, head — and no
percentile, gain band or centile-trend verdict. Verified, not merely observed:
the file references none of `Core/Growth`.

**Why.** A clinician reading the PDF has better instruments and their own
chart; an app's verdict in that document would be a second opinion nobody
asked for, printed with the authority of a record. If a verdict is ever added,
it must come from these same functions and no others — a second implementation
inside the exporter is how two surfaces start disagreeing.

`FeedingRhythm` is the other accepted exception in this area: it reads
CHRONOLOGICAL age at its call sites, unlike every growth reference. Left as
is, because it schedules a reminder cadence rather than reaching a verdict,
and a reminder is not measured against a table.

## 2026-09-05 — A count above its reference is never styled as an alarm

Nappy and feed references are floors with no ceiling. Exceeding one is
reassurance, so no surface may render it red, flagged or triangled; the
Dashboard's rings and `DiaperView`'s norm card are neutral above target and
neutral below it.

**Why.** `DiaperView` turned red with a warning triangle for a baby who wet
MORE nappies than the norm — clinically inverted, and in the one domain where
this app has to stay calm. The same reasoning covers `WeightVelocity.Band
.above`, which takes the neutral primary tint rather than the green "within"
tick: fast gain is not a worry, and it is not an achievement either. (Since
2026-11-04 every verdict word is in the text colour and the tier is a dot
before it; `.above` gets none.)

**Consequence.** The palette gained `BBAlert`, and red became a token instead
of the `#E05A5A` literal repeated across the growth cards. Having exactly one
name for it is the point: the colour now has a stated meaning — the growth
flags and the tails of the percentile chart, never a count — and a fourth
surface reaching for red has to justify itself against that sentence rather
than copy a hex code. Re-theming still means editing colorsets; there is now
one more of them.

## 2026-09-02 — Advancing on entitlement belongs to the paywall's HOST, not to its purchase button

`PlanPickerSection` has no `onPurchased` callback. `PremiumPage` observes
`store.isPremium` and calls `onPurchased()` from one place; `PaywallView`
observes nothing and navigates nowhere.

**Why.** The callback used to fire on the `isEntitled` TRANSITION inside the
button's closure — a deliberate fix so an already-entitled user who cancelled
the sheet did not advance. It was right about its own bug and wrong as the
ONLY advance path. Entitlement reaches the app four ways: a purchase, a
restore, `Transaction.updates`, and simply being subscribed before the screen
opened. A button closure sees the first. For the fourth — the case the owner
hit on build 9, with a sandbox subscription active — buying an owned product
raises StoreKit's "You are currently subscribed" alert and changes no state at
all, so there was no transition to fire on and no way out of onboarding but
the X.

**Also decided here.** Nothing in onboarding asked StoreKit who the user was,
so the paywall branched on an `isEntitled` that was `false` because it had
never been read. `hasResolvedEntitlements` makes that distinction explicit and
the selling half waits for it: a paywall must never sell on an unresolved
answer. And `purchase()` re-reads entitlements on `.userCancelled` and on a
thrown error, not only on success — a purchase that did not happen still says
nothing about what the Apple ID already owns.

**Consequence.** A new paywall host must observe `isPremium` itself. That is
the intended cost: the alternative — a callback that looks like it covers
purchase — is the arrangement that shipped this bug.

---

## 2026-09-01 — The onboarding loader runs after the permission ask, and the commitment CTA sits on the widget page

Onboarding order: Welcome → Name → Birth → Feeding → Growth → Fact →
Notifications → Widget → Generating → Paywall. «Создать мой трекер»
(`onboarding.widget.cta`, formerly `onboarding.fact.cta`) is the WIDGET page's
button; the Fact page ends with a plain `button.next`.

**Why.** `GeneratingPage`'s last step says smart reminders are being
configured — backwards while it ran before the permission ask (claiming a
permission that hadn't even been offered yet), so notifications had to move
ahead of the loader. The move only fixes the claim for a parent who taps
«Включить уведомления»: it is now honest for that path, and merely optimistic
— not backwards — for one who taps «Не сейчас», since the step still runs
without the permission it describes. With the loader last, its "your tracker
is ready" crescendo lands directly on the paywall instead of being spent on
two more info pages. The commitment CTA follows the loader it triggers: it
now sits on the last page before it, which also buys spacing between the
permission ask and the money ask (widget page + ~5s loader).

Consequence for anyone adding a page: the four pages after Growth are all
non-quiz, so `isQuiz` / `quizProgress` and the shared bottom nav are untouched
by any reordering among them — only the enum's case order defines the flow.

## 2026-09-01 — A permanent Growth teaser, and a gate on creating events only

> **Partly superseded 2026-11-20** (*Creating an event is free*): event
> creation is no longer gated, so the Consequence paragraph's single gate and
> padlocks are gone. The permanent teaser and free deletion stand.

> **Partly superseded 2026-09-22** (*The paywall's history promise becomes
> true*): "viewing … stay[s] free" no longer holds — free accounts see the last
> 15 days of activity lists. **Deleting is still free and still total**, and
> the reasoning below is why. Growth weighings remain exempt.

The Dashboard's Growth section always shows the latest weight and
`FeedingAdequacy`'s calm word for gain. The paid half — the weekly figure and
the percentile — sits behind a `LockedInsightCard` that never goes away. Event
CREATION asks for Premium at every entry point; viewing and deleting existing
events stay free.

**Why.** A free-first-days window was the alternative, and rejected: a section
that vanishes after two days reads as breakage, in the one domain where the
app must never frighten. A parent who has grown used to a calm word about
their baby's weight and then finds it gone does not conclude "my trial
expired". The permanent teaser is honest about what is paid without ever
withdrawing what was shown.

That rejection still stands, and the 2026-09-22 history window does not
contradict it — the distinction is *forever* versus *for a while*. A
free-first-days window takes something away on a date: it is there on day two
and gone on day three, which is the shape that reads as breakage. The history
window takes nothing away ever: the last 15 days are free on day one and on
day one thousand, and a row leaves the list by ageing out of it, one day at a
time, on a boundary the copy names. Nothing a parent is looking at vanishes
while they look at it.

Deletion in particular stays free because a paywall in front of it would hold
a person's own records hostage — the one thing a tracking app must not do. The
same reasoning is why the Growth screen's newborn red flags are free.

**Consequence.** Every creation path on the Events screen funnels through one
gate (`addEvent(_:)`): the four quick-add tiles wrote a `CustomEvent` straight
to the context, and left free they would have walked around the padlock two
rows above them. Adding a fifth tile means going through that function, not
around it. Each gated control carries a padlock badge — a control that looks
free and answers with a paywall is a bait-and-switch.

The free line reads `assessment.gain` and nothing else, so the 2026-08-25 rule
holds on the Dashboard too. `DashboardGrowthSummary` is a pure function for
exactly that reason: the rule is testable without a simulator.

---

## 2026-09-01 — The widget gets a second, guarded colour catalog

`WidgetResources/Colors.xcassets` duplicates the brand colorsets, and the
pre-build script fails the build when it drifts from the app's catalog.

**Why.** The widget extension bundled no catalog at all, so its gradient was
two hex literals with no dark variant — and the literals had been copied from
README's documented palette, which was itself wrong, rather than from the
shipped colorsets. Sharing the app's catalog is not available: its path is
inside the tree the app target scans, which is exactly the arrangement that
once made XcodeGen dedupe the references and ship an `.appex` with no
Resources build phase. A shared Swift constants file was rejected for putting
the palette back into source, against the 2026-07-21 decision.

**Consequence.** Re-theming stays a colorset edit, but it is now two colorset
edits plus the copy the error message spells out.

---

## 2026-08-28 — Every Dynamic Type scale goes through `BBTheme.Typography`

A bare `UIFontMetrics.scaledValue(for:)` anywhere in the app is a defect, and
the rule covers layout metrics as much as fonts.

**Why.** The form with no trait collection reads the *device* content size and
ignores the SwiftUI environment. So `.dynamicTypeSize(...accessibility2)` at
the app root — which only sets the environment — capped nothing it sized: a
card measured 774pt at AX5 against 442pt at AX2, under a ceiling that was
doing nothing. `NutritionSection`'s icon column was a second, independent
instance of the same call, and it kept growing after the text had stopped.

**Consequences.** The ceiling lives in one constant,
`Typography.maxContentSizeCategory`, from which `BabyBloomApp` derives its
modifier, so the two cannot drift apart again. The AX2 ceiling itself is a
deliberate MVP compromise — raising it means per-screen relayout across the
app and is a separate task, not a constant edit. And a render dump above AX2
now produces the AX2 image: the filename records the device setting, not the
rendered size.

## 2026-08-27 — Prices, savings and trial lengths are never written in source

The paywall derives all three from `Product` — `displayPrice` and
`subscriptionInfo?.introductoryOffer`.

**Why.** The products are configured in 175 territories. Any constant in the
source is correct in one of them and wrong in the rest, and a hardcoded
percentage turns a price change in App Store Connect into a screen
advertising a discount it does not give. The 52% yearly saving is arithmetic
over two fetched prices, not a number someone typed.

## 2026-08-25 — Weight gain is the only trigger in `FeedingAdequacy`

Feeding frequency and wet-nappy counts are context. If gain sits within the
reference, the app says nothing, whatever the other two signals say.

**Why.** This is the clinical spine of the feature, not a tuning choice. A
multi-signal alarm invents problems out of secondary signs and frightens
parents who are already frightened; the reference tables exist precisely so
the app can stay quiet when it should. Do not "improve" this into an
any-signal-fires rule.

## 2026-08-25 — Entries carry a `baby` link, but nothing scopes queries by it

Every entry type has a `baby` relationship with a cascade delete rule, and no
`@Query` in the app filters on it.

**Why.** The link exists so `Baby`'s cascade rules mean something — without it
deleting the baby left orphaned history. Scoping is a separate concern: the
app is single-baby by construction (onboarding creates one, every screen reads
`babies.first`). Multi-baby support is therefore not a model change but a
change to every query in the app, and pretending otherwise would leave a
half-migration nobody can finish safely.

## 2026-08-26 — Test hooks that wipe data or grant entitlement gate on `targetEnvironment(simulator)`, never `DEBUG`

`-BBSeedScenario` and `-BBForcePremium` are compiled out of anything but a
simulator build. (Decided and verified during feeding-weight-link; reached
`main` inside PR #17's squash, `76f1ac4`, not under its own commit.)

**Why.** `DEBUG` is false in a release-optimized QA build, which is still a
real build on a real device. No shipped binary may carry a path that wipes a
person's data or hands out a paid entitlement. The hooks are product code and
that is accepted: without `-BBForcePremium`, an assertion on a gated card
passes whether the paid card works, throws, or renders blank — the half of the
app people pay for would be structurally untestable.

## 2026-08-24 — The `appLanguage` choice travels through the App Group

`LocalizationManager.setLanguage` mirrors the choice into the suite
`group.com.nenita.app`; resolution order is launch argument → App Group →
this process's own defaults → device default.

**Why.** The widget runs in its own process and cannot see the app's
`UserDefaults.standard`. The legacy step keeps upgrading users' choice. The
launch argument must be read explicitly via `volatileDomain(forName:)`,
because the argument domain's precedence applies only within
`UserDefaults.standard` — the App Group is a separate store and would
otherwise shadow the `-appLanguage` argument that e2e flows depend on.

## 2026-08-09 — Brand is per-language, not global

Bitty (en) / Ночка (ru) / Nenita (es). App Store Connect app name
"Bitty: Baby tracker", app id 6799234275, primary locale en-US.

**Why.** A tender, native-sounding name in each language is the point of the
product's voice; the selection criterion was tenderness of sound, not legal
cleanliness or global recognisability. One global name was explicitly
rejected.

**Mechanism.** One token `brand.name` in `en/ru/es.json` and the widget
copies, plus per-locale `Resources/{en,ru,es}.lproj/InfoPlist.strings` for
`CFBundleDisplayName`. Russian copy must decline the name («в Ночку»).

## 2026-09-01 — One brand badge, one onboarding ground

`BBLogo` is never placed raw. Every appearance goes through `BrandMark`,
which clips the square app-icon art to a circle so its own opaque background
becomes the badge fill.

**Why.** The art was dropped raw into four places at four sizes; each read as
a screenshot of the app icon rather than a mark, and the four drifted apart
independently. One component makes the badge a decision instead of an
accident, and it retired the last wreath glyph from the paywall hero along
the way.

**Also decided here.** The onboarding backdrop is rendered ONCE, by
`OnboardingView`, as `OnboardingBackground` behind the page switcher — so
onboarding pages must not paint an opaque ground of their own, or they punch
a hole in it. Any page added to the flow inherits the backdrop by doing
nothing. `OnboardingBackground` drifts on a `repeatForever` animation, which
means Maestro's `waitForAnimationToEnd` has nothing to settle on during
onboarding; no flow uses it there today, and none should start.

## 2026-08-09 — Bundle ID, App Group, iCloud container and target names stay `com.nenita` / `BabyBloom`

**Why.** They are baked into existing stores; renaming them means data loss
for anyone already using the app. The cosmetic mismatch with the brand names
is accepted permanently — do not propose a "cleanup" rename.

## 2026-07-21 — The palette is fully tokenized in the Asset Catalog

All colours are colorsets with light and dark variants, reached through
`BBTheme.Colors`.

**Why.** Re-theming used to be a source-wide edit. It is now: colorset edits,
the two splash PNGs, and the hex constants in `ExportGenerator` — the PDF
renderer cannot read the Asset Catalog, so it is the single accepted
duplication.

**Also decided here.** The splash plays on every cold launch: no
`hasShownSplash` flag, and the launch screen is colour-only. Splash art is the
design PNG with its text band stitched out (`docs/design/*-notext.png`).

## 2026-07 — All UI strings go through the JSON `LocalizationManager`

`NSLocalizedString` is called exactly zero times.

**Why.** One JSON per language keeps the three locales and the widget's
physical copies in parity, and makes adding a language a mechanical change the
compiler can check (`SupportedLanguage` switches are exhaustive). The dead
`Localizable.strings` files were deleted in PR #14; the three
`InfoPlist.strings` remain live and drive the per-language app name.
