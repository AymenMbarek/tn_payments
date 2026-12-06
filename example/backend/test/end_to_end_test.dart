import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mock_gateway/mock_gateway.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';
import 'package:tn_payments_example_backend/merchant_api.dart';

/// Full flow over loopback HTTP, without any gateway account:
/// app → merchant backend → mock gateway → payment page → redirect →
/// webhook → verification.
void main() {
  late HttpServer mockServer;
  late HttpServer merchantServer;
  late MockGateway mock;
  late MerchantApi api;
  late Uri merchant;
  final client = http.Client();

  FlouciGateway flouci({
    FlouciWebhookVersion version = FlouciWebhookVersion.v2,
    String privateKey = 'mock_private',
  }) => FlouciGateway(
    credentials: FlouciCredentials(
      publicKey: 'mock_public',
      privateKey: privateKey,
    ),
    baseUrl: mock.config.link('/flouci'),
    acceptCard: true,
    webhookVersion: version,
  );

  KonnectGateway konnect({String apiKey = 'mock_konnect_key'}) =>
      KonnectGateway(
        credentials: KonnectCredentials(
          apiKey: apiKey,
          receiverWalletId: 'mock_wallet',
        ),
        environment: KonnectEnvironment.sandbox,
        baseUrl: mock.config.link('/konnect/api/v2'),
        silentWebhook: true,
      );

  Future<void> start(Map<TnGateway, PaymentGateway> Function() gateways) async {
    mockServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    mock = MockGateway(
      MockGatewayConfig(
        publicUrl: Uri.parse('http://127.0.0.1:${mockServer.port}'),
        log: (_) {},
      ),
    );
    io.serveRequests(mockServer, mock.handler);

    merchantServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    merchant = Uri.parse('http://127.0.0.1:${merchantServer.port}');
    api = MerchantApi(
      gateways: gateways(),
      returnBaseUrl: merchant,
      webhookBaseUrl: merchant,
      flouciWebhookVerifier: FlouciWebhookVerifier(privateKey: 'mock_private'),
      log: (_) {},
    );
    io.serveRequests(merchantServer, api.handler);
  }

  Future<void> stop() async {
    await mockServer.close(force: true);
    await merchantServer.close(force: true);
  }

  Future<PaymentSession> createPayment(int millimes, {String? gateway}) async {
    final res = await client.post(
      merchant.resolve('/payments'),
      body: jsonEncode({
        'amountMillimes': millimes,
        'orderId': 'A-1',
        'gateway': ?gateway,
      }),
    );
    expect(res.statusCode, 201, reason: res.body);
    return PaymentSession.fromJson(
      jsonDecode(res.body) as Map<String, Object?>,
    );
  }

  /// What the WebView does: open the page and press a button.
  Future<Uri> pressButton(PaymentSession session, String button) async {
    final page = await client.get(session.paymentUrl);
    expect(page.statusCode, 200);
    expect(page.body, contains('Payer'));
    expect(page.body, contains('Échouer'));
    final action = switch (session.gateway) {
      TnGateway.konnect => mock.config.link(
        '/konnect/pay/${session.paymentId}/$button',
      ),
      _ => Uri.parse('${session.paymentUrl}/$button'),
    };
    final request = http.Request('POST', action)..followRedirects = false;
    final res = await client.send(request);
    expect(res.statusCode, 303);
    return Uri.parse(res.headers['location']!);
  }

  Future<PaymentResult> verify(PaymentSession session) async {
    final res = await client.get(
      merchant.resolve('/payments/${session.paymentId}'),
    );
    expect(res.statusCode, 200, reason: res.body);
    return PaymentResult.fromJson(jsonDecode(res.body) as Map<String, Object?>);
  }

  for (final version in FlouciWebhookVersion.values) {
    group('Flouci, webhook ${version.name}', () {
      setUp(() => start(() => {TnGateway.flouci: flouci(version: version)}));
      tearDown(stop);

      test('successful payment', () async {
        final session = await createPayment(40300);
        expect(session.gateway, TnGateway.flouci);

        expect((await verify(session)).status, PaymentStatus.pending);

        final redirect = await pressButton(session, 'pay');
        expect(redirect, session.successUrl);

        final result = await verify(session);
        expect(result.isPaid, isTrue);
        expect(result.amount, const Money.millimes(40300));
        expect(result.orderId, 'A-1');

        await mock.flushWebhooks();
        expect(api.webhooks.single.result.paymentId, session.paymentId);
        expect(api.webhooks.single.result.status, PaymentStatus.success);
        expect(api.webhooks.single.source, 'flouci-${version.name}');
      });

      test('failed payment', () async {
        final session = await createPayment(1000);
        final redirect = await pressButton(session, 'fail');
        expect(redirect, session.failUrl);
        expect((await verify(session)).status, PaymentStatus.failed);
        await mock.flushWebhooks();
        expect(api.webhooks.single.result.status, PaymentStatus.failed);
      });
    });
  }

  group('Konnect', () {
    setUp(
      () => start(
        () => {TnGateway.flouci: flouci(), TnGateway.konnect: konnect()},
      ),
    );
    tearDown(stop);

    test('successful payment', () async {
      final session = await createPayment(40300, gateway: 'konnect');
      expect(session.gateway, TnGateway.konnect);
      expect(session.paymentUrl.queryParameters['payment_ref'], isNotEmpty);

      expect((await verify(session)).status, PaymentStatus.pending);

      final redirect = await pressButton(session, 'pay');
      expect(redirect, session.successUrl);

      final result = await verify(session);
      expect(result.isPaid, isTrue);
      expect(result.gateway, TnGateway.konnect);
      expect(result.amount, const Money.millimes(40300));
      expect(result.orderId, 'A-1');
      expect(result.rawStatus, 'completed');

      await mock.flushWebhooks();
      expect(api.webhooks.single.source, 'konnect');
      expect(api.webhooks.single.result.paymentId, session.paymentId);
      expect(api.webhooks.single.result.status, PaymentStatus.success);
    });

    test(
      'failed attempt: redirect to failUrl, payment stays pending',
      () async {
        final session = await createPayment(1000, gateway: 'konnect');
        final redirect = await pressButton(session, 'fail');
        expect(redirect, session.failUrl);
        // Documented: "pending: Payment has failed or hasn't been attempted".
        expect((await verify(session)).status, PaymentStatus.pending);
        await mock.flushWebhooks();
        expect(api.webhooks.single.result.status, PaymentStatus.pending);
      },
    );

    test('both gateways side by side', () async {
      final f = await createPayment(1000);
      final k = await createPayment(2000, gateway: 'konnect');
      expect(f.gateway, TnGateway.flouci);
      expect(k.gateway, TnGateway.konnect);
      expect((await verify(f)).gateway, TnGateway.flouci);
      expect((await verify(k)).amount, const Money.millimes(2000));
    });

    test('webhook without payment_ref, or unknown, is rejected', () async {
      final none = await client.get(merchant.resolve('/webhooks/konnect'));
      expect(none.statusCode, 400);
      final unknown = await client.get(
        merchant.resolve('/webhooks/konnect?payment_ref=nope'),
      );
      expect(unknown.statusCode, 404);
      expect(api.webhooks, isEmpty);
    });
  });

  group('backend safety', () {
    setUp(() => start(() => {TnGateway.flouci: flouci()}));
    tearDown(stop);

    test('forged Flouci webhook is rejected', () async {
      final res = await client.get(
        merchant.resolve('/webhooks/flouci?payment_id=x&success=True'),
        headers: {'X-Flouci-Signature': 't=1,v1=deadbeef'},
      );
      expect(res.statusCode, 401);
      expect(api.webhooks, isEmpty);
    });

    test('invalid amount, unknown payment, unconfigured gateway', () async {
      final bad = await client.post(
        merchant.resolve('/payments'),
        body: jsonEncode({'amountMillimes': 0}),
      );
      expect(bad.statusCode, 400);
      final missing = await client.get(merchant.resolve('/payments/nope'));
      expect(missing.statusCode, 404);
      for (final gateway in ['konnect', 'paypal']) {
        final res = await client.post(
          merchant.resolve('/payments'),
          body: jsonEncode({'amountMillimes': 1000, 'gateway': gateway}),
        );
        expect(res.statusCode, 400, reason: gateway);
      }
    });

    test('wrong keys surface as 502', () async {
      final wrong = MerchantApi(
        gateways: {
          TnGateway.flouci: flouci(privateKey: 'b'),
          TnGateway.konnect: konnect(apiKey: 'wrong'),
        },
        returnBaseUrl: merchant,
        log: (_) {},
      );
      final server = await io.serve(
        wrong.handler,
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => server.close(force: true));
      for (final gateway in ['flouci', 'konnect']) {
        final res = await client.post(
          Uri.parse('http://127.0.0.1:${server.port}/payments'),
          body: jsonEncode({'amountMillimes': 1000, 'gateway': gateway}),
        );
        expect(res.statusCode, 502, reason: gateway);
      }
    });
  });
}
