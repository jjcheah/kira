# Stats tab: design (short)

**Why:** the owner wants to see "how much I spend each month, and on what". History shows one
month at a time; nothing shows months side by side.

**Approaches considered**
- **A. A bar per month, tap one for its breakdown (chosen by the owner).** Readable on a phone;
  "vs average" per type shows what is creeping up. One month's breakdown at a time.
- B. Stacked bars per month, split by type colour. Shows "on what" across months at once, but
  11 type colours are hard to tell apart on a small screen.
- C. Table of types by months. Exact, but dense on a phone and needs sideways scrolling.

**Design (A)**
- New bottom tab **Stats** between History and Settings.
- Money out only. Money in stays in History.
- "Spent per month": one row per month, oldest at the top, newest (this month) at the bottom.
  Each row: month, a bar scaled to the largest month shown, the total.
- Shows the last 6 months, but never months before the first spending record.
  "Show earlier months" adds 6 more while older records exist.
- Months inside that range with no spending show RM 0.00.
- Tapping a month selects it (this month is selected at first) and shows its spending by type,
  largest first, each with "▲ RM x vs avg" / "▼ RM x vs avg" / "same as avg".
- No chart library: bars are plain widgets, like History's.
- No records yet: "Nothing spent yet" message.

**Builder's calls (mine, correctable)**
- The average leaves out this month, because a month in progress would drag it down.
  It covers the complete months shown. With no complete month yet, no average or "vs avg" is shown.
- A type's average counts months where it was zero.
- This month's row is labelled "so far".
- This month's types show their usual amount ("avg RM 446.00 a month") instead of ▲/▼: half a month
  against whole months always looks lower. Past months show ▲/▼.
- The "Tap a month" hint shows only when there is more than one month.
- Bars are hidden from screen readers; each month row reads its name and total.

**Non-goals:** money-in charts, budgets, custom date ranges, exporting charts.
