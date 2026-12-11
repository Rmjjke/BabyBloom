# M6 — Day plan: Home and sleep logging, the plan, schedule and reminders screens, onboarding (design note)

status: working, 2026-12-01; §§ 1–11 cover Home and logging, § 12 the plan screen, § 13 the schedule screen, § 14 the sleep reminders, § 15 the onboarding
decisions: the card reads the plan and computes nothing; one state and at most one notice at a time; a planned time carries "≈" and is rounded to 5 min, a fact is exact; no text tells a parent to wake a baby; no colour, icon or motion is the only cue; nothing here is locked or marked Premium
reference: `teamdocs/design/design-system.md`
triggers: a card state or notice added, removed or reordered; a question's condition or button changed; a control added to the logging block; `ActiveTimerCard`, `SleepTimerCard`, `AddSleepSheet`, `SwipeToDeleteRow` or `WeeklyHiddenLine` restyled; a row, switch, default or choice on the schedule or reminders screen changed; an onboarding page added, removed or moved
check: `grep -rnE 'struct BB(NextSleepCard|SleepLogBlock|NoticeCard|PlanRow|SleepQuestionSheet|UndoLine|ScheduleTimes|ScheduleFit|NapCountRow)' BabyBloom` → nine components once built; with the flag off, Home, the Sleep tab and the add sheet are those of 1.4.0

Drawn by hand. Sizes are targets, checked on the first render.

**Copy.** The English in the wireframes and tables is working text, **not final**. The layouts were checked with working strings in English, Russian, German and Finnish (§ 9); for some strings only English and Russian exist. The other eleven languages were not measured, except the hero's times (§ 2.3). A text marked † is a placeholder with no working string yet; § 11 lists these. The final strings are in the localization files. They decide the words and punctuation, and which optional parts a notice or an alert has. A text that changes under the flag gets a new key, and the 1.4.0 key stays while the flag exists.

**Type metrics.** The app sets no line spacing: a line is 1.177 × the point size. Tracking is 0 in every row below, in every language. Text scales to AX2, the app's ceiling, and every box height is a minimum. The AX2 sizes were measured with iOS 26.3's font metrics and are rounded to a point.

| name here | size, weight, design, style it scales with | line at Large | AX2 size / line |
|---|---|---|---|
| title | 18 semibold default, `.headline` (`BBSteppedText`, title3) | 21.2 | 33 / 38.8 |
| hero | 28 semibold rounded, monospaced digits, `.title2` (`metric`) | 33.0 | 47 / 55.3 |
| timer | 36 semibold rounded, monospaced digits, `.largeTitle` (`BBElapsedTimer.defaultFont`) | 42.4 | 50 / 58.9 |
| button | 17 semibold rounded, `.body` (`BBButtonLabel`) | 20.0 | 31 / 36.5 |
| field | 17 regular rounded, `.body` | 20.0 | 31 / 36.5 |
| value | 17 medium rounded, `.body` | 20.0 | 31 / 36.5 |
| figure | 17 semibold rounded, monospaced digits, `.body` (`metricSmall`) | 20.0 | 31 / 36.5 |
| text | 15 regular rounded, `.body` | 17.7 | 27 / 31.8 |
| action | 15 semibold rounded, `.body` | 17.7 | 27 / 31.8 |
| label | 13 medium rounded, `.footnote` | 15.3 | 24 / 28.2 |
| undo | 16 regular (sentence) and 16 semibold (button) rounded, `.callout` | 18.8 | 30 / 35.3 |

**Numbers and times.** A clock time comes from the app's time formatter: the app's language, and the device's 12- or 24-hour clock. "≈" and its value, a number and its unit, and a time and its AM/PM are held together with no-break spaces, set by the code that writes the phrase.

- **A planned time, and an amount taken from the plan,** are rounded to 5 min and carry "≈". A fact is exact and has no "≈".
- **An amount still ahead** that is under 5 min reads as the word "soon". A clock time never turns into "soon".
- **An amount already past the plan** that is under 5 min shows no line. "Soon" would be untrue there.
- **A preposition before a clock time** is used only where it is right for every hour in that language ("Move Bedtime to 8:45 PM"). Otherwise the text is a label and a value («Перенести отбой: 20:45»).

## 1. Home

Order with the flag on (`VStack`, spacing xl 32, side gutter md 16, as today):

1. header
2. running feeding timer: today's `ActiveTimerCard`, unchanged; absent when no feed runs
3. **day group**: `VStack(spacing: md 16)` of the next-sleep card (§ 2), the next-feeding line (§ 4) and one notice (§ 5). Only the card is always there; an absent part leaves no gap
4. medications
5. weekly summary
6. offer
7. quick actions, today, events, growth, progress

- A running sleep shows on the next-sleep card only. The sleep row leaves the active timers section, so the section is absent when no feed runs.
- The day group is one `VStack` so its three parts read as one thing. Its 16 pt gaps sit inside Home's 32 pt rhythm.
- The Today sleep tile and the sleep quick action still open `SleepQuickSheet`. It wraps the Sleep tab's view, so it has the same logging block (§ 3.5).
- Any sheet or alert opened from the card, the notice or the logging block counts as open in `anySheetOpen`. The offer waits for it.
- iPhone 320 pt: card 288 wide, content 256. iPad: the card keeps Home's own width, as the cards around it do.

## 2. Next-sleep card: `BBNextSleepCard`

### 2.1 Box and parts

```
AWAKE (layout "next")                     ASLEEP
┌────────────────────────────────┐       ┌────────────────────────────────┐
│ Next sleep                     │       │ Sleeping now...                │
│ Planned nap                    │       │ 00:42:10                       │
│ ≈ 1:20 PM                      │       │ Sleep Type              Nap ⌃⌄ │
│ ▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░       │       │ ▓▓▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░       │
│ In ≈ 1 h 40 min                │       │ Planned end: ≈ 2:40 PM         │
│ [        Fell Asleep         ] │       │ [          Woke Up           ] │
│ Earlier…                   (…) │       │ Earlier…                   (…) │
│ ────────────────────────────── │       │ ────────────────────────────── │
│ Day Plan                     › │       │ Day Plan                     › │
└────────────────────────────────┘       └────────────────────────────────┘
      (…) on an awake card only while "Continue Timer" applies (§ 3.4)
      320 pt phone: the title and the timer stack; on a wider phone they
      share a line when both fit
```

The card is **not one tap target**: it holds buttons. Content is leading, full width, top to bottom:

| part | spec |
|---|---|
| box, awake | `bbCard()`: BBSurface, radius md 16, `card` shadow, 1 pt top highlight; padding md 16 |
| box, asleep | fill BBSleep@0.08 over BBBackground, radius md 16, stroke BBSleep@0.3 at 1.5 pt, no shadow; padding md 16. Width and padding do not change with the state |
| content | `VStack(alignment: .leading, spacing: md 16)` of: state group · logging block (§ 3) · the state's own action (§ 2.4), if any · plan group |
| state group | `VStack(alignment: .leading, spacing: sm 8)`; its parts depend on the layout (§ 2.2) |
| title | title, BBTextPrimary; a header for VoiceOver |
| hero label | label, BBTextSecondary; xs 4 above the hero, in one `VStack` with it; wraps |
| hero | hero, BBTextPrimary; `lineLimit(1)`, `minimumScaleFactor(0.7)`, as the timer's digits; never broken, and whole down to that scale (§ 2.3) |
| bar | 8 pt high, full content width, radius 6. Track BBPrimary@0.12, fill solid BBPrimary from the leading edge (mirrors with the layout direction). Hidden from VoiceOver |
| line | text, BBTextPrimary in layouts "asleep" and "something to settle", BBTextSecondary in "next" and "empty"; wraps, no line limit. A whole line or sentence of its own, so it starts with a capital where the language uses one |
| value rows | `BBValueRow(.byFit)`, sm 8 apart: text in BBTextSecondary beside figure in BBTextPrimary. At accessibility sizes the value is under the label, 4 apart |
| plan group | `VStack(spacing: 0)`: `Divider()` at full content width, then the plan row |
| plan row | one `Button`, full content width, min height 44, the whole row is the target (`contentShape(Rectangle())`), `BBScaleButtonStyle`: action text "Day Plan" in BBPrimary, `Spacer(minLength: sm 8)`, `chevron.right` 13 semibold in BBTextSecondary (decorative). Wraps beside the chevron. Pushes the plan screen in Home's stack |

### 2.2 Layouts

| layout | states | state group, top to bottom |
|---|---|---|
| **asleep** | 1, 2 | title and timer (`BBTimerFit`: beside while both fit, else stacked sm 8 apart, always stacked at accessibility sizes) · type control (§ 3.3) · bar when the plan gives this sleep an end · line when there is one |
| **next** | 6, 7, 8, 9, 10, 14 | title · hero label and hero · bar in 6–9 · line when there is one |
| **something to settle** | 3, 4, 5, 12, 13 | title · line when there is one · value rows. No hero and no bar: a large number would claim what the app does not know |
| **empty** | 11 | title · hero label and hero · line. No bar: there is no waking to measure from |

- **Asleep, no plan for this sleep:** no bar and no line, in state 1 and state 2 alike. State 2's title says what it is.
- **Asleep on a 320 pt phone:** the title and the timer stack at Large too. "00:42:07" takes 158.9 of the 256 pt, so at most 97 is left for a title, and the narrowest measured title needs 111.9.
- **Bar, asleep:** elapsed ÷ planned length, capped at full. Past the plan it stays full in the same colour: nothing turns red or pulses.
- **Bar, next:** time awake ÷ the planned window, capped at full.

### 2.3 The fourteen states

The plan names the state; the card draws it. "Planned" means "≈" and rounded to 5 min. "Exact" means as logged or as the parent set it.

**The numbers are names, not an order.** Where the conditions of two states hold, the earlier in this check order wins: **2 → 1 → 11 → 3 → 4 → 13 → 12 → 14 → 5 → 10 → 6 → 7 → 8 → 9**. The exact conditions belong to the plan's code. State 2 is a running sleep that is joined to the night. Night waking (3) runs from the night's start to the morning edge, the earlier of 06:00 and the schedule's wake time. Early morning (4) runs from the morning edge to the planned wake.

| # | state | layout | title | hero label → hero | bar | line / value rows | own action |
|---|---|---|---|---|---|---|---|
| 1 | sleep running | asleep | Sleeping now... | — (timer, exact) | if planned | "Planned end: ≈ 2:40 PM"; past the plan "Longer than planned: ≈ 25 min"; under 5 min past it, no line | — |
| 2 | topping up the night | asleep | Night sleep continues | — (timer, exact) | if planned | as state 1, when the plan gives this sleep an end; otherwise none | — |
| 3 | night waking | settle | Awake during the night | — | — | "This waking is part of the night."† · value row "Woke up"†: exact | — |
| 4 | early morning | settle | Awake earlier than planned | — | — | no line (the title says it) · "Woke up"†: exact · "In your schedule": exact | — |
| 5 | a sleep may be missing | settle | A sleep may be missing | — | — | "It has been a long time since the last logged sleep."† · "Last woke up"†: exact | Add Sleep |
| 6 | time to sleep | next | Time to sleep | Planned nap (or Planned bedtime) → planned time | full | "≈ 20 min after the planned time"; under 5 min past it, no line | Put Down Now |
| 7 | woke up recently | next | Woke up recently | Planned nap (or Planned bedtime) → planned time | yes | "In ≈ 1 h 50 min"; under 5 min "Soon" | — |
| 8 | soon | next | Sleep soon | Planned nap (or Planned bedtime) → planned time | yes | "In ≈ 15 min"; under 5 min no line, because the title already says "soon" | — |
| 9 | next sleep | next | Next sleep | Planned nap, or Planned bedtime when no nap is left → planned time | yes | "In ≈ 1 h 40 min"; under 5 min "Soon" | — |
| 10 | the first day | next | The first day with the plan | Next sleep → planned time | — | "Counted from the last sleep and the usual time awake at this age."†; once the next sleep's planned time (a nap's or the bedtime's) is 5 min or more past and no sleep runs, state 6's "≈ 20 min after the planned time" in its place. Under 5 min past it, as before | — (no Put Down Now on a first day, even past the time) |
| 11 | empty | empty | Next sleep | Planned nap (or Planned bedtime) → the schedule's next slot, planned time; from 5 min past that time the hero label reads "In the plan" over the same time | — | "Log the last wake to make the plan more accurate." | Add Sleep |
| 12 | day not started | settle | The day hasn't started yet | — | — | "The last sleep is logged as a nap. Was it the night?"† · "Last sleep"†: its exact start–end | Change to Night Sleep |
| 13 | night not logged | settle | Last night isn't logged | — | — | "Add it, and the day is counted from the morning."† | Add Sleep |
| 14 | night only: above the table's range, or the nap count set to 0 | next | Night Sleep | Planned bedtime → planned time | — | "The plan shows only the night."† One text, true of both causes | — |

- **Where the words go.** A working string that joins a label and a time, such as "Planned bedtime: ≈ 8:00 PM", is drawn as the hero label and the hero. "Next sleep: ≈ 1:20 PM" is drawn as state 9's title and hero, and in state 10 as the hero label and hero. "Planned end: …" and "Longer than planned: …" stay whole, as the line. "Planned bedtime" labels a planned time, and plain "Bedtime" labels an exact one.
- **State 10 past its time.** The check order puts 10 before 6, so a first day whose next sleep is overdue stays state 10, with its title, hero label and hero: the planned time is not moved and not hidden. Only the line changes, so the card never shows a past time as still to come. No string is added: the amount is state 6's line, rounded the same way.
- **Softer texts** are chosen by the plan's weak-evidence mark, which the plan sets for ages under 4 months. The states, geometry, bar and buttons stay the same. Only states 6 and 10 change a part:
  - State 6's title is "It may be time to sleep", its hero label is "In the plan" over the same planned time, and it has no line, so the planned time shows once.
  - State 10, once its time is 5 min or more past: the hero label is "In the plan" over the same planned time, and the line stays the explanation sentence. No amount is shown.
  - State 8's title is "Sleep may be soon". Its line is hidden under 5 min, as in the ordinary version.
- **State 1 and hint 7 (§ 5) can both show how far a sleep is past its plan. Both stay.** The parent can hide the hint, but not the card, and the amount is hint 7's main fact. Both use **one value from the plan, rounded once**, so they never differ.
- **Why the hero is a clock time, with the amount in the line.** A clock time stays the same while the plan does, and it is short in every language. The amount changes as time passes, so it is in a sentence that can wrap.
- **Does it fit?** The phone's 12-hour clock can be on in any language. Times at minute 45 were measured in all 15 languages on that clock, for 256 pt of content. Widest is es "≈ 12:45 p. m.": 171.6 pt at Large and 284.8 at AX2, so it draws at 0.90 there. At AX2, ko (264.0), ja and zh-Hant (261.6 each) draw at 0.97–0.98; the others fit at full size (en 254.8). With the working strings' times, "≈ 12:55 PM" is 151.4 / 251.7, and the 24-hour times in ru, de and fi are 104.0 / 172.9: all at full size. The 0.7 floor is not reached. The strings were measured outside the app, so the first render checks the app's own times.
- **Why not `BBSteppedText` for the hero:** it can break a ja or zh-Hant time between characters, so the time would wrap instead of shrinking.
- **The timer:** "10:42:07" is 158.9 pt at Large and 219.1 at AX2, so on its own line it fits both the 256 pt here and the Sleep tab's 240.
- **Words:** "usual", never "norm". The card never says "personal", "learned" or "your baby's rhythm". No text discourages a night feed.
- **A baby's name**, where a string uses one, stands first as a label and is not declined.
- **With sleep notifications refused in iOS**, the card does not change.

### 2.4 A state's own action

`VStack(alignment: .leading, spacing: sm 8)`: an explanation where the table below has one (text, BBTextSecondary), then a full-width `BBSecondaryButton` (min height 56, radius lg 24, BBPrimary@0.10 over BBSurface, stroke BBPrimary@0.30 at 1.5 pt; button type in BBPrimary; no icon). It follows the logging block, so the card keeps one primary button, and the state's own action is always in the same place after it. No asleep state has an own action.

| action | states | explanation | does |
|---|---|---|---|
| Put Down Now | 6 | "Plans the rest of the day from now. It does not start the timer."† | re-plans the rest of the day from this moment and **starts no sleep** |
| Add Sleep | 5, 11, 13 | — | opens the add sheet (§ 7.1). From 13 the type is set to night |
| Change to Night Sleep | 12 | — (the line asks) | changes the named sleep's type to night; the state is read again. It has the same name as the day-or-night question's button (§ 6), because it does the same thing |

### 2.5 Light, dark, and contrast

Colours come from the Asset Catalog; nothing is drawn for one theme only. Ratios (light / dark):

| pair | where | ratio |
|---|---|---|
| BBTextPrimary on BBSurface | awake text, sheets' rows, notice titles | 14.28 / 14.07 |
| BBTextSecondary on BBSurface | labels, lines, chevrons, notice text | 5.62 / 6.12 |
| BBTextSecondary on BBBackground | the line under a question's button | 5.12 / 6.82 |
| BBPrimary on BBSurface | text actions, menu values | 5.62 / 6.16 |
| BBTextPrimary on the sleep wash | asleep title, timer, line | 12.42 / 14.09 |
| BBTextSecondary on the sleep wash | plan row's chevron | 4.88 / 6.13 |
| BBPrimary on the sleep wash | "Earlier…", "More", "Day Plan", the type's value | 4.89 / 6.17 |
| BBPrimary on the secondary button | own action, question sheets' choices | 4.91 / 5.23 |
| BBOnPrimary on the primary button, its 0.9 end | "Fell Asleep", "Woke Up" | 4.60 / 5.78 |
| bar fill against its track, on the surface | awake | 4.78 / 5.04 |
| bar fill against its track, on the wash | asleep | 4.19 / 5.05 |

Every text pair is above 4.5:1; every bar pair is above 3:1. BBSleep is a wash and a stroke, never text. BBAlert and platform red are not used on the card.

### 2.6 AX2

- Everything stacks: the timer under the title, every value under its label, the type's value under its label. The card scrolls with Home and has no inner scroll.
- There are no chips. The earlier times are rows in a sheet (§ 3.2).
- The title wraps between words and steps down only when one word is wider than its column; no measured title steps down (§ 9). The hero shrinks as a whole (§ 2.3). Other text wraps at spaces. Text in which one word can be wider than its column uses `wordFitTypesetting()`.
- Order never changes with size: the primary button always comes before the notice.

### 2.7 Motion and VoiceOver

- State change: `easeInOut(0.25)`. Bar: `spring(response: 0.6, dampingFraction: 0.8)` on a change. Press: `BBScaleButtonStyle`. Reduce Motion: states and bar change with no animation. Nothing loops.
- Order: title (header) → in an asleep state the timer and the type control, otherwise the hero label and hero as one element → line, value rows → block → own action → "Day Plan". The timer is one element; it is read when focused, not every second. "≈" is read as "about".
- A state change that the parent did not cause is announced once, as the new title, only while Home is in front and no sheet is open. A minute passing is not announced. After "Fell Asleep" or "Woke Up", focus moves to the new title; if a question sheet opens, it goes to the sheet's title instead.
- Identifiers: `home.next_sleep`, `home.next_sleep.title`, `home.next_sleep.hero`, `home.next_sleep.line`, `home.next_sleep.action`, `home.day_plan`. The state's number is not read out.

## 3. Logging block: `BBSleepLogBlock`

### 3.1 Buttons

`VStack(alignment: .leading, spacing: sm 8)`:

| part | spec |
|---|---|
| primary | `BBPrimaryButton`, full content width, min height 56, radius lg 24. Awake "Fell Asleep", asleep "Woke Up". One tap saves the current time. No icon, so the label gets the whole width. Its length budget is § 9's first two rows; the Sleep tab's is the tighter. Identifier `sleep.log.primary` |
| second row | `HStack(spacing: sm 8)`: "Earlier…", `Spacer(minLength: sm 8)`, "More" when it has an item |
| Earlier… | action text in BBPrimary, min 44 × 44, leading, whole frame is the target, `.plain` style; wraps. Identifier `sleep.log.earlier` |
| More | a `Menu`; `ellipsis.circle` 22 regular in BBPrimary in a 44 × 44 frame, the whole frame is the target. The glyph stays at 22 pt and the VoiceOver label is "More sleep actions". Identifier `sleep.log.more` |

| | awake | asleep |
|---|---|---|
| "Earlier…" logs | when the baby fell asleep | when the baby woke up |
| "More" | "Continue Timer", only while it applies (§ 3.4); otherwise no button | "Change Start Time" · "Cancel Sleep" |

The block's controls are disabled while a save is in progress, so a second tap saves nothing.

### 3.2 "Earlier…" sheet

An `entrySheet`: medium and large detents, opening large at accessibility sizes, visible drag indicator, content in a `ScrollView`. `bbSheetTitle`: "Fell Asleep Earlier" or "Woke Up Earlier". Bar: `BBBarButton(.cancel)`, leading: a row saves, and leaving the sheet saves nothing. While "Exact Time" is open, the bar also has `BBBarButton(.save)`, trailing, with the pinned "Save", as in the app's entry forms.

- **Rows:** one `VStack(spacing: 0)` on BBSurface, radius md 16, `card` shadow, padding md 16 at the sides, `Divider()` between rows. Each row is a `Button`, min height 56, vertical padding sm 8, and the whole row is the target. "5 min ago" (value, BBTextPrimary) sits beside its exact clock time (text, BBTextSecondary) in `BBValueRow(.byFit)`, stacked 4 apart at accessibility sizes.
- **Two taps in all:** "Earlier…", then a row. The row saves and closes the sheet.
- **Which rows:** 5 and 10 min ago by default, the shortest first. When waking up, a time at or before the running sleep's start is left out. If every time is left out, "Exact Time" is the only row, already open.
- **"Exact Time"** is the last row: value text in BBTextPrimary, `chevron.down` 13 semibold BBTextSecondary. It opens, with `easeInOut(0.25)` (none with Reduce Motion), a `BBLabeledDateTimePicker` (§ 7.1's picker box, md 16 below the rows). `BBSheetFooter` then shows `BBPrimaryButton` "Save". VoiceOver says expanded or collapsed, and its focus moves to the picker.
- The picker allows no future time. When waking up, it allows no time before the running sleep's start. The checks of § 8 run on every row and on the picker.
- Counts come from a plural family, never from a number joined to a word.
- Identifiers: `sleep.earlier.<minutes>`, `sleep.earlier.exact`, `sleep.earlier.save`.

### 3.3 Type of a sleep

- **Running sleep:** a labelled `Menu` with "Nap" and "Night Sleep" (`sleep.type.nap`, `sleep.type.night`). `BBValueRow(.byFit)`, min height 44: label "Sleep Type" (`form.sleep_type`; text, BBTextPrimary) beside the value (value type, BBPrimary) with `chevron.up.chevron.down` in `.footnote`, xs 4 apart. The value and its chevron are the menu, at least 44 × 44. At accessibility sizes the value is under the label, 4 apart.
- VoiceOver: one menu button with the label "Sleep Type" and the current type as its value; the visible label is hidden from VoiceOver. Identifier `sleep.type.menu`.
- A change is saved at once, and the plan and the Live Activity are read again. It opens no question.
- **Finished sleep:** the type tiles of the edit sheet (§ 7.3).
- **The type on a record** (the running card, history rows, the edit sheet, alerts, question sheets) is the type the record stores, even where the plan counts it otherwise. Example: a finished "Night Sleep" that began from noon on and ended before 17:00 counts as a nap, but its record still reads "Night Sleep".

### 3.4 Running sleep's "More" and "Continue Timer"

- **Change Start Time:** a form: a sheet with `bbSheetTitle` "Change Start Time", one `BBLabeledDateTimePicker` "Start", set to the saved start and allowing no future time, and `BBSheetFooter` with "Save". Bar: `BBBarButton(.cancel)` and `BBBarButton(.save)`, as in the app's entry forms. Medium and large detents, large at accessibility sizes. The checks of § 8 run on save.
- **Cancel Sleep:** an alert. Title "Cancel this sleep?", message "The timer stops and nothing is saved." Buttons: "Keep the Timer" (`.cancel`) and "Cancel Sleep" (`.destructive`, because it discards a record). The first button is not worded "Cancel": next to "Cancel Sleep" it would say the opposite of what it does.
- **Continue Timer:** in the awake block's "More", while the newest sleep ended up to 2 hours ago and no sleep runs. It reopens that record from its own start, with its type, place and Live Activity, and removes its end time. It asks nothing: the end can be set again with "Earlier…". When the 2 hours end, "More" goes; if its menu is still open then, choosing the item changes nothing. The same label is on the question sheets (§ 6), because the button does the same thing.
- Only the newest sleep can go back. An older one would run over the sleep after it.
- Why it is in "More": it stays two taps from Home for its 2 hours, with no extra control for the rest of the day.

### 3.5 The Sleep tab (flag on)

- The same block and type control are on the Sleep tab, and in `SleepQuickSheet`, which wraps that view. The start tiles are not shown.
- **Place:** the block stands where the start tiles were, above the history. "The button above" in the empty history's text is therefore the block's primary button, not an add button.
- **Awake:** `bbCard()`, padding md 16, with the block only. **Asleep:** today's `SleepTimerCard` box (padding lg 24, radius lg 24, BBSleep@0.08, stroke BBSleep@0.3 at 1.5 pt), `VStack(alignment: .leading, spacing: md 16)` of title and timer, type control, block. No plan bar, line or state action: those are the next-sleep card's, on Home.
- **The way to the plan:** straight under that card, md 16 below it, a separate `bbCard()` (padding md 16) holds the next-sleep card's "Day Plan" row as it is (§ 2.1). It pushes the plan screen (§ 12). It shows awake and asleep alike, so it never moves. It is outside the asleep wash, so its contrast is the surface's. Identifier `sleep.day_plan`.
- **Today's caption (flag on only):** Today's two tiles count the sleep day, as Home's tile does: last night whole on this morning, tonight's night on tomorrow, while the History list below stays records by start time. So one short sentence names that span. It stands straight under the section title "Today", xs 4 below it, and the tiles stay md 16 below the caption. Type: 15 regular rounded relative to `.body` (17.7 pt line), BBTextSecondary (5.12 / 6.82 on BBBackground), letter-spacing 0, leading, `wordFitTypesetting()`, wrapping onto more lines with no limit and never cut. It is plain text, not part of the header and not a button. VoiceOver reads it after "Today", before the tiles. Identifier `sleep.today.caption`. The words are Content's. With the flag off there is no caption, because the tiles count records by start time, as in 1.4.0.
- The FAB and the bar "+" still open the add sheet. On a 320 pt screen the asleep card's content is 240 pt wide, the narrowest place for the block; § 9 has its length budget.

## 4. Next-feeding line

```
┌────────────────────────────────┐       ┌────────────────────────────────┐
│ Next feeding        ≈ 3:40 PM  │       │ Last feeding          1:10 PM  │
└────────────────────────────────┘       └────────────────────────────────┘
  the forecast's time is ahead             the forecast's time has passed
```

| part | spec |
|---|---|
| box | `bbCard()`, padding md 16, full width, directly under the next-sleep card |
| content | `BBValueRow(.byFit)`: label (text, BBTextSecondary) beside the time (figure, BBTextPrimary); under when they do not fit on one line and at accessibility sizes, 4 apart |
| time ahead | "Next feeding", from the forecast the app already has (`FeedingRhythm.nextFeed`); "≈" and rounded to 5 min. Why rounded: "≈" then means the same precision everywhere on Home. The line adds no forecast logic of its own |
| time passed | "Last feeding" and the start of the feeding the forecast counts from: an exact time with no "≈". The change follows the forecast's own time, before rounding |
| tap | none, and no chevron: feeding is logged from the quick actions |
| VoiceOver | one element: "Next feeding, about 3:40 PM", or "Last feeding, 1:10 PM". The change is not announced. Identifier `home.next_feeding` |

- **Absent** when there is no forecast, from 12 months (counted from the birth date), and once the feeding it names began more than 12 hours ago. No placeholder.
- **After its time** the line states a fact. It has no count and no "late" wording, and does not say that it is time. The box and colours stay the same, and nothing turns red.
- **While a feed runs** the line follows the same rules. The forecast counts from the start of the newest feeding, a running one included, and the line does not repeat the running timer.
- The widget keeps its own words.
- **Fit:** in Russian the label alone is 165.3 pt at Large. With the 24-hour value (64.3) and an assumed 24 pt of gaps the row needs 253.6 of 256, so it only just fits. With a value as wide as the English 12-hour one (93.5) it needs 282.8, so the value goes under. Both layouts are correct; nothing is shortened to stay on one line.
- No string on this line tells a parent to feed, wait or wake a baby.

## 5. Notice: `BBNoticeCard`

```
the plan does not fit the schedule        a hint
┌────────────────────────────────┐       ┌────────────────────────────────┐
│ The day plan doesn't fit this  │       │ The last nap was shorter   (…) │
│ schedule                       │       │ than planned. The next one     │
│ The plan needs more time       │       │ is planned earlier and is      │
│ between wake and bedtime.      │       │ longer.                        │
│ For the plan                   │       └────────────────────────────────┘
│ 13 h 30 min                    │         menu: Hide for Today
│ In your schedule               │               Turn Off This Kind of Hint
│ 12 h                           │
│ Difference                     │       the day is too long: the same box,
│ 1 h 30 min                     │       "The plan needs less time between
│ Move Bedtime to 8:45 PM        │       wake and bedtime.", and the move is
└────────────────────────────────┘       to an earlier time
no bedtime fits: the title, sentence
and three values stay, and the action
is "Open Schedule"

new age                                   missing sleeps
┌────────────────────────────────┐       ┌────────────────────────────────┐
│ The plan has changed for a (×) │       │ Some sleeps may be         (×) │
│ new age                        │       │ missing. Add them to           │
│ Age: 6 months                  │       │ update the plan.               │
│ Naps                           │       │ Add Sleep                      │
│ Before: 4. Now: 3.             │       └────────────────────────────────┘
└────────────────────────────────┘
```

| part | spec |
|---|---|
| box | `bbCard()`, padding md 16, full width, last in the day group |
| content | `VStack(alignment: .leading, spacing: sm 8)`: title · text · value rows · action. The title, the text and the rows are **each optional**; a notice always has a title or a text. The final copy decides which parts each notice has, and the box holds any of them |
| title | action type in BBTextPrimary; header. Wraps |
| text | text in BBTextSecondary below a title; **text in BBTextPrimary when it stands without a title**. Wraps. Below a title, it never holds a value that has its own row |
| beside a control | the title (or the text, when there is no title) stays 52 pt clear of the card's trailing edge (8 + 44), which is 36 pt off the content width, so it has 220 of 256. After a one-line title, the next part keeps the same 36 pt clear: the control's 44 pt frame reaches below that line. With no control, every part has the full 256 |
| value row | `VStack(alignment: .leading, spacing: 4)`: label (text, BBTextSecondary) **over** value (figure, BBTextPrimary); rows sm 8 apart. Stacked at every size, so the rows line up in every language. `BBValueRow` is not used: it has no shape that is stacked at every size. Each row is one VoiceOver element |
| change row (new age) | the same stack: label over "Before: 4. Now: 3." in text type, BBTextPrimary. The line breaks only between its two parts when they do not fit on one line; a part wider than its line wraps at a space. No arrow. VoiceOver reads one whole line with the label and both values |
| action | at most one: action type in BBPrimary, min 44 × 44, leading, whole frame is the target, `.plain`; wraps. A move's time is exact, because it becomes the schedule's bedtime |
| close | `BBOfferCard`'s: `xmark` 13 bold in BBTextSecondary on a 28-pt BBBackground circle inside 44 × 44, 8 pt from the top and the trailing edge, outside every other button. **Its VoiceOver label names the notice it closes**, as `offer.close_a11y` does, not plain "Close". Why: a screen can have several × buttons (the offer card has one), and focus can land on one without reading its card first. The final words belong to the copy |
| menu | `ellipsis.circle` 22 regular in BBPrimary in 44 × 44, in the same place: "Hide for Today", "Turn Off This Kind of Hint". VoiceOver: "Hint options" |

There is at most one notice, the first that applies. **None of notices 1–4 depends on the hints switch.**

| order | notice | parts | action | leaves the screen by |
|---|---|---|---|---|
| 1 | the plan does not fit the schedule, **in either direction**; never with "No naps" (§ 13.4) | title "The day plan doesn't fit this schedule" (full 256 pt: there is no control) · a sentence for the direction, "The plan needs more time between wake and bedtime." or "The plan needs less time between wake and bedtime." · rows "For the plan", "In your schedule", "Difference" | "Move Bedtime to 8:45 PM", later or earlier. **When no bedtime within the limits fits: "Open Schedule" instead**; the title, sentence and rows stay. The plan supplies the direction and the bedtime; the card computes neither | nothing but a schedule that fits: no close, no menu |
| 2 | check your schedule | title "Check your schedule" · "The day plan uses these times." · rows "Wake" and "Bedtime", exact, as set | "Open Schedule" | its own close; shown once |
| 3 | new age, at 3, 4, 6, 12, 18 and 24 months, **only when the plan as shown changed** (nap count, rounded day sleep, rounded longest time awake) **or a bedtime move is asked**. Otherwise no notice: the age the plan is compared against moves on quietly (decided 2026-12-03; the comparison has nothing to tell, and the notice would hold the one notice slot) | title "The plan has changed for a new age" · age line "Age: 6 months" or "Corrected age: 6 months" · one change row per changed value, in this order: naps, day sleep (≈)†, longest time awake (≈)†. No rows when only a bedtime move is asked. The text "The plan stays the same at this age" stays in the strings and is shown nowhere | "Move Bedtime to 8:45 PM", only when the new plan asks for it | its own close; marked seen only once it has been on screen |
| 4 | some sleeps may be missing | "Some sleeps may be missing. Add them to update the plan." | "Add Sleep" → § 7.1 | **its own close, which hides it until the next morning**; it also goes when a sleep is added. **Not shown while the card is in state 5, 11 or 13:** the card already says the same there |
| 5 | a hint (the eight below) | the hint's text, or its title, text and rows | only hint 3 has one | the menu's two items; no × |

- **New age, the softer text at 3 months:** the title is "The plan has been updated.", then the age line, then the text "Sleep still varies a lot at this age, so the times are only a rough guide.", then the rows. The 4-month message uses the ordinary text. The words stay as written; only where they are split between parts is set here.
- **Values on notice 3** are planned amounts, so they carry "≈" and are rounded; the number of naps is exact.

**Hints**, first that applies. One at a time.

| # | hint | versions (working text; the first is the ordinary one) |
|---|---|---|
| 1 | earlier bedtime | **a:** "Today's bedtime is earlier: ≈ 7:20 PM. At the bedtime in your schedule, the time awake before it would be longer than usual at this age." **b** (from 4 months): "Today's bedtime is earlier: ≈ 7:40 PM. Yesterday there was less day sleep than usual at this age." When both reasons hold, a shows. **Softer a:** "Bedtime may be earlier today. In the plan: ≈ 7:20 PM." **Two forms, chosen by the plan's applied mark** (the card computes nothing): **applied**, the plan has moved today's bedtime: the versions above, with the row "In the plan". **Offered**, the bedtime can be earlier but the plan has not moved it (day sleep is still planned): title "Bedtime can be earlier today", the text "There is still day sleep in the plan. Without it, the time awake before bedtime could be longer than usual at this age." (softer: "… Without it, bedtime can be earlier.") and one row, "Earlier bedtime", over the planned time with "≈". Not "In the plan": the plan has not moved. The offered form is on Home only; the plan screen shows the plan's present bedtime (§ 12.2), so one screen never shows two bedtimes to choose from |
| 2 | awake longer than usual | "Awake for: 2 h 40 min. This is longer than usual at this age." **Softer:** "Awake for: 1 h 50 min. Time awake varies a lot at this age." Never "overtired" |
| 3 | the number of naps set by hand | "The number of naps you set doesn't fit this day. Naps set: 4. You can change the number or go back to Auto." The plan keeps the parent's number. Action: "Open Schedule" ("Auto" is there) |
| 4 | short night | "Last night was shorter than usual at this age. Day sleep added to today's plan: ≈ 15 min." **Softer:** "After last night, today's plan has room for more day sleep: ≈ 15 min." Shows only when the day sleep added, rounded to 5 min, is above 0: an addition that rounds to 0 shows no hint, so the row never reads "≈ 0 min" |
| 5 | short nap | **a**, only when the next nap really is earlier and longer: "The last nap was shorter than planned. The next one is planned earlier and is longer." **b**, otherwise: "The last nap was shorter than planned. The plan for the rest of the day has changed." **Softer a and b:** "The last nap was shorter than planned. Sleep varies a lot at this age. The plan for the rest of the day has changed." |
| 6 | a nap added or removed | **a:** "A nap was added to today's plan. Without it, the time awake would be longer than usual at this age." **b:** "Today's plan has one nap fewer, because the day is shorter." **Softer a:** "A nap was added to today's plan, so there is less time awake between sleeps." |
| 7 | sleeping longer than planned: shows above 60 min, clears at 45 | **a:** "Sleeping longer than planned by about 1 h 5 min. The later naps get shorter." **b**, when no nap is left: its first sentence only. **Softer a and b:** "Sleeping longer than planned by about 1 h 5 min. Sleep varies a lot at this age. The plan will change after this sleep." The amount is the same value that state 1's line shows (§ 2.3) |
| 8 | bedtime moved: shows above 30 min, clears at 20 | "Today's bedtime has moved. In your schedule: 8:00 PM. In today's plan: ≈ 7:20 PM." |

- **Hints are either a text or titled parts.** The working hints are texts with no title. When the final copy gives a hint a title, with or without rows, it uses the same parts as the other notices. Either way the words come whole from the copy; the code joins no sentences.
- **Why only hint 3 has an action:** the others report what the plan already shows. With the nap count set to 0, hints 2, 3, 5 and 6 never show.
- **Why a hint has no ×:** "for today" and "this kind, until turned back on" are two choices, so each has a name. The ones turned off are listed under "Hidden hints" on the schedule screen, with "Turn Back On".
- **A hint's text can be long.** A titleless hint takes 2–5 lines at Large and up to 9 at AX2 in the measured strings (§ 9). It is never cut or collapsed. Home scrolls, and the notice comes after the primary button.
- A day that goes to plan on the default schedule shows no hint.
- After a close, a menu choice or the action, VoiceOver focus goes to the next notice's title (or its text, if it has no title), if there is one, else to "Day Plan". An action that opens a sheet or a screen gives the focus to that instead. A new notice never takes focus by itself. Replacing one notice by the next uses `easeInOut(0.25)`; none with Reduce Motion.
- Identifiers: `home.notice`, `home.notice.<kind>`, `home.notice.action`, `home.notice.close`, `home.notice.menu`.

## 6. Question sheets: `BBSleepQuestionSheet`

**The sleep is saved first; the sheet asks afterwards and says why.** Closing it keeps the record as saved. (One exception is at the end of this section.)

```
nap or night                              check the wake time
┌────────────────────────────────┐       ┌────────────────────────────────┐
│ ×                              │       │ ×                              │
│ Is this a nap or night sleep?  │       │ When did your baby wake up?    │
│ At this hour it could be       │       │ This sleep was longer than     │
│ either. Your answer changes    │       │ planned. Please check the      │
│ the rest of today's plan.      │       │ wake time.                     │
│ [            Nap             ] │       │ End        Dec 1     2:55 PM   │
│ Planned bedtime: ≈ 8:00 PM     │       │ [            Save            ] │ primary
│                                │       │ [       Continue Timer       ] │ secondary
│ [        Night Sleep         ] │       └────────────────────────────────┘
│ Bedtime: 6:40 PM               │       when a stopped sleep cannot be
│                                │       reopened safely: the same, with
│ If you close this, the sleep   │       [ Save ] as the only button
│ stays a nap. You can change    │
│ that later.                    │
└────────────────────────────────┘
```

| part | spec |
|---|---|
| sheet | `entrySheet`, medium and large detents, opening large at accessibility sizes and in regular width (decided 2026-12-03: on the iPad the medium detent floats at about 580 × 360 pt and leaves the second action at its lower edge); visible drag indicator; BBBackground; `ScrollView`; padding md 16; bar `BBBarButton(.close)`, leading. It is `.close`, not `.cancel`, because leaving undoes nothing: the record is already saved |
| title | **the content's first line at every size:** `bbSheetTitle(_:placement: .content)` with `BBSheetHeading(title:placement: .content)`; title type, BBTextPrimary, wraps, a header. Why not the default placement: up to Large that shows the title in the bar, on one line that can shrink to 13/17. Most of the questions are longer than the bar's length budget (§ 9): German "nap or night" is 341.4 pt wide there, and still about 261 at 13/17 |
| record line | only when the sheet opens after a stop from the Live Activity: the first line under the title names the record, "Nap, 1:20 PM – 1:42 PM", with its date when it is another day's (text, BBTextPrimary) |
| content | `VStack(alignment: .leading, spacing: md 16)`: title · record line · why · picker, if any · buttons. The buttons scroll with the content, after the reason. They are not pinned, so the parent meets the reason first |
| why | text in BBTextPrimary, one or two sentences, wraps. A fact the parent needs is in the why or under its button; there is no separate box of facts |
| picker | `BBLabeledDateTimePicker`, as in § 7.1: "Start" or "End" |
| buttons | full width, min height 56, radius lg 24, **always stacked**, sm 8 apart. **For a time:** "Save" is `BBPrimaryButton`; on the wake question "Continue Timer" below it is `BBSecondaryButton`. "Save" with the time unchanged keeps it, so there is no "keep the time" button. **For a choice: both** are `BBSecondaryButton`, because the app does not know the answer and neither button should look right |
| line under a button (nap or night only) | text in BBTextSecondary, xs 4 below its button; the two button-and-line groups are md 16 apart. VoiceOver reads it as the button's value, and the visible line is hidden from VoiceOver |
| closing sentence (nap or night only) | text in BBTextSecondary, md 16 below the second group |
| VoiceOver | focus starts on the title, then record line → why → picker → buttons → closing sentence. Escape closes |

| question | asked | title and why (working text) | control | buttons |
|---|---|---|---|---|
| **1 · nap or night** | at a start **after the planned end of the day's last nap slot and before 60 min before the schedule's bedtime**, when the sleep is not joined to the night. Any other off-slot start earlier in the day is a nap, with no question. Never asked on a night-only day, where such a start is a nap | "Is this a nap or night sleep?" · "At this hour it could be either. Your answer changes the rest of today's plan." | — | Nap, with "Planned bedtime: ≈ 8:00 PM" under it · Night Sleep, with "Bedtime: 6:40 PM" (this sleep's start, exact) under it · then "If you close this, the sleep stays a nap. You can change that later." |
| **2 · late start** | at a start, when a planned nap began past the late-start limit; not after "Earlier…" | "When did your baby fall asleep?" · "The sleep started later than planned. If your baby fell asleep earlier, change the start." | picker "Start", set to the saved start | Save |
| **3 · check the wake time** | at a stop, when the sleep was longer than its plan by 15 min or above the age's longest nap; after "Earlier…" too | "When did your baby wake up?" · the reason that applied: "This sleep was longer than planned. Please check the wake time." or "For a nap this long, please check the wake time. The rest of the plan starts from it." | picker "End", set to the saved end | **Form A:** Save · Continue Timer. **Form B, when a stopped sleep cannot be reopened safely:** Save only |
| **4 · short nap** | at a stop under the short-nap length, or under 60 % of the plan | "Is your baby awake?" · "Nap length: 22 min. If the timer was stopped by mistake, it can keep running." | — | Yes, Awake · Continue Timer |
| **5 · day or night** | at a stop, when a day sleep crossed midnight | "Is this night sleep?" · "This is logged as a nap, but it went past midnight. Night sleep doesn't count as day sleep." | — | Change to Night Sleep · Keep as Nap |

- **Closed without an answer:** question 1 leaves a **nap**. In every question the times stay as saved. Question 4 leaves the sleep finished. Question 5 leaves a nap.
- **"Continue Timer"** reopens the same sleep and its Live Activity. The sheet closes, and the card is asleep again.
- **Two questions together share one sheet.** The time question (or question 4) comes first and the day-or-night question second, lg 24 apart with a `Divider()` between them. The sheet's title is "Please check this sleep". Each question keeps its own title (title type, a header), why, control and buttons.
  - An answer replaces that question's control and buttons with one line saying what is saved ("End saved: 2:40 PM"; text, BBTextPrimary); with VoiceOver, focus goes to the next question's title. The sheet closes after the last answer.
  - If an answer means that the other question no longer applies, that question goes. If none is left, the sheet closes. "Continue Timer" always closes it.
  - Closing half-way keeps the answers given.
- **A stop from the Live Activity** saves at once. Its question opens when the app is next opened, if that is within 2 hours of the stop; later, it is not asked. It waits for any sheet already on screen. If the record was changed, reopened or deleted meanwhile, it is not asked.
- A picker allows no future time, a start stays before its end, and § 8 checks "Save". A refused time leaves the sheet open and the saved record unchanged.
- The questions read the same at every age.
- Identifiers: `sleep.question.<kind>`, `sleep.question.<kind>.first`, `sleep.question.<kind>.second` (the buttons in the order listed).

**If a stopped sleep cannot be reopened safely,** "Continue Timer" cannot work after a save, and two questions change:

- **Question 3 takes form B.** It still asks after the save.
- **Question 4 asks before saving;** it is the only one that does. The buttons and layout are the same, and its why is "Nap length: 22 min. If your baby is still asleep, the timer can keep running." Closing the sheet leaves the timer running, because nothing has been stopped. If the final copy uses one why for both cases, the layout does not change.
- "Continue Timer" also goes from the awake "More" (§ 3.4).

## 7. Adding and editing a record

### 7.1 Add sheet (flag on)

Today's `AddSleepSheet`, with its tiles (type, then location), heading, pinned "Save" (`BBSheetFooter`), bar (`.cancel` and `.save`) and detents. Pickers: `BBLabeledDateTimePicker` (label, sm 8, compact picker; time under the date at accessibility sizes) on BBSurface, radius md 16, `card` shadow, padding md 16; no future time.

### 7.2 "Baby is still asleep"

- **Place and box:** between the "Start" and "End" pickers, in a box like the pickers': `VStack(alignment: .leading, spacing: xs 4)` of the switch row and, below it at the full content width, a description. The row's min height is 44.
- **Switch row:** a `Toggle`, tint BBPrimary, off by default. Its title, "Baby is still asleep", is field type in BBTextPrimary. It stays beside the switch while every word fits there. When a word does not fit, the switch goes under the title, sm 8 apart, leading: the pattern `MedicationReminderCard` already uses. The `Toggle` carries the title for VoiceOver at either place. Identifier `sleep.add.still_going`.
- **Description:** "The end stays open, and the sleep timer starts from this time." Text type, BBTextSecondary, its own VoiceOver element right after the switch. Why below the row and not inside the switch's label: beside the switch at AX2 the Russian text would take 7 lines. At full width it takes 4.
- **On:** the "End" picker goes (`easeInOut(0.25)`; none with Reduce Motion), so the form does not show an empty end; the description says what happens to it. "Save" runs § 8's checks, saves the record without an end and starts the timer, with its Live Activity, from the given start, with the chosen type and place. It asks no start question: the parent just gave the time and the type. Off brings "End" back with its last value. The switch keeps VoiceOver focus throughout.
- **While a sleep is running** the switch is absent: there can be only one timer. A finished sleep from before it can still be added. One that overlaps it gets § 8's message, which says that the timer is running.

### 7.3 Edit sheet

There is no sleep edit in 1.4.0; the history rows have no tap.

- A tap on a finished sleep's row opens the add sheet's form, filled with the record, titled "Edit Sleep". It can change the type, the location, the start and the end: every field the add form has, so that editing loses none of them. It has no still-asleep switch. "Save" applies § 8, ignoring the record itself. Bar: `BBBarButton(.cancel)` and `BBBarButton(.save)`, with the pinned "Save" as in the add sheet; leaving discards the changes.
- The row becomes a button (`BBScaleButtonStyle`) with the VoiceOver hint "Edits this sleep"; its swipe stays. The type tiles are the labelled type control for a finished record.
- A running sleep's row has no tap: its start and type are on the running card.

## 8. Record messages

Every message is a system alert: text only, no icon, no red, the same from every entry. **A message is one text (the alert's title) or a title with a message; the final copy decides, and the buttons are the same either way.** An alert with only a title already exists in the app (`profile.remove_photo`, `medication.dose_delete`); how a long one looks is checked on the first render.

"Change the Time" goes back to the time field; its value is kept, and VoiceOver focus moves to it. Where there is no field on screen ("Fell Asleep", "Woke Up", a "min ago" row), it opens "Exact Time" (§ 3.2) with the refused time in it, or the nearest allowed time when the picker cannot hold it. None of these alerts has a cancel-role button: "Change the Time" already saves nothing.

| case | text (working) | buttons |
|---|---|---|
| a time skipped on a clock-change day | "The clocks change that day, and this time is skipped. Choose another time." | Change the Time |
| future time | "This time hasn't come yet. Choose a time that isn't in the future." | Change the Time |
| overlaps a record | "This time overlaps another record: Nap, 1:20 PM – 2:40 PM. Change the time to save." Names the other record, type first, with its date when it is another day's | Change the Time |
| overlaps the running sleep | "This time overlaps the sleep timer that is running. Timer start: 1:20 PM. Change the time to save." | Change the Time |
| above the sleep table's sane length | title "Is this sleep length right?", message "Length: 16 h 20 min. Please check the start and end."; the length is exact | Save · Change the Time |
| Undo, and its time has been taken (§ 8.1) | "This record can't be brought back: its time overlaps another record. Nap, 1:20 PM – 2:40 PM." | Close |

- The checks run in the order skipped time → future time → overlap → length, and only the first that applies shows. "Save" on the length alert saves the record: the checks before it have already passed.
- The overlap alert has **no "save anyway"**, and nothing stops or shortens the other sleep. If several sleeps overlap, the running one is named; otherwise the earliest is. A sleep that starts exactly when another ends does not overlap it. Two records that already overlap stay as logged, and an edit of either is checked like any other edit.
- **One exception: two sleeps already running** (a pair left from 1.4.0). Stopping one does not count the other running sleep as an overlap, so the stop saves. Why: the stop did not make the overlap and no wake time removes it, so the alert would refuse every time and "Change the Time" could not help; the parent could not record that the baby woke. The finished sleep that overlaps the running one stays until the parent cancels the older timer. No new text.
- "Save" and "Change the Time" have no role: neither is destructive. "Close" (`button.close`) has the cancel role, as in the app's other one-button alerts. Each time in a message stays whole, and a range may break only after its dash.

### 8.1 Delete and Undo: `BBUndoLine`

**Sleep records only.** Feedings, diapers, growth, events, doses and the doctor report's rows keep their 1.4.0 behaviour, although they share `SwipeToDeleteRow` with sleep rows (`BBHistorySection`, Recent activity, Events, Growth, the doctor report).

| part | spec |
|---|---|
| place | exactly where the deleted row was, in the same list gap |
| box | `WeeklyHiddenLine`'s: `bbCard()`, padding md 16, full width |
| layout | below AX1, one line while both fit (`HStack`, first baseline, spacing 0, `Spacer(minLength: md 16)`), otherwise stacked 2 apart; from AX1, always stacked. On a 320 pt phone the German one (257.5 of 256) stacks at Large |
| sentence | undo type, 16 regular, BBTextSecondary: "Sleep record deleted" |
| button | undo type, 16 semibold, BBPrimary: "Undo"; min 44 × 44, leading, whole frame is the target. Identifier `sleep.undo` |

- **No time limit.** The line stays while the screen stays. It goes when the parent leaves the screen or deletes another sleep, whose line replaces it. There is never more than one line.
- If the deleted sleep was the last one in the list, the line takes the empty state's place; with the line gone, the empty state returns. In `BBHistorySection` this means the empty branch must not hide the line. The line does not count towards a list's row limit or totals.
- **Undo** restores the same record, with every field. VoiceOver focus goes to the restored row. **If its time has been taken since then,** by a finished sleep or by a running timer, nothing is restored: an alert says why and names the other sleep (the last row of § 8's table), the record stays deleted and the line stays.
- After a delete, VoiceOver focus goes to the line's sentence.
- **VoiceOver:** a sleep row has a named custom action, "Delete" (`button.delete`), that does the same as the swipe. The swipe's hidden button is not a second element.
- **A sleep that ended more than 5 hours ago** asks first: title "Delete this sleep record?", message "Nap, November 30, 1:20 PM – 2:40 PM", then "Delete" (`.destructive`) and "Cancel" (`.cancel`). This message **always has the date**. The 5 hours count from its end, when it became a finished record. It never says that this cannot be undone: after "Delete", the Undo line shows as for any other. Newer ones are deleted at once, with Undo.
- **A running sleep's row** deletes through § 3.4's "Cancel Sleep" alert, never at once, and has no Undo line: the alert says that nothing is saved.
- **"Delete all"** keeps its own alert and has no Undo, as in 1.4.0.
- **Confirmation and Undo must not share a word.** In Finnish both "Cancel" and "Undo" read "Kumoa" today, and here one follows the other. This flow needs two different Finnish words.
- Red marks only the swipe's delete button and the alerts' destructive buttons, as today.

## 9. Length budgets and measured strings

Widths are in points on a 320 pt phone, written Large / AX2. They come from iOS 26.3's font metrics, not from app renders; the first render decides. **No word in the measured strings is wider than its room, so no measured text steps down.** They cover English, Russian, German and Finnish, some only English and Russian, plus some possible wordings that are not working strings. The other eleven languages have not been measured, and their texts can be longer.

**Budgets for texts not yet written**, in characters, Latin / Cyrillic / CJK: room ÷ (k × size), with k 0.50 / 0.55 / 1.00. At Large the sizes are 17 for buttons and 15 for actions and notice titles; at AX2 they are 31 and 27. These are estimates. Being over a budget is not an error: the last column says what happens.

| place | room | one line at Large | widest word at AX2 | over it |
|---|---|---|---|---|
| "Fell Asleep", "Woke Up", own action (Home: 256 − 2 × 16) | 224 | ≤ 26 / 23 / 13 | ≤ 14 / 13 / 7 | wraps; steps down when one word is wider than the room |
| **the primary button, Sleep tab asleep** (240 − 2 × 16) | 208 | ≤ 24 / 22 / 12 | ≤ 13 / 12 / 6 | the same. **The tightest budget for "Woke Up"; "Fell Asleep" is never in this box** |
| question-sheet button (288 − 2 × 16) | 256 | ≤ 30 / 27 / 15 | ≤ 16 / 15 / 8 | the same |
| "Earlier…" beside "More" (Home: 256 − 44 − 3 × 8, the spacer and the gap on each side of it) | 188 | ≤ 25 / 22 / 12 | ≤ 13 / 12 / 6 | wraps |
| the same, Sleep tab asleep (240 − 44 − 3 × 8) | 172 | ≤ 22 / 20 / 11 | ≤ 12 / 11 / 6 | wraps |
| notice title beside its control (256 − 36) | 220 | ≤ 29 / 26 / 14 | ≤ 16 / 14 / 8 | wraps |
| notice title with no control (the fit notice), notice action | 256 | ≤ 34 / 31 / 17 | ≤ 18 / 17 / 9 | wraps; the time stays whole |
| sheet title in the bar, up to Large (§§ 3.2, 3.4, 7; not the question sheets) | — | ≤ 19 / 17 / 9 | — | from the first size above Large it is the content's first line |

The bar's real room is not measured, so its budget is the design system's. Two possible bar titles are at or close to it: "Fell Asleep Earlier" has 19 of 19 characters, and «Проснулся раньше» has 16 of 17.

Titles on the card, sentences, value labels and alert texts have no budget: they step, wrap or stack. Heroes shrink (§ 2.3).

**What the measured strings do** (lines at Large → at AX2):

| place (room) | result |
|---|---|
| card title (256) | mostly one line at Large. Two lines: ru state 5 (310.9 / 550.0, 3 at AX2), de states 5, 12 and 13 (264.8–276.6), fi state 10 (341.6 / 609.0, **4 at AX2**). The softer state 6 in ru takes two at Large (309.9). Widest word: ru "продолжается", 230.0 at AX2 |
| card line (256) | planned end, longer than planned, after the planned time and "In ≈ …": one line at Large (widest ru 237.8), mostly two at AX2; "In ≈ 1 h 40 min" stays on one. State 11's line: two at Large; at AX2 three in en and four in ru, de and fi (ru 407.8 / 711.0) |
| hero label (256) | one line at Large. At AX2 only fi "Suunniteltu nukkumaanmeno" takes two (311.5); ru 248.5 and de 246.0 fit on one. "Planned nap" exists only in en and ru |
| primary button (224 / 208) | one line everywhere. Widest: de "Eingeschlafen", 110.9 / 198.0. It is an awake label, so its real room is 224; it would fit 208 too. ru "Проснулся" is 161.0 at AX2 |
| own action (224) | "Put Down Now": one line at AX2 in en (205.6), de (198.3) and fi (219.8, the tightest); two in ru (280.7). "Change to Night Sleep": two at AX2 in en (313.9) and ru (302.2) |
| "Day Plan" (about 230, estimated) | one line at Large; at AX2 only fi takes two (236.8) |
| notice title (256 with no control, 220 beside one) | fit notice (256): two lines at Large in all four languages (260.8–329.3); at AX2 two in en and three in ru, de and fi. New age in en (220): two at Large (250.9) |
| notice value rows (256) | fit labels and values: one line at both sizes. Change parts: one line each, except ru "Раньше: ≈ 3 ч 30 мин." (265.9), two at AX2 |
| notice text with a title (256) | fit sentence: two lines at Large; at AX2 three in en, four in ru. The softer new-age text: two in en and four in ru at Large, four and seven at AX2. The ru corrected-age line: two lines at both sizes, with a widest word of 238.0 at AX2 |
| notice action (256) | "Move Bedtime …": one line at Large (de 235.9 is widest, with a 24-hour time); two at AX2, **three in fi** (its word "nukkumaanmenoa:" is 234.0). A 12-hour time would be wider in ru, de and fi. "Open Schedule": one line |
| titleless notice text (220) | two to five lines at Large; up to **nine** at AX2 (ru softer hint 5, 891.4 / 1552.8). "Some sleeps may be missing…" is four in en and five in ru at AX2. Not every softer hint was measured |
| question title (288) | at Large, de "nap or night" (360.3) and fi (295.9) take two lines; three at AX2. Widest word: de "Nachtschlaf?", 198.2 |
| question why (288) | two or three lines at Large, three to six at AX2 |
| line under a nap-or-night button (288) | one line at Large (fi 256.3). At AX2 "Planned bedtime: …" takes two (three in fi) and "Bedtime: …" takes one |
| question buttons (256) | one line at Large. At AX2 ru "Продолжить таймер" (303.1), "Change to Night Sleep" and «Оставить дневным» take two; "Continue Timer" fits on one in en (214.6), de (229.8) and fi (204.3) |
| still-asleep switch (§ 7.2) | title (en and ru): one line at Large, 135.7 and 133.4. At AX2, 241.0 and 238.8: two lines beside the switch (about 185, assumed), one line under it. Its words fit beside, so it stays there. Description at 256: two lines at Large; at AX2 three in en (701.4) and four in ru (843.0) |
| Undo line (256, with the 16 gap and the 44 minimum button) | on one line at Large: en 205.4, fi 211.7, ru 241.2. **de 257.5 stacks.** At AX2 the sentence takes two lines in all four languages |

## 10. Components

| component | used for | built from |
|---|---|---|
| `BBNextSleepCard` | Home, fourteen states (§ 2) | `bbCard()`, `BBTimerFit`, `BBSteppedText`, `metric`, `BBValueRow`, the 8-pt progress bar |
| `BBSleepLogBlock` | Home, Sleep tab, sleep quick sheet (§ 3) | `BBPrimaryButton`, `Menu` |
| `BBNoticeCard` | Home, one notice (§ 5) | `bbCard()`, `BBOfferCard`'s close button, `Menu` |
| `BBSleepQuestionSheet` | the five questions (§ 6) | `BBSheetHeading`, `BBPrimaryButton`, `BBSecondaryButton`, `BBLabeledDateTimePicker` |
| `BBUndoLine` | deleted sleep rows (§ 8.1) | `WeeklyHiddenLine`'s geometry; the weekly line keeps its own strings and behaviour |
| `BBPlanRow` | the plan screen's list (§ 12.2), the schedule screen's preview (§ 13.6) | below |
| `BBScheduleTimes` | wake time, bedtime and the limits line (§§ 13.3, 15.2) | compact `DatePicker` |
| `BBScheduleFit` | the fit check on the schedule screen and in onboarding (§§ 13.4, 15.2) | `BBSteppedText`, `BBValueRow` |
| `BBNapCountRow` | the nap count (§ 13.5) | two 44 × 44 buttons |

This note is the source for these components until they are built. After that, the design system has a row for each, checked against the built app.

`BBPlanRow`, its base box; its states belong to the plan screen. `bbBareRow()` (vertical padding sm 8 only), min height 44, on a surface, rows separated by `Divider()`, leading. The type ("Nap", "Night Sleep") is action type in BBTextPrimary. The time range is figure in BBTextPrimary. The duration is text in BBTextSecondary. Below accessibility sizes: type and duration stacked 2 apart on the leading side, the range trailing, with at least sm 8 between them; if they do not all fit, type, range and duration go on three lines, 2 apart. At accessibility sizes it is always three lines, in that order. A planned range carries "≈" on each time, rounded to 5 min; a logged one is exact. A range breaks only after its dash. VoiceOver reads the row as one element: type, range, duration.

No new colour, type size, radius, spacing step, shadow, motion value or asset. Every glyph is an SF Symbol: `ellipsis.circle`, `xmark`, `chevron.right`, `chevron.down`, `chevron.up.chevron.down`; and in §§ 12–15 also `checkmark`, `minus.circle`, `plus.circle`, `plus.circle.fill`, `bed.double.fill`, `moon.zzz.fill`, `alarm.fill`, `lightbulb.fill`, `eye.slash.fill`, `equal.circle.fill`, `clock.arrow.circlepath`, `heart.fill`, `bell.slash.fill`. The nap count's `minus.circle` and `plus.circle` stand without words, so each needs a spoken label.

## 11. Texts still to be written

The layout is settled. These are the texts §§ 1–8 need beyond the working strings; §§ 12.9, 13.9, 14.6 and 15.6 list their own. Each goes in the place named here.

- **No working text yet** (marked † above):
  - **Explanation lines** on the card: states 3, 5, 10, 12 and 13.
  - **Value-row labels** on the card: "Woke up" (states 3 and 4), "Last woke up" (5) and "Last sleep" (12).
  - **The explanation** above "Put Down Now".
  - **Change-row labels** on the new-age notice: day sleep and longest time awake.
- **Shown here in possible words, not final:**
  - **Card:** state 14's line (marked †).
  - **Logging:** the "min ago" rows, the titles of the "Earlier…" sheets, everything in "Change Start Time" and "Cancel Sleep", and the VoiceOver name of "More".
  - **Editing:** the edit sheet's title and its row's VoiceOver hint.
  - **Notices:** the VoiceOver labels of the menu and of each notice's close. Each close label names its notice.
  - **Question sheets:** the lines that replace an answered question.
- **Finnish** needs different words for "Cancel" and "Undo" (§ 8.1).
- **"Sleep soon"** and other softer or ordinary texts are whole strings. None is made by adding a word in code.

## 12. Plan screen

Its own screen, title "Day Plan" (`bbScreenTitle`). Two rows push it: "Day Plan" on the next-sleep card (§ 2.1) and "Day Plan" on the Sleep tab (§ 3.5). From `SleepQuickSheet` it is pushed inside the sheet's own stack. It is free, with no lock. "Tomorrow" is not on it.

The screen reads the plan and the card's state, and **computes nothing**. Its state, its times and its amounts are the same values the Home card shows, rounded once. Totals (§ 12.5, § 12.6) come ready with the plan. It redraws on the card's minute tick and has no timer of its own.

### 12.1 Order

```
 a day in progress                   the night has started
┌────────────────────────────────┐  ┌────────────────────────────────┐
│ ‹            Day Plan          │  │ ‹            Day Plan          │
│ Now                            │  │ Day Summary                  † │
│ ┌────────────────────────────┐ │  │ ┌────────────────────────────┐ │
│ │ Woke up                    │ │  │ │ Naps                       │ │
│ │ 2:40 PM                    │ │  │ │ 3                          │ │
│ │ Planned time awake       † │ │  │ │ Day sleep                  │ │
│ │ ≈ 1 h 45 min               │ │  │ │ 3 h 12 min                 │ │
│ └────────────────────────────┘ │  │ │ Time awake                 │ │
│ Next                           │  │ │ 9 h 48 min                 │ │
│ ┌────────────────────────────┐ │  │ └────────────────────────────┘ │
│ │ Nap ≈ 4:25 PM – ≈ 5:10 PM  │ │  │ Now                            │
│ │ ≈ 45 min                   │ │  │ ┌────────────────────────────┐ │
│ │ ────────────────────────── │ │  │ │ Night Sleep                │ │
│ │ Time awake    ≈ 2 h 50 min │ │  │ │ Fell asleep              † │ │
│ │ ────────────────────────── │ │  │ │ 8:04 PM                    │ │
│ │ Night Sleep      ≈ 8:00 PM │ │  │ └────────────────────────────┘ │
│ └────────────────────────────┘ │  │ Done                           │
│ Done                           │  │  (the day's rows)              │
│ ┌────────────────────────────┐ │  │ ┌────────────────────────────┐ │
│ │ Time awake      2 h 5 min  │ │  │ │ How This Plan Works        │ │
│ │ ────────────────────────── │ │  │ └────────────────────────────┘ │
│ │ Nap    9:05 AM – 10:20 AM  │ │  └────────────────────────────────┘
│ │ 1 h 15 min                 │ │
│ └────────────────────────────┘ │
│ (balance, if turned on)        │
│ ┌────────────────────────────┐ │
│ │ How This Plan Works        │ │
│ └────────────────────────────┘ │
└────────────────────────────────┘
```

| part | spec |
|---|---|
| shell | `ScrollView`, BBBackground, `VStack(alignment: .leading, spacing: lg 24)`; horizontal padding md 16, top md 16, bottom xl 32 |
| section | `VStack(alignment: .leading, spacing: sm 8)`: `BBSectionHeader` as built (title3, BBTextPrimary, a VoiceOver header), then one full-width `bbCard()`, padding md 16. A section with nothing in it is absent, header included |
| screen note | first on the screen, above the summary, no card: text type, BBTextSecondary on BBBackground (5.12 / 6.82), full width. Two notes are sm 8 apart (§ 12.4) |
| summary | § 12.5 |
| Now, or Time to sleep | § 12.3. Content `VStack(alignment: .leading, spacing: sm 8)`; value rows as on notices: label (text, BBTextSecondary) over value (figure, BBTextPrimary), xs 4 apart, always stacked |
| Next, Done | one `BBPlanRow` per entry, spacing 0, `Divider()` between rows. Both run from earlier to later |
| balance | § 12.6 |
| How This Plan Works | § 12.7 |

- **Next is before Done** because it is what the parent came for. Done grows through the day and would push Next off the first screen.
- **Done is not editable here.** A sleep is edited from the history on the Sleep tab. Rows have no chevron and no swipe.
- **No colour, icon or badge marks a row** as short, long or late. The time shows it, and hints on Home explain it.

### 12.2 Rows in Next and Done

`BBPlanRow`'s base box is in § 10. Its variants:

| row | leading | trailing | duration |
|---|---|---|---|
| nap, planned | "Nap" | "≈ 4:25 PM – ≈ 5:10 PM" | "≈ 45 min" |
| nap, logged | "Nap" | "9:05 AM – 10:20 AM" | "1 h 15 min" |
| night, planned | "Night Sleep" | "≈ 8:00 PM", the planned bedtime only | — |
| time awake, planned | "Time awake" | "≈ 2 h 50 min" | — |
| time awake, lived | "Time awake" | "2 h 5 min" | — |

- **The time-awake row** is always visible and is plain text: no eye icon, no switch. Same padding and min height 44 as a sleep row. Its label is text type in BBTextSecondary and its value is text type in BBTextPrimary, so sleep rows lead. They sit on one line with at least sm 8 between them, else stacked xs 4 apart, always stacked at accessibility sizes. It is one VoiceOver element.
- **Each time-awake row stands before the sleep it leads to.** A stretch already under way is never in Next: in states 7, 8 and 9 it is in Now, so Next starts with a sleep. In states 1, 6 and 11, Next starts with the time awake that comes first. In state 1 that is the stretch after the running sleep, in 6 the one after the sleep in "Time to sleep". In 11, with no wake logged, it is there only when the plan gives a whole stretch ahead.
- **The last stretch can be longer than usual** with no short nap added before bedtime. Its row looks like any other. Hint 2 on Home says it.
- **Bedtime.** The row shows the bedtime the plan ends at.
  - **Earlier bedtime applied:** the row shows it. Below the row's content, 2 apart, comes one value row: "In your schedule" over the schedule's bedtime, exact, no "≈". It shows only when the two times differ after the plan's is rounded.
  - **Earlier bedtime offered, not applied:** the row stays at the plan's present bedtime. The offer is on Home only, so one screen never shows two bedtimes to choose from.
- **The night row has no end.** Its end belongs to the next day, which this screen does not plan.

### 12.3 The card's state on this screen

| card state | top section | Next | Done |
|---|---|---|---|
| 1 sleep running | "Now": "Nap" or "Night Sleep" (title) · value row "Fell asleep"†, exact · the card's line, if it has one | what is left; none once the night runs | yes |
| 2 topping up the night | "Now": the card's title · "Fell asleep"†, exact · the card's line, if it has one | none | as the plan gives it |
| 3, 4, 5, 12, 13 something to settle | "Now": the card's title, line and value rows | **none**: the card shows no time, so neither does the list | as the plan gives it |
| 6 time to sleep | header **"Time to sleep"** in place of "Now": the sleep's type (title) · value row with the card's hero label and planned time · for a nap, its planned length · the card's line | the sleeps after it | yes |
| 7, 8, 9 awake | "Now": "Woke up"†, exact · "Planned time awake"†, "≈"; on an abandoned day the Now block has no "Planned time awake" row | all that is left | yes |
| 10 the first day | "Now": "Woke up"†, exact · the card's line (past the next sleep's time by 5 min or more, the same "≈ … after the planned time" as the card; softer, the explanation) | **the next sleep only**, as a start time with no end: that is all this state forecasts, also once that time has passed | yes |
| 11 empty | no "Now". The card's line is the screen note, with its action under it | what is left of the base plan | none |
| 14 night only | no "Now". The card's line is the screen note | "Night Sleep" only | logged sleeps, if any, with no time-awake rows |

- **Titles inside a section** are title type in BBTextPrimary (`BBSteppedText`). Lines are text type in BBTextSecondary.
- **State 6:** the slot's planned start does not move while the sleep is overdue, so it has no end time here; an end counted from it would be untrue. Under 4 months the header is the card's softer title, "It may be time to sleep", and there is no line.
- **The state's own action** (§ 2.4) is here too, with the same words, explanation and function, md 16 below the section's last line. A parent who sees "A sleep may be missing" should not have to go back to act. There is no "Fell Asleep" or "Woke Up" here: logging stays on Home and the Sleep tab.
- **Night only has one layout for both causes:** above the table's range, or "No naps" in the schedule. There is no nap row ahead, no time-awake row and no balance. A nap logged on such a day is listed in Done and moves nothing. While it runs, the card is in state 1, so the screen has "Now" with "Fell asleep" and no planned end, and "Next" still has only "Night Sleep".

### 12.4 Screen notes

At most two, in this order. Neither has a close or a switch.

1. **Reason:** state 11's line, state 14's line, or "Add sleeps for accuracy" on an abandoned day. These never hold together. On an abandoned day the plain plan stays, and the note stays after Home's notice has been closed, until a sleep is added or the day ends. It is not shown in states 5, 11 and 13.
2. **Under 4 months:** one extra line, "In the first months, sleep varies a lot. These times are only a rough guide." It shows when the plan has its weak-evidence mark **and** the screen shows a planned time, so it never speaks of times that are not there. It can wrap to any number of lines. Nothing is cut.

### 12.5 Day summary

- **When:** from the start of the night sleep until the next morning's wake, night wakings included. It does not depend on the hints or balance switch. A nap that becomes the night sleep brings it in; a night sleep changed to a nap takes it away.
- **Three value rows, md 16 apart:** "Naps" (a plain number), "Day sleep", "Time awake". They cover the day that just ended, from its morning wake to the start of the night. All are facts, so there is no "≈". With no logged nap, "Naps" is 0 and "Day sleep" is "0 min".
- **If that day was abandoned**, "Time awake" is absent, because a gap may hold a sleep nobody logged. The line "Counted from the logged sleeps."† stands under the rows.
- No score, target or comparison here.

### 12.6 Balance

Off by default. The switch is on the schedule screen (§ 13). When on, it is a section after Done with the header "Day Balance"†:

- **Two value rows, md 16 apart:** "Day sleep", the logged total so far, exact; and "Usual at this age"†, the table's range, no "≈" ("2 h – 3 h 30 min"; it breaks only after its dash).
- **One sentence, only after the night sleep has started:** "Day sleep was above the usual range."†, "… below …"† or "… within …"†, three whole strings (text, BBTextSecondary). Before that the total is still growing, and "below" would be true on every normal morning.
- The words carry the result. There is no chip, red, triangle, bar or percentage. The plan decides which sentence is true, and the screen compares nothing.
- **Absent even when on:** states 5, 10, 11, 12, 13 and 14, and an abandoned day. There the total is incomplete, or there is nothing to compare it with. The switch does not change.

### 12.7 "How This Plan Works"

- **On the plan screen:** the last part, in its own `bbCard()` (padding md 16): one whole-row button, min height 44, action type in BBPrimary, leading, `BBScaleButtonStyle`. It has no chevron, because it opens a sheet. The label is in words; an "ⓘ" alone would need explaining.
- **The sheet:** `NavigationStack` with the sheet's title and `BBBarButton(.close)` in the cancellation place, `.large` only, BBBackground. `ScrollView` → `VStack(alignment: .leading, spacing: lg 24)`, horizontal padding md 16, top md 16, bottom xl 32.
- **A step:** `VStack(alignment: .leading, spacing: xs 4)`: title in action type, BBTextPrimary, a VoiceOver header; body in text type, BBTextPrimary. No numbers, icons or folding: the steps are not a sequence, and folded text is easy to miss at AX2.
- **Content:** each step names something the plan really does, and no other step is listed. The step on sources says that evidence is weaker under 4 months.
- **The last step is always the doctor line:** "The plan is a guide and doesn't replace advice from your baby's doctor." Nothing in the sheet or the app says that a doctor reviewed the plan.

### 12.8 AX2, motion, VoiceOver, identifiers

- **AX2 on a 320 pt phone:** the content is 256 pt wide. Sleep rows take three lines and a range breaks only after its dash. Measured with font metrics, not in the app: of the en, es, ru and fi ranges, the widest first part is es "≈ 12:45 p. m. –", 208.7 pt in figure type at AX2. At Large that whole range is 226.1, on one line. A state title uses `BBSteppedText`. Everything else wraps, and nothing scales down.
- **Motion:** a row moving between sections and a section coming or going use `easeInOut(0.25)`; with Reduce Motion there is no animation. The scroll position never jumps by itself.
- **VoiceOver** reads in the order on screen. Section headers are headers. A plan row and a value row are one element each, and "≈" is read as "about". A minute passing is not announced. After an action, focus goes to the top section's header. If that section is gone, it goes to the first header on the screen. An action that opens a sheet gives the focus to the sheet.
- **Identifiers:** `dayplan.screen`, `dayplan.note.reason`, `dayplan.note.soft`, `dayplan.summary`, `dayplan.now`, `dayplan.action`, `dayplan.next.<index>`, `dayplan.done.<index>`, `dayplan.balance`, `dayplan.how`, `dayplan.how.close`. The header "Time to sleep" keeps `dayplan.now`. An index counts every row in its section, time-awake rows included, from 0.

### 12.9 Texts

- **No working text yet:** "Day Summary", "Planned time awake", "Fell asleep" as a label, "Counted from the logged sleeps.", "Day Balance", "Usual at this age", the three balance sentences. "Woke up" is in § 11.
- **Possible words, not final:** "Now", "Next", "Done", "Time awake", "Naps", "Day sleep", the under-4-months line, "Add sleeps for accuracy", and all of "How This Plan Works".
- **Reused as they are:** the card's titles, lines, hero labels and actions, and "In your schedule" from the notice. Each must have the same words in both places.

## 13. Sleep schedule screen

Settings → the baby section → "Sleep Schedule", a navigation row under the baby's own row. Home's "Open Schedule" (§ 5) pushes the same screen inside Home's stack. Nothing on it is locked.

### 13.1 Order

```
┌────────────────────────────────┐   Fit check, under the times:
│ ‹         Sleep Schedule       │  ┌────────────────────────────┐
│ ┌────────────────────────────┐ │  │ The day plan doesn't fit   │
│ │ Wake time          7:00 AM │ │  │ this schedule              │
│ │ Bedtime            8:00 PM │ │  │ The plan needs more time   │
│ └────────────────────────────┘ │  │ between wake and bedtime.  │
│ (the limits, in words)       † │  │ For the plan               │
│ (the fit check, when needed)   │  │ 13 h 30 min                │
│ ┌────────────────────────────┐ │  │ In your schedule           │
│ │ Naps               (−) (+) │ │  │ 13 h                       │
│ │ 2                          │ │  │ Difference                 │
│ │ Set by you               † │ │  │ 30 min                     │
│ │ Back to Auto               │ │  │ Not saved until it fits. † │
│ └────────────────────────────┘ │  │ Move Bedtime to 8:30 PM    │
│ Preview                      † │  └────────────────────────────┘
│ ┌────────────────────────────┐ │
│ │ (wake, naps, time awake,   │ │
│ │  night)                    │ │
│ └────────────────────────────┘ │
│ (what the preview shows)     † │
│ ┌────────────────────────────┐ │
│ │ Plan hints            (on) │ │
│ │ Hidden hints           2 › │ │
│ └────────────────────────────┘ │
│ ┌────────────────────────────┐ │
│ │ Day balance          (off) │ │
│ │ "Earlier…" times  5, 10  › │ │
│ └────────────────────────────┘ │
└────────────────────────────────┘
```

The same `List` as Settings, with the same background, insets and surfaces. Its first row is `BBScreenListHeading(title:)`. Rows are min height 44. A footer is text type in BBTextSecondary and wraps. Times, fit check, naps and preview come in that order, so each change and its result are next to each other. Where a row holds more than one button, each button has `.buttonStyle(.borderless)`; otherwise the List row takes every tap.

### 13.2 What saves, and when

- **Everything applies at once**, as elsewhere in Settings. There is no Save button, so switches and times behave the same way.
- **A change of wake time or bedtime that fits** is saved as soon as it is made. Only the time the parent changed becomes their own; the other may still move with age.
- **A change that does not fit is held, not saved.** The pickers, the fit check and the preview show the held times. The fit check adds "Not saved until it fits."† Home and the reminders keep the saved schedule. Once the held times fit, by hand or with the one-tap fix, they are saved together. This lets a parent change both times even when the first change alone does not fit. Leaving the screen drops the held times; the line has already said they are not saved.
- **A saved schedule can stop fitting**, for example at a new age. The fit check then shows on opening **without** that line, because these are the saved times. The other controls still work.
- **With "No naps" nothing is held**, because there is no fit check (§ 13.4). A change of a time is saved as soon as it is made. If times are held when the parent goes to "No naps", they are saved together with the count.
- **Going from "No naps" back to a number or to Auto** can bring the fit check back on the saved times. It then shows without "Not saved until it fits.", as above.
- **The nap count and the switches never wait for the times.** Except at "No naps", the fit check does not depend on the count: it asks whether any usual count for the age fits the day. A saved change to the times or the count updates the plan, Home and the reminders together.

### 13.3 Wake time and bedtime

- Two rows: label in field type, BBTextPrimary, and a compact `DatePicker` (hour and minute, to the minute). They stack sm 8 apart when they do not fit side by side, and always at accessibility sizes. The time is exact.
- **The pickers stay inside the limits**, so no impossible pair can be saved. A time the parent set never moves by itself:
  - **Wake:** from 5:00 to 9:30 AM, and from 10 to 17 h before the bedtime shown.
  - **Bedtime:** from 10 to 17 h after the wake shown, and no later than 11:30 PM.
  - **A time that is still the age's default does not limit the other picker.** While bedtime is the default, the wake picker runs the whole 5:00–9:30 AM; while wake is the default, the bedtime picker runs 3:00–11:30 PM. The default then moves by the least needed (below). A picker takes the 10–17 h limit only from a time the parent set; with both times the parent's, the limits above stand as written. Otherwise a valid time (a 5:00 AM wake in the first weeks, a 5:00 PM bedtime at three years) could not be picked until the other time was changed first. An early bedtime can move a default wake a long way; the screen shows the new wake with no note.
- **A footer gives the limits in words**†: the wake hours, the latest bedtime, and a night of 7 to 14 h. Otherwise a parent would only find that the picker stops.
- **The pair shown is always inside the limits.** When one time is the parent's and the other is the age's default, the default is moved by the least that brings the pair inside them. For example, with wake set to 5:00 AM and an age whose default bedtime is 10:30 PM, bedtime is 10:00 PM, a day of 17 h. The moved time is still a default:
  - It is shown as the time in use, with no mark or note, and it still moves with age.
  - When the parent changes their own time, it is worked out again from the age's default, so it can move back toward that default.
  - Home, the plan, the reminders, this screen and the onboarding all follow this rule, so the saved pair is the same everywhere. Times held on this screen follow it too, but stay here until they are saved (§ 13.2).
- **A pair inside the limits can still not fit the day.** That is the fit check (§ 13.4).

### 13.4 The fit check

It is a section of its own between the times and "Naps", present only when the times shown do not fit, and never with "No naps". Its parts come in this order, sm 8 apart: the notice's title (title type, `BBSteppedText`), the sentence for the direction (text), three stacked value rows, "Not saved until it fits."† when the times are held (text, BBTextPrimary), and the fix. These are § 5's words and rows, and the numbers come from the same check.

| case | sentence | fix |
|---|---|---|
| the day is too short | "The plan needs more time between wake and bedtime." | "Move Bedtime to 8:30 PM", later |
| the day is too long | "The plan needs less time between wake and bedtime." | "Move Bedtime to 7:30 PM", earlier |
| either, and no bedtime inside the limits fits | the same sentence | no button. A line instead: "Change the wake time too."† |

- **The last case:** Home's notice has "Open Schedule" in place of the move. On this screen that button would lead nowhere, so a line says what to change.
- The fix is action type in BBPrimary, at least 44 × 44, leading. It changes the bedtime only, to the exact time it names.
- There is no red, icon, close or menu. It shows with hints off too.
- **With "No naps" there is no fit check**, here or as Home's notice (§ 5): a day without naps has nothing to fit. The limits of § 13.3 still apply. Choosing "No naps" while the fit check shows makes it leave.

### 13.5 Naps

- **Row:** "Naps" (field type, BBTextPrimary), then the value (figure, BBTextPrimary) xs 4 below. Trailing, at least sm 8 from them: two buttons sm 8 apart, each 44 × 44, `minus.circle` and `plus.circle`, 22 regular, BBPrimary (5.62 / 6.16 on BBSurface). At accessibility sizes the buttons go under the value, leading, sm 8 below. Buttons keep their places as the value changes.
- **Under the value, sm 8 below:**
  - **Auto:** the line "Auto" (text, BBTextSecondary), and the value is the number the plan picked. There is no "Back to Auto".
  - **By hand:** the line "Set by you"† (text, BBTextSecondary) and the button "Back to Auto" (action, BBPrimary, at least 44 × 44). They sit on one line if they fit, at least sm 8 apart, else stacked; always stacked at accessibility sizes.
- **The first tap on − or +** starts from the number on screen, changes it by one and turns Auto off. The line and button appear right there. Choosing the number Auto had picked is still by hand.
- **Range:** from 1, or from **0 at 12 months and over**, up to 2 above the usual range for the age. The age is the one the plan uses. At 0 the value is the words "No naps". Auto never picks 0. At either end that button is disabled.
- **A saved number now outside the range**, for example after a birthday, is shown as it is. It can only move toward the range. **The one exception is a saved 0 under 12 months**, for example after the birth date is corrected: it reads as Auto, with Auto's number and line and no "Back to Auto".
- **One note at most**, under that line (text, BBTextSecondary, no colour change). The first that holds is shown: the number does not fit this schedule, "This number doesn't fit this schedule."†; or the number is outside the usual range, "Usual at this age: 1–2"†. A count of 0 has neither. A note never blocks anything, and the plan keeps the parent's number.
- **Past the table's range** there is no Naps section and no fit check. The preview shows the night only.

### 13.6 Preview

- **What it is:** the plan Home shows on a day with no change from logged sleeps, from the same engine and the times and count on screen. A footer says so.† Today's Home can differ, because logged sleeps move what is ahead.
- **Rows:** "Wake time", exact, as a time-awake row (§ 12.2); then § 12.2's planned rows in order, ending with "Night Sleep". Each planned time has "≈". At the weak-evidence ages, § 12.4's extra line comes first in this footer.
- **"No naps", or past the table's range:** "Wake time" and "Night Sleep" only, with the footer "The plan shows only the night." There are no nap or time-awake rows.
- It updates after every change, with `easeInOut(0.25)` or, with Reduce Motion, no animation. While the fit check shows, the preview stays and still follows the times on screen.

### 13.7 Hints, balance and the "Earlier…" times

| row | default | spec |
|---|---|---|
| "Plan hints" | **on** | `SettingsSwitchRow`, `lightbulb.fill`; its line says what hints do. The section's footer says that messages about the schedule, a new age and missing sleeps do not depend on this switch |
| "Hidden hints" | — | navigation row, `eye.slash.fill`, trailing a plain count, "0" included. It is there with hints off too, so it is always in the same place |
| "Day balance" | **off** | `SettingsSwitchRow`, `equal.circle.fill`; the line says it compares day sleep with the usual range on the plan screen† |
| "Earlier…" times† | **5 and 10 min** | navigation row, `clock.arrow.circlepath`, trailing the chosen numbers, shortest first; below the label if they do not fit, and always below it at accessibility sizes |

- **Hidden hints**, a pushed list: one row for each kind hidden with "Don't show such", in the order of the hints. The name is field type and wraps; "Turn Back On" is action type in BBPrimary, at least 44 × 44, always under the name, because most languages would not fit both on one line. The button removes the row, and that kind can show again when it next applies. VoiceOver reads the button with the hint's name; focus goes to the next row, or to the empty text. Empty: "No hidden hints."† (text, BBTextSecondary). "Until tomorrow" is not listed, as it ends by itself. With hints off, a footer says that a hint turned back on shows only when "Plan hints" is on.†
- **"Earlier…" times**, a pushed list: 5, 10, 15, 20, 30, 45, 60 and 90 min, each from a plural family. Each row is a whole-row button with a trailing `checkmark` (17 semibold, BBPrimary), and VoiceOver says selected. Any number can be chosen, none included; the "Earlier…" sheet then has "Exact Time" only (§ 3.2). A footer says so.†

### 13.8 Row in Settings, AX2, VoiceOver, identifiers

- **The row in Settings** is in the same section as the baby's row: "Sleep Schedule", `bed.double.fill`, drawn like the other navigation rows in Settings. It is there only when there is a baby, and the new features are on.
- **AX2 on a 320 pt phone:** everything wraps or stacks as above, and nothing is cut or scaled. **Font metrics, not renders, some en and ru strings only:** beside the nap buttons the value has 152 pt. Russian "No naps", «Без дневного сна», takes 143.9 of them at Large, so it can wrap at larger sizes. At AX2, with the buttons under it, it takes two lines of 256. The picker rows, the preview, and rows with an icon or a switch beside the words are not measured.
- **VoiceOver:** the value and its line are one element ("Naps, 2, Set by you"). The buttons say "Decrease number of naps" and "Increase number of naps", and after a tap the new value is announced. When the fit check appears, its title is announced once and focus stays on the picker. After the fix, focus goes to "Bedtime" and its new time is read. After "Back to Auto", focus goes to the value.
- **Identifiers:** `settings.sleep_schedule`; `schedule.wake`, `schedule.bedtime`, `schedule.fit`, `schedule.fit.move`, `schedule.naps.value`, `schedule.naps.decrease`, `schedule.naps.increase`, `schedule.naps.auto`, `schedule.naps.note`, `schedule.preview`, `schedule.hints`, `schedule.hidden`, `schedule.balance`, `schedule.earlier`; `schedule.hidden.<hint>`, `schedule.earlier.<minutes>`.

### 13.9 Texts

- **No working text yet:** the limits footer, "Not saved until it fits.", "Change the wake time too.", "Set by you", both nap notes, "Preview" and its footer, the balance switch's line, the "Earlier…" times row with its list title and footer, the empty Hidden hints text, and that list's footer with hints off.
- **Possible words, not final:** "Sleep Schedule", "Wake time", "Bedtime", "Naps", "No naps", "Auto", "Back to Auto", "Plan hints" with its line and footer, "Hidden hints", "Turn Back On", the eight names of hints, and the buttons' VoiceOver labels. "Day balance" also needs final words, the same as § 12.6's header.

## 14. Sleep reminders screen

Settings → Notifications → "Sleep Reminders", the first row of that section. It is a navigation row with `moon.zzz.fill`, present only when there is a baby and the new features are on. The row that opens the system's notification page stays just below it and keeps its action; with the new features on, its name says where it leads. Nothing here is locked.

### 14.1 Order

```
┌────────────────────────────────┐   Notifications refused,
│ ‹        Sleep Reminders       │   at the top:
│ (notifications off, if so)     │  ┌────────────────────────────┐
│ ┌────────────────────────────┐ │  │ Notifications are off      │
│ │ Before a nap          (on) │ │  │ Turn them on in iOS        │
│ │ How long before   20 min ⌄ │ │  │ Settings to get reminders. │
│ │ Before bedtime        (on) │ │  │ The day plan works         │
│ │ How long before   20 min ⌄ │ │  │ without them.              │
│ │ Before a nap's             │ │  │ Open Settings ›            │
│ │ planned end          (off) │ │  └────────────────────────────┘
│ └────────────────────────────┘ │
│ (how far ahead they are set)   │
│ Your reminders                 │
│ ┌────────────────────────────┐ │
│ │ Bath time             (on) │ │
│ │ 6:30 PM                    │ │
│ │ ⊕ Add Reminder             │ │
│ └────────────────────────────┘ │
│ (up to five)                   │
└────────────────────────────────┘
```

It is the same `List`, heading, row heights and footers as § 13.1. Every change except in the editor applies at once, and the pending reminders are rebuilt. These settings belong to the device, not the baby.

### 14.2 Plan reminders

| row | default | lead time | choices |
|---|---|---|---|
| "Before a nap" | **on** | **20 min** | 5, 10, 15, 20, 30, 45, 60 |
| "Before bedtime" | **on** | **20 min** | 5, 10, 15, 20, 30, 45, 60 |
| "Before a nap's planned end" | **off** | **5 min** | 5, 10, 15 |

- **Switch:** `SettingsSwitchRow` without a second line, since the name says when the reminder comes. If the component needs an icon: `moon.zzz.fill`, `bed.double.fill`, `alarm.fill`.
- **"How long before"** sits under its switch, only while that switch is on. It is a system menu picker: label in field type, BBTextPrimary; value in value type, BBPrimary, with `chevron.up.chevron.down`. The value goes under the label when they do not fit side by side, and always at accessibility sizes. VoiceOver reads the reminder's name with it, because the label alone is the same for all three. Turning a switch off keeps its lead time.
- **The last row's choices stop at 15 min**, because a longer lead could come before a short nap has begun. A saved lead time outside a list is shown as it is.
- **Nothing here says to wake the baby.** The row names a time in the plan, and the reminder does the same.
- **The last row's reminder belongs to a day sleep that is running.** It is set when that sleep starts, for its planned end minus the lead time. None waits for a nap that has not started.
- **Footer:** the reminders before a nap and before bedtime are set for today and tomorrow, and opening the app sets the next ones. It must not say this of the last row's reminder; the working text's "Plan reminders" covers all three, so it needs new words.† When the plan has no naps (the count is 0, or the age is past the table's range), it adds that only the bedtime reminder comes.† The two nap rows stay, so a choice is not lost if naps come back.
- **The softer texts** at the weak-evidence ages are in the reminders themselves. This screen's words are the same at every age.

### 14.3 Your reminders

- **Row:** the text (field type, BBTextPrimary, wraps in full), xs 4 above its exact time (text, BBTextSecondary). They are one button that opens the editor. The reminder's own switch is trailing, or under them when words don't fit beside it and always at accessibility sizes; it is a separate target. Rows go by time of day. Each reminder repeats every day.
- **None:** only "Add Reminder". **One to four:** the rows, then "Add Reminder" (`plus.circle.fill`, action type, BBPrimary, min 44). **Five:** the button is gone, so a sixth cannot be added and no dead button is left. The footer "You can add up to five." shows in all three cases and explains why it is missing.
- **Editor:** a sheet like the baby profile's: `NavigationStack`, Cancel and Save in the bar, and the pinned Save button. "Text" comes first: a visible label over a field that grows, with the placeholder from the texts below. "Time" is second, a compact picker. The time starts at the next full hour, and the switch of a new reminder is on. Save is disabled until the text has a character that is not a space.
- **Delete** is a named button at the end of the editor, only for a saved reminder: "Delete Reminder"† (`role: .destructive`, min 44). It asks first, as deleting a medication does, then closes the editor and removes the pending reminder. The row has no swipe.

### 14.4 When iOS does not allow notifications

| state | at the top | switches |
|---|---|---|
| allowed | nothing | as saved |
| not asked yet | a notice: "Notifications aren't allowed yet. Reminders won't come until you allow them."† and "Allow Notifications"† | as saved, and usable. Turning one on also asks, through the app's one request |
| refused | "Notifications are off", the body in the wireframe, and one button, "Open Settings" | all shown off and disabled, the parent's own included, as the medication reminder's switch is. Lead times are hidden. The saved choices are kept and come back once notifications are allowed |

- **Until the state has been read**, there is no notice and the switches show their saved values. Otherwise "not asked yet" would flash on every opening. The state is read on opening and each time the app becomes active, so the screen is right after a visit to Settings.
- **Notice:** the first section of the list, with no close. The title, where there is one, is title type with `BBSteppedText`; the body is text type, BBTextPrimary, sm 8 below. The action is action type in BBPrimary, at least 44 × 44, leading, sm 8 below. "Open Settings" has the `chevron.right` of the medication reminder's button. There is no red and no icon: the choice is the parent's.
- **Adding, editing and deleting the parent's own reminders still work** in every state, because the notice already says they will not come yet.
- **The plan, the card on Home and the hints do not change** in any of these states.

### 14.5 AX2, motion, VoiceOver, identifiers

- **AX2 on a 320 pt phone:** names, the parent's text, labels and buttons wrap in full. Nothing is cut or scaled. **Font metrics, not renders, en and ru only, at the row's full 256 pt:** the longest switch name is Russian and takes two lines at Large and three at AX2. The notice's text takes up to four lines at Large and seven at AX2. An icon or a switch beside the words leaves less room; that is not measured.
- **Motion:** a lead-time row and the notice come and go with `easeInOut(0.25)`, or with no animation under Reduce Motion.
- **VoiceOver:** a parent's reminder is two elements: its text and time as a button, and a switch with the same text as its label. Deleting moves focus to the next row, or to "Add Reminder". After the request is answered, focus goes to the notice if notifications are refused, otherwise to the first switch.
- **Identifiers:** `settings.sleep_reminders`; `sleepreminders.before_nap`, `.before_bedtime`, `.before_wake`, each with `.lead`; `sleepreminders.own.<index>` with `.switch`; `sleepreminders.add`, `sleepreminders.allow`, `sleepreminders.open_settings`; `sleepreminders.edit.text`, `.time`, `.save`, `.delete`.

### 14.6 Texts

- **No working text yet:** the notice and button for "not asked yet", a footer about only the nap and bedtime reminders (§ 14.2), its line for a plan with no naps, "Delete Reminder" with its question, the editor's titles for a new and a saved reminder, and VoiceOver's label for a lead time.
- **Possible words, not final:** the screen's name, the three rows, "How long before", the footer on how far ahead reminders are set, "Your reminders", "Add Reminder", "Text" with its placeholder, "You can add up to five.", "Notifications are off" with its body, and the new name of the system settings row. "Time" and "Open Settings" already exist.

## 15. Onboarding

Ten pages with the new features on; the nine of 1.4.0 with them off. A parent who updates sees none of them and gets "Check your schedule" once on Home (§ 5). A new parent does not get that notice, having just seen the times. Nothing here sells anything or mentions Premium.

| # | page | change |
|---|---|---|
| 1 | Welcome | **changed:** the promise, § 15.1 |
| 2 | Name | none |
| 3 | Birth | none in layout |
| 4 | **Schedule** | **new**, § 15.2 |
| 5 | Feeding | none |
| 6 | Growth | none |
| 7 | Fact | texts only; the first sentences, their numbers and the count-up stay |
| 8 | Growth showcase | none |
| 9 | Notifications | **changed:** texts and one icon, § 15.4 |
| 10 | Widgets | texts only, § 15.5 |

Schedule comes right after Birth because its defaults need the birth date and the weeks of pregnancy. Progress on the five question pages: name 0.18, birth 0.40, schedule 0.62, feeding 0.82, growth 1.0. With one more page the bar starts a little lower than in 1.4.0 (0.22), and no step is longer than the longest there (0.28). The other five pages have no bar. Schedule needs its own value in the recorded page views, so the pages after it must not be recorded under shifted numbers.

### 15.1 Welcome

- **The promise names sleep and feeding.** It takes the tagline's place: headline (18 medium, BBTextPrimary; line 21.2 at Large, 38.8 at AX2), then the body sm 8 below (text, BBTextPrimary), then the age note sm 8 below (label, BBTextSecondary). All three are centred, lg 24 from the sides, and wrap with no forced line breaks and no line limit.
- **The age note stays.** The page comes before the birth date, so every parent sees the same promise, but the feeding line on Home stops at 12 months.
- The brand, the three feature cards, the entrance motion and "Start" do not change. The top block's height of 320 is a minimum, so the promise makes it taller. The whole page scrolls, "Start" included.

### 15.2 Schedule

```
┌────────────────────────────────┐   The times don't fit:
│ ▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬▬──────────│  ┌────────────────────────────┐
│ ‹ Back                         │  │ Wake time          7:00 AM │
│              (bed)             │  │ Bedtime            9:30 PM │
│    What are your usual wake    │  └────────────────────────────┘
│       time and bedtime?        │  (the limits, in words)      †
│    The day plan starts from    │  ┌────────────────────────────┐
│          these times.          │  │ The day plan doesn't fit   │
│ ┌────────────────────────────┐ │  │ this schedule              │
│ │ Wake time          7:00 AM │ │  │ (sentence, three values)   │
│ │ Bedtime            7:30 PM │ │  │ Move Bedtime to 8:45 PM    │
│ └────────────────────────────┘ │  └────────────────────────────┘
│ (the limits, in words)       † │  (no preview)
│ Preview                      † │
│ ┌────────────────────────────┐ │
│ │ Naps                     3 │ │
│ │ First nap                  │ │
│ │ ≈ 9:05 AM – ≈ 10:20 AM     │ │
│ │ Night Sleep                │ │
│ │ ≈ 7:30 PM                  │ │
│ └────────────────────────────┘ │
│ [           Next  →          ] │   Next is disabled
└────────────────────────────────┘
```

- **The times, durations and counts in the drawings of §§ 12–15 are examples** that show the layout. They are not results from the engine. A "day" in the fit check is the time from wake to bedtime.
- **Frame:** as on Birth, with the progress bar, Back, a scroll view, and Next below it, not over it. The scroll area starts 8 pt below the Back label, so scrolled text never touches it (from 1.6 the same on Name, Birth, Feeding and Growth; design-system § 4.1). The content is `onboardingHeroIcon("bed.double.fill")` in the sleep colour, title and hint in Birth's types, then the cards, xl 32 apart. Cards are full width with lg 24 at the sides.
- **Times:** one `bbCard()` with § 13.3's two rows, picker limits (the same ranges from the same one place as the schedule screen, a default time included: it does not limit the other picker), stacking and limits line (text, BBTextSecondary, sm 8 below the card). The defaults come from the age, so a parent who agrees only taps Next.
- **The nap count is not asked.** It stays on Auto and can be changed in settings (§ 13.5).
- **Fit check:** § 13.4's parts, words and three cases, in a `bbCard()` md 16 below the limits line. There is no "Not saved until it fits.", as nothing is saved yet. In the last case the line says what to change. There is no "Open Schedule" here.
- **Next waits until the times fit.** Until then it is disabled, drawn as on the name page, and the fit check is its visible reason. The times are always inside the limits (§ 13.3), so the limits never hold Next. VoiceOver gets a hint on Next: "Available once the times fit."† Back always works.
- **When the fit check appears**, the page scrolls until its last line or button is fully visible above Next. If the card is taller than the space, its top is shown first and the button can be scrolled to. With Reduce Motion the scroll has no animation. VoiceOver announces the title once, and focus stays on the picker.
- **After the one-tap fix** the card leaves, Next works, and VoiceOver focus goes to "Bedtime", which reads its new time.

### 15.3 Preview, defaults and saving

- **Preview:** three stacked value rows from the base plan for the times on screen, with the real engine: "Naps" (the number Auto picked), "First nap"† (its planned start and end) and "Night Sleep" (its planned start, with no end). Planned times have "≈". It has only three rows because a newborn's seven naps would push everything else off the page; the full day is on the plan screen. The same label and footer as § 13.6 apply, with § 12.4's extra line first at the weak-evidence ages.
- **Past the table's range** there is no fit check. The preview has "Night Sleep" only, with "The plan shows only the night."
- **While the fit check shows, the preview is hidden**, so the reason and its fix are the next thing on the page.
- **Back, then a different birth date or number of weeks:** a time the parent has not touched takes the new age's default, kept inside the limits (§ 13.3). One they changed stays. The check runs again, and Next follows it.
- **The times are held until the last page** and saved with the baby when it is created there. Only a time the parent changed, by hand or with the fix, is marked as theirs. Until then nothing about the schedule is stored.
- **After the last page**, Home's card already shows the next slot of the base plan. There is no separate "your plan" page, because the preview has already shown what the times give.

### 15.4 Notifications

- The layout, the one system request, "Turn on notifications" and "Not now" do not change. Refusing or skipping leaves the plan and the card as they are; § 14.4 says what the reminders screen then shows.
- **The title and all three points get new texts** that match the new reminders: a feeding reminder up to 12 months, sleep reminders from the plan, and what can come through Do Not Disturb.
- **The first point's icon becomes `heart.fill`**, the feeding symbol on the welcome page, in place of `waveform.path.ecg`. A heart trace went with "learns your rhythm". Beside the new text, which makes no such claim, it would look like a medical reading. `moon.zzz.fill` and `bell.slash.fill` still fit. The tint and the badge stay.

### 15.5 Facts and the last page

- **Facts:** the second sentences of the newborn and infant facts change, because they spoke of the old tracking. The page's layout does not.
- **Last page:** the button, the title and the list of free features name the day plan. The button grows with its text and is never cut. The list wraps in full, with no price and no lock.

### 15.6 AX2, identifiers, texts

- **AX2 on a 320 pt phone:** the schedule page scrolls in full above Next, and rows and value rows stack. "Move Bedtime to …" can always be scrolled fully clear of Next. **Font metrics, not renders, en and ru only, 272 pt:** at AX2 the promise takes up to 2 + 5 + 4 lines (headline, body, age note), the schedule title four at its first step, and its hint up to four. The title's own steps, the cards and § 15.4's texts are not measured.
- **Identifiers:** `onboarding.page.schedule`; `onboarding.schedule.wake`, `.bedtime`, `.fit`, `.fit.move`, `.preview`; `onboarding.next` as on the other question pages.
- **No working text yet:** "First nap" and VoiceOver's hint on Next. The limits line, "Change the wake time too.", "Preview" and its footer are the same texts as in § 13.9.
- **Possible words, not final:** the promise's headline, body and age note; the schedule's title and hint; the notifications title and three points; both facts' second sentences; and the last page's button, title and list. "Wake time" and "Bedtime" are the same texts as in § 13.
