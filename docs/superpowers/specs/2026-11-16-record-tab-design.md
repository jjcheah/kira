# Record tab: shorter confirm cards, today and this month at the top

Approved 2026-11-16 from the mockup (scratchpad record.png): "yes".

## Why

The Record tab is the screen opened every day. Each waiting payment filled almost the
whole screen (warning, Out/In switch, four fields, date, two buttons), so clearing two or
three meant scrolling. And where you stand (spent today, left this month) was only at the
bottom of the screen, below the waiting payments.

## Approaches

- **A. Compact card, tap to edit (chosen).** One card shows amount, what, a detail line,
  the warning if any, and the same two buttons. Tapping it opens today's full form.
- B. Swipe to save / discard, no buttons. Faster, but hidden: nothing on screen says how,
  and an accidental swipe saves a payment nobody checked.
- C. A table of waiting payments with checkboxes. Dense, but hard to read with large text,
  and the warnings have nowhere to go.

## Design

Confirm card (`lib/ui/confirm_card.dart`):
- Compact by default: amount (green with "+ " for money in), what, a pencil "Edit" button;
  a line "Category · Paid with · Day", plus "· from <app>" for captured ones; the warning
  (same text as now); the same two buttons with the same names.
- Tap the card or the pencil: the full form as now, with "Done editing" to close it.
- Opens as the full form when Kira could not read an amount.

Top strip (`lib/ui/today_strip.dart`), under the title on the Record tab:
- "Spent today" (money out dated today) and "Left in <Month>" (In minus Out this month,
  red when below zero). Tapping it opens the History tab.
- Hidden until something has been recorded. Wraps to two lines with large text.

The full month summary stays at the bottom of the Record tab, unchanged.

## Builder's calls

- Typed notes don't repeat "Read instantly" on the compact card; it's still in the form.
- History opens on whatever month it last showed.
