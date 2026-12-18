// Urdu mode: server messages, notifications and spoken text must come out in Urdu.
// Run with:  flutter test test/urdu_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/i18n/ur_patterns.dart';
import 'package:agrisphere/services/device/speak.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart' show fmtIso;
import 'package:agrisphere/presentation/shared/widgets/contact.dart' show prettyPhone;
import 'package:agrisphere/presentation/machinery/screens/machinery_widgets.dart' show qtyUnit;

// people's, machines' and places' names, units and brands may stay in English letters
const _names = {'Ali', 'Raza', 'Bilal', 'Massey', 'Ferguson', 'Punjab', 'AgriSphere', 'C', 'MB', 'PNG', 'JPG', 'WEBP', 'GPS', 'TID'};

List<String> _english(String s) =>
    RegExp(r"[A-Za-z][A-Za-z']*").allMatches(s).map((m) => m.group(0)!).where((w) => !_names.contains(w)).toList();

// Messages exactly as the server writes them for the four modules (values filled in).
const _serverMessages = [
  // machinery
  'New booking request', 'New purchase request', 'Ali Raza wants to rent Massey Ferguson 385',
  'Ali Raza wants to buy Massey Ferguson 385', 'Booking cancelled', 'Ali Raza cancelled Massey Ferguson 385',
  'Cash payment', 'Ali Raza will pay Rs 4500 in cash for Massey Ferguson 385', 'Payment proof received',
  'Ali Raza sent Rs 4500 via Easypaisa for Massey Ferguson 385. Please verify.', 'Payment verified',
  'Payment for Massey Ferguson 385 was verified', 'Payment rejected',
  'Payment could not be verified. Please upload a correct screenshot.', 'Request declined',
  'The owner declined your request for Massey Ferguson 385', 'Machine sold', 'Massey Ferguson 385 was sold to another buyer',
  'Request accepted', 'Massey Ferguson 385 is confirmed with Bilal. Total Rs 4500', 'Massey Ferguson 385 is confirmed. Total Rs 4500',
  'Job completed', 'Work started', 'Massey Ferguson 385: completed', 'Massey Ferguson 385: on its way / started',
  'Machine update', 'Massey Ferguson 385: location updated', 'Payment confirmed',
  'Payment of Rs 4500 for Massey Ferguson 385 was confirmed', 'Booking request expired',
  'Massey Ferguson 385: the owner did not answer in 30 minutes, so the slot was released. You can book again.',
  "Ali Raza's request for Massey Ferguson 385 expired", 'Minimum booking is 2 hour(s)',
  'Technician hours must be between 1 and 8', 'Group booking works with per-acre booking',
  'This machine is not rented by the acre', 'Choose one of your technicians',
  // warehouse
  'New storage request', 'Ali Raza wants to store 5 t of Wheat in Punjab Cold Storage', 'Storage request cancelled',
  'Ali Raza cancelled the request for Punjab Cold Storage', 'Storage request declined', 'Punjab Cold Storage declined your request',
  'Storage approved', 'Punjab Cold Storage approved 5 t. Total Rs 4500', 'Crop received',
  '5 t of Wheat is now stored in Punjab Cold Storage', 'Stock released', '2 t of Wheat released from Punjab Cold Storage',
  'Check your Potato in Punjab Cold Storage', 'Reading out of range: Potato #12',
  'Temperature 9 °C is above the safe 2–4 °C. The warehouse has been told.',
  'Temperature 9 °C is above the safe 2–4 °C; Humidity 99% is above the safe 85–95%. Please fix it and add a new reading.',
  'Handling scheduled', 'Loading of Wheat is scheduled. Handling charge Rs 500', 'Rs 4500 received by Punjab Cold Storage',
  'Rs 4500 for Punjab Cold Storage was verified', 'Stored crop listed for sale',
  'Ali Raza listed 500 kg of Wheat from storage #12. Buyers may come to collect it.',
  'Not enough free Cold Storage for those dates (2.5 t free)', 'Only 2.5 t of Cold Storage is free for those dates',
  'Only 300 kg of your stored crop is not listed yet', 'Minimum quantity is 1 ton(s)', 'Enter a quantity up to 5 t',
  'Storage request expired',
  'Punjab Cold Storage: the owner did not answer in 30 minutes, so the space was released. You can request again.',
  "Ali Raza's request for 5 t expired", 'The receipt is ready once the crop is stored', 'Enter how many kg to sell',
  'Only crop that is in the warehouse can be sold from storage',
  // marketplace
  'New offer', 'Ali Raza offered Rs 110/kg for 200 kg of Potato', 'Offer accepted',
  'Deal agreed for Potato at Rs 110/kg. Order #12 created', 'Offer declined', 'Offer on Potato was declined',
  'Counter offer', 'Ali Raza proposed Rs 105/kg for Potato', 'Offer withdrawn', 'Ali Raza withdrew the offer on Potato',
  'Payment proof for order #12', 'Ali Raza uploaded a payment screenshot. Please verify it.', 'Payment verified for order #12',
  'Payment rejected for order #12', 'Thank you! Your payment was received.', 'New order #12', 'Order #12 received',
  'The buyer confirmed the order was received.', 'Order #12 was rejected', 'The seller could not accept your order.',
  'Order #12 was cancelled', 'Order #12 cancelled', 'Ali Raza cancelled the order.', 'Order #12: Out for delivery',
  'Order #12: Confirmed by seller', 'Your order status changed.', 'New 5-star review', 'Ali Raza rated order #12',
  'Only 20 kg left of Potato', 'Only 20 kg available', 'Only 20 kg is available', 'You cannot buy your own listing: Potato',
  'Sorry, Potato just sold out or has less stock now. Please update your cart.',
  'Your cart has no items. Items are kept for 30 minutes; add them again.', 'Cart item released',
  'An item stayed in your cart for 30 minutes and went back on sale.', 'This product is no longer available',
  'This product has expired and cannot be sold', 'Wheat is now Rs 120/kg',
  'Your target was Rs 115/kg. You can sell your stored crop from My storage in one tap.',
  'Your target was Rs 115/kg. A good time to sell.', 'Order #12 placed. Payment is being checked.',
  'Log in to set a price alert', 'You can keep up to 20 alerts',
  // shared
  'New message from Ali Raza', 'Enter a valid mobile number, e.g. 03001234567', 'Your contact details',
  'Saved on your profile', 'Enter the full address', 'Delete Massey Ferguson 385?', '120 left', 'Minimum is 2 tons',
  'Assalam o Alaikum, I saw your Massey Ferguson 385 on AgriSphere.', 'Assalam o Alaikum, about my AgriSphere order #12',
  // messages the app itself shows with a value inside
  'Order #12 updated', 'Order #12 placed', 'Enter an amount between 1 and 4500', 'Request sent to Ali Raza',
  'Request sent to the owner', 'Offer sent to Ali Raza', 'Number copied', 'Number copied: 0319 5082175',
  'Continue as Farmer', 'Continue with 2 roles', 'Send the exact amount to 03195082175 (Ali Raza).',
  'Name must be at least 3 characters',
];

void main() {
  tearDown(() => AppLang.urdu.value = false);

  group('Urdu mode', () {
    setUp(() => AppLang.urdu.value = true);

    test('server messages and notifications of the four modules are in Urdu', () {
      final left = <String>[];
      for (final m in _serverMessages) {
        final u = tr(m);
        final e = _english(u);
        if (e.isNotEmpty) left.add('$m  ->  $u   [${e.join(' ')}]');
      }
      expect(left, isEmpty, reason: 'still English:\n${left.join('\n')}');
    });

    test('names and numbers keep their place, crops are translated', () {
      expect(tr('Kamal wants to store 5 t of Wheat in Zafar Store'), 'Kamal Zafar Store میں گندم کے 5 ٹن رکھنا چاہتے ہیں');
      expect(tr('Order #12 received'), 'آرڈر #12 وصول ہو گیا');
    });

    test('the speaker gets Urdu words, sentence by sentence', () {
      final s = Speak.urduText('New booking request. Ali Raza wants to rent Massey Ferguson 385.');
      expect(_english(s), isEmpty, reason: s);
      expect(s, endsWith('کرائے پر لینا چاہتے ہیں\u06D4'), reason: s); // the verb comes last, not in the middle
      expect(Speak.urduText('آج کے منڈی ریٹ'), 'آج کے منڈی ریٹ'); // already Urdu: unchanged
    });
  });

  group('English mode', () {
    test('tr() leaves English as it is', () {
      expect(tr('Ali Raza wants to rent Massey Ferguson 385'), 'Ali Raza wants to rent Massey Ferguson 385');
    });

    test('the speaker never reads Urdu letters in English mode', () {
      expect(Speak.englishText('Wheat گندم 120 rupees'), 'Wheat 120 rupees');
      expect(Speak.englishText('آج کے منڈی ریٹ'), '');
    });
  });

  group('numbers and units inside Urdu text', () {
    setUp(() => AppLang.urdu.value = true);

    test('temperatures and phone numbers read left to right', () {
      expect(tr('Temperature 12 °C is above the safe 2–5 °C'), 'درجہ حرارت \u206612 °C\u2069 ہے، جو محفوظ حد \u20662–5 °C\u2069 سے زیادہ ہے');
      expect(prettyPhone('03195082175'), '\u20660319 5082175\u2069');
    });

    test('booking length has no "(s)" and acres stay acres', () {
      expect(qtyUnit(2, 'hour'), '2 گھنٹے');
      expect(qtyUnit(1, 'day'), '1 دن');
      expect(qtyUnit(12, 'acre'), '12 ایکڑ');
    });

    test('just after midnight is night, not morning', () {
      expect(fmtIso(DateTime(2026, 12, 18, 0, 13).toUtc().toIso8601String()), contains('رات'));
      expect(fmtIso(DateTime(2026, 12, 18, 9, 0).toUtc().toIso8601String()), contains('صبح'));
    });
  });

  test('English text gets no direction marks', () {
    AppLang.urdu.value = false;
    expect(prettyPhone('03195082175'), '0319 5082175');
    expect(qtyUnit(1, 'day'), '1 day');
    expect(qtyUnit(3, 'hour'), '3 hours');
    expect(qtyUnit(12, 'acre'), '12 acres');
  });

  test('every {n} in a pattern has a matching bracket', () {
    for (final (re, ur) in kUrduPatterns) {
      final groups = RegExp(r'\((?!\?)').allMatches(re.pattern.replaceAll(r'\(', '')).length;
      for (final m in RegExp(r'\{(\d)\}').allMatches(ur)) {
        expect(int.parse(m.group(1)!), lessThanOrEqualTo(groups), reason: re.pattern);
      }
    }
  });
}
