# 1.6 "Rhythm": the look

This file holds the look of release 1.6. It has four parts: § 1 is the fitted plan. The Rhythm screen with its days and trends, Baby's energy with My schedule and the two settings, and Day rhythm will follow as §§ 2–4.

The base is the day plan of 1.5 (`m6-day-plan.md`). Every rule there stays unless a section here changes it by name. Home's next-sleep card keeps its fourteen states and its layout. Every planned time keeps "≈" in both modes and at every step. A fact stays exact.

Texts marked † have no working words yet. All words here are working text: the final copy is written later, and it may change a word but not a part's place or its type.

## 1. The fitted plan

In 1.6 the plan can be **fitted to the baby**: nap lengths, the times between sleeps and the number of naps follow the baby's last 7 full days. Wake time and bedtime are never learned. They change only when the parent taps an offer or edits the schedule. Without Premium the plan is the one 1.5 gives, **by the table**.

### 1.1 Who sees what

| part | Premium, fit on | Premium, fit off | Premium, times fixed in My schedule | free (or lapsed) | not yet known |
|---|---|---|---|---|---|
| strip or mark, plan screen (§§ 1.3, 1.4) | yes | — | — | — | — |
| Tomorrow, plan screen, from 12:00 (§ 1.5) | yes | yes, by the table | yes, from My schedule | — | — |
| locked card, plan screen (§ 1.6) | — | — | — | yes | — |
| hints 9–12, Home (§ 1.8) | yes | — | — | — | — |
| fit switch, schedule screen (§ 1.10) | yes, on | yes, off | yes, with the paused line | absent | absent |
| lapse notice, Home (§ 1.9) | — | — | — | once, after a lapse | — |

- **"Not yet known"** is the time before the app knows whether the parent has Premium. It is a first launch before the store answers; later launches use the last answer this device received. In that time a screen draws neither a lock nor a Premium part. They are left out, with no space kept for them, and they come in once the answer arrives (§ 1.11).
- **Home shows none of the parts in this section** except the hints 9–12 and the lapse notice, which use the one notice slot. Home never shows the strip, the mark, Tomorrow or a lock.
- **"Sleep Schedule" on the plan screen** (§ 1.7) is for everyone.

### 1.2 The plan screen

```
 Premium, day 1 of the fit                 free
┌────────────────────────────────┐  ┌────────────────────────────────┐
│ ‹            Day Plan          │  │ ‹            Day Plan          │
│ ┌────────────────────────────┐ │  │ Now                            │
│ │ ▬ ▭ ▭                      │ │  │ ┌────────────────────────────┐ │
│ │ 1 of 3 days counted        │ │  │ │ Woke up                    │ │
│ └────────────────────────────┘ │  │ │ 2:40 PM                    │ │
│ Now                            │  │ │ …                          │ │
│ ┌────────────────────────────┐ │  │ └────────────────────────────┘ │
│ │ Woke up …                  │ │  │ Next                           │
│ └────────────────────────────┘ │  │  (rows)                        │
│ Next                           │  │ Done                           │
│  (rows)                        │  │  (rows)                        │
│ Done                           │  │ ┌────────────────────────────┐ │
│  (rows)                        │  │ │ Tomorrow and a fitted plan │ │
│ Tomorrow                       │  │ │ 🔒 See tomorrow's plan, …  │ │
│ ┌────────────────────────────┐ │  │ │    Available with Premium  │ │
│ │ Wake time       ≈ 7:00 AM  │ │  │ └────────────────────────────┘ │
│ │ ────────────────────────── │ │  │ ┌────────────────────────────┐ │
│ │ Time awake    ≈ 2 h 15 min │ │  │ │ Sleep Schedule           › │ │
│ │ ────────────────────────── │ │  │ │ ────────────────────────── │ │
│ │ Nap  ≈ 9:15 AM – ≈ 10:30 AM│ │  │ │ How This Plan Works        │ │
│ │ ≈ 1 h 15 min               │ │  │ └────────────────────────────┘ │
│ │ …                          │ │  └────────────────────────────────┘
│ │ Night Sleep      ≈ 8:00 PM │ │
│ └────────────────────────────┘ │   Premium, day 3 and later, when the
│ (what Tomorrow is)           † │   fitted plan differs from the table:
│ ┌────────────────────────────┐ │   the strip's card is gone, and the
│ │ Sleep Schedule           › │ │   first line on the screen is
│ │ ────────────────────────── │ │
│ │ How This Plan Works        │ │   ✦ Fitted to your baby
│ └────────────────────────────┘ │
└────────────────────────────────┘
```

The order, top to bottom:

1. The strip (§ 1.3), or the group of the mark (§ 1.4) and the screen notes (§ 12.4 of the 1.5 note).
2. The summary, Now or Time to sleep, Next, Done, and Day Balance when it is on, all as in 1.5.
3. Tomorrow (§ 1.5), or for a free parent the locked card (§ 1.6).
4. The last card: "Sleep Schedule" (§ 1.7) and "How This Plan Works".

The shell is the 1.5 shell: parts lg 24 apart, horizontal padding md 16, top md 16, bottom xl 32. Nothing else on the screen moves.

- **Tomorrow comes after today's parts, Day Balance included**, because the balance is about today. Balance is off by default, so Tomorrow usually stands right under Done.
- **The strip is first** because it says how much the plan knows. The parent should read that before the times. The mark is a caption, not a card, so it takes one line.

### 1.3 The strip

It shows **only** with Premium, the fit on and no time fixed in My schedule, while fewer than 3 full days are counted. It is also absent at night-only (state 14 of the card): with no naps there is nothing to fit.

| step | full days counted | segments | text (working) |
|---|---|---|---|
| 0 | none | ▭ ▭ ▭ | "Log the sleeps" |
| 1 | 1 | ▬ ▭ ▭ | "1 of 3 days counted" |
| 2 | 2 | ▬ ▬ ▭ | "2 of 3 days counted" · second text "The plan is still approximate" |
| — | 3 or more | the strip is gone | the mark may show (§ 1.4) |

| part | spec |
|---|---|
| box | `bbCard()`, padding md 16, full width (256 pt of content on a 320 pt phone). Not a button: nothing in it can be tapped |
| content | `VStack(alignment: .leading, spacing: sm 8)`: the segments, then one or two texts |
| segments | `HStack(spacing: xs 4)` of three capsules, each 24 × 6 pt, radius 3. A counted day is filled BBPrimary. A day not yet counted is a 1.5 pt BBPrimary stroke drawn inside the same 24 × 6 shape. Fill against outline marks the difference, so it does not rest on colour. Their size is fixed and does not scale with text size. Hidden from VoiceOver: the text says the same |
| first text | text type (15 regular rounded relative to `.body`, the SF line 17.7 pt at Large, letter-spacing 0), BBTextPrimary, leading, wraps with no line limit (`wordFitTypesetting()`) |
| second text | the same type in BBTextSecondary, xs 4 under the first; only where the copy has one (step 2) |
| geometry | at Large on 320 pt, one line of text: card 16 + 6 + 8 + 17.7 + 16 = 63.7 pt tall; the segments start at the content's leading edge, 16 pt inside the card |

- **No step says "ready", and no text says "fitted" before day 3.** Every time under the strip keeps "≈", as on every day.
- **The strip counts days and never names one.** A day stops counting when it is not full, and the strip can step back, for example from 2 to 1 when an old full day leaves the 7-day window. It shows the step as it stands and does not explain the change.
- **Not on Home**, and not in the schedule screen's preview.

### 1.4 The mark

A caption, "Fitted to your baby" (working), with a glyph. It shows **only when the strip is gone** (3 full days or more) **and** the fitted plan differs from the table's plan. When the two are the same, nothing shows: the plan is the usual one and needs no mark.

| part | spec |
|---|---|
| place | first on the screen, with no card, on BBBackground, full width (288 pt on 320). When there are screen notes, the mark and the notes form one group, sm 8 apart, the mark first; the group stands lg 24 above the next part |
| layout | `HStack(alignment: .firstTextBaseline, spacing: xs 4)`: glyph, then text |
| glyph | `sparkles`, 13 regular relative to `.footnote`, BBPrimary. Hidden from VoiceOver: the words carry the meaning |
| text | caption type: 13 regular rounded relative to `.footnote`, the SF line 15.3 pt at Large, letter-spacing 0, BBTextSecondary, leading, wraps (`wordFitTypesetting()`) |
| tap | none. It is not a button and has no chevron. "How This Plan Works" explains the fit in a step of its own, shown only where the mark may show |

- **The same glyph, `sparkles`, marks the fit switch** on the schedule screen (§ 1.10), so a parent can link the two. It stands for "fitted" nowhere else in the app.
- The mark never stands on Home, in Tomorrow, or beside a single row. It speaks for the whole plan.

### 1.5 Tomorrow

From 12:00 until midnight, the plan screen shows tomorrow's plan. It is computed as the plan stands today: tomorrow's age, the mode in use, the fit as it is today, and no carry-over from today. Its times are the times of tomorrow's reminders at the same moment.

| part | spec |
|---|---|
| header | `BBSectionHeader` "Tomorrow" (title3, BBTextPrimary, a VoiceOver header), sm 8 above its card, as the other sections |
| card | `bbCard()`, padding md 16; `BBPlanRow` and `BBPlanAwakeRow` as in § 12.2 of the 1.5 note, spacing 0, `Divider()` between rows |
| rows | "Wake time" over "≈ 7:00 AM", shaped as a time-awake row. Then, for each nap: a time-awake row, then the nap row with its range and length. Then the last time-awake row and "Night Sleep" with its start only. **Every time and amount carries "≈"**, the wake time included: tomorrow's real wake is not known yet. Night only: "Wake time" and "Night Sleep" |
| note | under the card, sm 8 below, no card: text type, BBTextSecondary on BBBackground. It says that tomorrow's times can change with tonight's sleep and the morning wake † |
| read only | no row is a button. No chevron, no swipe, no context menu, no focus target beyond reading |

- **It shows in every card state** from 12:00, because it does not depend on today's records. At midnight it leaves, and today's plan takes over.
- **The "In your schedule" footer is not used here**, and neither is a hint. Tomorrow has no applied changes to explain.
- **When the parent changes the schedule**, Tomorrow follows at once, as the reminders do.

### 1.6 The locked card on the plan screen

A free parent sees one `BBLockedCard` in the place of Tomorrow, at any hour. It stands for both the fitted plan and Tomorrow, so there is one card and not two. It has no section header above it: the card's own title names it.

| part | spec |
|---|---|
| component | `BBLockedCard` as it is (design system § 7): the title, then the lock row with `lock.fill` in BBPrimary and up to three lines. The shell is md 16 padding, BBSurface, radius lg and the `card` shadow. The whole card is one button to the paywall |
| title (working) | "Tomorrow and a fitted plan" |
| teaser (working) | "See tomorrow's plan. After 3 days of logged sleep, the plan can fit your baby." It promises **no change on the day of purchase** |
| hint | `premium.locked_hint`, as everywhere |
| reason line | none |
| tap | opens the paywall as a sheet. Closing the sheet returns to the plan screen at the same scroll position |

- **No figure stands behind it.** No blurred plan, no greyed rows, no Tomorrow times, no count of days.
- **After a purchase or a restore**, the card fades out and Tomorrow, from 12:00, takes its place. The strip comes in at the top with a 0.25 s crossfade, with no relaunch (§ 1.11).
- **A lapsed subscriber** gets the same card, with no reason line.
- **None on Home, and none on the schedule screen.** The fit switch is simply absent there.

### 1.7 "Sleep Schedule" on the plan screen

The plan screen had no way to its schedule. The last card now holds two whole-row buttons, with a `Divider()` between them:

1. "Sleep Schedule": action type in BBPrimary, leading, min height 44, with `chevron.forward` 13 semibold in BBTextSecondary trailing, sm 8 from the label. It pushes the schedule screen inside the plan screen's stack. It is the same screen as Settings → "Sleep Schedule", and the row has the same name.
2. "How This Plan Works", as in § 12.7 of the 1.5 note (no chevron: it opens a sheet).

It is there for everyone, in every state. `BBScaleButtonStyle` on each row.

### 1.8 Hints 9–12

Four hints join the eight of 1.5, after them in the same one-at-a-time order. They show only on a calm day, when none of hints 1–8 applies, and only with Premium and the fit on. Each uses the 1.5 notice card (`BBNoticeCard`, § 5 of the 1.5 note) with its menu ("Hide for Today", "Turn Off This Kind of Hint"). Each hint with an offer has **one action and one "no"**. Nothing changes until the parent taps the action.

| # | hint | parts (working text) | action | "no" |
|---|---|---|---|---|
| 9 | fewer naps may suit | text: "On most of the last days, there were fewer naps than planned. 2 naps may suit now." | "Set 2 Naps" | "Keep 3 Naps" |
| 10 | bedtime has shifted this week | text: "This week, bedtime has been later than in your schedule." · rows "This week" ≈ 8:40 PM, "In your schedule" 8:00 PM | "Move Bedtime to 8:40 PM" | "Keep 8:00 PM" |
| 11a | wake time has shifted this week | text: "This week, the baby has woken earlier than in your schedule." · rows "Wake time" 6:30 AM, "Bedtime" 7:30 PM (the offered pair, with the day's length kept) | "Move Both Times" | "Keep My Times" |
| 11b | wake time varies a lot | text only: "This week, wake times varied by more than an hour." | none | none |
| 12 | bedtime advice | text: "Night sleep has been shorter than usual at this age on the last nights. An earlier bedtime may help." · rows "Offered bedtime" 7:30 PM, "In your schedule" 8:00 PM | "Move Bedtime to 7:30 PM" | "Keep 8:00 PM" |

- **Hint 10 has two directions** ("later" and "earlier"), each a whole text. The same goes for hint 11a and for hint 12, where the night can be longer or shorter. The copy joins no sentences.
- **Values:** an observed week's time carries "≈" because it is a median. An offered time is exact, because it becomes the schedule's time, as the move on notice 1 in 1.5 does. The schedule's own time is exact.
- **The action** saves the change to the schedule, as a time or a nap count set by hand, the same as on the schedule screen. Home, the plan and the reminders follow together. The notice then leaves, and the next one that applies may take the slot.
- **The "no"** keeps the schedule as it is and takes the hint away. When the hint may return is the plan's rule: for example, the bedtime hint returns only when the gap has grown by 10 min more. A "no" is not "Hide for Today" and not "Turn Off This Kind of Hint", and nothing answered with "no" is listed under Hidden hints.
- **11b has no action and no "no"**: it reports, as the 1.5 hints do. Its menu stays.
- **"Turn Off This Kind of Hint"** puts the kind under "Hidden hints" on the schedule screen, after the eight of 1.5, in this order, with four new names †. Without Premium, kinds 9–12 are not listed there, and their hidden state is kept for a later return.
- **A free parent never sees them**, and no lock stands in their place.

**The "no" button on the notice card** (a new part of `BBNoticeCard`, used only by these hints):

| part | spec |
|---|---|
| type | text weight: 15 regular rounded relative to `.body`, the SF line 17.7 pt at Large, letter-spacing 0, BBPrimary, min 44 × 44, leading, `.plain`, the whole frame is the target, wraps |
| place | after the action. On one line, md 16 apart, when both fit the content's width whole (`ViewThatFits(in: .horizontal)` over the pair); otherwise the "no" goes sm 8 under the action. **Always stacked at the accessibility sizes** |
| why this look | the action leads in semibold; the "no" is an answer with the same tint, so it is not taken for a disabled button. Neither is red or grey |
| VoiceOver | a button with its own words ("Keep 8:00 PM"), read after the action. After either button, focus goes as after a close in § 5 of the 1.5 note |

### 1.9 The lapse notice

When Premium ends, the plan goes back to the table's plan at its next rebuild, and the reminders are rebuilt with it. Home then shows **one notice, once**:

| part | spec |
|---|---|
| place in the order | after the new-age notice and before "Some sleeps may be missing": the fit, "Check your schedule", the new age, **the lapse**, missing sleeps, the hints |
| parts (working) | title "The plan follows the usual times again" · text "Without Premium, the plan uses the usual times for this age, not the baby's last days. All records are kept." |
| action | **none**. It does not open the paywall, because Home sells nothing beyond the offer card's rule |
| close | its own ×, the `BBNoticeCard` close, with a VoiceOver label that names it † |
| leaves by | the close, or it is marked seen once it has been on screen, as the new-age notice is. It is not shown again for the same lapse |
| switch | it does not depend on the hints switch |

- **A lapse while the app is closed** is seen at the next launch. The notice comes then.
- **On the plan screen after a lapse**, the strip, the mark and Tomorrow are gone, and the locked card stands in Tomorrow's place.
- **A hint 9–12 on screen at the lapse** leaves at the same rebuild.

### 1.10 The fit switch on the schedule screen

A section of its own, **directly under "Naps"** and before "Preview", because it changes what the naps and the preview show.

```
┌────────────────────────────────┐
│ ┌────────────────────────────┐ │
│ │ Naps               (−) (+) │ │
│ │ 2 · Auto                   │ │
│ └────────────────────────────┘ │
│ ┌────────────────────────────┐ │
│ │ ✦ Fit to Your Baby    (on) │ │
│ │   Nap lengths and the time │ │
│ │   between sleeps follow …  │ │
│ └────────────────────────────┘ │
│ (paused line, only then)     † │
│ Preview                        │
```

| part | spec |
|---|---|
| row | `SettingsSwitchRow` as built: title "Fit to Your Baby" (working), the glyph `sparkles` (as the mark), and its line: "Nap lengths and the time between sleeps follow the last 7 full days. Wake time and bedtime stay as you set them." Beside the switch while every word fits, else under it, as the row already does |
| default | **on** |
| footer | only while a time is fixed in My schedule: "Paused while times are fixed in My schedule." † (text, BBTextSecondary). The switch keeps its value and stays operable; it takes effect when the times are freed |
| off | the plan is the table's plan. The plan, Home, Tomorrow and the reminders follow at once. The strip and the mark leave the plan screen |
| free parent | **no section at all**: no switch, no lock and no line. The screen is the 1.5 screen |
| not yet known | no section, until the answer comes |

- **The preview follows the switch**: with the fit on it shows the fitted plan from the same engine; its footer stays as in 1.5.
- **"Auto" under Naps** keeps its word. With the fit on, its number is the fitted one.
- **Identifiers:** `schedule.fitted`, `schedule.fitted.paused`.

### 1.11 Motion

- **Parts coming or going** use `easeInOut(0.25)` as a crossfade, and Reduce Motion removes the animation. This covers the strip's step and its change to the mark on day 3, Tomorrow at 12:00 and at midnight, the locked card after a purchase, and the parts that arrive once Premium is known.
- **The scroll position never jumps by itself.** A part that comes in above what is on screen keeps the visible content in place. Opening the screen starts at the top, as before.
- **The segments do not animate** a day counted: the step changes with the crossfade of the whole strip.
- A step change, Tomorrow's arrival and a purchase are **not announced** to VoiceOver.

### 1.12 Light, dark and contrast

No new colour. Pairs, light / dark, from the colorsets:

| part | pair | contrast |
|---|---|---|
| strip, first text | BBTextPrimary on BBSurface | 14.28 / 14.07 |
| strip, second text | BBTextSecondary on BBSurface | 5.62 / 6.12 |
| strip, segments (non-text, carry meaning: 3:1) | BBPrimary on BBSurface | 5.62 / 6.16 |
| mark, text | BBTextSecondary on BBBackground | 5.12 / 6.82 |
| mark, glyph | BBPrimary on BBBackground | 5.12 / 6.87 |
| Tomorrow, rows | as the plan rows of 1.5, on BBSurface | 14.28 / 14.07; length 5.62 / 6.12 |
| Tomorrow, note | BBTextSecondary on BBBackground | 5.12 / 6.82 |
| "Sleep Schedule" row, label / chevron | BBPrimary / BBTextSecondary on BBSurface | 5.62 / 6.16; 5.62 / 6.12 |
| hint action and "no" | BBPrimary on BBSurface | 5.62 / 6.16 |
| lapse notice, × | as the notice card's close | — |
| locked card, fit switch | as built | — |

In dark mode the segments' outline is the dark BBPrimary on the dark surface (6.16), so an uncounted day stays visible.

### 1.13 AX2 on a 320 pt phone, the longest language

The texts of 1.6 are not written yet, so this section gives **budgets** and the layout at AX2. The render check, light and dark at AX2 on a 320 pt phone in Finnish and Russian, belongs to the UI review. Finnish and Russian took the most lines among the 1.5 strings measured in en, ru, de and fi. Budgets use § 9 of the 1.5 note: room ÷ (k × size), with k 0.50 / 0.55 / 1.00 for Latin / Cyrillic / CJK. A 15 pt text is 27 at AX2. A 13 pt caption is estimated at 23, scaled in the same ratio. These are estimates.

| place (room) | one line at Large | widest word at AX2 | over it |
|---|---|---|---|
| strip text (256) | ≤ 34 / 31 / 17 | ≤ 18 / 17 / 9 | wraps; no limit |
| mark (288 − glyph 15 − 4 = 269 at Large; about 257 at AX2) | ≤ 41 / 37 / 20 | ≤ 22 / 20 / 11 | wraps; the glyph stays at the first line |
| Tomorrow rows (256) | as § 12.8 of the 1.5 note: the widest range part, es "≈ 12:45 p. m. –", is 208.7 at AX2 | — | three lines a row at AX2 |
| Tomorrow note (288) | ≤ 38 / 34 / 19 | ≤ 21 / 19 / 10 | wraps |
| locked card teaser (256 − 15 − 8 = 233) | ≤ 35 / 32 / 17 | ≤ 20 / 18 / 10 | wraps; no limit |
| "Sleep Schedule" (256 − 13 − 8 = 235) | ≤ 31 / 28 / 15 | ≤ 17 / 15 / 8 | wraps; the chevron stays at the first line |
| hint action, "no" each (256) | ≤ 34 / 31 / 17 | ≤ 18 / 17 / 9 | wraps; a time stays whole |
| hint action and "no" on one line (256 − 16) | ≤ 32 / 29 / 16 together | — | the "no" goes under; always under at AX sizes |
| lapse notice title beside × (220) | ≤ 29 / 26 / 14 | ≤ 16 / 14 / 8 | wraps; steps down only when a word misses the column, as the notice title does |
| fit switch title | the row's own fit | — | under the switch when a word would not fit beside it |

- **At AX2 nothing is cut, collapsed or scaled down**, except the notice title's step-down where one word is wider than its column. The strip, the mark and the hints wrap to any number of lines. The plan screen and Home scroll.
- **A titleless hint at AX2** can take as many lines as the long hints of 1.5 (up to nine). The two buttons under it then take two more blocks.

### 1.14 VoiceOver and identifiers

- **Strip:** one element, its texts in order. The segments are hidden.
- **Mark:** one element, its words. The glyph is hidden.
- **Tomorrow:** the header is a header; each row is one element, as in 1.5, and "≈" is read "about". The note is plain text.
- **Locked card:** as `BBLockedCard`: one button, with the hint `premium.opens_a11y_hint`.
- **Plan screen order** for VoiceOver is the order on screen.
- **Identifiers:** `dayplan.strip`, `dayplan.mark`, `dayplan.tomorrow`, `dayplan.tomorrow.<index>` (every row, time-awake rows included, from 0), `dayplan.tomorrow.note`, `dayplan.locked`, `dayplan.schedule`; `home.notice.decline`; the notice kinds of hints 9–12 and of the lapse keep the `home.notice.<kind>` form, named as the code names the kinds; `schedule.fitted`, `schedule.fitted.paused`.

### 1.15 Texts

- **No working text yet:** Tomorrow's note, the paused line, the lapse notice's close label, and the four names of hints 9–12 in Hidden hints.
- **Possible words, not final:** the strip's three steps, "Fitted to your baby", "Tomorrow", the locked card's title and teaser, "Fit to Your Baby" with its line, every hint 9–12 text, action and "no", and the lapse notice. Each direction of a hint is a whole text of its own.
- **Reused as they are:** "Sleep Schedule" (the Settings row's words), "How This Plan Works", "Wake time", "Night Sleep", "Time awake", "In your schedule", `premium.locked_hint`, `premium.opens_a11y_hint`.
- **A count is a plural family:** "Set 2 Naps", "Keep 3 Naps" and "1 of 3 days counted" each take one.
- **The word "fitted"** stands only where the mark may show, and in the switch and the locked card, which describe the feature. No strip step uses it.

### 1.16 Components

| component | new or changed | built from |
|---|---|---|
| `BBPlanStrip` | new (§ 1.3) | `bbCard()`, three capsules, text type |
| `BBPlanMark` | new (§ 1.4) | `sparkles`, caption type |
| `BBNoticeCard` | changed: an optional "no" button after the action (§ 1.8) | `BBActionLabel`; the "no" in text weight |
| `BBLockedCard` | new place: the plan screen (§ 1.6) | as built |
| `BBPlanRow`, `BBPlanAwakeRow` | new place: Tomorrow (§ 1.5) | as built; every time with "≈" |
| `SettingsSwitchRow` | new row: the fit switch (§ 1.10) | as built |

New glyphs: `sparkles` and `chevron.forward`. No new colour, type size, radius, spacing step, shadow or motion value.
