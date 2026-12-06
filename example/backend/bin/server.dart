import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:tn_payments_core/tn_payments_core.dart';
import 'package:tn_payments_example_backend/env.dart';
import 'package:tn_payments_example_backend/merchant_api.dart';

/// Example merchant backend. By default it talks to the local mock gateway
/// (`packages/mock_gateway`) with the mock keys: no account, no network.
///
/// Settings (environment or `.env` file, see `.env.example`):
/// - PORT (8080)
/// - PUBLIC_URL: how the payer device reaches this server
///   (http://10.0.2.2:8080 from an Android emulator)
/// - WEBHOOK_BASE_URL: how the gateways reach this server
/// - FLOUCI_BASE_URL (http://localhost:8090/flouci = mock)
/// - FLOUCI_PUBLIC_KEY / FLOUCI_PRIVATE_KEY (mock keys by default)
/// - FLOUCI_ACCEPT_CARD (true), FLOUCI_WEBHOOK_VERSION (2)
/// - KONNECT_BASE_URL (http://localhost:8090/konnect/api/v2 = mock)
/// - KONNECT_API_KEY / KONNECT_WALLET_ID (mock values by default)
Future<void> main() async {
  final env = loadEnv();
  final port = int.parse(env['PORT'] ?? '8080');

  final flouciBaseUrl = Uri.parse(
    env['FLOUCI_BASE_URL'] ?? 'http://localhost:8090/flouci',
  );
  final flouciPrivateKey = env['FLOUCI_PRIVATE_KEY'] ?? 'mock_private';
  final konnectBaseUrl = Uri.parse(
    env['KONNECT_BASE_URL'] ?? 'http://localhost:8090/konnect/api/v2',
  );
  final konnectApiKey = env['KONNECT_API_KEY'] ?? 'mock_konnect_key';

  if ((flouciBaseUrl.host != 'localhost' &&
          flouciPrivateKey == 'mock_private') ||
      (konnectBaseUrl.host != 'localhost' &&
          konnectApiKey == 'mock_konnect_key')) {
    stderr.writeln('A gateway URL is not the mock: set real keys in .env');
    exit(64);
  }

  final api = MerchantApi(
    gateways: {
      TnGateway.flouci: FlouciGateway(
        credentials: FlouciCredentials(
          publicKey: env['FLOUCI_PUBLIC_KEY'] ?? 'mock_public',
          privateKey: flouciPrivateKey,
        ),
        baseUrl: flouciBaseUrl,
        acceptCard: (env['FLOUCI_ACCEPT_CARD'] ?? 'true') == 'true',
        webhookVersion: env['FLOUCI_WEBHOOK_VERSION'] == '1'
            ? FlouciWebhookVersion.v1
            : FlouciWebhookVersion.v2,
      ),
      TnGateway.konnect: KonnectGateway(
        credentials: KonnectCredentials(
          apiKey: konnectApiKey,
          receiverWalletId: env['KONNECT_WALLET_ID'] ?? 'mock_wallet',
        ),
        environment: KonnectEnvironment.sandbox,
        baseUrl: konnectBaseUrl,
        // successUrl/failUrl are "ignored if webhook is active and not
        // silent"; the app needs them to close the WebView.
        silentWebhook: true,
      ),
    },
    returnBaseUrl: Uri.parse(env['PUBLIC_URL'] ?? 'http://localhost:$port'),
    webhookBaseUrl: Uri.parse(
      env['WEBHOOK_BASE_URL'] ?? 'http://localhost:$port',
    ),
    flouciWebhookVerifier: FlouciWebhookVerifier(privateKey: flouciPrivateKey),
  );

  final server = await io.serve(
    const Pipeline().addMiddleware(logRequests()).addHandler(api.handler),
    InternetAddress.anyIPv4,
    port,
  );
  stdout.writeln('Merchant backend on http://localhost:${server.port}');
  stdout.writeln('Flouci API : $flouciBaseUrl');
  stdout.writeln('Konnect API: $konnectBaseUrl');
}
