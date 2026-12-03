import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models.dart';
import 'package:kira/parsing/ai_parser.dart';
import 'package:kira/parsing/notification_parser.dart';
import 'package:kira/parsing/text_parser.dart';

void main() {
  test('withoutStatusWords trims only trailing status words', () {
    expect(withoutStatusWords('ZUS Coffee successfully'), 'ZUS Coffee');
    expect(withoutStatusWords('Mydin telah berjaya'), 'Mydin');
    expect(withoutStatusWords('Shell is successful'), 'Shell');
    expect(withoutStatusWords('Berjaya Times Square'), 'Berjaya Times Square');
    expect(withoutStatusWords('successfully'), 'successfully');
  });

  final now = DateTime(2026, 11, 15, 12);
  const parser = TextParser();

  group('quick entry', () {
    void expectEntry(String text, double? amount, String item, String category, String? payment, String date) {
      final e = parser.parse(text, now: now);
      expect(e.amount, amount, reason: text);
      expect(e.item, item, reason: text);
      expect(e.category, category, reason: text);
      expect(e.payment, payment, reason: text);
      expect(e.date, date, reason: text);
    }

    test('common Malaysian phrases', () {
      expectEntry('nasi lemak 5', 5, 'Nasi lemak', 'food', null, '2026-11-15');
      expectEntry('Grab 18 ke office tng', 18, 'Grab office', 'transport', 'tng', '2026-11-15');
      expectEntry('semalam petrol 50 kad', 50, 'Petrol', 'transport', 'card', '2026-11-14');
      expectEntry('Shopee RM45.90', 45.9, 'Shopee', 'shopping', null, '2026-11-15');
      expectEntry('99 speedmart 23.40', 23.4, '99 speedmart', 'groceries', null, '2026-11-15');
      expectEntry('teh tarik 2 ringgit pakai boost', 2, 'Teh tarik', 'food', 'boost', '2026-11-15');
      expectEntry('parking 50 sen', 0.5, 'Parking', 'transport', null, '2026-11-15');
      expectEntry('sewa rumah 1,200 duitnow', 1200, 'Sewa rumah', 'bills', 'duitnow', '2026-11-15');
      expectEntry('grabfood 32', 32, 'Grabfood', 'food', null, '2026-11-15');
      expectEntry('kelmarin klinik 60', 60, 'Klinik', 'health', null, '2026-11-13');
    });

    test('several expenses separated by commas', () {
      final list = parser.parseAll('kopi 4.50, roti canai 2', now: now);
      expect(list.map((e) => e.amount), [4.5, 2]);
      expect(list.every((e) => e.category == 'food'), isTrue);
    });

    test('no amount and unknown words', () {
      final e = parser.parse('something random', now: now);
      expect(e.amount, isNull);
      expect(e.category, 'other');
    });

    test('learned words override the built-in guess', () {
      const learned = TextParser(learned: {'grab': 'food'});
      expect(learned.parse('grab 18', now: now).category, 'food');
    });

    test('money in', () {
      void expectIn(String text, double amount, String item, String category, [String? payment]) {
        final e = parser.parse(text, now: now);
        expect((e.direction, e.amount, e.item, e.category, e.payment),
            (Direction.moneyIn, amount, item, category, payment), reason: text);
      }

      expectIn('gaji 4500', 4500, 'Gaji', 'salary');
      expectIn('bonus 1,500', 1500, 'Bonus', 'salary');
      expectIn('freelance 800 duitnow', 800, 'Freelance', 'side', 'duitnow');
      expectIn('shopee refund 20', 20, 'Shopee refund', 'refund');
      expect(parser.parse('nasi lemak 5', now: now).direction, Direction.moneyOut);
    });

    test('words that can also mean spending', () {
      void expectTyped(String text, Direction direction, String category) {
        final e = parser.parse(text, now: now);
        expect((e.direction, e.category), (direction, category), reason: text);
      }

      expectTyped('side mirror 80', Direction.moneyOut, 'other');
      expectTyped('allowance anak 50', Direction.moneyOut, 'family');
      expectTyped('elaun mak 200', Direction.moneyOut, 'family');
      expectTyped('side income 300', Direction.moneyIn, 'side');
      expectTyped('elaun 300', Direction.moneyIn, 'salary');
    });

    test('new spending types', () {
      expect(parser.parse('bagi mak 300', now: now).category, 'family');
      expect(parser.parse('yuran sekolah 120', now: now).category, 'education');
      expect(parser.parse('ptptn 200', now: now).category, 'education');
      expect(parser.parse('takaful 150', now: now).category, 'insurance');
      expect(parser.parse('tnb 85', now: now).category, 'bills');
    });

    test('a learned word from the other direction is ignored when the direction is fixed', () {
      const p = TextParser(learned: {'grab': 'salary'});
      expect(p.guessCategory('grab 18', direction: Direction.moneyOut), 'transport');
    });

    test('learned words pick the type but never flip a typed note between in and out', () {
      void expectTyped(Map<String, String> learned, String text, Direction direction, String category) {
        final e = TextParser(learned: learned).parse(text, now: now);
        expect((e.direction, e.category), (direction, category), reason: '$learned $text');
      }

      // Learned after flipping "ayah 300" to In: a gift for Dad is still spending.
      expectTyped({'ayah': 'from_others'}, 'bagi ayah 300', Direction.moneyOut, 'family');
      expectTyped({'ayah': 'from_others'}, 'beli hadiah ayah 100', Direction.moneyOut, 'family');
      // Learned from a "received RM35 from Grab" card retyped as side income.
      expectTyped({'grab': 'side'}, 'grab 18', Direction.moneyOut, 'transport');
      // An old spending word does not turn a refund into spending.
      expectTyped({'grab': 'food'}, 'grab refund 15', Direction.moneyIn, 'refund');
      // Within the same direction a learned word still wins.
      expectTyped({'freelance': 'salary'}, 'freelance 800', Direction.moneyIn, 'salary');
    });
  });

  // These notification texts are made up to resemble typical Malaysian bank
  // and e-wallet alerts. Real wording varies by app and version: check the
  // in-app Capture log and add real samples here as they are collected.
  group('payment notifications', () {
    const reader = NotificationParser(TextParser());
    final at = DateTime(2026, 11, 15, 9, 30).millisecondsSinceEpoch;
    RawNotification n(String pkg, String title, String text) =>
        RawNotification(package: pkg, app: '', title: title, text: text, postedAt: at);

    test('e-wallet payment to a merchant', () {
      final r = reader.read(n('my.com.tngdigital.ewallet', 'Payment successful',
          'You have paid RM12.50 to ZUS Coffee Bangsar.'));
      expect(r.kind, NotificationKind.spending);
      expect(r.amount, 12.5);
      expect(r.item, 'ZUS Coffee Bangsar');
      expect(r.category, 'food');
      expect(r.payment, 'tng');
      expect(r.date, '2026-11-15');
    });

    test('status word after the merchant is not part of its name', () {
      void expectMerchant(String text, String merchant) {
        final r = reader.read(n('com.maybank2u.life', 'Payment', text));
        expect(r.item, merchant, reason: text);
      }

      expectMerchant('You have paid RM12.50 to ZUS Coffee successfully.', 'ZUS Coffee');
      expectMerchant('Payment of RM30.00 to Tealive successful', 'Tealive');
      expectMerchant('Pembayaran RM 8.00 kepada Mydin berjaya.', 'Mydin');
      expectMerchant('Pembayaran RM 8.00 kepada Mydin telah berjaya.', 'Mydin');
      // Real CIMB OCTO alert, 19 Nov 2026.
      expectMerchant('CIMB: FPX Payment RM1.00 to Shopee MarketPlace accepted on 19-Nov-2026, 14:28:05.', 'Shopee MarketPlace');
      expect(withoutStatusWords('Shopee MarketPlace accepted'), 'Shopee MarketPlace');
    });

    test('bank card transaction', () {
      final r = reader.read(n('com.maybank2u.life', 'Card transaction',
          'Your debit card was charged MYR 89.00 at SHELL JLN TUN RAZAK on 15/11.'));
      expect(r.kind, NotificationKind.spending);
      expect(r.amount, 89);
      expect(r.category, 'transport');
      expect(r.payment, 'card');
    });

    test('top-up is a transfer, not spending', () {
      final r = reader.read(n('my.com.tngdigital.ewallet', 'Reload successful', 'You have reloaded RM50.00 into your eWallet.'));
      expect(r.kind, NotificationKind.transfer);
    });

    test('bank payment to an e-wallet is a transfer', () {
      final r = reader.read(n('com.maybank2u.life', 'Payment successful', "You've paid RM50.00 to Touch 'n Go eWallet."));
      expect(r.kind, NotificationKind.transfer);
    });

    // Real CIMB alerts, 3 Dec 2026: the app's push and the same text in CIMB's email.
    test('CIMB DuitNow to an account names the person, not "Acct"', () {
      const alert = 'Dear Valued Customer, DuitNow to Acct RM 450.00 to TAN SHAYAN SHUH/United Ove '
          'on 03-Dec-2026, 09:16:08. Call the no at the back of your card for queries. Thank you.';
      for (final r in [
        reader.read(n('com.cimb.cimbocto', 'CIMB OCTO MY', alert)),
        reader.read(RawNotification(
            package: 'com.google.android.gm',
            app: 'Gmail',
            title: 'CIMB OCTO',
            text: 'Transaction Alert\nTransaction Notification\n$alert',
            postedAt: at)),
      ]) {
        expect((r.kind, r.direction, r.amount, r.item), (NotificationKind.spending, Direction.moneyOut, 450.0, 'TAN SHAYAN SHUH'));
      }
    });

    test('a slash in a name is kept when it is part of the name', () {
      final r = reader.read(n('com.maybank2u.life', 'DuitNow', 'You have received RM100.00 from AHILAN A/L PACHIAPPAN.'));
      expect(r.item, 'AHILAN A/L PACHIAPPAN');
    });

    test('CIMB top-ups of GrabPay and TNG are transfers, not spending', () {
      final fpx = reader.read(n('com.cimb.cimbocto', 'CIMB OCTO MY',
          'CIMB: FPX Payment RM50.00 to GPAY NETWORK (M) SDN BHD accepted on 30-Nov-2026, 12:09:27.'));
      expect(fpx.kind, NotificationKind.transfer);
      final card = reader.read(n('com.cimb.cimbocto', 'CIMB OCTO MY',
          'CIMB:RM 100.00 was charged to your Debit Card on 21-11-26 at TNG EWALLET TOP. Pls call the no. at the back of your card.'));
      expect(card.kind, NotificationKind.transfer);
    });

    test('money received is read as money in', () {
      final r = reader.read(n('com.maybank2u.life', 'DuitNow', 'You have received RM100.00 from AHMAD.'));
      expect((r.kind, r.direction, r.amount, r.item, r.category),
          (NotificationKind.incoming, Direction.moneyIn, 100.0, 'AHMAD', 'from_others'));
    });

    test('salary and refunds get their own types', () {
      expect(
          reader
              .read(n('com.maybank2u.life', 'DuitNow', 'You have received RM4,500.00 from ACME SDN BHD. Ref: GAJI NOV'))
              .category,
          'salary');
      final refund = reader.read(n('com.shopee.my', 'Refund', 'Refund of RM25.00 from Shopee has been credited.'));
      expect((refund.category, refund.item), ('refund', 'Shopee'));
    });

    test('money from your own account is a transfer, not income', () {
      final r = reader.read(n('com.cimb.example', 'Transfer', 'RM500.00 transferred to you from your own account.'));
      expect((r.kind, r.direction), (NotificationKind.transfer, Direction.moneyIn));
    });

    test('a cashback promotion is not money in', () {
      final r = reader.read(n('com.shopee.my', 'Cashback deal', 'Claim your RM10 cashback now!'));
      expect(r.kind, NotificationKind.notPayment);
    });

    test('a payment that mentions cashback is still spending', () {
      final r = reader.read(n('my.com.tngdigital.ewallet', 'Payment successful',
          'You have paid RM10.00 to Tealive. You earned RM0.10 cashback.'));
      expect((r.kind, r.direction, r.amount, r.category), (NotificationKind.spending, Direction.moneyOut, 10.0, 'food'));
    });

    test('payments, receipts and vouchers are not money in', () {
      void expectKind(String text, NotificationKind kind) {
        final r = reader.read(n('com.maybank2u.life', 'Notice', text));
        expect(r.kind, kind, reason: text);
      }

      expectKind('Thank you. We have received your payment of RM85.00.', NotificationKind.spending);
      expectKind('Terima kasih. Bayaran RM120.50 anda telah diterima.', NotificationKind.spending);
      expectKind('Payment of RM10.00 to Tealive successful. You earned RM0.10 cashback.', NotificationKind.spending);
      expectKind('You have been charged RM10.00 at Tealive. RM0.10 cashback credited.', NotificationKind.spending);
      expectKind('Your purchase of RM50.00 at LAZADA was successful. You earned 50 reward points.',
          NotificationKind.spending);
      expectKind('Terima kasih! Anda telah membayar RM5.00 kepada KEDAI ALI.', NotificationKind.spending);
      expectKind('You have received a RM5 voucher!', NotificationKind.notPayment);
    });

    test('money in stays money in when the reference or wording mentions paying', () {
      final ref = reader.read(n('com.maybank2u.life', 'DuitNow', 'RM50.00 received from AHMAD. Ref: paid back makan'));
      expect((ref.kind, ref.amount, ref.item), (NotificationKind.incoming, 50.0, 'AHMAD'));
      final payment = reader.read(n('com.maybank2u.life', 'DuitNow', 'You have received a payment of RM50.00 from AHMAD.'));
      expect((payment.kind, payment.item), (NotificationKind.incoming, 'AHMAD'));
    });

    test('real refunds and cashback are kept even when they sound like ads', () {
      void expectRead(String text, NotificationKind kind, [String? category]) {
        final r = reader.read(n('com.shopee.my', 'Shopee', text));
        expect(r.kind, kind, reason: text);
        if (category != null) expect(r.category, category, reason: text);
      }

      expectRead('Refund RM25.00 ke akaun anda. Jom shopping!', NotificationKind.incoming, 'refund');
      expectRead('Cashback of RM2.00 has been added to your wallet. Grab more deals!', NotificationKind.incoming, 'refund');
      expectRead('Get RM5 refund on your next order! Promo ends soon.', NotificationKind.notPayment);
    });

    test('promotion is ignored', () {
      final r = reader.read(n('com.shopee.my', '11.11 deals', 'Claim your RM10 voucher now!'));
      expect(r.kind, NotificationKind.notPayment);
    });

    // Real Grab notifications from a GrabCar ride paid with GrabPay (17 Nov 2026).
    group('Grab ride', () {
      const grab = 'com.grabtaxi.passenger';

      test('the charge is a Grab ride, not a booking code', () {
        final r = reader.read(n(grab, 'Grab', 'Your GrabPay Wallet has been charged RM 7.30 for booking A-A3DALCLGWQVFAV.'));
        expect(r.kind, NotificationKind.spending);
        expect(r.amount, 7.3);
        expect(r.item, 'Grab');
        expect(r.category, 'transport');
        expect(r.payment, 'grabpay');
      });

      test('a hold on the fare is not spending', () {
        const text = "You'll only be charged the final amount once the service is complete. "
            'Any unused amount will be returned.';
        expect(reader.read(n(grab, 'RM9.30 is currently on hold', text)).kind, NotificationKind.notPayment);
        expect(reader.read(n(grab, 'RM7.30 is currently on hold', text)).kind, NotificationKind.notPayment);
      });

      test('ride updates and coins are not payments', () {
        expect(reader.read(n(grab, 'You earned 4 GrabCoins from your ride.', 'Check out the catalogue to use your GrabCoins!')).kind,
            NotificationKind.notPayment);
        expect(
            reader.read(n(grab, "Don't forget your stuff",
                "No need to pay your driver again as you're on cashless payment. Left something? Call your driver in the app.")).kind,
            NotificationKind.notPayment);
      });

      group('food or ride, from what Grab said just before', () {
        const charge = 'Your GrabPay Wallet has been charged MYR 11.73 for booking 001562189580-C8LJT8ATAXXUTN-G-3.';
        const min = 60 * 1000;
        EarlierNote note(String title, String text, int minsBefore, {String channel = 'hedwig_channel_id'}) =>
            EarlierNote(title: title, text: text, channel: channel, postedAt: at - minsBefore * min);
        RawNotification chargeAfter(List<EarlierNote> earlier) =>
            RawNotification(package: grab, app: '', title: 'Grab', text: charge, postedAt: at, earlier: earlier);

        test('a charge after a food order is GrabFood', () {
          final r = reader.read(chargeAfter([
            note('GrabFood – Group Order', 'Group order placed! Your food is on the way.', 11),
            note('Yay, your food came early! 😊', '', 1),
          ]));
          expect((r.kind, r.amount, r.item, r.category, r.payment),
              (NotificationKind.spending, 11.73, 'GrabFood', 'food', 'grabpay'));
        });

        test('the latest note decides: a ride after a food order is a ride', () {
          final r = reader.read(chargeAfter([
            note('Collected your food?', 'Let the host know.', 90),
            note('Your driver is arriving', 'Look for the white Myvi.', 20),
          ]));
          expect((r.item, r.category), ('Grab', 'transport'));
        });

        test('a food order hours ago does not make a ride food', () {
          final r = reader.read(chargeAfter([note('Collected your food?', 'Let the host know.', 150)]));
          expect((r.item, r.category), ('Grab', 'transport'));
        });

        test('an offer about food is not a food order', () {
          final r = reader.read(chargeAfter([
            note('Hungry?', 'Get 30% off GrabFood today!', 5, channel: 'Offers From Grab'),
          ]));
          expect((r.item, r.category), ('Grab', 'transport'));
        });

        test('a ride stays a ride even after a Grab charge was once changed to food', () {
          const taught = NotificationParser(TextParser(learned: {'grab': 'food'}));
          final r = taught.read(chargeAfter([note('Your driver is arriving', 'Look for the white Myvi.', 20)]));
          expect(r.category, 'transport');
        });

        test('earlier notes come over from Android', () {
          final raw = RawNotification.fromJson({
            'package': grab, 'title': 'Grab', 'text': charge, 'postedAt': at,
            'earlier': [
              {'title': 'Collected your food?', 'text': 'Let the host know.', 'channel': 'hedwig_channel_id', 'postedAt': at - 5 * min},
            ],
          });
          expect(raw.earlier.single.title, 'Collected your food?');
          expect(reader.read(raw).category, 'food');
        });
      });

      test('an order number is not a merchant either', () {
        final r = reader.read(n('com.shopee.my', 'Payment', 'You have paid RM45.90 for order 2311ABCDEF.'));
        expect(r.item, 'Shopee');
      });
    });

    // Real notifications from the capture log on the phone (16–24 Nov 2026), names removed.
    // Apps that don't handle money must say money moved; an amount and "salary" or
    // "purchase" is not enough.
    group('apps that are not banks or e-wallets', () {
      const gmail = 'com.google.android.gm';

      test('job alerts, offers and reminders are not payments', () {
        void expectNone(String pkg, String title, String text) =>
            expect(reader.read(n(pkg, title, text)).kind, NotificationKind.notPayment, reason: text);

        expectNone(gmail, 'LiNa Recommendations',
            'Software Engineer [Very strong applicant] + 11 new jobs - Job Alert from Jobstreet.com\n'
            'Software Engineer\nVery strong applicant\nIpoh, Perak\nRM 2,500 – RM 3,500 per month\nProfile salary match\n'
            'Competitive salary, attractive commission scheme and annual salary review');
        expectNone('com.instagram.barcelona', 'ajobthingcom · New',
            '🇲🇾 DATA ROLES SALARY GUIDE 📊\n1. Data Analyst (Junior) — RM3,500–RM5,500');
        expectNone('com.mcdonalds.mobileapp', "TODAY'S THE DAY! 🍗 ",
            "IT'S GO TIME! 🍗 5 pieces of Ayam Goreng McD™ for just RM20 with any McValue™ Meal purchase. "
            'ONE DAY ONLY! Visit your nearest McD outlet now!');
        expectNone('com.mcdonalds.mobileapp', "🥲 Hold On...You'll skip this?",
            'A min. spend of RM10 per order is your best chance at unlocking more Mekdi Superfans rewards next month. Order now!');
        expectNone(gmail, 'Google Play',
            'Your trial for Google One will end on Nov 27, 2026\n'
            "You'll be automatically charged as described below to the payment method provided unless you cancel before then.\n"
            'Next payment\nRM 97.99/month\nPayment date\nNov 27, 2026');
        expectNone(gmail, 'Spotify',
            'Stay in the moment. Get 3 months of Premium for MYR 9.50.\nIndividual plan only. Offer ends December 31, 2026. '
            'MYR 17.50/month after.');
      });

      test('a receipt or bank alert by email is still a payment', () {
        final mcd = reader.read(n(gmail, "McDonald's Account Servi.",
            "Your payment is successful!\nThank you for your order.\nRestaurant:\nMcDonald's Jalan Gopeng DT\nTotal:\nRM 32.90"));
        expect((mcd.kind, mcd.amount), (NotificationKind.spending, 32.9));
        final cimb = reader.read(n(gmail, 'CIMB OCTO',
            'Transaction Alert\nCIMB: FPX Payment RM1.00 to Shopee MarketPlace accepted on 19-Nov-2026, 14:28:05.'));
        expect((cimb.kind, cimb.amount), (NotificationKind.spending, 1.0));
      });

      test('money in needs wording that money arrived', () {
        final r = reader.read(n(gmail, 'Bank', 'RM100.00 has been credited to your account from AHMAD.'));
        expect((r.kind, r.direction, r.amount), (NotificationKind.incoming, Direction.moneyIn, 100.0));
      });

      // Malaysian SMS start with the cost of the message, "RM0".
      test('the RM0 at the start of an SMS is not the amount', () {
        final r = reader.read(n('com.google.android.apps.messaging', '66300',
            'RM0 MAYBANK: Your account has been debited RM50.00 for payment to TNB on 24/11.'));
        expect((r.kind, r.amount), (NotificationKind.spending, 50.0));
        expect(
            reader.read(n('com.google.android.apps.messaging', '28140',
                'RM0 UMobile: Upgrade your home internet to ULTRA Home 5G and enjoy 3 months FREE, saving RM204! T&C apply')).kind,
            NotificationKind.notPayment);
      });
    });

    test('a non-breaking space between RM and the amount is still read', () {
      final r = reader.read(n('com.maybank2u.life', 'Payment', 'You have paid RM 12.50 to Tealive.'));
      expect(r.amount, 12.5);
    });

    test('Malay wording', () {
      final r = reader.read(n('com.cimb.example', 'Pembayaran berjaya', 'Pembayaran RM 23.40 kepada 99 SPEEDMART telah berjaya.'));
      expect(r.kind, NotificationKind.spending);
      expect(r.amount, 23.4);
      expect(r.category, 'groceries');
      expect(r.payment, 'bank');
    });

    test('duplicate within 15 minutes is flagged', () {
      final flag = assessDuplicate(
        amount: 12.5,
        postedAt: at,
        package: 'com.maybank2u.life',
        direction: Direction.moneyOut,
        recent: [(amount: 12.5, at: at - 3 * 60 * 1000, app: "Touch 'n Go", direction: Direction.moneyOut)],
      );
      expect(flag, Flag.duplicate);
      expect(
        assessDuplicate(
            amount: 12.5,
            postedAt: at,
            package: 'x',
            direction: Direction.moneyOut,
            recent: [(amount: 12.5, at: at - 60 * 60 * 1000, app: null, direction: Direction.moneyOut)]),
        Flag.none,
      );
      // Paying RM50 and receiving RM50 a minute apart are two different records.
      expect(
        assessDuplicate(
            amount: 50,
            postedAt: at,
            package: 'x',
            direction: Direction.moneyIn,
            recent: [(amount: 50, at: at - 60 * 1000, app: null, direction: Direction.moneyOut)]),
        Flag.none,
      );
    });
  });

  group('AI reply decoding', () {
    test('reads a JSON array and drops bad values', () {
      final list = AiParser.decode(
        'Here you go:\n[{"amount": 7.5, "item": "teh ais", "category": "food", "payment": "cash", "date": "2026-11-15"},'
        '{"amount": null, "item": "parking", "category": "nope", "payment": "x", "date": "bad"}]',
        now,
      );
      expect(list.length, 2);
      expect(list[0].amount, 7.5);
      expect(list[0].item, 'Teh ais');
      expect(list[1].amount, isNull);
      expect(list[1].category, 'other');
      expect(list[1].payment, isNull);
      expect(list[1].date, '2026-11-15');
    });

    test('reads money in', () {
      final list = AiParser.decode(
        '[{"amount": 4500, "item": "gaji", "direction": "in", "category": "salary", "payment": "bank", "date": "2026-11-01"},'
        '{"amount": 30, "item": "x", "direction": "in", "category": "food", "payment": null, "date": "2026-11-01"},'
        '{"amount": 20, "item": "refund", "category": "refund", "payment": null, "date": "2026-11-01"}]',
        now,
      );
      expect(list.map((e) => (e.direction, e.category)), [
        (Direction.moneyIn, 'salary'),
        (Direction.moneyIn, 'other_in'),
        (Direction.moneyIn, 'refund'),
      ]);
    });

    test('reply without JSON fails clearly', () {
      expect(() => AiParser.decode('Sorry, no expenses here.', now), throwsA(isA<AiParseException>()));
    });
  });
}
