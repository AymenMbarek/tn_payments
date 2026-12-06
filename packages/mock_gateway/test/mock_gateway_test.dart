import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mock_gateway/mock_gateway.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late MockGateway mock;
  late List<http.Request> webhooks;
  late DateTime now;

  setUp(() {
    webhooks = [];
    now = DateTime.utc(2026, 12, 6, 10);
    mock = MockGateway(
      MockGatewayConfig(
        publicUrl: Uri.parse('http://10.0.2.2:8090'),
        flouciPrivateKey: 'test_private_token',
        flouciPublicKey: 'pub',
        webhookClient: MockClient((r) async {
          webhooks.add(r);
          return http.Response('ok', 200);
        }),
        now: () => now,
        log: (_) {},
      ),
    );
  });

  Future<Response> call(
    String method,
    String path, {
    Object? json,
    Map<String, String> headers = const {},
  }) async {
    final response = await mock.handler(
      Request(
        method,
        Uri.parse('http://localhost:8090$path'),
        body: json == null ? null : jsonEncode(json),
        headers: headers,
      ),
    );
    return response;
  }

  Future<Map<String, Object?>> body(Response r) async =>
      jsonDecode(await r.readAsString()) as Map<String, Object?>;

  group('Flouci', () {
    const auth = {'authorization': 'Bearer pub:test_private_token'};

    Future<Map<String, Object?>> create([Map<String, Object?>? extra]) async {
      final r = await call(
        'POST',
        '/flouci/api/v2/generate_payment',
        headers: auth,
        json: {
          'amount': '40300',
          'success_link': 'https://shop.example/success',
          'fail_link': 'https://shop.example/fail',
          'developer_tracking_id': 'order-1',
          ...?extra,
        },
      );
      expect(r.statusCode, 200);
      return body(r);
    }

    test('generate_payment returns the documented shape', () async {
      final json = await create();
      final result = json['result']! as Map<String, Object?>;
      expect(result['success'], isTrue);
      expect(result['payment_id'], isA<String>());
      expect(
        result['link'],
        'http://10.0.2.2:8090/flouci/checkout/${result['payment_id']}',
      );
      expect(result['developer_tracking_id'], 'order-1');
      expect(json['version'], 'v2');
    });

    test('rejects wrong keys with 401', () async {
      final r = await call(
        'POST',
        '/flouci/api/v2/generate_payment',
        headers: {'authorization': 'Bearer pub:wrong'},
        json: {'amount': '1'},
      );
      expect(r.statusCode, 401);
    });

    test('documented 400 for invalid input', () async {
      for (final bad in <Map<String, Object?>>[
        {'amount': 40300}, // must be a string
        {'amount': '0'},
        {'amount': '12.5'},
        {'success_link': 'not a url'},
        {'webhook_version': 3},
      ]) {
        final r = await call(
          'POST',
          '/flouci/api/v2/generate_payment',
          headers: auth,
          json: {
            'amount': '1000',
            'success_link': 'https://a.example/ok',
            'fail_link': 'https://a.example/ko',
            ...bad,
          },
        );
        expect(r.statusCode, 400, reason: '$bad');
        expect(await body(r), {
          'result': {'status': 400, 'message': 'Bad Request'},
        });
      }
    });

    test('verify: PENDING, then SUCCESS after Payer, with redirect', () async {
      final id = ((await create())['result']! as Map)['payment_id'] as String;

      var v = await body(
        await call('GET', '/flouci/api/v2/verify_payment/$id', headers: auth),
      );
      expect((v['result']! as Map)['status'], 'PENDING');

      final page = await call('GET', '/flouci/checkout/$id');
      final html = await page.readAsString();
      expect(html, contains('40,300 DT'));
      expect(html, contains('Payer'));
      expect(html, contains('Échouer'));

      final pay = await call('POST', '/flouci/checkout/$id/pay');
      expect(pay.statusCode, 303);
      expect(pay.headers['location'], 'https://shop.example/success');

      v = await body(
        await call('GET', '/flouci/api/v2/verify_payment/$id', headers: auth),
      );
      final result = v['result']! as Map;
      expect(v['success'], isTrue);
      expect(result['status'], 'SUCCESS');
      expect(result['amount'], 40300);
      expect(result['developer_tracking_id'], 'order-1');

      // A second click does not change the outcome.
      final again = await call('POST', '/flouci/checkout/$id/fail');
      expect(again.statusCode, 200);
    });

    test('Échouer gives FAILURE and redirects to fail_link', () async {
      final id = ((await create())['result']! as Map)['payment_id'] as String;
      final fail = await call('POST', '/flouci/checkout/$id/fail');
      expect(fail.headers['location'], 'https://shop.example/fail');
      final v = await body(
        await call('GET', '/flouci/api/v2/verify_payment/$id', headers: auth),
      );
      expect((v['result']! as Map)['status'], 'FAILURE');
    });

    test('session timeout gives EXPIRED', () async {
      final id =
          ((await create({'session_timeout_secs': 60}))['result']!
                  as Map)['payment_id']
              as String;
      now = now.add(const Duration(seconds: 61));
      final v = await body(
        await call('GET', '/flouci/api/v2/verify_payment/$id', headers: auth),
      );
      expect((v['result']! as Map)['status'], 'EXPIRED');
      final pay = await call('POST', '/flouci/checkout/$id/pay');
      expect(pay.statusCode, 200); // no redirect once expired
    });

    test('documented 404', () async {
      final r = await call(
        'GET',
        '/flouci/api/v2/verify_payment/missing',
        headers: auth,
      );
      expect(r.statusCode, 404);
      expect(await body(r), {
        'result': {'status': 404, 'message': 'Payment not found'},
      });
    });

    test('webhook v1: signed GET with payment_id and success=True', () async {
      final id =
          ((await create({
                'webhook': 'https://shop.example/hook?shop=1',
              }))['result']!
              as Map)['payment_id'];
      await call('POST', '/flouci/checkout/$id/pay');
      await mock.flushWebhooks();

      final hook = webhooks.single;
      expect(hook.method, 'GET');
      expect(hook.url.queryParameters, {
        'shop': '1',
        'payment_id': id,
        'success': 'True',
      });
      final t = now.millisecondsSinceEpoch ~/ 1000;
      expect(
        hook.headers['X-Flouci-Signature'],
        mock.flouci.signature(utf8.encode('payment_id=$id&success=True'), t),
      );
    });

    test('webhook v2: signed POST JSON', () async {
      final id =
          ((await create({
                'webhook': 'https://shop.example/hook',
                'webhook_version': 2,
                'accept_card': true,
              }))['result']!
              as Map)['payment_id'];
      await call('POST', '/flouci/checkout/$id/pay');
      await mock.flushWebhooks();

      final hook = webhooks.single;
      expect(hook.method, 'POST');
      expect(hook.headers['X-Flouci-Event'], 'payment.succeeded');
      final json = jsonDecode(hook.body) as Map<String, Object?>;
      expect(json['payment_id'], id);
      expect(json['amount'], 40300);
      expect(json['currency'], 'TND');
      expect(json['payment_method'], 'card');
      final t = now.millisecondsSinceEpoch ~/ 1000;
      expect(
        hook.headers['X-Flouci-Signature'],
        mock.flouci.signature(hook.bodyBytes, t),
      );
    });

    test('signature matches the reference HMAC vector', () {
      // Same vector as tn_payments_core tests, computed with Python hmac.
      expect(
        mock.flouci.signature(
          utf8.encode('payment_id=AgCKuBm0S5uLPghBo571MQ&success=True'),
          1791014400,
        ),
        't=1791014400,v1=880ab0502dd8adb0d1f54f6f4b4c3aefe0714589a6cb9082ef5a1794a3988a64',
      );
    });
  });

  group('Konnect', () {
    const auth = {'x-api-key': 'mock_konnect_key'};

    Future<String> init([Map<String, Object?>? extra]) async {
      final r = await call(
        'POST',
        '/konnect/api/v2/payments/init-payment',
        headers: auth,
        json: {
          'receiverWalletId': '5f7a209aeb3f76490ac4a3d1',
          'amount': 10000,
          'orderId': '1234657',
          ...?extra,
        },
      );
      expect(r.statusCode, 200);
      final json = await body(r);
      expect(
        json['payUrl'],
        'http://10.0.2.2:8090/konnect/pay?payment_ref=${json['paymentRef']}',
      );
      return json['paymentRef']! as String;
    }

    Future<Map<String, Object?>> details(String id) async {
      final r = await call(
        'GET',
        '/konnect/api/v2/payments/$id',
        headers: auth,
      );
      expect(r.statusCode, 200);
      return (await body(r))['payment']! as Map<String, Object?>;
    }

    test('init + details: pending then completed', () async {
      final id = await init();
      var p = await details(id);
      expect(p['status'], 'pending');
      expect(p['amount'], 10000);
      expect(p['token'], 'TND');
      expect(p['orderId'], '1234657');

      final html = await (await call(
        'GET',
        '/konnect/pay?payment_ref=$id',
      )).readAsString();
      expect(html, contains('10,000 DT'));

      await call('POST', '/konnect/pay/$id/pay');
      p = await details(id);
      expect(p['status'], 'completed');
      expect(p['reachedAmount'], 10000);
      expect(p['amountDue'], 0);
      expect(
        (p['transactions']! as List).single,
        containsPair('status', 'success'),
      );
    });

    test('failed attempt keeps status pending', () async {
      final id = await init();
      await call('POST', '/konnect/pay/$id/fail');
      final p = await details(id);
      expect(p['status'], 'pending');
      expect(
        (p['transactions']! as List).single,
        containsPair('status', 'failure'),
      );
    });

    test('auth, validation and 404', () async {
      expect(
        (await call(
          'POST',
          '/konnect/api/v2/payments/init-payment',
          json: {},
        )).statusCode,
        401,
      );
      expect(
        (await call(
          'POST',
          '/konnect/api/v2/payments/init-payment',
          headers: auth,
          json: {'amount': 10},
        )).statusCode,
        400,
      );
      expect(
        (await call(
          'GET',
          '/konnect/api/v2/payments/nope',
          headers: auth,
        )).statusCode,
        404,
      );
    });

    test(
      'webhook GET ?payment_ref=, no redirect when webhook is not silent',
      () async {
        final id = await init({
          'webhook': 'https://shop.example/konnect-hook',
          'successUrl': 'https://shop.example/ok',
        });
        final r = await call('POST', '/konnect/pay/$id/pay');
        expect(r.statusCode, 200); // successUrl ignored (documented)
        await mock.flushWebhooks();
        expect(webhooks.single.method, 'GET');
        expect(webhooks.single.url.queryParameters['payment_ref'], id);
      },
    );

    test('redirects to successUrl without webhook', () async {
      final id = await init({'successUrl': 'https://shop.example/ok'});
      final r = await call('POST', '/konnect/pay/$id/pay');
      expect(r.statusCode, 303);
      expect(r.headers['location'], 'https://shop.example/ok');
    });

    test('lifespan expiry', () async {
      final id = await init({'lifespan': 10});
      now = now.add(const Duration(minutes: 11));
      final r = await call('POST', '/konnect/pay/$id/pay');
      expect(r.statusCode, 200);
      expect((await details(id))['status'], 'pending');
    });
  });

  test('health and index', () async {
    expect((await call('GET', '/health')).statusCode, 200);
    expect(await (await call('GET', '/')).readAsString(), contains('/flouci'));
  });
}
