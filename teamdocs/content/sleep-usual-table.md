# What is usual by age: sleep, 0–36 months

The one table behind the day plan. It describes what is usual, not what is
right for one baby. It is general guidance made from published sources, not
medical advice. The sources and the basis of each column are below the
tables.

- Age is the corrected age, counted as everywhere in the app.
- Times are hours:minutes. A usual value is one number; a range is from–to.
- **Evidence "weak"** marks every row under 4 months: practice, not
  consensus. AASM 2016 gives no recommendation at that age because normal
  variation is wide and there is too little evidence. WHO and NSF give a
  total for 0–3 months. One cohort gives day sleep and night at 1 and 3
  months. The windows, naps, lengths and default times are practice and
  product choices.
- **"Mixed"** marks the other rows: a consensus total, day and night based
  on the cohort, practice for naps and for windows up to 24 months, and
  product choices for the rest. Mixed does not mean strong.

## The tables

The `table:` comments mark the blocks a script reads. Keep them.

### Wake windows

<!-- table:windows -->
| Month | Shortest | Usual | Longest usual | Cap | Evidence |
|---|---|---|---|---|---|
| 0 | 0:40 | 1:05 | 1:15 | 1:30 | weak |
| 1 | 0:45 | 1:15 | 1:30 | 1:45 | weak |
| 2 | 1:00 | 1:30 | 1:50 | 2:00 | weak |
| 3 | 1:15 | 1:55 | 2:15 | 2:30 | weak |
| 4 | 1:30 | 2:00 | 2:30 | 2:45 | mixed |
| 6 | 1:45 | 2:30 | 3:00 | 3:30 | mixed |
| 9 | 2:15 | 3:25 | 3:45 | 4:30 | mixed |
| 12 | 2:45 | 3:30 | 4:30 | 6:00 | mixed |
| 18 | 3:00 | 5:20 | 5:45 | 6:15 | mixed |
| 24 | 4:30 | 5:30 | 6:00 | 6:30 | mixed |
| 36 | 4:45 | 5:40 | 6:15 | 6:45 | mixed |
<!-- end -->

### Day sleep, night and default times

<!-- table:day-night -->
| Month | Day sleep | Usual day | Night | Usual night | Default wake | Default bedtime | Evidence |
|---|---|---|---|---|---|---|---|
| 0 | 5:00–8:00 | 7:00 | 7:00–10:00 | 8:30 | 7:00 | 22:30 | weak |
| 1 | 4:15–6:45 | 6:30 | 7:00–10:00 | 8:30 | 7:00 | 22:30 | weak |
| 2 | 3:45–6:15 | 5:45 | 8:00–10:30 | 9:15 | 7:00 | 21:45 | weak |
| 3 | 3:30–5:45 | 4:30 | 9:00–11:00 | 10:00 | 7:00 | 21:00 | weak |
| 4 | 3:00–5:30 | 4:00 | 9:15–11:15 | 10:15 | 7:00 | 20:45 | mixed |
| 6 | 2:15–4:30 | 3:15 | 10:15–11:45 | 10:45 | 7:00 | 20:15 | mixed |
| 9 | 1:45–3:45 | 2:45 | 10:30–12:00 | 11:00 | 7:00 | 20:00 | mixed |
| 12 | 1:30–3:15 | 2:15 | 11:00–12:30 | 11:15 | 7:00 | 19:45 | mixed |
| 18 | 1:30–2:45 | 2:00 | 11:00–12:15 | 11:15 | 7:00 | 19:45 | mixed |
| 24 | 1:15–2:15 | 1:45 | 10:45–12:15 | 11:15 | 7:00 | 19:45 | mixed |
| 36 | 1:15–2:00 | 1:30 | 10:45–12:00 | 11:15 | 7:15 | 20:00 | mixed |
<!-- end -->

### Lengths that ask a question or send a reminder

The two reminder columns are for the "still sleeping?" reminder, by day and
at night.

<!-- table:lengths -->
| Month | Longest nap | Short nap | Late start | Sane nap | Sane night | Day reminder | Night reminder | Evidence |
|---|---|---|---|---|---|---|---|---|
| 0 | 3:00 | 0:30 | 0:20 | 5:00 | 14:00 | 3:30 | 10:30 | weak |
| 1 | 3:00 | 0:30 | 0:20 | 5:00 | 14:00 | 3:30 | 10:30 | weak |
| 2 | 3:00 | 0:30 | 0:20 | 5:00 | 14:00 | 3:30 | 11:00 | weak |
| 3 | 2:30 | 0:30 | 0:20 | 5:00 | 14:00 | 3:00 | 11:30 | weak |
| 4 | 2:30 | 0:40 | 0:25 | 4:00 | 14:00 | 3:00 | 11:45 | mixed |
| 6 | 2:30 | 0:40 | 0:25 | 4:00 | 14:00 | 3:00 | 12:15 | mixed |
| 9 | 2:30 | 0:40 | 0:30 | 4:00 | 14:00 | 3:00 | 12:30 | mixed |
| 12 | 3:00 | 0:45 | 0:30 | 4:00 | 14:00 | 3:30 | 13:00 | mixed |
| 18 | 3:00 | 0:45 | 0:30 | 4:00 | 14:00 | 3:30 | 12:45 | mixed |
| 24 | 3:00 | 0:45 | 0:30 | 4:00 | 14:00 | 3:30 | 12:45 | mixed |
| 36 | 2:30 | 0:45 | 0:30 | 4:00 | 14:00 | 3:00 | 12:30 | mixed |
<!-- end -->

### Naps and total sleep, by whole months

Every month from 0 to 36 is in exactly one row. Naps are whole numbers and
total sleep is in whole hours, so neither is interpolated. Inside a band
"Auto" picks the count whose windows are closest to the usual one. "Usual
naps" is the count "Auto" picks for the month's default schedule and usual
day sleep.

<!-- table:steps -->
| Months | Naps | Usual naps | Total sleep per 24 h, hours | Evidence |
|---|---|---|---|---|
| 0 | 6–8 | 7 | 14–17 | weak |
| 1 | 5–7 | 6 | 14–17 | weak |
| 2 | 4–6 | 5 | 14–17 | weak |
| 3 | 4–5 | 4 | 14–17 | weak |
| 4 | 3–4 | 4 | 12–16 | mixed |
| 5–6 | 3–4 | 3 | 12–16 | mixed |
| 7 | 2–3 | 3 | 12–16 | mixed |
| 8–9 | 2–3 | 2 | 12–16 | mixed |
| 10–11 | 2 | 2 | 12–16 | mixed |
| 12–14 | 1–2 | 2 | 11–14 | mixed |
| 15–17 | 1–2 | 1 | 11–14 | mixed |
| 18–35 | 1 | 1 | 11–14 | mixed |
| 36 | 1 | 1 | 10–13 | mixed |
<!-- end -->

## The months between

- **Interpolated and marked so:** windows, day sleep and night (the ranges
  and the usual day), the longest nap, the late-start threshold and the
  default times. Draw a straight line by month between the two nearest
  anchor rows. Round halves up: to 15 minutes for the default wake and
  bedtime, to 5 minutes for the rest. A month made this way carries the
  mark `interpolated`.
- **Not interpolated:** the short nap and both sane lengths keep the value
  of the anchor row before. Naps and total sleep come from the table by
  whole months.
- **The two reminder lengths** of a month between come from that month's
  own values: its longest nap plus 0:30 by day, and the top of its night
  range plus 0:30 at night.
- The usual night of a month between is its default bedtime to its default
  wake. It has no line of its own, so the two can't disagree.
- The anchor rows 0, 2 and 4 have no cohort visit of their own (see
  "Day sleep and night").
- After month 36 there is no row.

## How to read it

**Hard limits and the usual middle.**

| Kind | Columns | Meaning |
|---|---|---|
| Hard limits of a planned window | Shortest, Cap | No planned window is outside them unless the app tells the parent that the schedule doesn't fit. The cap is the ceiling for every window; the last is the longest, so it meets the cap first. |
| Usual middle | Usual and Longest usual window, the day sleep range and usual day, the usual night, the nap band | What the plan aims at. It fits day sleep inside its range and, when it picks the nap count, stays in the nap band. The longest usual window isn't a limit and triggers nothing. |
| The parent's choice | Wake, bedtime; the nap count, when the parent sets it (from 12 months it can be "No naps") | The table only offers the first values. The night range is for information. It doesn't limit the parent's schedule, which has its own limits. |
| Points where the app asks | Longest nap, Short nap, Late start, Sane nap, Sane night, Day reminder, Night reminder | The two reminder columns send the "still sleeping?" reminder; the others open a question. The sane lengths are only for the confirmation when a sleep is saved, never for the reminder. No column here says that a sleep was too long or too short for the baby. |

- **Total sleep** is a range for information. Where one number is needed
  (the progress card on Home), use usual day + usual night, not the middle
  of the total range. With "No naps" it is the usual night alone.
- **The night reminder has one more condition,** which isn't a column: it
  never comes before the schedule's wake time + 0:30.
- **Night means bedtime to wake**, so it includes time awake. Consensus
  totals count sleep. Night + day here therefore includes some time awake
  that those totals don't. That the sum is inside the total range is a
  check that the row makes sense, not proof of how long a baby sleeps.
- **One cap per month, not per nap count.** In months 12–17 a day can have
  one or two naps, and the cap has to leave room for the one-nap day. It is
  therefore loose for a two-nap day. The interpolated caps at 10 and 11
  months rise toward it too.
- **A day without a nap is not in this table.** In the cohort, 13% of
  children no longer napped at 24 months and half no longer napped at 36.
  That day is one long stretch awake, which a cap for windows around naps
  can't describe. "1 nap" here describes children who still nap. It
  doesn't mean every child of that age naps. From 12 months the parent can
  set "No naps"; "Auto" never picks it. The plan then shows the night only,
  as it does after month 36. It has no nap and no nap reminder. It gives no
  hint about a long time awake, the nap count, a short nap, or a nap added
  or removed. The schedule's own limits still apply. A nap logged on such a
  day is kept as a record and doesn't change the plan.

**From rows to data.**

1. Store the anchor rows and the table by whole months as minutes and whole
   numbers. Build the other months by the rule above. Don't type them in.
2. Keep the evidence mark (`weak` or `mixed`) and the `interpolated` mark
   with each month. A month between anchors takes its evidence mark from
   the table by whole months.
3. Test the data against this file: the sum of each anchor row, the order
   shortest < usual < longest usual ≤ cap, each reminder length above its
   base and under its sane length, and a default schedule for each month
   0–36 that has no warning.
4. A changed number is changed here first, together with its reason. When
   a longest nap or the top of a night range changes, so does its reminder.

**The sum of a row.** In each anchor row, usual night + usual day + usual
window × (usual naps + 1) is 24 h, give or take 20 minutes. The difference
comes from rounding the window to 5 minutes and multiplying it by up to 8.
In the months between anchors the nap count changes in steps and the window
doesn't, so this sum isn't expected there. What is expected in every month
is a default day that fits.

**What the check doesn't cover.** It uses a simple day: windows that run
from 10% under the average to 10% over it, with equal naps. That stands in
for the real growth toward the evening. A steeper growth, or naps of
different lengths, needs the check run again with the real numbers. The
default days that come closest to a window limit are month 2 with 4 naps (1
minute under the cap), and month 6 with 4 naps and month 9 with 3 (3
minutes over the shortest). The check also moves the default bedtime by up
to an hour each way, in steps of 15 minutes. From 18 months, some of those
bedtimes fit only when day sleep moves inside its range. At months 34–36, a
bedtime an hour earlier than the default doesn't fit at all.

## The basis of each column

| Column | Basis | Sources |
|---|---|---|
| Total sleep | Consensus ranges | AASM, NSF, WHO |
| Day sleep, night (ranges) | Cohort; between cohort ages at months 2 and 4; at month 0 the night is month 1's and the day is a product choice | Iglowstein |
| Usual day, usual night | Product choice inside the ranges, so that the row adds up | Iglowstein |
| Windows: shortest, usual, longest usual | Practice to 24 months, with the exact value a product choice; at 36 months a product choice based on the row's sum | Cleveland Clinic, Sleep Foundation, Pampers |
| Cap | Product choice | Compared with the windows sources |
| Naps | Practice, compared with cohort data and a review; the exact band and usual count are product choices | Pampers, Sydney, Perth, Sleep Foundation; Iglowstein, Galland |
| Longest nap, short nap | Product choice, compared with practice | Pampers, Sydney, Perth |
| Late start | Product choice | Compared with Galland |
| Sane nap | Product choice | None |
| Sane night | Product choice | Compared with Iglowstein |
| Day reminder, night reminder | Product choice: the longest nap + 0:30, and the top of the night range + 0:30 | None for the 30 minutes; the lengths they are added to have their own rows above |
| Default wake and bedtime | Product choice, compared with cohort data from 6 months | Iglowstein |

### Total sleep

Hours per 24 h, naps included. At 3–4 years WHO says the total may include
a nap.

| Age | AASM 2016 | NSF 2015, recommended | WHO 2019 |
|---|---|---|---|
| 0–3 months | none | 14–17 | 14–17 |
| 4–11 months | 12–16 (4–12 months) | 12–15 | 12–16 |
| 1–2 years | 11–14 | 11–14 | 11–14 |
| 3 years | 10–13 (3–5 years) | 10–13 (3–5 years) | 10–13 (3–4 years) |

The table takes the widest of these: 12–16 at 4–11 months, where NSF is an
hour narrower. AASM counts month 12 in its 4–12 month band. This table uses
the 1–2 year band from month 12, as NSF and WHO do. NSF also gives wider
"may be appropriate" hours: 11–13 and 18–19 at 0–3 months, 10–11 and 16–18
at 4–11 months, 9–10 and 15–16 at 1–2 years, and 8–9 and 14 at 3–5 years.
So a total outside our range isn't a problem in itself. Galland's means
are lower than the cohort's: for example, 12.9 h at about 6 months, against
14.2 h in Iglowstein. The samples and methods differ.

### Day sleep and night

Iglowstein 2003 followed 493 children in Zurich, with data from 1974–1993.
It used parent interviews and counted preterm babies' age from term. Night
runs from bedtime to wake. Day sleep includes only children who napped.
Printed means, in hours:

| Age | Night | Day | Still napping |
|---|---|---|---|
| 3 months | 10.0 | — | — |
| 6 months | 11.0 | 3.4 | 100% |
| 9 months | 11.2 | 2.8 | 100% |
| 12 months | 11.7 | 2.4 | 100% |
| 18 months | 11.6 | 2.0 | 96% |
| 24 months | 11.5 | 1.8 | 87% |
| 36 months | 11.4 | 1.7 | 50% |

- **Ranges:** the 25th to 75th percentile, the middle half of children, not
  limits. The paper doesn't print these percentiles, so they are our
  estimates, rounded outward to 15 minutes. One upper end isn't: the night
  at 3 months reads about 11.0–11.1 h and is kept at 11:00.
  - **Read from the curves** (Figs 2 and 3): day sleep at 1, 3, 6, 9, 12,
    18, 24 and 36 months, and the night at 1, 3, 6, 9, 12 and 24 months.
  - **Night at 18 months:** between the 12- and 24-month readings. The
    printed mean ± 0.67 SD, which is the middle half of a normal
    distribution, gives 11.0–12.2 h and agrees with it.
  - **Night at 36 months:** the printed mean ± 0.67 SD, 10.9–11.9 h.
  - **Months 2 and 4:** on a line between the range ends of the cohort ages
    either side, rounded outward the same way.
- **Curve readings in hours, 25th–75th percentile:**

  | Age | Night | Day |
  |---|---|---|
  | 1 month | 7–10 (median 8) | 4.4–6.7 (median 5.5) |
  | 3 months | 9–11.0 or 11.1 (median 10) | 3.5–5.7 (median 4.6) |
  | 6 months | 10.25–11.7 | 2.4–4.4 |
  | 9 months | 10.6–11.9 | 1.9–3.6 |
  | 12 months | 11.05–12.35 | 1.65–3.1 |
  | 18 months | — | 1.55–2.55 |
  | 24 months | 10.95–12.15 | 1.45–2.15 |
  | 36 months | — | 1.4–1.95 |

- **Month 0:** the cohort has no visit before 1 month. The night range is
  copied from month 1, and the day range is our choice around the usual 7:00.
- **Month 1:** the usual day of 6:30 is inside the range but an hour above
  the median of 5.5 h. With windows this short, the row needs it to add up.
- **The abstract isn't used.** It gives a night of 11.0 h "at 1 month",
  but that is Table 1's 6-month value, and the 1-month median on the curve
  is about 8 h.
- **Where the usual night is shorter than the cohort mean:** by 12–27
  minutes from 6 to 24 months and by 9 at 36. The usual day is also a
  little shorter at 6, 9, 12, 24 and 36 months. The cohort's data are from
  decades ago, and its paper reports later bedtimes and less total sleep in
  its newer groups. All of these values are inside the ranges above. This
  is a product choice, not a finding.
- **Why month 6 has a usual night of 10:45.** The cohort mean is 11.0 h
  from bedtime to wake, and the middle half is about 10:15–11:45. A
  night that counts only sleep would be shorter, but a schedule needs the
  time from bedtime to wake. The usual window of 2:30 follows from three
  naps and 3:15 of day sleep, and it is inside all three practice ranges
  below for that age.

- **Why month 6 has window limits of 1:45 and 3:30.** They are wider than
  its default three-nap day needs (2:15–2:45 in the check). The shortest
  leaves room for a four-nap day, whose first window is 1:48. The cap
  leaves room for a bedtime an hour later, when the last of three naps'
  windows is about 3:02. It also sets month 7's cap of 3:50, and a two-nap
  day there needs 3:44. The shortest is under Cleveland's and Pampers' 2:00
  and over the Sleep Foundation's 1:30. The cap is compared with all three
  in "Wake windows" below.

### Wake windows

Practice means pages written for parents. They aren't studies, and they
don't agree. Pampers is a commercial page that also promotes its own sleep
app.

| Age | Cleveland Clinic | Sleep Foundation | Pampers, by month |
|---|---|---|---|
| 0 | 0:30–1:00 (birth–1 month) | 0:30–1:30 (0–1 month) | 0:10–1:15 |
| 1 | 1:00–2:00 (1–3 months) | 1:00–3:00 (1–4 months) | 0:45–1:45 |
| 2 | 1:00–2:00 | 1:00–3:00 | 0:45–1:15 |
| 3 | 1:15–2:30 (3–4 months) | 1:00–3:00 | 1:15–2:00 |
| 4 | 1:15–2:30 | 1:00–3:00 | 1:30–2:00 |
| 6 | 2:00–4:00 (5–7 months) | 1:30–4:30 (5–7 months) | 2:00–3:00 |
| 9 | 2:30–4:30 (7–10 months) | 1:30–6:00 (7–10 months) | 2:45–3:30 |
| 12 | 3:00–6:00 (10–12 months) | 3:00–7:30 (10–12 months) | 3:15–4:00 |
| 18 | — | — | 5:00–5:30 |
| 24 | — | — | 5:30–6:00 |
| 36 | — | — | — |

Where two of a page's bands meet, at months 1 and 3, the table uses the
later one.

- **Usual:** chosen so the row adds up, then compared with these pages. It
  is inside every range given for its month except in two places. At month
  0, 1:05 is 5 minutes over Cleveland's top. At month 2, 1:30 is 15
  minutes over Pampers' by-month range. Pampers' own summary on the same
  page gives 45 minutes to 2 hours at 2–3 months.
- **After 12 months** Pampers is the only windows source we have read. At
  14, 15 and 16 months it gives separate windows for one nap and for two:
  5:00–5:30 and 3:15–4:00 across those months.
- **Month 36** has no windows source. A night of 11:15 and a nap of 1:30
  leave 11:15 awake, or about 5:40 for each of the two windows.
- **Shortest and longest usual** are round values on either side of the
  usual one. They leave room for different nap counts and don't copy the
  edges of any page. Through month 17 the shortest has to allow a two-nap
  day, so at 12–18 months it is well under Pampers' one-nap figures. Month
  24's 4:30 is also below Pampers' 5:30.
- **The cap** is our choice. It is above the longest usual window and
  leaves room for the smallest nap count in the band. It is looser than
  some pages:
  - month 0: 1:30 is the Sleep Foundation's top and over the other two;
  - months 2, 3, 6 and 9: over Pampers, but not over the other two;
  - month 4: 2:45 is over Cleveland and Pampers, and inside the Sleep
    Foundation's range;
  - month 12: 6:00 is the top of Cleveland's range and over Pampers' 4:00.
    We chose it so that a one-nap day fits. Cleveland doesn't give a nap
    count for it;
  - months 18 and 24: 45 and 30 minutes over Pampers.

  A cap isn't a safe or unsafe time awake.

### Naps

- **0–3 months:** the sources disagree most here. Galland's review has a
  mean of 3.1 naps at 0–5 months. Sleep Foundation says newborns may take
  six or more. Pampers gives no count and speaks of short cycles. With
  windows of about an hour, three naps can't fill a newborn's day, so the
  counts here follow the windows. One possible reason for the gap is that
  parents don't report every short sleep as a nap, but the sources don't
  show this.
- **4–11 months:** Pampers gives 3–4 naps at 4–7 months and 2–3 at 8–12.
  Galland's mean is 2.2 at 6–11 months. At 9 months about 61% of the
  Iglowstein cohort took two or more naps (our reading of Fig 4's bars).
- **Month 7 has 2–3 naps,** not Pampers' 3–4. With four naps, the check's
  first window is 1:50, under the shortest of 1:55. Two naps fit, and
  Galland's mean of 2.2 covers this age. The usual count is three.
- **Months 10–11 have two naps,** not Pampers' 2–3. With three naps, the
  check's first window would be about 2:20, under the shortest of 2:25 and
  2:35.
- **12–17 months, 1–2 naps:** Sydney says two naps become one between 12
  and 18 months. Sleep Foundation says most children take two or fewer.
  Pampers' nap page doesn't agree with itself: one line says a 1-year-old
  has "likely" moved to a single nap, and another that most toddlers start
  dropping from two naps to one sometime after their first birthday. In the
  cohort only about 36% took two or more at 12 months (read from the bars),
  so one nap was more common. We still build month 12 on two naps. That is
  a product choice, so that the usual count changes inside Sydney's 12–18
  months. It changes to one at 15 months, where the one-nap day's average
  window is closer to the interpolated usual one. The band allows one nap
  from month 12.
- **18–36 months, 1 nap:** about 5% of the cohort took two or more at 18
  months (read from the bars). Perth says usually one nap at 18–24 months.
  Pampers says two shorter naps can still happen at 2 years; this band
  leaves that out. For children who have stopped napping, see "How to read
  it".

### Product choices and their reasons

- **Longest nap:** above this length, the app asks the parent to confirm the
  wake. Practice pages describe naps of 30 minutes to 2 hours (Pampers),
  1–2 hours at 18–24 months (Perth), and 1–2.5 hours at one and two years
  (Sydney). Pampers suggests limiting a single nap to 2–3 hours, but we
  don't use that as advice. The threshold is at or above the top of the
  nap lengths these pages describe, so a nap they call typical isn't
  questioned for being too long. Under 3 months it is 3:00, to ask less
  often where the evidence is weakest. From 12 to 24 months it is 3:00,
  because one nap can hold the whole day's sleep.
- **Short nap:** through month 3 it is 30 minutes, the low end of Pampers'
  range. After that it rises to 40 and then 45 minutes as planned naps get
  longer. It has to stay under the shortest planned nap, or a nap that went
  to plan would count as short. The check tests this for equal naps only.
- **Late start:** Galland's review gives an average of 19 minutes to fall
  asleep from 0 to 2 years (0–43). It isn't a figure for naps alone; we
  apply it to them. The threshold starts at 20 minutes, so average settling
  doesn't trigger the question, and rises to 30 minutes as windows get
  longer.
- **Sane nap:** 5:00 under 4 months and 4:00 from 4 months, at least an
  hour above the longest nap. A nap this long can mean the timer was left
  running or the sleep was really the night. That is our assumption, not a
  figure from a source.
- **Sane night, 14:00:** this equals the longest night a schedule can have,
  so the app doesn't question a night only for being as long as planned.
  From 6 to 36 months the cohort's printed 98th percentile is at most 13.6 h
  (at 12 months). At 1 month the curve reads about 13.3 h, and at 3 months
  about 13.1 h.
- **Day and night reminders:** the longest nap + 0:30, and the top of the
  night range + 0:30. The reminder is there for a timer left running. The
  30 minutes keep it from coming during a sleep inside those lengths. The
  sane lengths would be too late for it: 4–5 hours by day and 14 hours at
  night. The 30 minutes are our choice, not a figure from a source.
- **Default wake and bedtime:** in the 1986–1993 group, mean bedtime and wake
  were 20:16 and 7:13 at 6 months, 19:46 and 7:19 at 1 year, and 20:07
  and 7:35 at 3 years. The default bedtimes are within 10 minutes of these.
  The default wakes are 13–20 minutes earlier, so that the times match the
  usual night. We have no cohort clock times under 6 months. There the
  bedtime follows from the wake at 7:00 and the usual night. Late bedtimes
  for newborns come from that calculation. They aren't a recommendation.

## Sources

Figures come from the pages and papers below, not from search results.
Curve and bar readings are labelled as ours.

- **AASM 2016.** J Clin Sleep Med 2016;12(6):785–786.
  <https://pmc.ncbi.nlm.nih.gov/articles/PMC4877308/>
- **NSF 2015.** Hirshkowitz et al., Sleep Health 2015;1(1):40–43,
  doi 10.1016/j.sleh.2014.12.010. Table 2 was read in a hosted copy of
  the paper:
  <https://www.nursesinaidscare.org/files/VAT%20pages/prevention-hiskwokwitz.pdf>
- **WHO 2019.** The figures were read on WHO's own news page about its
  guideline. We couldn't open the guideline document itself:
  <https://www.who.int/news/item/24-04-2019-to-grow-up-healthy-children-need-to-sit-less-and-play-more>
- **Iglowstein 2003.** Pediatrics 2003;111:302–307,
  doi 10.1542/peds.111.2.302. Read in a copy hosted on
  nationaljewish.org: Table 1, Table 2, the text, and Figs 2–4 (our
  readings).
- **Galland 2012.** Sleep Med Rev 2012;16:213–222, a systematic review of
  studies based on parents' reports:
  <https://www.nationaljewish.org/NJH/media/pdf/Meltzer%20References/Galland-(2012)-Normal-sleep-patterns-in-infants-and-children.pdf>
- **Cleveland Clinic**, 2024-04-25:
  <https://health.clevelandclinic.org/wake-windows-by-age>
- **Sleep Foundation**, updated 2026-10-13:
  <https://www.sleepfoundation.org/baby-sleep/newborn-wake-windows>
- **Pampers**, windows, updated 2026-02-06:
  <https://www.pampers.com/en-us/baby/sleep/article/why-wake-windows-are-more-important-than-the-clock>;
  naps, updated 2026-02-25:
  <https://www.pampers.com/en-us/baby/sleep/article/nap-schedules>
- **Sydney Children's Hospitals Network**, toddlers 1–3 years:
  <https://www.schn.health.nsw.gov.au/kids-health-hub/healthy-sleep-children/sleep-recommendations-age/sleep-recommendations-toddlers-1-3>
- **Perth Children's Hospital**, sleep guide 18–24 months:
  <https://www.pch.health.wa.gov.au/~/media/Files/Hospitals/PCH/General-documents/Patients-and-Families/Health-facts/Sleep-guide-18-24-months.pdf>

None of these sources endorses this table.
