import 'package:cartboat/features/checkout/payment_verification.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rule the checkout screen relies on: never say "not charged" unless the
/// server said failed; never give up silently while it is still pending.
void main() {
  Duration noDelay(int _) => Duration.zero;

  test('paid on the first answer', () async {
    final v = await pollPaymentStatus(() async => 'paid', delayFor: noDelay);
    expect(v, PaymentVerdict.paid);
  });

  test('pending, pending, then paid on the third poll', () async {
    final answers = ['pending', 'pending', 'paid'];
    var calls = 0;
    final v = await pollPaymentStatus(() async => answers[calls++], delayFor: noDelay);
    expect(v, PaymentVerdict.paid);
    expect(calls, 3);
  });

  test('failed / refunded are final: stops polling at once', () async {
    for (final status in ['failed', 'refunded']) {
      var calls = 0;
      final v = await pollPaymentStatus(() async {
        calls++;
        return status;
      }, delayFor: noDelay);
      expect(v, PaymentVerdict.failed, reason: status);
      expect(calls, 1, reason: '$status needs no more polls');
    }
  });

  test('still pending after every attempt is UNKNOWN (the UI shows "confirming", not "not charged")', () async {
    var calls = 0;
    final v = await pollPaymentStatus(() async {
      calls++;
      return 'pending';
    }, delayFor: noDelay);
    expect(v, PaymentVerdict.unknown);
    expect(calls, 6, reason: 'default is six attempts');
  });

  test('network errors count as "don\'t know yet", then a later success is still picked up', () async {
    var calls = 0;
    final v = await pollPaymentStatus(() async {
      calls++;
      if (calls < 3) throw Exception('offline');
      return 'paid';
    }, delayFor: noDelay);
    expect(v, PaymentVerdict.paid);
    expect(calls, 3);
  });

  test('errors all the way down are unknown, never failed', () async {
    final v = await pollPaymentStatus(() async => throw Exception('503'), attempts: 3, delayFor: noDelay);
    expect(v, PaymentVerdict.unknown);
  });

  test('the "left the payment" quick check is a single attempt', () async {
    var calls = 0;
    final v = await pollPaymentStatus(
      () async {
        calls++;
        return 'pending';
      },
      attempts: 1,
      delayFor: noDelay,
    );
    expect(v, PaymentVerdict.unknown);
    expect(calls, 1);
  });

  test('a disposed screen stops the loop early', () async {
    var calls = 0;
    final v = await pollPaymentStatus(
      () async {
        calls++;
        return 'pending';
      },
      delayFor: noDelay,
      isCancelled: () => calls >= 2,
    );
    expect(v, PaymentVerdict.unknown);
    expect(calls, 2);
  });

  test('the default delays grow 1s, 2s, 3s', () async {
    final delays = <int>[];
    // Fake clock: record what was asked for without waiting.
    await pollPaymentStatus(
      () async => 'pending',
      attempts: 4,
      delayFor: (i) {
        delays.add(i + 1);
        return Duration.zero;
      },
    );
    expect(delays, [1, 2, 3]);
  });
}
