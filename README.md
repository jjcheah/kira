# Kira

Quick expense tracker for Malaysia (Android, Flutter). Version 1 from the Expense App Plan.

## What it does

- **Automatic capture**: reads payment notifications from bank and e-wallet apps (needs "Notification access"). Only notifications that mention an amount in RM/MYR are kept.
- **Quick entry**: type or speak "nasi lemak 5", "Grab 18 ke office tng", "kopi 4.50, roti canai 2". Malay, English or both.
- **Confirm inbox**: everything waits for one tap. Top-ups and duplicate alerts are flagged so totals stay right.
- **Learns**: change a category once and Kira remembers that word.
- **Optional AI**: with your own Claude API key (Settings), notes the built-in reader can't place are sent to Claude. Notification text is never sent.
- Expense list with search and edit, monthly summary, average entry time, CSV export.
- All data stays on the phone (SQLite).

## Install on your phone

1. On the phone: Settings → About phone → tap **Build number** 7 times → Developer options → turn on **USB debugging**.
2. Connect the phone by USB and allow the computer.
3. In this folder run:
   ```
   flutter run --release
   ```
   Or copy `build/app/outputs/flutter-apk/app-debug.apk` to the phone and open it (allow "Install unknown apps").

## Test plan (2–4 weeks)

1. On first launch tap **Turn on automatic capture**, find **Kira** in the list, switch it on.
2. Pay as normal. Open Kira and confirm what was captured.
3. Every few days open **Settings → Capture log**. For any payment that shows "not a payment" or is missing, screenshot the notification: those samples are how the parser gets better (add them to `test/parser_test.dart`).
4. For cash, use quick entry. The month summary shows your average entry time (goal: under 3 seconds).

Some phones (Xiaomi, Oppo, Vivo, Huawei) stop background services to save battery. If captures stop, set Kira's battery usage to **Unrestricted / No restrictions**.

## Project layout

```
lib/
  main.dart                  app shell, tabs, sync on resume
  models.dart                Expense, PendingItem, categories, payment methods
  util.dart                  dates, money formatting
  parsing/text_parser.dart   quick-entry reader (Malaysian keywords, amounts, dates)
  parsing/notification_parser.dart  bank/e-wallet notification reader, duplicate check
  parsing/ai_parser.dart     optional Claude API fallback
  data/db.dart               SQLite storage
  data/capture_channel.dart  bridge to the Android listener
  state/app_state.dart       app logic
  ui/                        screens and widgets
android/app/src/main/kotlin/com/kiraapp/kira/
  PaymentNotificationListener.kt   reads notifications, keeps RM amounts only
  MainActivity.kt                  method channel: isEnabled, openSettings, drain
test/parser_test.dart        parser tests
```

## Before a public release

- Replace the package name `com.kiraapp.kira` and the app name if you rename it.
- Set up a release signing key (currently signed with the debug key).
- Write a privacy policy (PDPA) and complete Google Play's notification-access declaration.
- Check the notification wording of each bank and e-wallet with real samples.
