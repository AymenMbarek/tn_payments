import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  final success = Uri.parse('https://shop.example/ok');
  final fail = Uri.parse('https://shop.example/ko');

  group('PaymentRequest', () {
    test('valid request', () {
      final r = PaymentRequest(
        amount: Money.dinars(40, 300),
        successUrl: success,
        failUrl: fail,
        orderId: 'order-1',
      );
      expect(r.amount.millimes, 40300);
    });

    test('rejects non-positive amounts', () {
      for (final amount in [Money.zero, const Money.millimes(-1)]) {
        expect(
          () => PaymentRequest(
            amount: amount,
            successUrl: success,
            failUrl: fail,
          ),
          throwsA(isA<PaymentValidationException>()),
        );
      }
    });

    test('rejects relative or non-http URLs', () {
      expect(
        () => PaymentRequest(
          amount: Money.dinars(1),
          successUrl: Uri.parse('/ok'),
          failUrl: fail,
        ),
        throwsA(isA<PaymentValidationException>()),
      );
      expect(
        () => PaymentRequest(
          amount: Money.dinars(1),
          successUrl: success,
          failUrl: fail,
          webhookUrl: Uri.parse('ftp://x.example/hook'),
        ),
        throwsA(isA<PaymentValidationException>()),
      );
    });

    test('rejects non-positive session timeout', () {
      expect(
        () => PaymentRequest(
          amount: Money.dinars(1),
          successUrl: success,
          failUrl: fail,
          sessionTimeout: Duration.zero,
        ),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });

  group('PaymentSession JSON', () {
    test('round trip', () {
      final session = PaymentSession(
        gateway: TnGateway.flouci,
        paymentId: 'abc',
        paymentUrl: Uri.parse('https://checkout.example/abc'),
        successUrl: success,
        failUrl: fail,
      );
      final decoded = PaymentSession.fromJson(session.toJson());
      expect(decoded.toJson(), session.toJson());
    });

    test('missing field', () {
      expect(
        () => PaymentSession.fromJson({'gateway': 'flouci'}),
        throwsA(isA<PaymentValidationException>()),
      );
      expect(
        () => PaymentSession.fromJson({
          'gateway': 'paypal',
          'paymentId': 'a',
          'paymentUrl': 'https://a',
          'successUrl': 'https://a',
          'failUrl': 'https://a',
        }),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });

  group('PaymentResult', () {
    test('JSON round trip and isPaid', () {
      final result = PaymentResult(
        gateway: TnGateway.flouci,
        paymentId: 'abc',
        status: PaymentStatus.success,
        verified: true,
        amount: Money.dinars(1),
        rawStatus: 'SUCCESS',
        orderId: 'o-1',
      );
      expect(PaymentResult.fromJson(result.toJson()), result);
      expect(result.isPaid, isTrue);
      expect(result.copyWith(verified: false).isPaid, isFalse);
    });

    test('invalid JSON', () {
      expect(
        () => PaymentResult.fromJson({'gateway': 'flouci'}),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });

  test('PaymentStatus.isFinal', () {
    expect(PaymentStatus.success.isFinal, isTrue);
    expect(PaymentStatus.pending.isFinal, isFalse);
    expect(PaymentStatus.cancelled.isFinal, isFalse);
  });
}
