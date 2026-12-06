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
/// - WEBHOOK_BASE_URL: how the gateway reaches this server
/// - FLOUCI_BASE_URL (http://localhost:8090/flouci = mock)
/// - FLOUCI_PUBLIC_KEY / FLOUCI_PRIVATE_KEY (mock keys by default)
/// - FLOUCI_ACCEPT_CARD (true), FLOUCI_WEBHOOK_VERSION (2)
Future<void> main() async {
  final env = loadEnv();
  final port = int.parse(env['PORT'] ?? '8080');
  final flouciBaseUrl = Uri.parse(
    env['FLOUCI_BASE_URL'] ?? 'http://localhost:8090/flouci',
  );
  final privateKey = env['FLOUCI_PRIVATE_KEY'] ?? 'mock_private';

  if (flouciBaseUrl.host != 'localhost' && privateKey == 'mock_private') {
    stderr.writeln('FLOUCI_BASE_URL is not the mock: set real keys in .env');
    exit(64);
  }

  final gateway = FlouciGateway(
    credentials: FlouciCredentials(
      publicKey: env['FLOUCI_PUBLIC_KEY'] ?? 'mock_public',
      privateKey: privateKey,
    ),
    baseUrl: flouciBaseUrl,
    acceptCard: (env['FLOUCI_ACCEPT_CARD'] ?? 'true') == 'true',
    webhookVersion: env['FLOUCI_WEBHOOK_VERSION'] == '1'
        ? FlouciWebhookVersion.v1
        : FlouciWebhookVersion.v2,
  );
  final api = MerchantApi(
    gateway: gateway,
    returnBaseUrl: Uri.parse(env['PUBLIC_URL'] ?? 'http://localhost:$port'),
    webhookBaseUrl: Uri.parse(
      env['WEBHOOK_BASE_URL'] ?? 'http://localhost:$port',
    ),
    webhookVerifier: FlouciWebhookVerifier(privateKey: privateKey),
  );

  final server = await io.serve(
    const Pipeline().addMiddleware(logRequests()).addHandler(api.handler),
    InternetAddress.anyIPv4,
    port,
  );
  stdout.writeln('Merchant backend on http://localhost:${server.port}');
  stdout.writeln('Flouci API: $flouciBaseUrl');
}
