# 1.6 "Rhythm": the look

This file holds the look of release 1.6. It has four parts: § 1 is the fitted plan, and § 2 is the Rhythm screen with its days and trends. § 3 is Baby's energy, My schedule, the two settings and the widget's sleep button. Day rhythm will follow as § 4.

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
| 10 | bedtime has shifted over the last 7 days | text: "Over the last 7 days, bedtime has been later than in your schedule." · rows "Last 7 days" ≈ 8:40 PM, "In your schedule" 8:00 PM | "Move Bedtime to 8:40 PM" | "Keep 8:00 PM" |
| 11a | wake time has shifted over the last 7 days | text: "Over the last 7 days, the baby has woken earlier than in your schedule." · rows "Wake time" 6:30 AM, "Bedtime" 7:30 PM (the offered pair, with the day's length kept) | "Move Both Times" | "Keep My Times" |
| 11b | wake time varies a lot | text only: "Over the last 7 days, wake times varied by more than an hour." | none | none |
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

## 2. The Rhythm screen: days and trends

One row on the Sleep tab opens the **Rhythm screen**. It has three parts: **Days** (sleep day by day, free), **Trends** (Premium) and **Day rhythm** (Premium; its look is § 4). There is no new tab and nothing new on Home.

Every figure on the screen counts the **sleep day**: a night belongs to the date of its morning. Trends read **full days only**. A day that is not full shows "—" or a gap, never 0, and it is left out of every average. The same date gives the same figure in Days, in Trends and in Day rhythm.

### 2.1 Who sees what

| part | Premium | free, or a lapsed subscriber |
|---|---|---|
| "Rhythm" row on the Sleep tab | yes | yes, with no lock: Days is free |
| Days | up to 120 days | today and the 14 days before it (the free history window), then the locked history row |
| Trends | the charts | one locked card |
| Day rhythm | § 4 | one locked card (§ 4) |

While Premium is not yet known (§ 1.1), Trends draws neither the locked card nor the charts, and Days shows the 15 days with neither the locked row nor older days.

With the 1.6 flag off the row is not there, and the Sleep tab is the one 1.5.0 has.

### 2.2 The "Rhythm" row on the Sleep tab

The day-plan card under the sleep log card now holds **two whole-row buttons**, with a full-width `Divider()` between them: "Day Plan", as in 1.5, then "Rhythm". It is the same shape as the last card of the plan screen (§ 1.7). The card shows wherever the Day Plan row shows today: when a baby exists.

| part | spec |
|---|---|
| label | "Rhythm" (working): action type, 15 semibold rounded relative to `.body`, 17.7 pt line, letter-spacing 0, BBPrimary, leading, wrapping with no limit (`wordFitTypesetting()`) |
| glyph | `chevron.forward`, 13 semibold, BBTextSecondary, trailing, sm 8 from the label, centred on the label's first line. The Day Plan row takes `chevron.forward` too (design system § 4.1) |
| row | one `Button`, the whole row, min height 44, `BBScaleButtonStyle`; the label centred in the 44 |
| card | `bbCard()`: md 16 padding, full width (content 256 on a 320 pt phone). At Large: 16 + 44 + hairline + 44 + 16 |
| tap | pushes the Rhythm screen in the Sleep tab's stack |
| lock | none. A free parent finds Days inside, and the locks sit on the parts that are Premium |

### 2.3 The Rhythm screen

- **A pushed page.** It takes the plan screen's heading: `BBScreenHeading` with the screen's name, "Rhythm" (working), and no top padding. The back button is the system's. There is no floating + (design system § 4.1). The page is BBBackground.
- **Order:** the heading, the part picker (§ 2.4) lg 24 below it, then the part's content lg 24 below the picker.
- **Column:** md 16 side padding on a phone, so 288 on a 320 pt phone. On iPad and in phone landscape the content stands in the readable column, at most 672 pt wide and centred (design system § 4.1; § 2.7).
- **It opens on Days** every time. The chosen part is not stored. Only the trends' period is stored, on the device.
- **Switching parts:** the new part's content replaces the old with a 0.2 s `easeInOut` crossfade, and the scroll goes back to the top. Under Reduce Motion it changes at once.

### 2.4 The part picker

The picker has the same three choices in two forms. The form is chosen by **measuring the words**, never from a list of languages or text sizes.

**Segments.** A track: `HStack(spacing: 2)` of three equal segments, padding 4, `primary@0.08` fill, radius 14, full column width. The chosen segment is a radius 10 rounded rectangle in BBPrimary with its word in BBOnPrimary. The other words are BBTextSecondary on the track. Each segment is at least 36 tall, so the track is at least 44. The word is 13 semibold rounded (the chosen one) or 13 medium rounded (the others), relative to `.footnote`. Unlike the history filter, this picker scales with the text size. The line is 15.3 pt at Large, letter-spacing 0, on one line, centred, with 4 pt of padding at each side. A tap anywhere in a segment chooses it.

**The rule.** The segments show when the widest of the three words, set on one line in semibold at the text size in use, is no wider than one segment less 8: ((column − 12) ÷ 3) − 8. That is **84 pt** on a 320 pt phone and 205.3 pt in the 640 pt column of the iPad. Otherwise the picker is a menu.

**Menu.** A `Menu`, full column width, on the same track (`primary@0.08`, radius 14), min height 44, padding md 16 at the sides and sm 8 at top and bottom. On the leading side is the current part's word, in action type in BBPrimary, wrapping. On the trailing side is `chevron.up.chevron.down`, 13 semibold in BBPrimary, sm 8 from the word and centred on its first line. A tap opens the system menu with the three parts, the current one with a checkmark (an inline `Picker` inside the `Menu`).

**Measured** with the working words (macOS CoreText, SF Pro Rounded semibold; the render on the phone decides). The label is 13 pt at Large and 24 pt at AX2.

| language | working words | widest at 13 / 24 | form on a 320 pt phone |
|---|---|---|---|
| en | Days · Sleep Trends · Day Rhythm | 80.4 / 148.3 | segments to 13.6 pt; menu above Large |
| da | Dage · Søvntrends · Dagsrytme | 70.9 / 130.9 | segments to 15.4 pt |
| de | Tage · Schlaftrends · Tagesrhythmus | 95.6 / 176.5 | menu at every size |
| es | Días · Tendencias de sueño · Ritmo del día | 130.1 / 240.1 | menu at every size |
| fi | Päivät · Unitrendit · Päivärytmi | 65.2 / 120.3 | segments to 16.8 pt |
| fr | Jours · Tendances du sommeil · Rythme du jour | 141.1 / 260.6 | menu at every size |
| ja | 日別 · 睡眠の傾向 · 1日のリズム | 67.1 / 123.9 | segments to 16.3 pt |
| ko | 일별 · 수면 추이 · 하루 리듬 | 48.1 / 88.8 | segments to 22.7 pt |
| nb | Dager · Søvntrender · Dagsrytme | 76.5 / 141.1 | segments to 14.3 pt |
| pt-BR, pt-PT | Dias · Tendências do sono · Ritmo do dia | 122.8 / 226.6 | menu at every size |
| ru | Дни · Тренды сна · Ритм дня | 75.6 / 139.6 | segments to 14.4 pt |
| sv | Dagar · Sömntrender · Dagsrytm | 80.9 / 149.4 | segments to 13.5 pt |
| uk | Дні · Тренди сну · Ритм дня | 73.8 / 136.3 | segments to 14.8 pt |
| zh-Hant | 每日 · 睡眠趨勢 · 每日節奏 | 51.6 / 95.3 | segments to 21.2 pt |

With one-word names ("Days · Trends · Rhythm" and their like), the widest word at 13 pt is 22.5–70.5. The segments then hold to 15.5–23.5 pt in the Latin and Cyrillic languages, and to AX2 in ja, ko and zh-Hant.

- **At AX2 on a 320 pt phone the picker is a menu in every language** with the working words, and in every language but ja, ko and zh-Hant with one-word names. The menu wraps and cuts nothing.
- **Budget for the words**, to keep the segments at Large on a 320 pt phone: the widest word ≤ 84 pt at 13 pt semibold. That is about 12 / 11 / 6 characters (Latin / Cyrillic / CJK). A word over it is still correct: the picker becomes the menu.
- **The words in the picker may be shorter than the names** of the parts. The working names "Sleep by day", "sleep trends" and "Day rhythm" stand in the locked cards' titles and in VoiceOver. Neither may be a bare "trend", nor "feed" or "score".

### 2.5 Days

**Content, in order:** a key line, then the days in month groups, newest first. The list runs from today back to the first date with a sleep record, at most 120 days.

**Key line.** It explains the two things a parent might not guess: a night counts on the date it ends, and "—" is a day not logged in full. Working words: "A night counts on the morning it ends. "—" marks a day not logged in full." It is 13 regular rounded relative to `.footnote`, 15.3 pt line, letter-spacing 0, BBTextSecondary on BBBackground, leading, wrapping with no limit.

**Month group.** `BBSectionHeader` with the month and year, from the app's date formatter. Under it sits one `bbCard()` holding the month's rows, with a `Divider()` between rows. At the top of each card is the **hour scale**: four labels at 0, 6, 12 and 18 o'clock from the app's time formatter, hour only (on a 12-hour clock: "12 AM", "6 AM", "12 PM", "6 PM"). They are 11 pt rounded, fixed size (as the weekly chart's labels), BBTextSecondary. The first label is aligned to the strip's leading edge and the others are centred on their tick. The scale is 13 pt tall and sm 8 above the first row. VoiceOver skips it.

**The day row**, phone form (a column under 400 pt, or any column from AX1):

```
┌ card content 256 ─────────────────────────┐
│ Tue, Dec 9                     12 h 40 min│  line 1: date · figure
│ ████████▌▐███          ▬▬▬    ▬▬    ██████│  line 2: the strip, 20 tall
└───────────────────────────────────────────┘
```

- **Line 1:** the date leading, and the figure trailing on the same baseline, sm 8 apart at least.
  - The date reads "Today", "Yesterday", then the weekday and the day, from the app's date formatter. It is text type, 15 regular rounded relative to `.body`, 17.7 pt line, letter-spacing 0, BBTextPrimary, one line.
  - The figure is 15 semibold rounded with monospaced digits, relative to `.body`, BBTextPrimary, from the app's duration formatter. It is the sleep day's total, the night that ends this morning plus the day's naps, for a full day. It is "—" for a day that is not full; today is never full.
  - **From AX1** the date and the figure take a line each: the date, then the figure xs 4 below it, then the strip.
- **Line 2:** the strip (`BBDayStrip`, below), sm 8 under line 1, the full row width.
- **Row padding:** sm 8 at top and bottom. Every row of the list has the same height at one text size: at Large 8 + 17.7 + 8 + 20 + 8 = 61.7, and at AX2 8 + 31.8 + 4 + 31.8 + 8 + 20 + 8 = 111.6. No row wraps, so the list can lay rows out by a fixed height.

**The row, wide form** (a column of 400 pt or more, below AX1: iPad, phone landscape): one line. The date is in a leading column 120 wide, the strip fills the middle sm 8 from each side, and the figure is in a trailing column 104 wide, trailing-aligned. The row is at least **44 tall**, its content centred: at Large 8 + max(17.7, 20) + 8 = 36 grows to 44, and every row has the same height at one text size. The hour scale aligns to the strip in this form too.

**The strip (`BBDayStrip`):** one drawing per row (a `Canvas`), 20 tall, fixed in every text size.
- **The track** is the date's clock, 00:00 to 24:00 from leading to trailing: a rounded rectangle, radius 4, `primary@0.08`. Ticks at 06, 12 and 18 are 1 pt lines the track's height, in BBTextSecondary at 0.25. They are decoration; the hour scale carries the hours.
- **A night piece** is a rectangle the full 20 tall in BBPrimary, radius 2.
- **A nap** is a rectangle 10 tall, centred on the track, in BBPrimary, radius 2. **The height tells a nap from the night**, not a colour.
- **A night waking** is the gap between two night pieces: the track shows through. A gap narrower than 2 pt is drawn 2 pt wide, so a five-minute waking still shows. A piece narrower than 2 pt is drawn 2 pt wide.
- **A sleep across midnight** is cut at 00:00. Its evening part stands on the earlier date's row, and its morning part on the later date's row, which is the row above it. Each strip is a picture of its date's clock. The figure counts the sleep day, so a night is counted once, on its morning.
- **Today:** the pieces logged so far are drawn. A running sleep reaches to now. Nothing marks the hours to come.
- **A date with no sleep logged** inside the list's range shows an empty track and "—".

**A row opens nothing.** It is not a button: no chevron, no highlight, no context menu, no swipe. The day review opens from Day rhythm's calendar only (§ 4).

**Past the free window.** A free parent sees today and the 14 days before it. After them comes `BBLockedHistoryFooter` as it is: its own text with the window's count, and "Unlock". It opens the paywall, sm 8 below the last card. No row follows it, and no blurred or greyed rows stand behind it. A Premium parent sees up to 120 days. When older records exist, a last line under the last card tells where they are. It is label type in BBTextSecondary, and its working words are "The last 120 days. Every record is in History." †

**Empty.** With no sleep record at all, Days shows one `bbCard()` with a text in text type, BBTextSecondary. Its working words are "Sleep you log shows here, day by day." †

### 2.6 Trends

**Content, in order:** the period picker, the caption sm 8 below it, then the five chart cards md 16 apart, md 16 below the caption. When the period has too few full days, one card stands in place of the five.

**Period picker.** `BBHistoryFilterPicker` as it is: fixed 13 pt, four equal segments, 68.5 each on a 320 pt phone. Its options are passed in: Week, Month, 6 Months, Year. "Week", "Month" and "Year" are the history filter's words. "6 Months" is a new text, fixed, not a count. The chosen period is stored on the device; the first one is **Month**. Measured "6 Months" at 13 pt semibold: 31.1–67.3 in 14 languages. In fi, "6 kuukautta" is 74.0 and misses 68.5, so fi needs a shorter word (for example "6 kk", 25 or so).

**Caption.** It says "full days only", so a bar on the Sleep tab's weekly chart can stand beside a "—" here. Working words: "Full days only: a day not logged in full is left out." It is label type, 13 regular rounded relative to `.footnote`, 15.3 pt line, BBTextSecondary on BBBackground, wrapping.

**The periods.**

| period | a point is | x labels (11 pt fixed, BBTextSecondary) | a point shows when |
|---|---|---|---|
| Week | a sleep day; the 7 days that end yesterday | the weekday, narrow | the day is full |
| Month | a sleep day; the 30 days that end yesterday | the day of the month on every 7th point | the day is full |
| 6 Months | a week; the 26 weeks that end with yesterday's week | the month's short name at its first week | the week has 3 full days or more |
| Year | a month; the 12 months that end with this month | the month, narrow | the month has 10 full days or more |

Today is never full, so no period ends with an empty today.

**A chart card (`BBTrendChart`)**, one for each of the five metrics in this order: total sleep, night sleep, day sleep, the number of naps, time awake.

```
┌ card content 256 ─────────────────────────┐
│ Night Sleep                               │  name
│ 10 h 45 min  average of 23 full days      │  figure · count
│        ·─·─·        ·─·                ─ 12 h│
│ ┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄    │  band, dashed edges
│ ·─·        ·─·  ·      ·─·─·─·         ─ 10 h│
│ ┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄┄    │
│ 1      8      15      22      29          │  x labels
│ [▭] Usual for the age                     │  key
└───────────────────────────────────────────┘
```

- **Shell:** `bbCard()`, md 16 padding, full width.
- **Name:** action type in BBTextPrimary, wrapping. It is a header for VoiceOver.
- **Figure line**, xs 4 below the name: the period's average over its full days. The figure is 17 semibold rounded with monospaced digits, relative to `.body`, 20.0 pt line, BBTextPrimary. After it, xs 4 apart on the same baseline, comes the count "average of 23 full days" (a plural family). The count is 13 regular rounded relative to `.footnote`, BBTextSecondary. The line wraps between the two and within the count, and never cuts.
- **The chart**, sm 8 below the figure line: Swift Charts, 160 tall on a phone and 200 in a column of 400 pt or more. It is fixed in every text size, and its labels are 11 pt fixed, as on the weekly chart.
  - **The usual range** for the age is a band: an `AreaMark` from the range's low to its high at each point, in `primary@0.08`. Its two edges are 1 pt lines, dashed 4 on, 3 off, in BBTextSecondary. Where the age changes inside the period, the band steps with it (`.stepCenter`); every date is read by its corrected age.
  - **The baby's line** is a `LineMark` 2 pt wide in BBPrimary, round caps and joins, straight between points. A `PointMark` circle 6 pt across, in BBPrimary, stands at every point that shows.
  - **A gap:** a point that does not show (a day not full, or a week or month under its count) draws no mark. The line stops at the point before it and starts again at the point after it; it never crosses a gap, and it never drops to 0. A lone point between two gaps shows as its circle.
  - **Y axis:** trailing, three values (hours for the four durations, whole numbers for naps), 11 pt fixed rounded, BBTextSecondary. Grid lines are BBTextSecondary at 0.06, as on the weekly chart. The scale holds the band and every point with room above and below. There is no 0 line unless the data reach it.
  - **X axis:** labels as the table above, with no grid.
  - **No touch selection** in 1.6. Days gives each date's figure.
- **Key**, sm 8 below the chart: a swatch 16 × 10 (the band's fill with its two dashed edges), then sm 8 from it "Usual for the age" (working), label type in BBTextSecondary. This is the band's label. The line needs none: the card's name says what it is.
- **No colour carries a meaning alone.** The baby's data is a solid line with points, and the usual range is a filled band with dashed edges and a label. A gap is an absence, and it is said to VoiceOver in words.
- **Height at Large** on a 320 pt phone, with one line each: 16 + 17.7 + 4 + 20.0 + 8 + 160 + 8 + 15.3 + 16 = 265.

**Not enough full days yet.** When the period holds under 3 full days in all, the five cards give way to one `bbCard()`. It has the title "Not enough full days yet" (working), action type in BBTextPrimary. Under it, xs 4 apart, is a text in text type in BBTextSecondary, wrapping. Its working words are "Trends count only days logged in full. 2 more to go." (a plural family). There is no chart, no band, no empty frame and no figure. Another period may have enough: the parent can switch.

**The locked card.** A free parent, or a lapsed subscriber, sees one `BBLockedCard` as the whole of Trends, with no period picker and no caption.

| part | spec |
|---|---|
| title (working) | "Sleep trends" |
| teaser (working) | "Total, night and day sleep, naps and time awake over weeks and months, beside what is usual for the age." |
| hint | `premium.locked_hint`, as everywhere; no reason line |
| tap | opens the paywall as a sheet; closing it returns to Trends |

After a purchase or a restore, the card fades out and the period picker, the caption and the charts come in, with a 0.25 s crossfade and no relaunch. Under Reduce Motion they change at once. No figure stands behind the card.

**Motion.** A period change crossfades the cards in 0.2 s. No line draws itself and no point grows. Under Reduce Motion it changes at once.

### 2.7 iPad and landscape

- **Both orientations** show the same readable column, at most 672 pt wide and centred, with content 640 inside md 16 padding. The space beside it is BBBackground. Landscape on a 13-inch iPad looks like portrait with more margin.
- **Picker:** the segments have 205.3 pt for a word. With the working words they hold to AX2 in every language measured except es, fr, pt-BR and pt-PT (226.6–260.6 at 24 pt), which take the menu at AX2. The menu takes over wherever a word misses.
- **Days:** the wide row form (§ 2.5). The card's content is 608, so the strip is 608 − 120 − 104 − 2 × 8 = 368 wide. From AX1 the rows take the phone form.
- **Trends:** one column of cards, as on the phone. The charts are 200 tall. The cards are not set side by side, so the reading order stays the same on every device.
- **Phone landscape** takes the readable column too, with the wide row form below AX1.

### 2.8 Light, dark and contrast

No new colour. Pairs, light / dark, from the colorsets:

| part | pair | contrast |
|---|---|---|
| Rhythm row, label / chevron | BBPrimary / BBTextSecondary on BBSurface | 5.62 / 6.16; 5.62 / 6.12 |
| picker, the chosen word | BBOnPrimary on BBPrimary | 5.62 / 6.87 |
| picker, the other words | BBTextSecondary on `primary@0.08` over BBBackground | 4.62 / 6.08 |
| menu, word and glyph | BBPrimary on `primary@0.08` over BBBackground | 4.62 / 6.12 |
| key line, caption | BBTextSecondary on BBBackground | 5.12 / 6.82 |
| date, figure, card name, average | BBTextPrimary on BBSurface | 14.28 / 14.07 |
| average's count, hour scale, axis labels, key | BBTextSecondary on BBSurface | 5.62 / 6.12 |
| strip pieces (non-text, carry meaning: 3:1) | BBPrimary on the track (`primary@0.08` over BBSurface) | 5.05 / 5.41 |
| strip track against the card | `primary@0.08` over BBSurface | 1.11 / 1.14: decoration; the hour scale carries the hours |
| chart line and points | BBPrimary on BBSurface / on the band | 5.62 / 6.16; 5.05 / 5.41 |
| band edges (non-text: 3:1) | BBTextSecondary on BBSurface / on the band | 5.62 / 6.12; 5.05 / 5.37 |
| band fill | `primary@0.08` over BBSurface | 1.11 / 1.14: decoration; the dashed edges and the key carry it |

The 11 pt labels are small text and pass 4.5:1 in both modes.

### 2.9 AX2 on a 320 pt phone

Budgets use § 9 of the 1.5 note: room ÷ (k × size), with k 0.50 / 0.55 / 1.00 for Latin / Cyrillic / CJK. These are estimates; the render check, light and dark at AX2 on a 320 pt phone in Finnish and Russian, belongs to the UI review.

| place (room) | one line at Large | widest word at AX2 | over it |
|---|---|---|---|
| "Rhythm" row (256 − 13 − 8 = 235) | ≤ 31 / 28 / 15 | ≤ 17 / 15 / 8 | wraps; the chevron stays at the first line |
| part picker, a segment (84) | measured, § 2.4 | — | the menu |
| menu word (288 − 32 − 13 − 8 = 235) | ≤ 31 / 28 / 15 | ≤ 17 / 15 / 8 | wraps |
| key line, caption (288) | ≤ 44 / 40 / 22 | ≤ 24 / 22 / 12 | wraps; no limit |
| date (256 − a figure of about 85 − 8 = 163) | ≤ 21 / 19 / 10 | ≤ 18 / 17 / 9, on its own line | no wrap; from AX1 a line of its own |
| figure (the duration formatter's longest, about "13 h 45 min") | beside the date, as above | ≤ 18 / 17 / 9, on its own line | no wrap; from AX1 a line of its own |
| chart card name, average's count (256) | ≤ 34 / 31 / 17 | ≤ 18 / 17 / 9 | wraps |
| period word (68.5, fixed 13 pt) | measured, § 2.6 | the same at every size | fi "6 Months" needs a shorter word |
| key "Usual for the age" (256 − 16 − 8 = 232) | ≤ 35 / 32 / 17 | ≤ 19 / 17 / 9 | wraps |
| locked card teaser (233) | as § 1.13 | — | wraps |

- **At AX2 nothing is cut or scaled down.** The rows grow to 111.6 and keep one height. The charts, the strips and their 11 pt labels keep their size. The screen scrolls.

### 2.10 VoiceOver and identifiers

- **Rhythm row:** a button, "Rhythm". **Picker:** each segment is a button with the selected trait on the chosen one. The menu is a button that reads the current part, and its items are the three parts.
- **Day row:** one element. The label is the full date. The value is the sleep day:
  - for a full day, the total, then the night and how many times the baby woke, then the naps and their time;
  - for a day not full, "not logged in full", then what was logged;
  - for today, "so far" and what was logged.
  The strip and the hour scale are hidden. The figure is read from the value, so "—" is never read as a dash.
- **Chart card:** the name is a header and the figure line is one element. The chart gives an `AXChartDescriptor` with two series, the baby's metric and "usual for the age", so VoiceOver can play the Audio Graph. Each point is an element: its date, week or month, and its figure or "not logged in full". The key is hidden, because the descriptor names the band.
- **Not enough** and **empty** cards: one element each. **Locked card:** as `BBLockedCard`.
- **Order** is the order on screen.
- **Identifiers:** `sleep.rhythm`; `rhythm.picker`, `rhythm.part.days`, `rhythm.part.trends`, `rhythm.part.day_rhythm` (in both forms); `rhythm.days.key`, `rhythm.day.<yyyy-MM-dd>`, `rhythm.days.end`, `rhythm.days.empty`; the history footer keeps its own; `rhythm.trends.period`, `rhythm.trends.caption`, `rhythm.trends.<metric>` (`total`, `night`, `day`, `naps`, `awake`), `rhythm.trends.not_enough`, `rhythm.trends.locked`.

### 2.11 Texts

- **No working text yet (†):** the last line of Days and the empty card.
- **Possible words, not final:** "Rhythm", the three part names and the picker's words, the key line, the caption, the five metric names, "Usual for the age", "Not enough full days yet" with its line, the locked card's title and teaser, "6 Months", and every VoiceOver value of a day row and a point.
- **Reused as they are:** "Day Plan", "Today", "Yesterday" (the app's date words), "Week", "Month", "Year", `premium.locked_hint`, `premium.opens_a11y_hint`, the locked history row's texts.
- **A count is a plural family:** "average of 23 full days", "2 more to go", and, in VoiceOver, the wakings and the naps.
- **Never** "feed", "score" or a bare "trend" in any language. Each day row and point names a full day the way the glossary does ("a day logged in full").

### 2.12 Components

| component | new or changed | built from |
|---|---|---|
| `BBDayStrip` | new (§ 2.5) | one `Canvas`: the track, night pieces, naps, gaps |
| `BBTrendChart` | new (§ 2.6) | Swift Charts: `AreaMark` band, `LineMark` and `PointMark`; the key |
| `BBPartPicker` | new (§ 2.4) | the history filter's track and chip, scaling, with a `Menu` form |
| `BBHistoryFilterPicker` | changed: its options are passed in (§ 2.6) | as built |
| `BBLockedHistoryFooter` | new place: Days (§ 2.5) | as built |
| `BBLockedCard` | new place: Trends (§ 2.6) | as built |
| day-plan card on the Sleep tab | changed: a second row, "Rhythm" (§ 2.2) | the two-row card of § 1.7 |

New glyph: `chevron.up.chevron.down`. New stroke: the band's edge, 1 pt dashed 4 on, 3 off. No new colour, type size, radius, spacing step, shadow or motion value.

## 3. Baby's energy, My schedule, the two settings and the widget's sleep button

All four parts are **free**. None has a lock, a locked card or a Premium variant, and each shows the same way while Premium is not yet known. With the 1.6 flag off none of them is there.

### 3.1 Baby's energy on the plan screen

The current time awake, shown as zones on a time bar with a moving "now". Only the zone edges are data, so there is no curve. The zones come from the plan in use: fitted, by the table, or from My schedule (§ 3.2).

```
 three zones                               two zones (a short time awake)
┌────────────────────────────────┐  ┌────────────────────────────────┐
│ Baby's Energy                  │  │ Baby's Energy                  │
│ ┌────────────────────────────┐ │  │ ┌────────────────────────────┐ │
│ │ Best time to play          │ │  │ │ Time to wind down          │ │
│ │ Until ≈ 3:55 PM            │ │  │ │ Until ≈ 10:05 AM           │ │
│ │ (the zone's line)        † │ │  │ │ (the zone's line)        † │ │
│ │ ████ ███|░░░░░░░ ░░░░░░░░░ │ │  │ │ █████████ ███|░░░░░░░░░░░░ │ │
│ │ calm   play       wind down│ │  │ │ calm        wind down      │ │
│ └────────────────────────────┘ │  │ └────────────────────────────┘ │
│ Now                            │  │ Now                            │
│ ┌────────────────────────────┐ │  │  …                             │
│ │ Woke up            2:40 PM │ │  └────────────────────────────────┘
│ │ …                          │ │
│ └────────────────────────────┘ │   during a sleep, and past the
└────────────────────────────────┘   window's end: the same header and
  (the zone words under the bar      card, one line of text, no bar
   are not drawn; they are shown
   here only to name the segments)
```

**Place.** A section of its own on the day-plan screen, after the group of the strip, or the mark and the screen notes (§ 1.2, item 1), and before the summary and Now. For a free parent, who has no strip or mark, it is the first part on the screen. Its header is a `BBSectionHeader` with the working name "Baby's Energy" †, and the card is a `bbCard()` (padding md 16, full width, radius md).

**When it shows** (the card's states, § 12.3 of the 1.5 note):

| card state | the energy card |
|---|---|
| 7, 8, 9 awake; 10 the first day | the bar, with the current zone |
| 7, 8, 9 on an abandoned day (no "Planned time awake" row) | absent: the window has no planned end |
| 1, 2 sleep running | the header and one line: "Shows again when the baby wakes." † |
| 6 time to sleep (past the window's planned end) | the header and one line: "The planned time awake is over." † |
| 3, 4, 5, 12, 13 something to settle; 11 empty; 14 night only | absent |

**The card, top to bottom** (a leading `VStack`):

| part | spec |
|---|---|
| zone name | title type (`BBSteppedText`, title3 ≈ 20 semibold rounded, line 23.5 at Large), BBTextPrimary, wraps. Working names: "Calm start", "Best time to play", "Time to wind down" |
| until | xs 4 below: "Until ≈ 3:55 PM", the zone's planned end, text type (15 regular rounded relative to `.body`, line 17.7), BBTextSecondary. In the last zone this is the next sleep's planned time |
| zone line | sm 8 below: one line of advice per zone †, text type, BBTextSecondary, wraps |
| bar | sm 8 below: the bar row, 20 pt tall, full content width (256 on a 320 pt phone, 376 on 440) |

Letter-spacing is the system's default for every text. In the sleep and past states the card holds only the one line, in text type and BBTextSecondary.

**The bar** (one `Canvas`, fixed in every text size):

- **Track:** one segment per zone, leading to trailing in time order. Each segment is a rounded rect 12 pt tall (radius 4), centred in the 20 pt row, xs 4 between segments. Widths are proportional to the zone's minutes over the content width less the gaps, with a 16 pt minimum.
- **Unlived time:** a 1.5 pt BBPrimary stroke inside the segment, no fill (as the strip's uncounted segments).
- **Lived time:** BBPrimary fill from the window's start up to now, across the zones already passed and into the current one.
- **Now:** a tick 2 pt wide and 20 pt tall, radius 1, BBTextPrimary, centred on now's x, 4 pt above and below the track.
- **Two zones** when the engine gives two (the middle is under 20 minutes): calm start and time to wind down, two segments. Nothing marks the missing zone.
- **No labels on the bar.** The text above names the current zone. There are no times at the ends, because Now just under the card gives the wake time and Next gives the next sleep (one fact, once).

**Height at Large, one line each:** the header 23.5, sm 8, then the card: 16 + 23.5 + 4 + 17.7 + 8 + 17.7 + 8 + 20 + 16 ≈ 131 (149 with a two-line zone line), so about 162–180 with the header. In the sleep and past states the card is about 50–68.

**Motion and touch.** The bar redraws on the screen's minute tick with no animation: the tick moves about 2 pt a minute on a two-hour window at 320 pt. When the zone changes, the text crossfades in 0.25 s easeInOut (none under Reduce Motion). The bar takes no gesture: no tap, no drag, no scrubbing, no tooltip. The card is not a button.

**iPad and landscape.** The card follows the plan screen's other cards (§ 12.1 of the 1.5 note). The bar stretches with the card; the segments keep their proportions and the 20 pt row.

### 3.2 My schedule on the schedule screen

The parent fixes the nap times they want, and the plan fills in the rest on a 5-minute grid, inside the usual ranges for the age and the app's limits for wake time, bedtime and the night. Wake time and bedtime are already the parent's (the times section at the top). Open to everyone.

```
┌────────────────────────────────────┐
│ Naps                       (−) (+) │
│ 2 · Set by you                     │
│ ✦ Fit to Your Baby            (on) │  ← Premium only (§ 1.10)
│ Paused while times are fixed …     │
│ YOUR NAP TIMES                   † │
│ ┌────────────────────────────────┐ │
│ │ Nap 1 Starts   [9:30 AM] Clear │ │
│ │ ────────────────────────────── │ │
│ │ Nap 1 Ends    ≈ 10:45 AM   Set │ │
│ │ ────────────────────────────── │ │
│ │ Nap 2 Starts   ≈ 1:20 PM   Set │ │
│ │ ────────────────────────────── │ │
│ │ Nap 2 Ends     ≈ 2:50 PM   Set │ │
│ │ ────────────────────────────── │ │
│ │ Clear All Times                │ │
│ └────────────────────────────────┘ │
│ Set the times you want; the        │
│ plan fills in the rest.          † │
│ PREVIEW                            │
```

**Place.** A list section of its own on the schedule screen, after the Naps section and the fit switch (§ 1.10), before Preview. Its header is the working name "Your Nap Times" †; the final name is written in the app's voice. Without naps ("No naps" from 12 months, or a night-only age) the section is absent.

**Rows.** One row per nap time for the current count, in time order: "Nap 1 Starts", "Nap 1 Ends", and so on †. Every row is at least 44 pt tall. On one line while the label and the controls fit (`ViewThatFits`), else the label on top and the controls under it, leading.

| row | spec |
|---|---|
| free | the label (text type, BBTextPrimary) · the solver's value "≈ 9:35 AM" (text type, monospaced digits, BBTextSecondary) · the button "Set" (borderless, 15 semibold rounded relative to `.body`, BBPrimary, hit area at least 44 × 44). "Set" fixes the time at the value shown; the row becomes a fixed row and VoiceOver focus moves to its field |
| fixed | the label · the time field (compact, 5-minute steps, as every hour-minute field in the app: it follows the time-entry setting, § 3.3) · the button "Clear" (as "Set"). "Clear" frees the time, and the solver's value takes its place |
| Clear All Times | the last row, only while at least one time is fixed: a borderless button, 15 semibold rounded, BBPrimary, leading. Frees every time at once |

- **Fixed and free differ by the "≈" and the control**, not by colour: a fixed time is the parent's and has no "≈"; a free one is the plan's and keeps it.
- **Range of a field:** between the nearest fixed times before and after it in the list, or the wake time and bedtime where there are none. A start cannot pass its own end.
- **Footer** (text type, BBTextSecondary): "Set the times you want; the plan fills in the rest." †
- **Changes** go through the screen's `change {}`: the free values move with the 0.25 s easeInOut, none under Reduce Motion. VoiceOver announces the first value that moved.

**The nap count.** Fixing the first time makes the count the parent's, as a tap on − or + does: the Naps row stops reading "Auto". Lowering the count frees the times of the naps it removes, and raising it adds free rows. (Why: under "Auto" the count can change by itself with age or the fit, and a fixed time would lose its nap without the parent seeing it.)

**When no plan fits** (the "free this time" message). The parent's last change leaves no answer inside the usual ranges for the age:

```
│ │ Nap 2 Starts  [12:10 PM] Clear │ │
│ │ ────────────────────────────── │ │
│ │ Nap 2 Ends              —      │ │
│ │ ────────────────────────────── │ │
│ │ No plan fits these times at    │ │
│ │ this age.                      │ │
│ │ Clear Nap 1 Ends               │ │
│ └────────────────────────────────┘ │
│ Not saved until it fits.           │
```

- **The change is held, not saved**, as § 13.2 of the 1.5 note does for the times: the field keeps the held value, the plan, Home and the reminders keep the last saved times, and the footer reads "Not saved until it fits." (the existing words).
- **Free values read "—"** and their "Set" buttons are gone while there is no answer.
- **A row under the time rows:** "No plan fits these times at this age." † (text type, BBTextPrimary, wraps) and xs 4 under it one borderless button that names the one time to free, "Clear Nap 1 Ends" † (15 semibold rounded, BBPrimary). The solver picks that time. The button frees it, and the plan saves.
- **Undoing the held change** (moving the field back, or "Clear" on it) also ends the message.

**While the times do not fit the night** (the schedule's own check of 1.5, `BBScheduleFit`, is showing): every free value reads "—", there are no "Set" buttons, and the footer adds the line "These work once the times above fit." †. Fixed times keep their fields.

**The fit while a time is fixed.** The plan is the solver's: the fit switch keeps its value and shows the paused line under it (§ 1.10), and the strip and the mark are not on the plan screen (§ 1.1). Tomorrow uses My schedule.

### 3.3 The two settings

Both are device settings. They are rows in the Appearance section of Settings, under the segmented control, because both change how the app shows something, not what is recorded.

```
│ APPEARANCE                     │
│ ┌────────────────────────────┐ │
│ │ [ Auto | Light | Dark ]    │ │
│ │ ────────────────────────── │ │
│ │ 🕘 Time Entry      Wheels › │ │
│ │ ────────────────────────── │ │
│ │ 📅 Age          Automatic › │ │
│ └────────────────────────────┘ │
```

| row | spec |
|---|---|
| shape | as the Language row: a `Picker` in the `.navigationLink` style with a `Label` (a glyph and the title); the current choice in the system's value place; the choice list pushed, with a checkmark on the current one |
| Time Entry | glyph `clock`. Choices: **"Wheels"** (the default; today's field, which opens wheels) and **"Keypad"** (the time is typed on the number pad) †. Each choice has a second line in BBTextSecondary that says what it does † |
| Age | glyph `calendar`. Choices: **"Automatic"** (the default; days, then weeks, then months, as today), **"Months and Days"** ("3 months 12 days"; under a month, days only), and **"Months with a Decimal"** ("3.4 months"; under a month as Automatic) †. Each choice's second line is the current baby's age in that format, or a sample age before a baby exists. "Months with a Decimal" is listed only in a language whose plural rules have a form for a decimal |

- **Time Entry applies to every hour-minute field** in the app: the sleep, feeding, dose, diaper, event and growth fields, the schedule's times, My schedule, the reminders. The date part of a date-and-time field does not change, and the birth date keeps its calendar.
- **"Keypad"** is the system's typed time field (the inline hour-and-minute picker, which takes the number pad) if the system gives one on iOS 17 and on iOS 26. If it does not, the look of a typed field is a separate question, not part of this note.
- **Age applies wherever the age is written as words**: Home's header, the baby row in Settings, the export and the doctor's PDF. The months in the age table's rows and the plan's notices keep their own words.
- **An age with two numbers is two plural families** joined by a pattern per language ("3 months 12 days", «3 месяца 12 дней»), never a number glued to a word.

### 3.4 The widget's sleep button

The widget logs a sleep as the app does and never opens the app for it: a start or a stop saves at once; where the app would ask (day or night, the end of a sleep), the record is saved as the app saves it and the question waits for the next opening of the app. A Live Activity starts and ends as it does from the app, and the reminders follow.

**Both families.** The small family gets a new kind, **"Sleep"**, beside the feeding widget, because one small widget holds one subject: two capsules in 116 pt would push out the feeding widget's countdown. The medium family gets the sleep button beside the feeding button.

```
 small "Sleep", awake          small "Sleep", asleep
┌──────────────────┐          ┌──────────────────┐
│ Awake for      † │          │ Sleeping         │
│ 1 h 25 min       │          │ 45 min           │
│                  │          │                  │
│ (☾ Fell Asleep ) │          │ (☀ Woke Up     ) │
└──────────────────┘          └──────────────────┘

 medium
┌────────────────────────────────────────────────┐
│ Feeding in          ♥ Last feed     2 h 5 min  │
│ 35 min              ☾ Sleep        1 h 10 min  │
│ (▶ Start Feeding )  (☾ Fell Asleep          )  │
└────────────────────────────────────────────────┘
```

**The sleep capsule** (`WidgetSleepControl`) is the feeding capsule's shape: visually 36 pt tall with a 44 pt hit area, horizontal padding 12, glyph and words 6 apart, semibold rounded, BBPrimary on a BBSurface capsule (5.62 / 6.16). Both states are actions, so both are drawn the same way:

| state | glyph | words | what a tap does |
|---|---|---|---|
| awake | `moon.fill` | "Fell Asleep" (the app's words) | starts a sleep now |
| asleep | `sun.max.fill` | "Woke Up" (the app's words) | stops the running sleep now |
| before the baby exists | `moon.fill` | "Fell Asleep" | opens the app, as the feeding capsule does |

- **The words' steps** (`ViewThatFits`): the glyph and the words at 14; the glyph and the words at 12; the words alone at 12, which may scale down to 0.75. A different, shorter word is never used, because the words carry the state. Measured with SF Pro Rounded semibold (macOS metrics) in the 15 languages: the room for the words beside the glyph is about 70 pt at 14 in the small capsule (116 wide) and about 92 pt in a medium half (138.5 wide). In the medium every language fits with the glyph except French "Endormissement", which takes the words alone. In the small, en, da, es, pt-PT and ru take the 12 step, and de, fr and uk the words alone.
- **While the tap runs**, the hero and the capsule are marked `.invalidatableContent()` and the system dims them until the widget reloads.

**The small "Sleep" widget** (148 pt on a 375 pt phone; content 116 × 116). A leading `VStack`, spacing 6:

| state | top | then |
|---|---|---|
| awake, a sleep logged before | "Awake for" † (12 medium) · the time since the last sleep ended (30 bold, one line, may scale to 0.5) | Spacer, the capsule |
| asleep | "Sleeping" (the widget's word, 12 medium) · the time since the sleep started (30 bold) | Spacer, the capsule |
| no sleep logged yet | the baby's name (16 semibold) · "Log the first sleep" † (13 medium) | Spacer, the capsule |

Everything is white on the brand gradient, as the feeding widget. A tap outside the capsule opens the Sleep tab. Gallery name "Sleep" † and a description †. Height: 14.1 + 6 + 35.3 + 44 = 99.4 of 116.

**The medium widget** (321 × 148 on a 375 pt phone; content 285 × 112 inside the 2 pt padding):

- **Top, two columns** (as today, 20 apart): the feeding column (headline 12 and hero 32, or "Time to feed" and the overdue line, or the running-feed state) and the right column (the last-feed row and the sleep row, 30–40 each). Each column is 56–68 pt tall.
- **Bottom, one row of two capsules,** sm 8 apart, each half the width: the feeding capsule under the feeding column and the sleep capsule under the sleep column. The capsule row is 44 pt, so 112 = 68 + 44. The feeding capsule keeps its own steps (its words at 14, at 12, then the shorter "Feeding" at 14: it names an action with no state, so a shorter word is allowed there). In the half, about 92 pt for the words beside the glyph, French, Russian and Ukrainian take "Feeding" (measured: "Начать кормление" 113.3 at 12).
- **The baby's name leaves the medium widget.** It was the feeding column's last line, and the capsule row takes that height. The gallery entry still names the widget.
- **No feeding logged yet:** the name (20 semibold) and "Log the first feeding" (15 medium) as today, then the two capsules side by side at full width.
- The capsules are outside the links. The links of the top areas stay as they are.

**When a tap is refused.** The tap's result is written for the widget, and for about 2 minutes the widget shows one line in place of the headline (the small widget) or of the last-feed row (the medium widget). The line is 12 semibold white, at most two lines in about 110 pt, and may scale to 0.8. The capsule always shows the true state after the reload.

| tap | why it is refused | the line † | the capsule after |
|---|---|---|---|
| Fell Asleep | a sleep is already running (started in the app or on the Lock Screen) | "A sleep is already going." | Woke Up |
| Woke Up | the stop would overlap a finished sleep | "Not stopped: it overlaps another sleep. Fix it in the app." | Woke Up |
| Woke Up | the sleep was already stopped elsewhere | "This sleep was already stopped." | Fell Asleep |

**Contrast.** White on the gradient 4.67:1 or more. BBPrimary on BBSurface 5.62 light, 6.16 dark. Raw sizes 12–32, as the widget's other words.

### 3.5 Light, dark and contrast

| pair | light | dark |
|---|---|---|
| energy bar stroke and fill, BBPrimary on BBSurface | 5.62 | 6.16 |
| now tick, BBTextPrimary on BBSurface | 14.28 | 14.07 |
| zone name, BBTextPrimary on BBSurface | 14.28 | 14.07 |
| "Until", the zone's line, BBTextSecondary on BBSurface | 5.62 | 6.12 |
| My schedule: free value and footer, BBTextSecondary on the list's cell and background | 5.62 / 5.12 | 6.12 / 6.82 |
| My schedule: "Set", "Clear", the free-this-time button, BBPrimary on the cell | 5.62 | 6.16 |
| widget capsule, BBPrimary on BBSurface | 5.62 | 6.16 |
| widget words, white on the gradient | 4.67 or more | 4.67 or more |

The bar's track and the now tick both pass 3:1 as graphics. The bar uses no tracker colour: the sleep and feeding colours fail 3:1 on the surface in light.

### 3.6 AX2 on a 320 pt phone

Content width 256 inside the cards. The widget takes no Dynamic Type.

| text | size at AX2 | room | Latin / Cyrillic / CJK per line |
|---|---|---|---|
| zone name (`BBSteppedText`) | stepped as built | 256 | wraps; never cut |
| "Until ≈ 3:55 PM", the zone's line | 27 (line 31.8) | 256 | 19 / 17 / 9 |
| My schedule label | 27 | 256 on its own line | 19 / 17 / 9 |
| "Set", "Clear" | 27 | beside the value, else under the label | 4 / 4 / 2 words or characters wide each, about |
| Time Entry, Age rows | system | as the Language row | wraps under the glyph |

- **The bar keeps 20 pt and its tick** at every size; the card grows with the text above it.
- **My schedule rows at AX2** are two lines each: the label, then the value or field and the button. Eight rows (four naps) make a long section; the screen scrolls.
- **Nothing is cut or scaled down** in the app's parts.

### 3.7 VoiceOver and identifiers

- **Energy:** the header is a header. The zone name, "Until" and the zone's line are one element. The bar is one element: label "Energy zones" †, value the zones in order with their times and then "Now: best time to play" †. The sleep and past lines are one element each.
- **My schedule:** each row is one element with the label, the value or "not set", and its button as an action ("Set", "Clear"); the field stays reachable by itself. The free-this-time row reads the sentence, then its button.
- **Settings:** the rows read as the Language row: the title, the current choice, the push.
- **Widget:** the capsule is a button with its words ("Fell asleep", "Woke up"); the refusal line is read before the rest.
- **Identifiers:** `dayplan.energy`, `dayplan.energy.zone`, `dayplan.energy.bar`, `dayplan.energy.sleeping`, `dayplan.energy.past`; `schedule.mine`, `schedule.mine.<n>.start`, `schedule.mine.<n>.end` (each with `.set` and `.clear`), `schedule.mine.clear_all`, `schedule.mine.no_fit`, `schedule.mine.no_fit.action`; `settings.time_entry`, `settings.time_entry.wheels`, `settings.time_entry.keypad`, `settings.age_format`, `settings.age_format.auto`, `settings.age_format.months_days`, `settings.age_format.months_decimal`; `widget.sleep_control`, `widget.refusal`.

### 3.8 Texts

- **No working text yet (†):** each zone's line; the sleep and past lines; "Awake for"; "Log the first sleep"; the three refusal lines; the "Sleep" widget's gallery name and description; the second lines of the two settings' choices; My schedule's footer and its line under the fit check.
- **Possible words, not final:** "Baby's Energy", the three zone names, "Until", "Your Nap Times", "Nap 1 Starts" / "Nap 1 Ends", "Set", "Clear", "Clear All Times", "No plan fits these times at this age.", "Clear Nap 1 Ends", "Time Entry", "Wheels", "Keypad", "Age", "Automatic", "Months and Days", "Months with a Decimal", "Energy zones".
- **Reused as they are:** "Fell Asleep", "Woke Up", "Sleeping" (the widget's word), "Not saved until it fits.", "Paused while times are fixed in My schedule." (§ 1.10), "Log the first feeding", the medium widget's gallery description (to be reread: it names only the feeding button).
- **A count is a plural family:** every duration, and each part of "3 months 12 days".
- **Never** "feed", "score" or a bare "trend".

### 3.9 Components

| component | new or changed | built from |
|---|---|---|
| `BBEnergyBar` | new (§ 3.1) | one `Canvas`: the segments, the lived fill, the now tick |
| energy card | new place: the day-plan screen (§ 3.1) | `BBSectionHeader`, `bbCard()`, `BBSteppedText` |
| My schedule rows | new (§ 3.2) | list rows with `ViewThatFits`; the compact time field |
| Time Entry and Age rows | new (§ 3.3) | the Language row's `Picker` |
| `WidgetSleepControl` | new (§ 3.4) | the feeding capsule's shape |
| small "Sleep" widget | new kind (§ 3.4) | the small feeding widget's layout |
| medium widget | changed: a row of two capsules, no name (§ 3.4) | as built |

New glyphs: `moon.fill` and `sun.max.fill` on the capsule (both already in the app), `clock`, `calendar`. No new colour, type size, radius, spacing step, shadow or motion value.
