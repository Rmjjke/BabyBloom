# Free and Premium from 1.4.0

The reference that every Premium string is checked against: a paywall row,
an offer, a teaser, a lock hint. A string that sells something in the Free
column is wrong. A free promise that reaches into the Premium column is
wrong too.

## The line

| area | Free | Premium |
|---|---|---|
| Logging | Feeding, sleep, diapers, events (bath, walk, mood), medications, weighings | — |
| History | The last 15 days | Records older than 15 days. They are kept and never deleted; Premium opens them |
| Weekly charts (Feeding, Sleep, Diaper screens) | — | The charts of one Mon–Sun week, steppable back: feeds and diapers as counts, sleep in hours. Premium for everyone from 1.4.0 |
| Home weekly summary | The card, its per-day bars of feeds and sleep, and its notification | — |
| Growth screen | The WHO curve with the child's points; the percentile card; `NewbornProgressCard`; the nutrition summary (gain as a word up to 6 months) | The weekly gain in grams, the centile trend, the feeding breakdown |
| Home growth card | The card itself | Its percentile and gain rows |
| Growth notifications | — | The low-gain notification |
| Pediatrician report | The report on screen (averages) | Its PDF (Share) |
| Export | — | PDF and CSV |
| Day plan (from 1.5) | The plan by the times usual at the baby's age: the next sleep and the next feeding on Home, the plan screen, the plan hints of 1.5, the notices, the sleep schedule | From 1.6: the plan fitted to the baby's last 7 full days (the strip that counts the days, the mark, the "Fit to Your Baby" switch), "Tomorrow", and the hints that read the sleep history (one nap fewer, bedtime and wake time over 7 days, the bedtime advice) |
| Rhythm (from 1.6) | Sleep by Day (the day-by-day list, within the free 15 days; older days sit behind the history lock), Baby's Energy, Nap Times in the sleep schedule, the Time Entry and Age Format settings | Sleep Trends; Day Rhythm with its day review, its note at the top and the "Last 7 days" cards. Each has a named locked card for a free parent ("See …") |
| Reminders | All of them | — |
| Widgets, Live Activity | All of them, the widget's sleep button included | — |

## Where the paywall opens

Settings → Premium (the only place for Restore), the history lock, a locked
Growth card, the pediatrician report's Share, a locked weekly chart, and the
offer card on Home. Onboarding and events no longer open it.

From 1.6, also one locked card for each Premium part: on the plan screen
(the fitted plan and "Tomorrow"), in Sleep Trends and in Day Rhythm. Home
has none. The "Fit to Your Baby" switch is not shown to a free parent.

## How a string is checked

- A free promise never says or implies unlimited, all or forever history:
  "Tracking is free" promises the act of recording, and the Premium side
  names "records older than 15 days".
- A Premium line names a figure or a function from the Premium column: "gain
  in grams", "the centile trend", "a PDF for your pediatrician", "a day plan
  fitted to your baby's logged days". It never names a free surface: the WHO
  curve, the percentile, the weekly summary on Home, the report on screen,
  the day plan by age, Sleep by Day, Baby's Energy.
- A Premium line about the fitted plan promises no change on the day of
  purchase: the plan fits the baby only after full days are logged.
- No Premium line sells a warning or a safety fact: the low-gain
  notification, medications and reminders are never sold.
- No string names a price, a saving or a trial length outside the paywall's
  own price lines.
- When Premium ends, the plan goes back to the times usual at the age, and
  one notice says so; no text says "expired", "ended" or "locked".
- The rules for each surface: `voice.md` § Surface rules (Paywall list, The
  Premium offer, Locked weekly chart, Locked Premium part, Lapse notice).
