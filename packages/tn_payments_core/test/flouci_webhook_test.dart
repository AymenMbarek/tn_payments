import 'dart:convert';

import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  // Reference values computed independently with Python's hmac/hashlib:
  //   hmac.new(b"test_private_token", b"<t>.<content>", sha256).hexdigest()
  const key = 'test_private_token';
  const t = 1791014400;
  const v1Hex =
      '880ab0502dd8adb0d1f54f6f4b4c3aefe0714589a6cb9082ef5a1794a3988a64';
  const v2Body =
      '{"event":"payment.succeeded","payment_id":"AgCKuBm0S5uLPghBo571MQ","amount":40300}';
  const v2Hex =
      'b8626251034d8dfed346e55f64947bc3aadff68e7524f20ec6b6d0d460639c32';

  FlouciWebhookVerifier verifier({int nowSeconds = t}) => FlouciWebhookVerifier(
    privateKey: key,
    now: () => DateTime.fromMillisecondsSinceEpoch(nowSeconds * 1000),
  );

  group('v1', () {
    test('accepts the reference signature', () {
      expect(
        verifier().verifyV1(
          signature: 't=$t,v1=$v1Hex',
          paymentId: 'AgCKuBm0S5uLPghBo571MQ',
          success: 'True',
        ),
        isTrue,
      );
    });

    test('is sensitive to the exact success value', () {
      expect(
        verifier().verifyV1(
          signature: 't=$t,v1=$v1Hex',
          paymentId: 'AgCKuBm0S5uLPghBo571MQ',
          success: 'true',
        ),
        isFalse,
      );
    });

    test('rejects another payment id', () {
      expect(
        verifier().verifyV1(
          signature: 't=$t,v1=$v1Hex',
          paymentId: 'other',
          success: 'True',
        ),
        isFalse,
      );
    });
  });

  group('v2', () {
    test('accepts the reference signature on raw bytes', () {
      expect(
        verifier().verifyV2(
          signature: 't=$t,v1=$v2Hex',
          rawBody: utf8.encode(v2Body),
        ),
        isTrue,
      );
    });

    test('rejects a re-serialized body', () {
      final reserialized = const JsonEncoder.withIndent(
        ' ',
      ).convert(jsonDecode(v2Body));
      expect(
        verifier().verifyV2(
          signature: 't=$t,v1=$v2Hex',
          rawBody: utf8.encode(reserialized),
        ),
        isFalse,
      );
    });
  });

  group('header and replay protection', () {
    test('timestamp within tolerance (300 s)', () {
      expect(
        verifier(
          nowSeconds: t + 299,
        ).verifyV2(signature: 't=$t,v1=$v2Hex', rawBody: utf8.encode(v2Body)),
        isTrue,
      );
    });

    test('timestamp too old', () {
      expect(
        verifier(
          nowSeconds: t + 301,
        ).verifyV2(signature: 't=$t,v1=$v2Hex', rawBody: utf8.encode(v2Body)),
        isFalse,
      );
    });

    test('changing t invalidates the signature', () {
      expect(
        verifier().verifyV2(
          signature: 't=${t + 1},v1=$v2Hex',
          rawBody: utf8.encode(v2Body),
        ),
        isFalse,
      );
    });

    test('malformed or missing headers', () {
      for (final header in [
        null,
        '',
        'v1=$v2Hex',
        't=$t',
        't=abc,v1=$v2Hex',
        'garbage',
      ]) {
        expect(
          verifier().verifyV2(signature: header, rawBody: utf8.encode(v2Body)),
          isFalse,
          reason: '$header',
        );
      }
    });

    test('tolerates spaces and upper-case hex', () {
      expect(
        verifier().verifyV2(
          signature: 't=$t, v1=${v2Hex.toUpperCase()}',
          rawBody: utf8.encode(v2Body),
        ),
        isTrue,
      );
    });

    test('sign() produces what verify accepts', () {
      final v = verifier();
      final header = v.sign(utf8.encode('hello'), timestamp: t);
      expect(header, startsWith('t=$t,v1='));
      expect(
        v.verifyV2(signature: header, rawBody: utf8.encode('hello')),
        isTrue,
      );
    });

    test('empty key is rejected', () {
      expect(
        () => FlouciWebhookVerifier(privateKey: ''),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });

  group('FlouciWebhookEvent', () {
    // Example body from api-reference/payment-webhooks (v2).
    final docExample = {
      'amount': 40300,
      'created': '2026-10-04T10:00:00.120000+00:00',
      'currency': 'TND',
      'developer_tracking_id': 'order-1042',
      'event': 'payment.succeeded',
      'event_id': '3b8e9c1d-5f2a-5c7e-8d4b-2a1f0e9c7b6a',
      'payment_id': 'AgCKuBm0S5uLPghBo571MQ',
      'payment_method': 'card',
    };

    test('parses the documented example', () {
      final e = FlouciWebhookEvent.fromJson(docExample);
      expect(e.succeeded, isTrue);
      expect(e.amount, const Money.millimes(40300));
      expect(e.paymentId, 'AgCKuBm0S5uLPghBo571MQ');
      expect(e.developerTrackingId, 'order-1042');
      expect(e.paymentMethod, 'card');
      expect(e.created, DateTime.utc(2026, 10, 4, 10, 0, 0, 120));
    });

    test('rejects incomplete bodies', () {
      expect(
        () => FlouciWebhookEvent.fromJson({'event': 'payment.failed'}),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });
}
