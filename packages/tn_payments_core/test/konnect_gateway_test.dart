import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

void main() {
  final credentials = KonnectCredentials(
    apiKey: 'key_test',
    receiverWalletId: '5f7a209aeb3f76490ac4a3d1',
  );
  final request = PaymentRequest(
    amount: Money.dinars(10),
    successUrl: Uri.parse('https://shop.example/success'),
    failUrl: Uri.parse('https://shop.example/fail'),
    orderId: '1234657',
    webhookUrl: Uri.parse('https://merchant.tech/api/notification_payment'),
    sessionTimeout: const Duration(minutes: 10),
    description: 'Commande 1234657',
    customer: const PaymentCustomer(
      firstName: 'Amel',
      lastName: 'Ben Salah',
      email: 'amel@example.com',
      phoneNumber: '22000000',
    ),
  );

  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  // Response example from initiate-payment.
  final initOk = {
    'payUrl':
        'https://dev.konnect.network/admin/pay?payment_ref=5e870a611631215d633fe083',
    'paymentRef': '60889219a388f75c94a943ec',
  };

  Map<String, Object?> details(
    String status, {
    String? expirationDate,
    String token = 'TND',
  }) => {
    'payment': {
      'id': '5e68ed190a43a43998c6eeba',
      'status': status,
      'amountDue': 0,
      'reachedAmount': 10000,
      'amount': 10000,
      'token': token,
      'convertedAmount': 10000,
      'exchangeRate': 1,
      'expirationDate': expirationDate,
      'orderId': '1234657',
      'type': 'immediate',
      'transactions': <Object>[],
    },
  };

  KonnectGateway gateway(
    MockClientHandler handler, {
    DateTime Function()? now,
    List<KonnectPaymentMethod>? methods,
    bool? silentWebhook,
  }) => KonnectGateway(
    credentials: credentials,
    environment: KonnectEnvironment.sandbox,
    httpClient: MockClient(handler),
    acceptedPaymentMethods: methods,
    checkoutForm: true,
    addPaymentFeesToAmount: true,
    theme: 'dark',
    silentWebhook: silentWebhook,
    now: now,
  );

  group('createPayment', () {
    test('sends the documented request to the sandbox', () async {
      late http.Request sent;
      await gateway(
        (r) async {
          sent = r;
          return json(initOk);
        },
        methods: [KonnectPaymentMethod.bankCard, KonnectPaymentMethod.eDinar],
      ).createPayment(request);

      expect(sent.method, 'POST');
      expect(
        sent.url.toString(),
        'https://api.sandbox.konnect.network/api/v2/payments/init-payment',
      );
      expect(sent.headers['x-api-key'], 'key_test');
      expect(jsonDecode(sent.body), {
        'receiverWalletId': '5f7a209aeb3f76490ac4a3d1',
        'token': 'TND',
        'amount': 10000,
        'type': 'immediate',
        'description': 'Commande 1234657',
        'acceptedPaymentMethods': ['bank_card', 'e-DINAR'],
        'lifespan': 10,
        'checkoutForm': true,
        'addPaymentFeesToAmount': true,
        'firstName': 'Amel',
        'lastName': 'Ben Salah',
        'phoneNumber': '22000000',
        'email': 'amel@example.com',
        'orderId': '1234657',
        'webhook': 'https://merchant.tech/api/notification_payment',
        'successUrl': 'https://shop.example/success',
        'failUrl': 'https://shop.example/fail',
        'theme': 'dark',
      });
    });

    test('production host and optional silentWebhook', () async {
      late http.Request sent;
      final g = KonnectGateway(
        credentials: credentials,
        environment: KonnectEnvironment.production,
        silentWebhook: true,
        httpClient: MockClient((r) async {
          sent = r;
          return json(initOk);
        }),
      );
      await g.createPayment(
        PaymentRequest(
          amount: const Money.millimes(1500),
          successUrl: Uri.parse('https://a.example/ok'),
          failUrl: Uri.parse('https://a.example/ko'),
          sessionTimeout: const Duration(seconds: 61),
        ),
      );
      expect(
        sent.url.toString(),
        'https://api.konnect.network/api/v2/payments/init-payment',
      );
      final body = jsonDecode(sent.body) as Map<String, Object?>;
      expect(body['silentWebhook'], isTrue);
      expect(body['lifespan'], 2); // rounded up to whole minutes
      expect(body.containsKey('acceptedPaymentMethods'), isFalse);
      expect(body.containsKey('webhook'), isFalse);
    });

    test('returns a PaymentSession', () async {
      final session = await gateway(
        (_) async => json(initOk),
      ).createPayment(request);
      expect(session.gateway, TnGateway.konnect);
      expect(session.paymentId, '60889219a388f75c94a943ec');
      expect(session.paymentUrl.queryParameters['payment_ref'], isNotEmpty);
      expect(session.successUrl, request.successUrl);
    });

    test('custom base URL (mock gateway)', () async {
      late Uri url;
      await KonnectGateway(
        credentials: credentials,
        environment: KonnectEnvironment.sandbox,
        baseUrl: Uri.parse('http://localhost:8090/konnect/api/v2'),
        httpClient: MockClient((r) async {
          url = r.url;
          return json(initOk);
        }),
      ).createPayment(request);
      expect(
        url.toString(),
        'http://localhost:8090/konnect/api/v2/payments/init-payment',
      );
    });

    test('401, 400, non-JSON and missing fields', () async {
      expect(
        gateway((_) async => http.Response('', 401)).createPayment(request),
        throwsA(isA<PaymentAuthException>()),
      );
      expect(
        gateway(
          (_) async => json({'message': 'bad'}, 400),
        ).createPayment(request),
        throwsA(
          isA<PaymentGatewayException>().having(
            (e) => e.statusCode,
            'statusCode',
            400,
          ),
        ),
      );
      expect(
        gateway(
          (_) async => http.Response('<html>', 200),
        ).createPayment(request),
        throwsA(isA<PaymentGatewayException>()),
      );
      expect(
        gateway((_) async => json({'payUrl': 'x'})).createPayment(request),
        throwsA(isA<PaymentGatewayException>()),
      );
    });

    test('network failure', () {
      expect(
        gateway(
          (_) async => throw http.ClientException('offline'),
        ).createPayment(request),
        throwsA(isA<PaymentNetworkException>()),
      );
    });
  });

  group('verifyPayment', () {
    test('sends the documented request', () async {
      late http.Request sent;
      await gateway((r) async {
        sent = r;
        return json(details('completed'));
      }).verifyPayment('5e68ed190a43a43998c6eeba');
      expect(sent.method, 'GET');
      expect(
        sent.url.toString(),
        'https://api.sandbox.konnect.network/api/v2/payments/5e68ed190a43a43998c6eeba',
      );
      expect(sent.headers['x-api-key'], 'key_test');
    });

    test('completed is a verified success', () async {
      final r = await gateway(
        (_) async => json(details('completed')),
      ).verifyPayment('p');
      expect(r.status, PaymentStatus.success);
      expect(r.isPaid, isTrue);
      expect(r.amount, Money.dinars(10));
      expect(r.orderId, '1234657');
      expect(r.rawStatus, 'completed');
    });

    test(
      'pending stays pending (failed attempts are not distinguishable)',
      () async {
        final r = await gateway(
          (_) async => json(details('pending')),
        ).verifyPayment('p');
        expect(r.status, PaymentStatus.pending);
      },
    );

    test('pending past expirationDate is expired', () async {
      final now = DateTime.utc(2026, 12, 6, 12);
      final r = await gateway(
        (_) async => json(
          details('pending', expirationDate: '2026-12-06T11:59:00.000Z'),
        ),
        now: () => now,
      ).verifyPayment('p');
      expect(r.status, PaymentStatus.expired);

      final notYet = await gateway(
        (_) async => json(
          details('pending', expirationDate: '2026-12-06T12:10:00.000Z'),
        ),
        now: () => now,
      ).verifyPayment('p');
      expect(notYet.status, PaymentStatus.pending);
    });

    test('unknown status and non-TND amount', () async {
      final r = await gateway(
        (_) async => json(details('weird', token: 'EUR')),
      ).verifyPayment('p');
      expect(r.status, PaymentStatus.unknown);
      expect(r.amount, isNull);
    });

    test('404 and malformed body', () async {
      expect(
        gateway((_) async => http.Response('', 404)).verifyPayment('nope'),
        throwsA(
          isA<PaymentNotFoundException>().having(
            (e) => e.paymentId,
            'paymentId',
            'nope',
          ),
        ),
      );
      expect(
        gateway(
          (_) async => json({'payment': <String, Object?>{}}),
        ).verifyPayment('p'),
        throwsA(isA<PaymentGatewayException>()),
      );
      expect(
        gateway((_) async => json(details('completed'))).verifyPayment(''),
        throwsA(isA<PaymentValidationException>()),
      );
    });
  });

  test('paymentRefFromWebhook', () {
    expect(
      KonnectGateway.paymentRefFromWebhook(
        Uri.parse(
          'https://www.monsite.tn/module/konnect/webhook?payment_ref=5f9498735289e405fc7c18ac',
        ),
      ),
      '5f9498735289e405fc7c18ac',
    );
    expect(
      KonnectGateway.paymentRefFromWebhook(Uri.parse('https://a.example/h')),
      isNull,
    );
  });

  test('credentials are redacted and validated', () {
    expect(credentials.toString(), isNot(contains('key_test')));
    expect(
      () => KonnectCredentials(apiKey: '', receiverWalletId: 'w'),
      throwsA(isA<PaymentValidationException>()),
    );
  });
}
