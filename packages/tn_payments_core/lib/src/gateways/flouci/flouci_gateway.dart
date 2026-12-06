import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../exceptions.dart';
import '../../gateway.dart';
import '../../models/payment_request.dart';
import '../../models/payment_result.dart';
import '../../models/payment_session.dart';
import '../../models/payment_status.dart';
import '../../money/money.dart';
import '../http_support.dart';

/// Flouci application keys. **Server-side only.**
///
/// Source: https://docs.flouci.com/api-reference/generate-transaction —
/// requests carry `Authorization: Bearer <PUBLIC_KEY>:<PRIVATE_KEY>`.
/// Keys come from the Flouci dashboard; the "TEST APP" keys are for
/// integration (https://docs.flouci.com/essentials/testing).
@immutable
final class FlouciCredentials {
  /// Creates credentials. Both keys must be non-empty.
  FlouciCredentials({required this.publicKey, required this.privateKey}) {
    if (publicKey.isEmpty || privateKey.isEmpty) {
      throw const PaymentValidationException(
        'Flouci public and private keys must not be empty',
      );
    }
  }

  /// Public key (`PUBLIC_KEY`).
  final String publicKey;

  /// Private key (`PRIVATE_KEY`); also the webhook signing secret.
  final String privateKey;

  /// Value of the `Authorization` header.
  String get authorizationHeader => 'Bearer $publicKey:$privateKey';

  @override
  String toString() =>
      'FlouciCredentials(publicKey: $publicKey, '
      'privateKey: <redacted>)';
}

/// Format of the Flouci payment webhook, sent as `webhook_version`.
///
/// Source: https://docs.flouci.com/api-reference/payment-webhooks
enum FlouciWebhookVersion {
  /// `GET <webhook>?payment_id=...&success=True|False` (Flouci default).
  v1(1),

  /// `POST` with a signed JSON body.
  v2(2);

  const FlouciWebhookVersion(this.number);

  /// Value sent to Flouci.
  final int number;
}

/// Server-side Flouci client implementing [PaymentGateway].
///
/// Endpoints (API v2), from https://docs.flouci.com:
/// - `POST /api/v2/generate_payment` (api-reference/generate-transaction)
/// - `GET /api/v2/verify_payment/{payment_id}`
///   (api-reference/verify-transaction)
///
/// The same host serves test and live payments: only the keys change
/// (https://docs.flouci.com/essentials/production). Pass [baseUrl] to target
/// the local mock gateway in tests.
final class FlouciGateway implements PaymentGateway {
  /// Creates a client.
  ///
  /// If [httpClient] is given, the caller owns it and [close] leaves it open.
  FlouciGateway({
    required this.credentials,
    Uri? baseUrl,
    http.Client? httpClient,
    this.acceptCard = false,
    this.webhookVersion = FlouciWebhookVersion.v1,
    this.imageUrl,
    this.timeout = const Duration(seconds: 30),
  }) : baseUrl = baseUrl ?? productionBaseUrl,
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  /// `https://developers.flouci.com`.
  static final Uri productionBaseUrl = Uri.parse(
    'https://developers.flouci.com',
  );

  /// Application keys.
  final FlouciCredentials credentials;

  /// API host.
  final Uri baseUrl;

  /// `accept_card`: whether card payments are accepted. The Flouci default
  /// is `false` (wallet only).
  final bool acceptCard;

  /// `webhook_version`, sent only when the request has a webhook URL.
  final FlouciWebhookVersion webhookVersion;

  /// `image_url`: image shown on the payment page.
  final Uri? imageUrl;

  /// Timeout of each HTTP call.
  final Duration timeout;

  final http.Client _client;
  final bool _ownsClient;

  @override
  TnGateway get id => TnGateway.flouci;

  @override
  Future<PaymentSession> createPayment(PaymentRequest request) async {
    final body = <String, Object?>{
      // "amount (string, required): The amount to be paid in millimes."
      'amount': request.amount.millimes.toString(),
      'success_link': request.successUrl.toString(),
      'fail_link': request.failUrl.toString(),
      'accept_card': acceptCard,
      if (request.orderId != null) 'developer_tracking_id': request.orderId,
      if (request.sessionTimeout != null)
        'session_timeout_secs': request.sessionTimeout!.inSeconds,
      if (request.webhookUrl != null) ...{
        'webhook': request.webhookUrl.toString(),
        'webhook_version': webhookVersion.number,
      },
      if (imageUrl != null) 'image_url': imageUrl.toString(),
    };

    final response = await sendGuarded(
      () => _client.post(
        _endpoint(['api', 'v2', 'generate_payment']),
        headers: {
          'Authorization': credentials.authorizationHeader,
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      ),
      timeout: timeout,
      gatewayName: 'Flouci',
    );
    final json = _decodeOrThrow(response);
    final result = json['result'];
    if (result is! Map<String, Object?> || result['success'] != true) {
      throw PaymentGatewayException(
        'Flouci did not confirm the payment creation',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    final paymentId = result['payment_id'];
    final link = result['link'];
    if (paymentId is! String || link is! String) {
      throw PaymentGatewayException(
        'Flouci response lacks payment_id or link',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    return PaymentSession(
      gateway: TnGateway.flouci,
      paymentId: paymentId,
      paymentUrl: Uri.parse(link),
      successUrl: request.successUrl,
      failUrl: request.failUrl,
    );
  }

  @override
  Future<PaymentResult> verifyPayment(String paymentId) async {
    if (paymentId.isEmpty) {
      throw const PaymentValidationException('paymentId must not be empty');
    }
    final response = await sendGuarded(
      () => _client.get(
        _endpoint(['api', 'v2', 'verify_payment', paymentId]),
        headers: {
          'Authorization': credentials.authorizationHeader,
          'Accept': 'application/json',
        },
      ),
      timeout: timeout,
      gatewayName: 'Flouci',
    );
    final json = _decodeOrThrow(response, paymentId: paymentId);
    final result = json['result'];
    if (json['success'] != true || result is! Map<String, Object?>) {
      throw PaymentGatewayException(
        'Flouci did not return a verification result',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    final rawStatus = result['status'];
    if (rawStatus is! String) {
      throw PaymentGatewayException(
        'Flouci verification result has no status',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    final amount = result['amount'];
    final trackingId = result['developer_tracking_id'];
    return PaymentResult(
      gateway: TnGateway.flouci,
      paymentId: paymentId,
      status: mapStatus(rawStatus),
      verified: true,
      amount: amount is int ? Money.millimes(amount) : null,
      rawStatus: rawStatus,
      orderId: trackingId is String ? trackingId : null,
    );
  }

  /// Maps a Flouci `status` to [PaymentStatus].
  ///
  /// Documented meanings (api-reference/verify-transaction): `SUCCESS`
  /// confirmed, `PENDING` session still active, `EXPIRED` session expired,
  /// `FAILURE` payment failed.
  ///
  /// TODO(doc): `PREAUTH_SUCCESS` and `SYSTEM_FAILURE` are listed without a
  /// meaning: they map to [PaymentStatus.unknown] (raw value kept).
  static PaymentStatus mapStatus(String status) => switch (status) {
    'SUCCESS' => PaymentStatus.success,
    'PENDING' => PaymentStatus.pending,
    'EXPIRED' => PaymentStatus.expired,
    'FAILURE' => PaymentStatus.failed,
    _ => PaymentStatus.unknown,
  };

  @override
  void close() {
    if (_ownsClient) _client.close();
  }

  Uri _endpoint(List<String> segments) => baseUrl.replace(
    pathSegments: [
      ...baseUrl.pathSegments.where((s) => s.isNotEmpty),
      ...segments,
    ],
  );

  /// Decodes a JSON object or throws the matching [TnPaymentException].
  ///
  /// Documented error bodies: `{"result": {"status": 400, "message":
  /// "Bad Request"}}` (generate) and `{"result": {"status": 404, "message":
  /// "Payment not found"}}` (verify).
  /// TODO(doc): the HTTP status for invalid keys is not documented; 401 and
  /// 403 are mapped to [PaymentAuthException] by HTTP convention.
  Map<String, Object?> _decodeOrThrow(
    http.Response response, {
    String? paymentId,
  }) {
    final json = tryDecodeObject(response.body);
    final result = json?['result'];
    final embeddedStatus = result is Map<String, Object?>
        ? result['status']
        : null;
    final message =
        result is Map<String, Object?> && result['message'] is String
        ? result['message']! as String
        : 'HTTP ${response.statusCode}';
    final status = response.statusCode >= 400
        ? response.statusCode
        : (embeddedStatus is int && embeddedStatus >= 400
              ? embeddedStatus
              : response.statusCode);

    if (status == 401 || status == 403) {
      throw PaymentAuthException(
        'Flouci rejected the credentials: $message',
        statusCode: status,
      );
    }
    if (status == 404 && paymentId != null) {
      throw PaymentNotFoundException(
        'Flouci payment not found: $message',
        paymentId: paymentId,
      );
    }
    if (status >= 400) {
      throw PaymentGatewayException(
        'Flouci error: $message',
        statusCode: status,
        responseBody: truncateBody(response.body),
      );
    }
    if (json == null) {
      throw PaymentGatewayException(
        'Flouci returned a non-JSON response',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    return json;
  }
}
