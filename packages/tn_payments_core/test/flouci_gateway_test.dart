import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  final credentials = FlouciCredentials(
    publicKey: 'pub_test',
    privateKey: 'priv_test',
  );
  final request = PaymentRequest(
    amount: Money.dinars(40, 300),
    successUrl: Uri.parse('https://shop.example/success'),
    failUrl: Uri.parse('https://shop.example/fail'),
    orderId: 'order-1042',
    webhookUrl: Uri.parse('https://shop.example/webhook'),
    sessionTimeout: const Duration(minutes: 20),
  );

  http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  // Response example from api-reference/generate-transaction.
  final generateOk = {
    'result': {
      'success': true,
      'payment_id': 'AgCKuBm0S5uLPghBo571MQ',
      'link': 'https://checkout.flouci.com/company_name/AgCKuBm0S5uLPghBo571MQ',
      'developer_tracking_id': 'order-1042',
    },
    'name': 'developers',
    'code': 0,
    'version': 'v2',
  };

  // Response example from api-reference/verify-transaction.
  Map<String, Object?> verifyOk(String status) => {
    'success': true,
    'result': {
      'type': 'wallet',
      'amount': 1250,
      'status': status,
      'details': {'order_number': '1', 'approval_code': '182848'},
      'developer_tracking_id': 'your_internal_tracking_id',
      'settlement_status': 'AVAILABLE',
    },
    'status_code': 200,
    'name': 'developers',
    'code': 0,
    'version': '2.0.0',
  };

  group('createPayment', () {
    test('sends the documented request', () async {
      late http.Request sent;
      final gateway = FlouciGateway(
        credentials: credentials,
        acceptCard: true,
        webhookVersion: FlouciWebhookVersion.v2,
        httpClient: MockClient((r) async {
          sent = r;
          return jsonResponse(generateOk);
        }),
      );

      await gateway.createPayment(request);

      expect(sent.method, 'POST');
      expect(
        sent.url.toString(),
        'https://developers.flouci.com/api/v2/generate_payment',
      );
      expect(sent.headers['Authorization'], 'Bearer pub_test:priv_test');
      expect(sent.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(sent.body), {
        'amount': '40300',
        'success_link': 'https://shop.example/success',
        'fail_link': 'https://shop.example/fail',
        'accept_card': true,
        'developer_tracking_id': 'order-1042',
        'session_timeout_secs': 1200,
        'webhook': 'https://shop.example/webhook',
        'webhook_version': 2,
      });
    });

    test('omits optional fields', () async {
      late Map<String, Object?> body;
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((r) async {
          body = jsonDecode(r.body) as Map<String, Object?>;
          return jsonResponse(generateOk);
        }),
      );
      await gateway.createPayment(
        PaymentRequest(
          amount: const Money.millimes(500),
          successUrl: Uri.parse('https://a.example/ok'),
          failUrl: Uri.parse('https://a.example/ko'),
        ),
      );
      expect(body.keys, ['amount', 'success_link', 'fail_link', 'accept_card']);
      expect(body['accept_card'], isFalse);
    });

    test('returns a PaymentSession', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => jsonResponse(generateOk)),
      );
      final session = await gateway.createPayment(request);
      expect(session.gateway, TnGateway.flouci);
      expect(session.paymentId, 'AgCKuBm0S5uLPghBo571MQ');
      expect(
        session.paymentUrl.toString(),
        'https://checkout.flouci.com/company_name/AgCKuBm0S5uLPghBo571MQ',
      );
      expect(session.successUrl, request.successUrl);
      expect(session.failUrl, request.failUrl);
    });

    test('honours a custom base URL (mock gateway)', () async {
      late Uri url;
      final gateway = FlouciGateway(
        credentials: credentials,
        baseUrl: Uri.parse('http://localhost:8090/flouci'),
        httpClient: MockClient((r) async {
          url = r.url;
          return jsonResponse(generateOk);
        }),
      );
      await gateway.createPayment(request);
      expect(
        url.toString(),
        'http://localhost:8090/flouci/api/v2/generate_payment',
      );
    });

    test('documented 400 error body', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient(
          (_) async => jsonResponse({
            'result': {'status': 400, 'message': 'Bad Request'},
          }, 400),
        ),
      );
      expect(
        gateway.createPayment(request),
        throwsA(
          isA<PaymentGatewayException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.message, 'message', contains('Bad Request')),
        ),
      );
    });

    test('400 embedded in a 200 response is still an error', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient(
          (_) async => jsonResponse({
            'result': {'status': 400, 'message': 'Bad Request'},
          }),
        ),
      );
      expect(
        gateway.createPayment(request),
        throwsA(isA<PaymentGatewayException>()),
      );
    });

    test('401 becomes PaymentAuthException without leaking keys', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => http.Response('nope', 401)),
      );
      await expectLater(
        gateway.createPayment(request),
        throwsA(
          isA<PaymentAuthException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.toString(), 'toString', isNot(contains('priv'))),
        ),
      );
    });

    test('non-JSON 200 response', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => http.Response('<html>', 200)),
      );
      expect(
        gateway.createPayment(request),
        throwsA(isA<PaymentGatewayException>()),
      );
    });

    test('success=false', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient(
          (_) async => jsonResponse({
            'result': {'success': false},
          }),
        ),
      );
      expect(
        gateway.createPayment(request),
        throwsA(isA<PaymentGatewayException>()),
      );
    });

    test('network failure', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => throw http.ClientException('DNS')),
      );
      expect(
        gateway.createPayment(request),
        throwsA(isA<PaymentNetworkException>()),
      );
    });

    test('timeout', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        timeout: const Duration(milliseconds: 10),
        httpClient: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return jsonResponse(generateOk);
        }),
      );
      expect(
        gateway.createPayment(request),
        throwsA(isA<PaymentNetworkException>()),
      );
    });
  });

  group('verifyPayment', () {
    test('sends the documented request', () async {
      late http.Request sent;
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((r) async {
          sent = r;
          return jsonResponse(verifyOk('SUCCESS'));
        }),
      );
      await gateway.verifyPayment('AgCKuBm0S5uLPghBo571MQ');
      expect(sent.method, 'GET');
      expect(
        sent.url.toString(),
        'https://developers.flouci.com/api/v2/verify_payment/AgCKuBm0S5uLPghBo571MQ',
      );
      expect(sent.headers['Authorization'], 'Bearer pub_test:priv_test');
    });

    test('encodes the payment id as a path segment', () async {
      late Uri url;
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((r) async {
          url = r.url;
          return jsonResponse(verifyOk('PENDING'));
        }),
      );
      await gateway.verifyPayment('a/b?c');
      expect(url.pathSegments.last, 'a/b?c');
      expect(url.query, isEmpty);
    });

    test('parses the documented response', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => jsonResponse(verifyOk('SUCCESS'))),
      );
      final result = await gateway.verifyPayment('abc');
      expect(result.status, PaymentStatus.success);
      expect(result.verified, isTrue);
      expect(result.isPaid, isTrue);
      expect(result.amount, const Money.millimes(1250));
      expect(result.rawStatus, 'SUCCESS');
      expect(result.orderId, 'your_internal_tracking_id');
    });

    const mapping = {
      'SUCCESS': PaymentStatus.success,
      'PENDING': PaymentStatus.pending,
      'EXPIRED': PaymentStatus.expired,
      'FAILURE': PaymentStatus.failed,
      'PREAUTH_SUCCESS': PaymentStatus.unknown,
      'SYSTEM_FAILURE': PaymentStatus.unknown,
      'SOMETHING_NEW': PaymentStatus.unknown,
    };
    mapping.forEach((raw, expected) {
      test('maps $raw', () async {
        final gateway = FlouciGateway(
          credentials: credentials,
          httpClient: MockClient((_) async => jsonResponse(verifyOk(raw))),
        );
        final result = await gateway.verifyPayment('abc');
        expect(result.status, expected);
        expect(result.rawStatus, raw);
      });
    });

    test('documented 404 body', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient(
          (_) async => jsonResponse({
            'result': {'status': 404, 'message': 'Payment not found'},
          }, 404),
        ),
      );
      expect(
        gateway.verifyPayment('missing'),
        throwsA(
          isA<PaymentNotFoundException>().having(
            (e) => e.paymentId,
            'paymentId',
            'missing',
          ),
        ),
      );
    });

    test('empty id', () {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => jsonResponse(verifyOk('SUCCESS'))),
      );
      expect(
        gateway.verifyPayment(''),
        throwsA(isA<PaymentValidationException>()),
      );
    });

    test('500 error', () async {
      final gateway = FlouciGateway(
        credentials: credentials,
        httpClient: MockClient((_) async => http.Response('boom', 500)),
      );
      expect(
        gateway.verifyPayment('abc'),
        throwsA(
          isA<PaymentGatewayException>().having(
            (e) => e.responseBody,
            'body',
            'boom',
          ),
        ),
      );
    });
  });

  test('credentials are redacted and validated', () {
    expect(credentials.toString(), isNot(contains('priv_test')));
    expect(
      () => FlouciCredentials(publicKey: 'a', privateKey: ''),
      throwsA(isA<PaymentValidationException>()),
    );
  });

  test('close leaves an injected client open', () async {
    final client = MockClient((_) async => jsonResponse(generateOk));
    FlouciGateway(credentials: credentials, httpClient: client).close();
    await client.get(Uri.parse('https://still-open.example'));
  });
}
