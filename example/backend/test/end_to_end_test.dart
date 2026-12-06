import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:mock_gateway/mock_gateway.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:test/test.dart';
import 'package:tn_payments_core/tn_payments_core.dart';
import 'package:tn_payments_example_backend/merchant_api.dart';

/// Full flow over loopback HTTP, without any gateway account:
/// app → merchant backend → mock Flouci → payment page → redirect →
/// webhook (signed) → verification.
void main() {
  late HttpServer mockServer;
  late HttpServer merchantServer;
  late MockGateway mock;
  late MerchantApi api;
  late Uri merchant;
  final client = http.Client();

  for (final version in FlouciWebhookVersion.values) {
    group('webhook ${version.name}', () {
      setUp(() async {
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
          gateway: FlouciGateway(
            credentials: FlouciCredentials(
              publicKey: 'mock_public',
              privateKey: 'mock_private',
            ),
            baseUrl: mock.config.link('/flouci'),
            acceptCard: true,
            webhookVersion: version,
          ),
          returnBaseUrl: merchant,
          webhookBaseUrl: merchant,
          webhookVerifier: FlouciWebhookVerifier(privateKey: 'mock_private'),
          log: (_) {},
        );
        io.serveRequests(merchantServer, api.handler);
      });

      tearDown(() async {
        await mockServer.close(force: true);
        await merchantServer.close(force: true);
      });

      Future<PaymentSession> createPayment(int millimes) async {
        final res = await client.post(
          merchant.resolve('/payments'),
          body: jsonEncode({'amountMillimes': millimes, 'orderId': 'A-1'}),
        );
        expect(res.statusCode, 201, reason: res.body);
        return PaymentSession.fromJson(
          jsonDecode(res.body) as Map<String, Object?>,
        );
      }

      /// What the WebView does: open the page and press a button.
      Future<Uri> pressButton(PaymentSession session, String button) async {
        final page = await client.get(session.paymentUrl);
        expect(page.body, contains('Payer'));
        expect(page.body, contains('Échouer'));
        final request = http.Request(
          'POST',
          Uri.parse('${session.paymentUrl}/$button'),
        )..followRedirects = false;
        final res = await client.send(request);
        expect(res.statusCode, 303);
        return Uri.parse(res.headers['location']!);
      }

      Future<PaymentResult> verify(PaymentSession session) async {
        final res = await client.get(
          merchant.resolve('/payments/${session.paymentId}'),
        );
        expect(res.statusCode, 200, reason: res.body);
        return PaymentResult.fromJson(
          jsonDecode(res.body) as Map<String, Object?>,
        );
      }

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
        expect(api.webhooks.single.version, version.number);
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

  group('backend safety', () {
    setUp(() async {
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
        gateway: FlouciGateway(
          credentials: FlouciCredentials(
            publicKey: 'mock_public',
            privateKey: 'mock_private',
          ),
          baseUrl: mock.config.link('/flouci'),
        ),
        returnBaseUrl: merchant,
        webhookBaseUrl: merchant,
        webhookVerifier: FlouciWebhookVerifier(privateKey: 'mock_private'),
        log: (_) {},
      );
      io.serveRequests(merchantServer, api.handler);
    });

    tearDown(() async {
      await mockServer.close(force: true);
      await merchantServer.close(force: true);
    });

    test('forged webhook is rejected', () async {
      final res = await client.get(
        merchant.resolve('/webhooks/flouci?payment_id=x&success=True'),
        headers: {'X-Flouci-Signature': 't=1,v1=deadbeef'},
      );
      expect(res.statusCode, 401);
      expect(api.webhooks, isEmpty);
    });

    test('invalid amount and unknown payment', () async {
      final bad = await client.post(
        merchant.resolve('/payments'),
        body: jsonEncode({'amountMillimes': 0}),
      );
      expect(bad.statusCode, 400);
      final missing = await client.get(merchant.resolve('/payments/nope'));
      expect(missing.statusCode, 404);
    });

    test('wrong keys surface as 502', () async {
      final wrong = MerchantApi(
        gateway: FlouciGateway(
          credentials: FlouciCredentials(publicKey: 'a', privateKey: 'b'),
          baseUrl: mock.config.link('/flouci'),
        ),
        returnBaseUrl: merchant,
        log: (_) {},
      );
      final server = await io.serve(
        wrong.handler,
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => server.close(force: true));
      final res = await client.post(
        Uri.parse('http://127.0.0.1:${server.port}/payments'),
        body: jsonEncode({'amountMillimes': 1000}),
      );
      expect(res.statusCode, 502);
    });
  });
}
