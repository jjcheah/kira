# Month forecast: design

## Why

Partway through the month, the owner wants to know whether they are heading for trouble, so they can
spend less while there is still time. "Trouble" means ending the month with less money in than money
out. Today Kira only shows what has already happened ("Left in November", Stats "so far" and the usual
amount per type); nothing looks ahead.

The owner also wants to see *what* they will probably spend on and how much, not just one total.

## Goals

- One forecast for this month: **what will be left (or short) on the last day**, against money in.
- Name what is coming: repeating payments with a date and amount ("Insurance ~RM 210, around 25 Nov"),
  and the everyday pace per type ("Food & drinks ~RM 28 a day").
- Seen where spending is recorded (Record tab), explained where the numbers already are (Stats tab).

## Non-goals

- Next month, or several months ahead.
- Budgets or a spending limit the owner sets (option C, not chosen).
- Alerts or notifications about the forecast.
- A day-by-day calendar screen (option 3, not chosen).
- Sending spending to an AI. All forecasting is done on the phone with simple rules.

## Anti-goals (a failure even if it works)

- **A confident number from too little data.** Records only start around 15 Nov 2026. A forecast from a
  few days of records is noise and must not be shown as a number.
- **A false "short" because salary hasn't arrived yet.** If salary lands on the 28th, money in "so far"
  is small for most of the month; comparing against it would scare the owner every month.
- **A forecast that can't be explained.** Every part of the number must be visible in the Coming up
  list, so the owner can see why it says what it says.

## Approaches

1. **A line on Record, details in Stats (chosen by the owner).** The warning sits where spending is
   recorded every day; the detail goes on the screen that already shows this month by type. No new
   screen.
2. Everything in Stats. Cleaner Record tab, but the owner has to go and look, and the point is to
   notice in time.
3. A new "Ahead" screen with a day-by-day calendar. Room for detail, but a fourth place to check, and it
   repeats much of Stats.

Compared against: **money in (chosen by the owner)**, over "your usual month" (says nothing about
whether you can afford it) and "a limit you set" (a new setting to keep up to date).

## How the forecast is worked out

A pure function, in a new file `lib/state/forecast.dart`, from all records and today's date. No
database changes.

```
left at month end = money in so far + expected money in still to come
                  − spent so far − repeating payments still to come
                  − everyday pace × days left after today
```

### Repeating payments and repeating money in

- Records are grouped by name (item, lower-cased and trimmed). For money in, all **Salary** records
  form one group whatever their name, because salary notes vary ("gaji nov", "salary").
- A group is **repeating** when it appears in at least **2 of the last 3 complete months**, with days
  of the month within ±4 days of each other.
- Its expected amount is the **median** of those months' amounts (one per month, summed if it
  appeared twice in a month). Its expected day is the median day of the month, clamped to the month's length.
- It is **still to come** if no record of that group exists yet this month. It stays expected until
  the month ends, even if its day has passed (shown as "expected around 25 Nov, not seen yet").
- Applies to money out (bills, insurance, subscriptions, a monthly transfer to family) and money in
  (salary, regular side income) alike.

### Everyday pace

- Per spending type: the total of that type's records that are **not** in a repeating group, over
  the **last 56 days ending yesterday** (or from the first record, if that's more recent), divided by
  the number of days in that window.
- **Big one-offs** are left out of the pace: a single non-repeating record over **RM 300**. They count
  in "spent so far" when they're in this month, but aren't expected again.
- Days left = days in the month after today. Today counts only what's already recorded.

### When there is too little data

- **Still learning:** fewer than **14 days** from the first record to today. No forecast number
  anywhere. Stats shows "Kira is still learning your spending. A forecast appears from 29 Nov."
  (the date the 14 days are reached). The Record line is hidden.
- Repeating items need 2 months, so for roughly the first two months the forecast is pace-only. That's
  fine: the Coming up list simply has no dated items yet.
- **No money in ever recorded:** don't compare with zero. Show the predicted spending only
  ("Likely to spend about RM 3,150 by 30 Nov") instead of left/short.

### Rounding

Forecast figures are estimates: round to the nearest RM 10 and say "about". Exact figures (spent so
far) keep cents.

## What the owner sees

### Record tab

A new row under the In/Out bars, above "Spent today", same style as "Spent today":

```
By 30 Nov: about RM 450 left        ›
By 30 Nov: about RM 200 short       ›     ← "short" amount in coral, like "Over budget"
```

Tapping it opens the Stats tab with this month selected. Hidden while still learning. Shown whether
the forecast is good or bad: knowing you're fine is also useful.

### Stats tab, this month only (past months unchanged)

- **Month bar:** this month's bar gets a dashed outline extending from what's spent up to the
  predicted spending total. The bar scale takes the predicted total into account.
- **Under "November so far RM 1,850.00":** "Likely about RM 3,150 by the 30th".
- **Each type's note:** "Likely about RM 640 by the 30th" instead of "Usually RM 600 a month". In
  cili when it's above the type's usual amount, as today's "Already … over" is.
  The "Already RM x over a usual month" note still wins when it applies.
- **Coming up** (new section below the types):

```
Coming up
  25 Nov   Great Eastern              ~RM 210    every month
  28 Nov   Salary                    +~RM 4,600   every month     ← money in, in mint
  Every day  Food & drinks            ~RM 28
  Every day  Transport                ~RM 15

By 30 Nov
  In     ~RM 4,600
  Out    ~RM 4,800
  Short  about RM 200
```

  Dated items first, by date; then everyday pace per type, largest first; types with pace under
  RM 1 a day are left out. The By 30 Nov block repeats the Record line's figures in full.

Stats has been "money out only". Expected money in appears only in Coming up and the By 30 Nov
block, because the forecast is measured against it; there are still no money-in charts.

## Constraints

- Flutter/Android, existing design rules: bars mean money, category colours only in Stats, no "·"
  meta strings, no "RM" in History (Stats and Record keep RM).
- Must hold up at 2× font size (earlier screens overflowed there).
- Pure Dart logic so it can be unit tested like `spending_stats.dart`; screen tests via
  `test/helpers.dart`.

## Builder's calls (mine, correctable)

- Grouping by item name. Merchant names from notifications are already cleaned (status words removed).
  Typed notes with varying names won't be seen as repeating, except salary.
- 2 of the last 3 complete months, ±4 days, median amount.
- 56-day pace window, 14-day learning period, RM 300 one-off cut-off.
- Repeating items not seen yet stay expected until month end.
- Round forecasts to RM 10.
- The Record row is shown in both good and bad cases.
- Money in has no everyday pace. Only repeating money in is expected, so one-off refunds or gifts are
  never predicted.
- A type's "Likely by the 30th" = spent so far in that type + its pace × days left + its repeating
  payments still to come.
- Type rows still list only types with spending this month. A type that has a pace but nothing spent
  yet shows up only in Coming up.

## Left to the builder

- Exact widget structure, the dashed-outline drawing, and semantics labels (screen readers should
  read e.g. "November, spent RM 1,850, likely RM 3,150 by the 30th").
- Test cases, including: salary on the 28th not yet in, a bill late past its day, a big one-off
  purchase, fewer than 14 days, no money in ever, month with 28/29/30/31 days.
