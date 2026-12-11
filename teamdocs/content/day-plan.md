# Day plan copy

Voice and shared terms: `voice.md` in this folder. The words in the newer
languages: `glossary.md` § 5; the words of 1.6: `glossary.md` § 13. The
usual sleep at each age and its sources: `sleep-usual-table.md`. Screens
and their states: `teamdocs/design/m6-day-plan.md`, and for the fitted plan
`teamdocs/design/m7-rhythm.md` § 1.

Strings: `dayplan.*`, `nextsleep.*`, `planhint.*`, `notice.*`, `newage.*`,
`schedule.*`, `sleeplog.*`, `sleeprecord.*`, `sleepcheck.*`,
`sleepreminders.*`, `onboarding.plan.*`, `notification.plan_*`,
`form.preterm_plan_hint` and `settings.notifications_ios`.

## What the texts may say

- **Usual, never a norm.** The plan compares a day with what is usual at the
  baby's age. No text calls an amount of sleep normal, right, late or bad,
  and none says that a doctor has checked the plan.
- **The plan is worked out, not learned.** By the age table it comes from
  the age, the parent's schedule, today's log, last night and yesterday, and
  uses no times or lengths of older sleeps. Fitted to the baby (Premium,
  § Fitted mode) it also reads the last 7 full days, within fixed limits.
  Either way, no text says "personal", "learned", "smart" or "your baby's
  rhythm" about the sleep plan.
- **No text gives an instruction about night feeds or waking.** None
  discourages a night feed, and none says to wake the baby or to let the
  baby sleep on.
- **Under 4 months the texts are softer,** because sleep varies a lot then.
  The plan screen calls its times "only a rough guide" / «только примерный
  ориентир» (`dayplan.note_soft`). The balance and the reminders have soft
  forms too: `dayplan.balance_soft`, `notification.plan_body_soft`.
- **Feeding.** The next feeding comes from the app's feeding forecast, not
  from the sleep plan, and is shown up to 12 months, once a feeding is
  logged. About the parent's own feeding intervals, a text says only that the
  forecast **can** use the average gap between recent feedings: it doesn't
  always. The line for the next feeding never says "late".
- **A nap or bedtime reminder set from the sleep schedule alone says so,** at
  every age (`notification.plan_base_body`). These are tomorrow's reminders
  and, when the baby wakes during the night, today's until the night ends.
- **Do Not Disturb.** Plan reminders and the parent's own reminders are not
  time-sensitive, so no text says that they come through it. Only the
  reminders about a long feeding and a long sleep can.
- **The plan by the age table is free,** with the hints of 1.5, the notices
  and every reminder. Its texts mention no price, lock or Premium. The
  fitted plan, "Tomorrow" and the hints that read the sleep history are
  Premium (`free-premium.md`).
- **The baby's name** goes only where it stays in its basic form.

## Fitted mode (1.6, Premium)

With Premium and "Fit to Your Baby" on, the number of naps, their lengths
and the times awake follow the last 7 full days. A full day has the morning
wake, the naps and the bedtime logged.

| surface | keys | what the text keeps |
|---|---|---|
| The strip, before 3 full days | `dayplan.strip_start`, `dayplan.strip_counted.*`, `dayplan.strip_approx` | It counts days: "counted", not "logged", because a logged day that is not full does not count and the count can step back. No "fitted", "ready" or "learned". "N of 3" / «N … из 3» is not glued |
| The mark | `dayplan.mark` | A whole sentence, one line at Large. Shown only while the plan is fitted |
| The switch | `schedule.fitted_switch`, `schedule.fitted_hint`, `schedule.fitted_paused` | The line says what follows the last 7 full days and that wake time and bedtime stay as set. The paused line says why, without naming the section. A free parent does not see the switch |
| Tomorrow | `dayplan.tomorrow_title`, `dayplan.tomorrow_note` | The note says the times may change after the night and the morning wake. The rows reuse the plan's row keys |
| The locked card | `dayplan.locked_title`, `dayplan.locked_teaser` | One card for the fitted plan and "Tomorrow". "See …", and nothing changes on the day of purchase ("After 3 full days …") |
| The hints that read the history | `planhint.fewer_naps_body`, `planhint.week_*`, `planhint.wake_varied_body`, `planhint.advice_*`, their buttons and names | See below |
| The lapse notice | `notice.lapse_title`, `notice.lapse_body`, `notice.lapse_a11y_close` | Once, when Premium ends: the plan uses the times usual at this age, and every record is kept. No "expired", "ended" or "locked" |
| How the Plan Works | `dayplan.how.fitted_title`, `dayplan.how.fitted_body`, `dayplan.how.earlier_body_fitted` | The step shows only where the mark may show; while the plan is fitted, `earlier_body_fitted` replaces `earlier_body` |

The How step names the limits in plain words:

- which days count (the last 7 full days, and what a full day is);
- the more full days, the more closely the plan follows them;
- nap lengths and times awake stay within 10 minutes of what is usual at
  the age; the number of naps is at most one more or one fewer than usual;
- the fit leaves the first time awake of the day, the wake time and the
  bedtime alone: wake time and bedtime come from the schedule, and the day
  starts from the logged wake;
- a number of naps the parent chooses is kept.

The hints that read the sleep history:

- **One nap fewer.** One text covers both signals (fewer naps than planned,
  a very short last nap). It never says "ready for", "regression" or
  "transition". The number is only in the buttons, so the text has no
  plural. `planhint.set_no_naps` is read only where the plan can offer no
  naps (from 12 months).
- **Bedtime and wake time over 7 days.** "Over the last 7 days", never
  "this week". Each direction is its own text. An observed time carries ≈
  through `dayplan.approx_fmt`; an offered time is exact.
- **Bedtime advice.** It says what was seen ("shorter than usual at this
  age") and what may help, never what is wrong. The offered time's row is
  "Suggested bedtime".
- **ru verbs have no gender:** «подъём был», not «малыш просыпался».

## Terms

The other languages are in `glossary.md` § 5; es has no column there, so
its words are here. The 1.6 terms (full day, fitted, last 7 days, Tomorrow,
suggested bedtime): `glossary.md` § 13; es takes them with the other
languages.

| meaning | en | ru | es | note |
|---|---|---|---|---|
| start a sleep | Fell Asleep | Уснул | Se durmió | `sleeplog.fell_asleep`, the pair of `button.woke_up` (es «Se despertó») |
| day plan | Day Plan | План дня | Plan del día | what the app works out for today |
| sleep schedule | Sleep Schedule | Режим сна | Horario de sueño | what the parent sets: the wake time, bedtime and the number of naps. Never called a plan |
| bedtime | Bedtime | Отбой | Hora de dormir | the planned start of the night sleep |
| wake time (in the schedule) | Wake time | Подъём | Hora de despertar | |
| time awake | Time awake | Время без сна | Ventana de vigilia | between two sleeps |
| number of naps | Naps; No naps | Дневные сны; Без дневного сна | Siestas; Sin siestas | 0 reads as words |
| plan hints | Plan hints | Подсказки плана | Sugerencias del plan | short explanations of changes in the plan |
| undo | Undo | Вернуть | Deshacer | `sleeprecord.undo` and `weekly.undo`: the same word in each language |

ru «отбой», «режим сна» and «вернуть» differ from Apple's words on purpose.
«Отбой» also works in short labels. «Режим сна» is how parents speak of a
child's sleep schedule. «Вернуть» is the app's existing word for undo.

es «Horario de sueño» keeps «plan» for the day plan alone. «Se durmió»
follows the form of «Se despertó».

## Numbers and times

- **"≈" marks a planned value,** rounded to 5 minutes. A logged time is exact
  and has no "≈". The sign is written in one place, `dayplan.approx_fmt`, with
  a no-break space after it. Besides that, only the "Rounding" step of "How
  the Plan Works" shows it, to explain it. VoiceOver says the word instead:
  "about" / «примерно» (`dayplan.a11y_approx_fmt`).
- **A range of times** is `dayplan.range_fmt`: a no-break space before the
  dash, so a line never starts with it. **A range of numbers** is
  `dayplan.range_numbers_fmt`: U+2060 after the dash, so it stays whole. The
  rules are in `voice.md`. VoiceOver reads a range in words.
- **No preposition before a clock time** unless it is right for every hour.
  ru therefore uses a label and a value: «Перенести отбой: 20:45».
- **Plural families:** `sleeplog.ago` ("%d min ago" / «%d мин назад»), and
  from 1.6 `dayplan.strip_counted` ("%d of 3 full days counted"),
  `planhint.set_naps` ("Switch to %d Naps") and `planhint.keep_naps` ("Keep
  %d Naps"). The categories each language holds:
  - `.one`, `.few`, `.many`, `.other`: ru, uk.
  - `.one`, `.many`, `.other`: fr, pt-BR, pt-PT.
  - `.other` only: ja, ko, zh-Hant (no space between the number and the
    counter).
  - `.one`, `.other`: en, de, es, sv, nb, da, fi.

## VoiceOver names of glyph-only buttons

The rule is in `voice.md` § Surface rules. These strings are VoiceOver-only,
so they take sentence case. A close button says what it closes, and one that
hides a message only for a while says for how long.

| button | key | en | ru |
|---|---|---|---|
| Naps − | `schedule.a11y_naps_decrease` | Decrease number of naps | Уменьшить число дневных снов |
| Naps + | `schedule.a11y_naps_increase` | Increase number of naps | Увеличить число дневных снов |
| A hint's menu | `planhint.a11y_options` | Hint options | Действия с подсказкой |
| The sleep block's menu | `sleeplog.a11y_more` | More sleep actions | Другие действия со сном |
| New age × | `newage.a11y_close` | Close the message about the new age | Закрыть сообщение о новом возрасте |
| Missing sleeps × | `notice.a11y_missing_close` | Hide the message about missing sleeps until the next morning | Скрыть сообщение о недостающих снах до следующего утра |
| Check your schedule × | `notice.a11y_schedule_close` | Close the message about the schedule | Закрыть сообщение о режиме сна |
| Back to the plan for this age × | `notice.lapse_a11y_close` | Close the message about the plan for this age | Закрыть сообщение о плане по возрасту |

The switches and their lines are in the table in `voice.md` § Surface rules.

## 1.4.0 texts with a new key

With the day plan on, these 1.4.0 texts are untrue, incomplete or too close
to a new name. The day plan's screens read the key on the right. Each key on
the left stays while a 1.4.0 screen can still be shown.

| 1.4.0 key | with the day plan on |
|---|---|
| `onboarding.tagline` | `onboarding.plan.promise_title`, with `promise_body` and `promise_note` |
| `onboarding.notify.title`, `.b1`, `.b2`, `.b3` | `onboarding.plan.notify_title_fmt`, `notify_b1`, `notify_b2`, `notify_b3` |
| `onboarding.fact.newborn2`, `.infant2`, `.formula1` | `onboarding.plan.fact_newborn2`, `fact_infant2`, `fact_formula1` |
| `onboarding.widget.cta`, `.free_title`, `.free_list` | `onboarding.plan.widget_cta`, `free_title`, `free_list` |
| `form.preterm_hint` | `form.preterm_plan_hint` |
| `empty.add_sleep` | `sleeplog.empty_body` |
| `settings.reminders` | `settings.notifications_ios` |
| `notification.sleep_title`, `notification.sleep_body` | `notification.plan_nap_title_fmt`, `plan_nap_body`, `plan_bedtime_title_fmt`, `plan_bedtime_body`, `plan_body_soft`, `plan_base_body` |
| `button.start` on the Sleep tab's start tiles | no tiles: the main button is `sleeplog.fell_asleep`. Feeding and the welcome page keep `button.start` |
| `status.baby_sleeping` on Home and the Sleep tab's running card | `status.sleeping_now` or `nextsleep.night_continues` |

A fact's first sentence keeps its words, number and source. Its second
sentence says only what the log keeps; it doesn't promise a forecast.

The 1.4.0 value of `weekly.undo` changes in uk, de, ja, pt-PT and fi to
the glossary's word for undo, so that it reads the same as
`sleeprecord.undo`.

## Changes

- 2026-12-01 — First version, with the day plan's strings in en and ru.
- 2026-12-02 — The day plan's strings in the other 13 languages: the es
  words, the plural categories of each language, the `weekly.undo` change.
- 2026-12-11 — 1.6, first wave (en, ru): the fitted mode (§ Fitted mode),
  three new plural families, the lapse notice's close button, and "How the
  Plan Works" reread (the age step no longer names a table; "adjusts it to
  your day"; the ru steps in shorter sentences).
- 2026-12-11 — 1.6, first wave in the other 13 languages. The words for a
  full day, the switch, Tomorrow and the suggested bedtime are in
  `glossary.md` § 5. ru: the paywall row names the fit
  («План дня с подстройкой под малыша и план на завтра»), and the "Auto" step
  keeps the range usual at this age.
- 2026-12-11 — 1.6, second wave (en, ru): Baby's Energy (three zones, each a
  time and never a state of the baby; a line for each zone, one while the
  baby sleeps and one after the planned time awake, which blames no one) and
  Nap Times in the Sleep Schedule (the parent sets nap starts and ends, the
  plan fills in the rest; one line when no plan fits). Words:
  `glossary.md` § 13.
