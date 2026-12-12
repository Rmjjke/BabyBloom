# Paywall and Settings copy

Voice and terms: `voice.md` in this folder.

## Paywall feature list

- From 1.4.0 there is one paywall, the in-app `PaywallView` sheet.
  Onboarding has no Premium page. `PremiumHero` reads
  `onboarding.premium.title` and `.headline`; the list reads
  `onboarding.premium.f*`.
- The list names only what Premium unlocks. A row for a free feature sells
  the parent something they already have.
  - Before writing or changing a row, check it against `free-premium.md`
    and the code's `isPremium` gates.
  - The rows from 1.6, in this order: f7 the day plan fitted to the baby's
    logged days and tomorrow's plan, f5 the weekly charts with sleep trends
    and Day Rhythm, f6 the weekly gain in grams and the centile trend, f3
    the pediatrician report and data export (PDF, CSV). The rules:
    `voice.md` § Surface rules, Paywall list.
  - f1 (history beyond the free 15-day window) leaves the list in 1.6: the
    headline "Charts, reports and your whole history" still names it. Its
    key stays until the list's order in the code no longer reads it.
  - The list stays at four rows. The hints that read the sleep history are
    part of the plan row (f7), not a row of their own.
  - f7 promises nothing on the day of purchase: the plan fits the baby
    only after days are logged.
  - Events (bath, walk, mood) are free from 1.4.0. The paywall's events row
    is gone, and its key with it.
  - Reminders are free and stay free: gating them would take a feature away
    from current users.
  - Medications are free (the list, doses, the early-dose confirmation and
    the dose reminder). No row names them, and no row sells the confirmation
    or the reminder: they are safety facts, and selling them would say a free
    parent is less safe. Notes: `medications.md`.
- f4 («Несколько профилей детей») is not shown: the app has one baby. The
  key numbering keeps its gap on purpose (comment in `PaywallView`).
- A non-breaking space stands before the dash in a row ("export — PDF,
  CSV"), so a wrapped row never starts with a dash.

## Settings rows

Each row that looks tappable does one thing.

- About: the title reuses `settings.about`; `about.version_fmt` takes one
  string (the code may pass "1.4 (52)" if the build number is wanted); Terms
  and Privacy reuse `premium.terms` / `premium.privacy`, the same links as the
  paywall.
- Configure Reminders keeps its label; it opens the app's page in the iOS
  Settings app. With the day plan on, the same row is "iOS Notification
  Settings" (`settings.notifications_ios`): beside the new "Sleep Reminders",
  the old name would look like a second screen of reminders.
- Usage Statistics is a switch, on by default. `settings.analytics_hint`
  under its title says what it does: "We see which features are used." It
  names only what is sent and never says "anonymous", because the install
  keeps one random id. The rule for a switch's line: `voice.md` § Surface
  rules.
- Time Entry (`settings.time_entry`, from 1.6) is a choice of two: Wheels /
  «Прокрутка» and Keypad / «Клавиатура». Each has a second line that says
  how a time is entered; it does not repeat the choice's word.
- Age Format (`settings.age_format`, from 1.6): Automatic, Months and Days,
  Months with a Decimal. The second line of each choice is the baby's own
  age in that format, written by the app; before a baby exists it reads
  "For example, %@" (`settings.age_format.sample_fmt`) with a sample age. No
  number is typed into a text, so the decimal sign follows the locale. Months
  with a Decimal is listed only in a language whose plural rules have a form
  for a decimal.

## Changes

- 2026-10-28 — The paywall's second row now sells events instead of the free
  reminders. New `about.version_fmt` for the About row, which opened nothing.
- 2026-11-03 — The paywall's events row lists baths, walks and mood:
  medications are free in 1.3.0.
- 2026-11-04 — `settings.analytics_hint` under Usage Statistics.
- 2026-11-08 — Settings has no sync row in 1.3.0: the entries stay on the
  device. Its four keys are deleted (`settings.icloud`, `settings.icloud_on`,
  `settings.icloud_off`, `settings.icloud_off_hint`).
- 2026-11-20 — 1.4.0 (en, ru): four rows (f1, f5, f6, f3). The headline says
  what Premium adds instead of "Everything for confident baby care". f3
  names the pediatrician report with the export; f5 names the weekly charts;
  the new f6 names the growth figures; the events row leaves the list,
  because events are free.
- 2026-11-20 — The events row's key is deleted from all 15 languages: no
  list reads it in 1.4.0.
- 2026-12-01 — `settings.notifications_ios` (en, ru) names the Configure
  Reminders row when the day plan is on.
- 2026-12-11 — 1.6 (en, ru): new row f7 for the fitted plan and tomorrow's
  plan in place of f1; f5 names sleep trends and Day Rhythm; the headline
  is kept. The other 13 languages follow.
- 2026-12-11 — 1.6, second wave (en, ru): the Time Entry and Age Format
  settings.
