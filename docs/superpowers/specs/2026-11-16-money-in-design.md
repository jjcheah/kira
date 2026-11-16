# Money in: salary, side income and "left this month"

Status: draft for approval, 2026-11-16

## Why

Kira tracks only spending. The owner also wants to record their own salary
and side income, so the app can answer one question at a glance: **how much
came in, how much went out, and how much is left this month.** This is a
personal money tracker, not business accounting.

## Goals

- Record money coming in, both typed ("gaji 4500") and captured from bank
  and e-wallet notifications. Today Kira recognises incoming payments and
  throws them away.
- Show **In / Out / Left** for the month on the Record screen.
- Show money in alongside spending in the history list and the CSV export.
- Add three spending types that are common in Malaysia: Family, Education,
  Insurance / takaful.

## Non-goals

- Account balances, budgets, savings goals, invoices, tax reports.
- Custom, user-defined types (the fixed lists keep automatic guessing working).
- The Statistics tab. It is the next project (see the end of this document).
- The new app icon. It waits until this work settles what Kira is.

## Anti-goals (would count as failure even if it works)

- Quick entry gets slower or needs an extra tap for the common case (spending).
- Money in is ever counted as spending, or the reverse, without the person
  being able to see and fix it before it is saved.
- Existing saved expenses or pending items are lost or changed by the upgrade.

## Decisions

### All money in is recorded, not only earnings

A friend paying back their share, a refund and a salary all arrive as
"received RM...". For "left this month" the kind doesn't matter: RM80 dinner
out, RM40 back from a friend, net RM40. So every incoming payment is recorded
and given a type. Filtering to Salary + Side income gives earnings alone.

### Types

| Money out | key | Money in | key |
|---|---|---|---|
| Food & drinks | `food` | Salary (gaji, bonus) | `salary` |
| Transport | `transport` | Side income (freelance, driving, selling) | `side` |
| Groceries | `groceries` | Refund / cashback | `refund` |
| Shopping | `shopping` | From others (friends, family) | `from_others` |
| Bills | `bills` | Other | `other_in` |
| Fun & leisure | `fun` | | |
| Health | `health` | | |
| **Family** (new) | `family` | | |
| **Education** (new) | `education` | | |
| **Insurance / takaful** (new) | `insurance` | | |
| Other | `other` | | |

Keys are stored in the database and must not change later. New spending types
go before Other so Other stays last in the dropdown.

### How money in enters Kira

- **Typed or spoken:** income words mark an entry as money in, for example
  gaji, salary, bonus, elaun, allowance → Salary; freelance, upah, komisen,
  commission, side → Side income; refund, cashback, rebate → Refund. "gaji 4500"
  becomes +RM4,500 Salary. Anything without an income word stays spending, so
  the common case is unchanged.
- **Notifications:** what the reader now calls `incoming` becomes a pending item
  marked as money in, in "To confirm", like spending. Type guess: salary words →
  Salary; refund/cashback words → Refund; otherwise From others.
- **The duplicate check** applies to money in too, matched only against other
  money in (bank and e-wallet often both announce the same transfer).
- **Moving money between your own accounts** (incoming text mentions "own
  account" or "akaun sendiri") is flagged as a transfer, as top-ups already are,
  so it isn't counted as income without a look.
- **Fixing a wrong guess:** every "To confirm" card and the edit sheet get an
  **In / Out** switch. Switching it swaps the type list and resets the type to
  the guess for that direction (or Other).

### Screens

- **Quick entry:** heading "What did you spend or earn?"; one example chip
  becomes "gaji 4500".
- **To confirm cards:** In / Out switch; money in shows the amount in green
  with "+". "Save all N" includes ready money-in items.
- **Record screen month card:**
  ```
  November
  In      + RM 5,200.00
  Out     − RM 1,834.50
  ────────────────────
  Left      RM 3,365.50
  14 expenses · 2 money in · average entry 6.1 s
  Spent RM 210 less than October
  ```
  Below it: spending bars by type (as now), then a short list of money in by
  type. Left can be negative and then shows in red. The comparison line is
  hidden when the previous month has no records.
- **Expenses tab becomes History** (tab label and title). Money in rows show
  "+RM" in green; search covers them.
- **CSV export:** new "Type" column (In / Out); amounts stay positive.
- **Onboarding and README:** say that Kira now also reads money-received
  notifications, still only on the phone. This keeps the privacy promise
  accurate.

## Approaches considered (data model)

1. **One records table with a direction column (chosen).** Add `direction`
   (`in` / `out`, default `out`) to the existing `expenses` table and to pending
   items. In − out is one pass over one list, history and export need no merging,
   and existing rows become `out` automatically.
2. Separate `income` table. Cleaner names, but every list, total, search and
   export would have to merge two sources, and the confirm inbox would need two
   kinds of items.
3. Signed amounts (negative for money in). No schema change, but every display
   and total has to remember the sign, and a wrong sign silently flips a total.

Choice: 1, my call; the owner described outcomes and left the how to me.

## Constraints and builder notes

- **Database upgrade:** bump `AppDb` to version 2 with an `onUpgrade` that runs
  `ALTER TABLE expenses ADD COLUMN direction TEXT NOT NULL DEFAULT 'out'`.
  `onCreate` creates the column for fresh installs. Pending items are JSON, so a
  missing `direction` reads as `out`.
- **Naming:** keep the `Expense` class and `expenses` table names to limit churn
  (my call); add the `direction` field. Category lists become two lists (spending
  and money in); `categoryOf` looks across both.
- **Learned types** (`learned` table: first word → type) keep working; a learned
  word can also point to a money-in type.
- **AI fallback:** the prompt gains `direction` and both type lists; `decode`
  validates the type against the list for its direction.
- **Tests:** add parser tests for income words, the new spending types and
  incoming notifications; change "money received is ignored" to expect a
  money-in reading with type From others. A database upgrade test needs
  `sqflite_common_ffi` as a dev dependency; the builder decides whether to add it.
- Kotlin listener: no change; it already passes any notification with an RM amount.

## Left to the builder

Keyword lists for the new types; exact colours and icons for new types; widget
layout details within the sketches above; whether to extract the month-card
maths into a testable function (recommended).

## Next project: Statistics tab (not in this work)

Sketched so far: in vs out for the last 6 months, amount and share saved,
each spending type against the usual month, side income over time. Open
question for the owner: what they want to find out when they open it, which
decides which charts come first.
