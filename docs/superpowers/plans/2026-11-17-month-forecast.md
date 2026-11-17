# Month Forecast Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Predict what will be left (or short) at the end of this month, against money in, and show what's coming: repeating payments with dates and an everyday pace per type.

**Architecture:** A pure function `forecast(all, today)` in `lib/state/forecast.dart` (no database change) built on repeating-group detection. The Record header shows one line from it; the Stats tab shows the detail for the current month: a likely total, per-type notes, a dashed extension on the month bar, a Coming up list and a By-month-end block.

**Tech Stack:** Flutter/Dart, flutter_test, sqflite_common_ffi for screen tests (`test/helpers.dart`).

**Spec:** `docs/superpowers/specs/2026-11-17-month-forecast-design.md`

## Global Constraints

- Everything is worked out on the phone; no AI calls, no database changes.
- Learning period: fewer than **14 days** from the first record (any direction) to today → no forecast number anywhere.
- Repeating: a group appears in at least **2 of the last 3 complete months**, days of the month at most **4** apart; amount = **median** of monthly sums; day = median day, rounded, clamped to the month's length.
- Group key: money in with category `salary` → one group; otherwise direction + item lower-cased and trimmed.
- Pace window: last **56 days ending yesterday**, starting no earlier than the first record. Non-repeating records over **RM 300** are left out of the pace.
- Days left = days in the month after today.
- Totals (Record line, "Likely", By block) round to the nearest **RM 10** and say "about" or "~"; Coming up amounts round to whole ringgit; spent-so-far stays exact.
- Never compare with zero money in: if no money in was ever recorded, show predicted spending only.
- Design rules: category colours only in Stats; must not overflow at 2× text on a 360 dp wide phone.
- Copy (exact):
  - Record: `By 30 Nov: about RM 450 left` / `By 30 Nov: about RM 200 short` (short part in coral) / `By 30 Nov: likely to spend about RM 3,150`
  - Stats: `Likely about RM 3,150 by the 30th`
  - Stats learning: `Kira is still learning your spending. A forecast appears from 29 Nov.`
  - Type note: `Likely about RM 640 by the 30th`
  - Sections: `Coming up`, `By 30 Nov`; row labels `Every day`, `every month`, `not seen yet`, `In`, `Out`, `Left`, `Short`

## Review Focus

- **Today is the last day of the month:** days left is 0; forecast = so far + repeating still to come. (Task 2 test.)
- **A repeating day past the month's end** (31st in a 30-day month, February): clamped to the last day. (Task 1 test.)
- **A record dated tomorrow** (the date picker allows it): counts in this month's so-far and as "seen" for its group. (Task 2 test.)
- **Large text (2×) on a 360 dp phone:** the Record line wraps, and Coming up rows don't overflow. (Task 4 and Task 5 tests.)
- **Names differing only in case or spaces** ("Netflix " / "netflix"): one group. (Task 1 test.)

Known limitation, not handled: a payment that moves across a month boundary (paid on the 31st one month, the 1st the next) isn't seen as repeating.

---

### Task 1: Forecast helpers and repeating groups

**Files:**
- Modify: `lib/util.dart` (add helpers)
- Create: `lib/state/forecast.dart`
- Test: `test/forecast_test.dart`
- Also commit: `docs/superpowers/specs/2026-11-17-month-forecast-design.md`, this plan

**Interfaces:**
- Produces (`lib/util.dart`):
  - `String aboutMoney(double v)`: `v.abs()` rounded to nearest 10, no cents: `aboutMoney(3643.2) == 'RM 3,640'`
  - `String roughMoney(double v)`: `v.abs()` rounded to whole RM: `roughMoney(28.4) == 'RM 28'`
  - `String ordinalDay(int d)`: `'1st' '2nd' '3rd' '4th' '11th' '12th' '13th' '21st' '22nd' '23rd' '28th' '30th' '31st'`
- Produces (`lib/state/forecast.dart`):
  - `class ExpectedItem { final String name; final String category; final Direction direction; final double amount; final int day; }` (const constructor, all required named)
  - `String groupKey(Expense e)`
  - `Map<String, ExpectedItem> repeatingGroups(List<Expense> all, String month)`: keyed by `groupKey`; `month` is `YYYY-MM`; looks at the 3 complete months before `month`; `day` clamped to `month`'s length; `name`/`category` from the group's most recent record.

- [ ] **Step 1: Write the failing tests** in `test/forecast_test.dart`, with a helper like `spending_stats_test.dart`'s `spent()` that also takes `item`:
  - `'helpers round and name days'`: the `aboutMoney`, `roughMoney`, `ordinalDay` values above; `aboutMoney(-204) == 'RM 200'`.
  - `'a payment in 2 of the last 3 months near the same day repeats'`: Great Eastern 210 on 2026-09-25 and 2026-10-24, month `2026-11` → one group, `amount == 210`, `day == 25` (median 24.5 rounds up), `category == 'insurance'`, `direction == Direction.moneyOut`.
  - `'one month, far-apart days, or too old is not repeating'`: only 2026-10-24 → empty; 2026-09-05 + 2026-10-25 → empty; 2026-07-25 + 2026-10-25 → empty; 2026-08-25 + 2026-10-25 → one group.
  - `'names differing in case and spaces are one group, named by the latest'`: 'Netflix ' 2026-09-10, 'netflix' 2026-10-11 → one group named `'netflix'`.
  - `'salary is one group whatever its name'`: money in 'Gaji Sept' (salary) 4600 on 2026-09-28, 'salary oct' 4600 on 2026-10-28 → one group, `direction == Direction.moneyIn`, `day == 28`, `amount == 4600`.
  - `'two payments in one month count as that month's sum'`: 'Mama' family 300 on 2026-09-01 and 2026-09-03, 500 on 2026-10-02 → `amount == 550` (median of 600, 500).
  - `'a day past the month's end is clamped'`: bill on 2026-12-31 and 2027-01-31, month `2027-02` → `day == 28`.

- [ ] **Step 2: Run to see them fail**
  Run: `flutter test test/forecast_test.dart`
  Expected: compile errors (`aboutMoney`, `repeatingGroups` not defined).

- [ ] **Step 3: Implement** the helpers in `lib/util.dart` and `groupKey`, `ExpectedItem`, `repeatingGroups` in `lib/state/forecast.dart`. Per group, per complete month: sum of amounts, and the earliest day. Repeating when ≥2 months present and max day − min day ≤ 4.

- [ ] **Step 4: Run to see them pass**
  Run: `flutter test test/forecast_test.dart`
  Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/util.dart lib/state/forecast.dart test/forecast_test.dart docs/superpowers/specs/2026-11-17-month-forecast-design.md docs/superpowers/plans/2026-11-17-month-forecast.md
  git commit -m "Forecast: find repeating payments and salary"
  ```

### Task 2: The month forecast

**Files:**
- Modify: `lib/state/forecast.dart`
- Test: `test/forecast_test.dart`

**Interfaces:**
- Consumes: `groupKey`, `repeatingGroups`, `ExpectedItem` (Task 1); `monthKey`, `isoDay`, `parseIso` (`lib/util.dart`).
- Produces:
  ```dart
  class Forecast {
    final bool learning;
    final String? learningUntil;   // ISO date the forecast first appears; null if not learning or no records
    final String month;            // YYYY-MM
    final int lastDay;             // days in the month
    final int daysLeft;            // days after today
    final bool hasMoneyIn;         // any money in ever recorded
    final double inSoFar, outSoFar;           // all records dated in this month
    final Map<String, double> outSoFarByType;
    final List<ExpectedItem> toCome;          // repeating groups with no record this month; by day, then name
    final Map<String, double> dailyPace;      // spending type -> RM per day, only > 0, largest first
    double get expectedIn;   // inSoFar + toCome money in
    double get expectedOut;  // outSoFar + toCome money out + sum(dailyPace) * daysLeft
    double get left;         // expectedIn - expectedOut
    double likelyFor(String type); // outSoFarByType[type] + pace * daysLeft + toCome money out of that type
  }
  Forecast forecast(List<Expense> all, DateTime today);
  ```
  While learning, every amount is 0 and lists are empty.

- [ ] **Step 1: Write the failing tests**, all with `today = DateTime(2026, 11, 20)` unless stated:
  - `'learning until 14 days of records'`: first record 2026-11-10 → `learning`, `learningUntil == '2026-11-24'`; first record 2026-11-06 → not learning. No records → `learning`, `learningUntil == null`.
  - `'adds up so far, still to come and the everyday pace'`: records: insurance 'Great Eastern' 210 on 2026-09-25 and 2026-10-24; salary 'Gaji' 4600 in on 2026-09-28 and 2026-10-28; food 'lunch' 280 on 2026-10-01 and 280 on 2026-11-05; shopping 'laptop' 350 on 2026-11-02; food 'teh' 20 on 2026-11-20. Expect: `daysLeft == 10`, `lastDay == 30`, `outSoFar == 650`, `inSoFar == 0`, `dailyPace == {'food': 10.0}` (560 over the 56 days 2026-09-25..2026-11-19; laptop over RM 300 and insurance repeating are left out; today's teh is outside the window), `toCome` = [Great Eastern day 25 210 out, Gaji day 28 4600 in], `expectedOut == 960`, `expectedIn == 4600`, `left == 3640`, `likelyFor('food') == 400`, `likelyFor('insurance') == 210`, `likelyFor('shopping') == 350`, `hasMoneyIn`.
  - `'a repeating payment already made this month is not still to come'`: the same, plus Great Eastern 210 on 2026-11-21 (tomorrow) → `toCome` has only Gaji, `outSoFar == 860`.
  - `'the last day of the month has no days left'`: same records as the sum test, today 2026-11-30 → `daysLeft == 0`, `expectedOut == 650 + 210`.
  - `'a short window starts at the first record'`: food 140 on 2026-11-01 (first record), today 2026-11-20 → window 2026-11-01..2026-11-19 is 19 days, `dailyPace['food']` closeTo `140 / 19`.
  - `'no money in ever'`: only spending → `hasMoneyIn == false`.

- [ ] **Step 2: Run to see them fail**
  Run: `flutter test test/forecast_test.dart`
  Expected: compile errors (`forecast` not defined).

- [ ] **Step 3: Implement** `Forecast` and `forecast()` in `lib/state/forecast.dart`. Days between dates via `DateTime.utc` differences (avoid daylight-saving surprises).

- [ ] **Step 4: Run to see them pass**
  Run: `flutter test test/forecast_test.dart`
  Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/state/forecast.dart test/forecast_test.dart
  git commit -m "Forecast: what will be left at the end of the month"
  ```

### Task 3: Stats: likely total, learning note, type notes, bar extension

**Files:**
- Modify: `lib/state/spending_stats.dart` (`typeNote`)
- Modify: `lib/ui/stats_screen.dart`
- Test: `test/spending_stats_test.dart`, `test/screens_test.dart`

**Interfaces:**
- Consumes: `forecast`, `Forecast` (Task 2); `aboutMoney`, `ordinalDay` (Task 1).
- Produces: `typeNote(double amount, double? typeAverage, {required bool current, double? likely, int? lastDay})`. With `likely == null` it behaves exactly as today.

- [ ] **Step 1: Write the failing tests**
  - In `test/spending_stats_test.dart`, `'this month says what a type is likely to reach'`:
    ```dart
    expect(typeNote(300, 600, current: true, likely: 640, lastDay: 30), (text: 'Likely about RM 640 by the 30th', more: true));
    expect(typeNote(300, 600, current: true, likely: 590, lastDay: 30), (text: 'Likely about RM 590 by the 30th', more: false));
    expect(typeNote(700, 600, current: true, likely: 900, lastDay: 30), (text: 'Already RM 100.00 over a usual month', more: true));
    expect(typeNote(12.5, null, current: true, likely: 40, lastDay: 31), (text: 'Likely about RM 40 by the 31st', more: false));
    expect(typeNote(12.5, 0, current: true, likely: 40, lastDay: 30), (text: 'Likely about RM 40 by the 30th', more: false));
    ```
  - In `test/screens_test.dart`, `'stats: this month is forecast once there are two weeks of records'`: seed food 'lunch' 200 on the 10th of last month and food 12.50 today; open Stats → `find.byKey(ValueKey('stats-likely'))` shows text starting `'Likely about RM '` and ending `'by the ${ordinalDay(lastDayOfThisMonth)}'`; the Food & drinks note starts with `'Likely about RM '`; with semantics on, the current month bar's label contains `'likely about RM '`.
  - `'stats: still learning shows a note and no forecast'`: seed only food 12.50 today → `stats-learning` shows `'Kira is still learning your spending. A forecast appears from ${DateFormat('d MMM').format(today + 14 days)}.'`; `stats-likely` findsNothing.

- [ ] **Step 2: Run to see them fail**
  Run: `flutter test test/spending_stats_test.dart test/screens_test.dart`
  Expected: the new tests fail; the others pass.

- [ ] **Step 3: Implement**
  - `typeNote`: when `current` and `likely != null`, "Already … over" still wins; otherwise `Likely about ${aboutMoney(likely)} by the ${ordinalDay(lastDay)}`, `more` when `typeAverage > 0.005` and `likely > typeAverage + 0.005`.
  - `StatsScreen`: compute `forecast(s.expenses, DateTime.now())` once per build. For the current month only: below the total, the `stats-likely` line (muted, 13) when not learning, or the `stats-learning` note when learning and `learningUntil != null`; pass `likely: f.likelyFor(type)` and `lastDay` to each type row's note.
  - `_MonthBars`: take `double? likely` for the current month. `top` includes it. When `likely > amount`, draw a dashed rounded outline (a `CustomPainter` next to `_Dashes`, in `k.muted`) from the bar's top up to the likely height, same width. Semantics label for the current month adds `, likely about RM X by the 30th`.

- [ ] **Step 4: Run to see them pass**
  Run: `flutter test`
  Expected: all pass, including the existing stats tests.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/state/spending_stats.dart lib/ui/stats_screen.dart test/spending_stats_test.dart test/screens_test.dart
  git commit -m "Stats: what this month is likely to reach, overall and per type"
  ```

### Task 4: Stats: Coming up and By month end

**Files:**
- Modify: `lib/ui/stats_screen.dart` (new private widgets `_ComingUp`, `_ByMonthEnd`)
- Test: `test/screens_test.dart`

**Interfaces:**
- Consumes: `Forecast` (Task 2); `aboutMoney`, `roughMoney` (Task 1); `categoryOf`.

- [ ] **Step 1: Write the failing tests**
  - `'stats: coming up lists repeating payments, salary and the daily pace'`: seed for the two months before this one, each on the 28th: insurance 'Great Eastern' 210 (out) and salary 'Gaji' 4600 (in); food 'lunch' 200 on the 10th of last month; food 12.50 today. Open Stats, scroll to `coming-up`. Within `ValueKey('coming-up')`: `'Coming up'`, `'Great Eastern'`, `'~RM 210'`, `'+ ~RM 4,600'`, `'Every day'`, `'Food & drinks'`. Within `ValueKey('forecast-by')`: `'By ${lastDay} ${MMM}'`, `'In'`, `'Out'`, `'Left'`.
  - `'stats: coming up fits with large text'`: same seed, 360 dp wide, text scale 2.0, scroll to the end → `tester.takeException()` isNull.
  - `'stats: with no money in, only spending is forecast'`: seed food 200 on the 10th of last month → `forecast-by` has `'Out'`, no `'In'`, `'Left'` or `'Short'`.

- [ ] **Step 2: Run to see them fail**
  Run: `flutter test test/screens_test.dart`
  Expected: the three new tests fail.

- [ ] **Step 3: Implement** below the type rows, current month, not learning:
  - `_ComingUp` (key `coming-up`): heading `Coming up`. One row per `toCome` item: left `d MMM` of its day; middle its name with a small muted line `every month`, or `not seen yet` when its day is before today; right `~${roughMoney}` in ink for money out, `+ ~${roughMoney}` in `k.moneyIn` for money in. Then one row per `dailyPace` entry of at least RM 1: left `Every day`, middle the type's label, right `~${roughMoney(pace)}`. Hidden when both are empty. The middle column is `Expanded` so long names wrap.
  - `_ByMonthEnd` (key `forecast-by`): heading `By ${lastDay} ${MMM}`. Rows `In ~aboutMoney(expectedIn)` (only when `hasMoneyIn`), `Out ~aboutMoney(expectedOut)`, then `Left about …` or `Short about …` (short in `k.cili`), only when `hasMoneyIn`.

- [ ] **Step 4: Run to see them pass**
  Run: `flutter test`
  Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/ui/stats_screen.dart test/screens_test.dart
  git commit -m "Stats: what's coming up this month, and where it ends"
  ```

### Task 5: Record line that opens Stats

**Files:**
- Modify: `lib/ui/record_header.dart`, `lib/ui/home_screen.dart`, `lib/main.dart`
- Test: `test/screens_test.dart`

**Interfaces:**
- Consumes: `forecast` (Task 2); `aboutMoney` (Task 1).
- Produces: `RecordHeader({VoidCallback? onOpenHistory, VoidCallback? onOpenForecast})`, `HomeScreen({VoidCallback? onOpenHistory, VoidCallback? onOpenForecast})`.

- [ ] **Step 1: Write the failing tests**
  - `'header: the month-end forecast line opens Stats on this month'`: seed food 30 on the 5th of last month and salary 5000 (in) today → `find.byKey(ValueKey('forecast-line'))` shows text starting `'By ${lastDay} ${MMM}: about RM '` and ending `' left'`. In Stats, select last month first, go back to Record, tap the line → `NavigationBar.selectedIndex == 2` and `stats-likely` is shown (this month selected again).
  - `'header: a short month is shown in coral, and wraps with large text'`: 360 dp wide, text scale 2.0; seed food 30 on the 5th of last month, salary 10 (in) today, shopping 500 today → line ends `' short'`, the short span's colour is `KiraColors.light.coral`, `takeException()` isNull.
  - `'header: no forecast line while learning'`: seed food 12.50 today → `forecast-line` findsNothing.
  - `'header: with no money in, the line says what will be spent'`: seed food 30 on the 5th of last month → text contains `': likely to spend about RM '`.

- [ ] **Step 2: Run to see them fail**
  Run: `flutter test test/screens_test.dart`
  Expected: the four new tests fail.

- [ ] **Step 3: Implement**
  - `RecordHeader`: a row keyed `forecast-line` between the bars section and `spent-today`, in the same row style (top rule, padding, chevron), hidden while learning. `Text.rich`: `'By ${lastDay} ${MMM}: '` plus `'about ${aboutMoney(left)} left'`, `'about ${aboutMoney(left)} short'` (coral) or `'likely to spend about ${aboutMoney(expectedOut)}'` when `!hasMoneyIn`. `Expanded` so it wraps; no FittedBox. Tap calls `onOpenForecast`.
  - `HomeScreen`: pass `onOpenForecast` through.
  - `main.dart`: `_statsKey` counter; `onOpenForecast: () => setState(() { _tab = 2; _statsKey++; })`; `StatsScreen(key: ValueKey(_statsKey))` so it opens on this month.

- [ ] **Step 4: Run to see them pass**
  Run: `flutter test`
  Expected: all pass.

- [ ] **Step 5: Commit**
  ```bash
  git add lib/ui/record_header.dart lib/ui/home_screen.dart lib/main.dart test/screens_test.dart
  git commit -m "Record: where this month will end, tap for the details"
  ```

### Task 6: Check it all

- [ ] **Step 1:** Run `flutter analyze`. Expected: `No issues found!`
- [ ] **Step 2:** Run `flutter test`. Expected: all pass (111 before this work, plus the new ones).
- [ ] **Step 3:** Run on the Medium_Phone emulator (see memory note on emulator testing). Add records for two past months (a bill and salary on the same day each month, a few meals) and check, in light and dark: the Record line, tapping it, the dashed bar extension, the type notes, Coming up and By 30 Nov. Take a screenshot of each for the owner.
