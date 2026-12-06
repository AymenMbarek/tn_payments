import 'package:http/http.dart' as http;

/// Settings of the mock gateway.
class MockGatewayConfig {
  /// Creates a configuration.
  MockGatewayConfig({
    required this.publicUrl,
    this.flouciPublicKey = 'mock_public',
    this.flouciPrivateKey = 'mock_private',
    this.konnectApiKey = 'mock_konnect_key',
    http.Client? webhookClient,
    DateTime Function()? now,
    this.log = print,
  }) : webhookClient = webhookClient ?? http.Client(),
       now = now ?? DateTime.now;

  /// Base URL the payer's device uses to reach this mock (payment links).
  /// For an Android emulator talking to the host: `http://10.0.2.2:8090`.
  final Uri publicUrl;

  /// Expected Flouci public key.
  final String flouciPublicKey;

  /// Expected Flouci private key, also the webhook signing secret.
  final String flouciPrivateKey;

  /// Expected Konnect `x-api-key`.
  final String konnectApiKey;

  /// Client used to call merchant webhooks.
  final http.Client webhookClient;

  /// Clock (overridable in tests).
  final DateTime Function() now;

  /// Logger.
  final void Function(String message) log;

  /// Absolute URL on this mock for [path].
  Uri link(String path, [Map<String, String>? query]) {
    final base = publicUrl.path.endsWith('/')
        ? publicUrl.path.substring(0, publicUrl.path.length - 1)
        : publicUrl.path;
    return publicUrl.replace(path: '$base$path', queryParameters: query);
  }
}
