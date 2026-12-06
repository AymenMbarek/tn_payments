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

/// Konnect API hosts.
///
/// Source: https://docs.konnect.network/docs/en/overview/environments
enum KonnectEnvironment {
  /// `https://api.sandbox.konnect.network/api/v2/`
  sandbox('https://api.sandbox.konnect.network/api/v2'),

  /// `https://api.konnect.network/api/v2/`
  production('https://api.konnect.network/api/v2');

  const KonnectEnvironment(this.url);

  /// API base URL (version prefix included).
  final String url;
}

/// Payment methods accepted on the Konnect page (`acceptedPaymentMethods`).
///
/// Source: api-integration/endpoints/initiate-payment — "wallet, bank_card,
/// e-DINAR. Defaults to `["wallet","bank_card","e-DINAR"]`".
enum KonnectPaymentMethod {
  /// Konnect wallet.
  wallet('wallet'),

  /// Bank card.
  bankCard('bank_card'),

  /// e-DINAR card.
  eDinar('e-DINAR');

  const KonnectPaymentMethod(this.wireName);

  /// Value sent to Konnect.
  final String wireName;
}

/// Konnect credentials. **Server-side only.**
@immutable
final class KonnectCredentials {
  /// Creates credentials. Both values must be non-empty.
  KonnectCredentials({required this.apiKey, required this.receiverWalletId}) {
    if (apiKey.isEmpty || receiverWalletId.isEmpty) {
      throw const PaymentValidationException(
        'Konnect apiKey and receiverWalletId must not be empty',
      );
    }
  }

  /// `x-api-key`: "Unique API key identifying your organization".
  final String apiKey;

  /// `receiverWalletId`: "Konnect wallet ID of the payment receiver (found
  /// in dashboard)".
  final String receiverWalletId;

  @override
  String toString() =>
      'KonnectCredentials(receiverWalletId: $receiverWalletId, '
      'apiKey: <redacted>)';
}

/// Server-side Konnect client implementing [PaymentGateway].
///
/// Endpoints, from https://docs.konnect.network (API integration):
/// - `POST /payments/init-payment` (header `x-api-key`)
/// - `GET /payments/:paymentId`
/// - webhook: Konnect calls `GET <webhook>?payment_ref=<id>` on every status
///   change; see [paymentRefFromWebhook].
///
/// Redirects (option kept on purpose): `successUrl` / `failUrl` are sent so
/// that the app can detect the end of the payment, although the
/// documentation marks them **deprecated** and says they are "ignored if
/// webhook is active and not silent". The reliable result is always
/// [verifyPayment] on the server.
///
/// TODO(doc): which query parameters Konnect appends to those redirects,
/// and what the payer sees when they are ignored, is not documented.
final class KonnectGateway implements PaymentGateway {
  /// Creates a client.
  ///
  /// [environment] is required so that live payments are never created by
  /// accident; [baseUrl] overrides it (e.g. the local mock gateway). If
  /// [httpClient] is given, the caller owns it and [close] leaves it open.
  KonnectGateway({
    required this.credentials,
    required KonnectEnvironment environment,
    Uri? baseUrl,
    http.Client? httpClient,
    this.acceptedPaymentMethods,
    this.checkoutForm,
    this.addPaymentFeesToAmount,
    this.theme,
    this.silentWebhook,
    this.timeout = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : baseUrl = baseUrl ?? Uri.parse(environment.url),
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _now = now ?? DateTime.now;

  /// API key and receiver wallet.
  final KonnectCredentials credentials;

  /// API base URL, including `/api/v2`.
  final Uri baseUrl;

  /// `acceptedPaymentMethods`; `null` keeps the Konnect default.
  final List<KonnectPaymentMethod>? acceptedPaymentMethods;

  /// `checkoutForm`: "Whether payer must fill checkout form before payment".
  final bool? checkoutForm;

  /// `addPaymentFeesToAmount`: "If true, adds Konnect fees to payers
  /// amount. Defaults to false".
  final bool? addPaymentFeesToAmount;

  /// `theme`: `light` or `dark` ("Defaults to light").
  final String? theme;

  /// `silentWebhook` (DEPRECATED in the docs): "If true, calls webhook
  /// without redirecting payer". `successUrl`/`failUrl` are "ignored if
  /// webhook is active and not silent". `null` does not send the field.
  final bool? silentWebhook;

  /// Timeout of each HTTP call.
  final Duration timeout;

  final http.Client _client;
  final bool _ownsClient;
  final DateTime Function() _now;

  @override
  TnGateway get id => TnGateway.konnect;

  @override
  Future<PaymentSession> createPayment(PaymentRequest request) async {
    final customer = request.customer;
    final timeout = request.sessionTimeout;
    final body = <String, Object?>{
      'receiverWalletId': credentials.receiverWalletId,
      // "token: Currency of payment: TND, EUR, or USD".
      'token': Money.currencyCode,
      // "amount: Payment amount (in Millimes for TND ...)".
      'amount': request.amount.millimes,
      'type': 'immediate',
      'description': ?request.description,
      if (acceptedPaymentMethods != null)
        'acceptedPaymentMethods': [
          for (final m in acceptedPaymentMethods!) m.wireName,
        ],
      // "lifespan: Payment link expiration time in minutes".
      if (timeout != null) 'lifespan': (timeout.inSeconds / 60).ceil(),
      'checkoutForm': ?checkoutForm,
      'addPaymentFeesToAmount': ?addPaymentFeesToAmount,
      'firstName': ?customer?.firstName,
      'lastName': ?customer?.lastName,
      'phoneNumber': ?customer?.phoneNumber,
      'email': ?customer?.email,
      'orderId': ?request.orderId,
      if (request.webhookUrl != null) 'webhook': request.webhookUrl.toString(),
      'silentWebhook': ?silentWebhook,
      'successUrl': request.successUrl.toString(),
      'failUrl': request.failUrl.toString(),
      'theme': ?theme,
    };

    final response = await sendGuarded(
      () => _client.post(
        _endpoint(['payments', 'init-payment']),
        headers: _headers(json: true),
        body: jsonEncode(body),
      ),
      timeout: this.timeout,
      gatewayName: 'Konnect',
    );
    final json = _decodeOrThrow(response);
    final payUrl = json['payUrl'];
    final paymentRef = json['paymentRef'];
    if (payUrl is! String || paymentRef is! String) {
      throw PaymentGatewayException(
        'Konnect response lacks payUrl or paymentRef',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    return PaymentSession(
      gateway: TnGateway.konnect,
      paymentId: paymentRef,
      paymentUrl: Uri.parse(payUrl),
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
      // TODO(doc): the get-payment-details page does not name its auth
      // header; the x-api-key of init-payment is sent.
      () =>
          _client.get(_endpoint(['payments', paymentId]), headers: _headers()),
      timeout: timeout,
      gatewayName: 'Konnect',
    );
    final json = _decodeOrThrow(response, paymentId: paymentId);
    final payment = json['payment'];
    if (payment is! Map<String, Object?> || payment['status'] is! String) {
      throw PaymentGatewayException(
        'Konnect response lacks payment.status',
        statusCode: response.statusCode,
        responseBody: truncateBody(response.body),
      );
    }
    final rawStatus = payment['status']! as String;
    final amount = payment['amount'];
    final token = payment['token'];
    final orderId = payment['orderId'];
    return PaymentResult(
      gateway: TnGateway.konnect,
      paymentId: paymentId,
      status: _mapStatus(rawStatus, payment['expirationDate']),
      verified: true,
      amount: amount is int && (token == null || token == Money.currencyCode)
          ? Money.millimes(amount)
          : null,
      rawStatus: rawStatus,
      orderId: orderId is String ? orderId : null,
    );
  }

  /// Maps `payment.status`.
  ///
  /// Documented: "completed: Payment was successful"; "pending: Payment has
  /// failed or hasn't been attempted yet". The docs say to rely on the
  /// payment status, not on transaction statuses.
  ///
  /// - `pending` past `expirationDate` → [PaymentStatus.expired]
  ///   ("Expired Payment: Check expirationDate field").
  /// - TODO(doc): `pending` cannot tell a failed attempt from no attempt,
  ///   so it maps to [PaymentStatus.pending], never to `failed`.
  /// - any other value → [PaymentStatus.unknown].
  PaymentStatus _mapStatus(String status, Object? expirationDate) {
    switch (status) {
      case 'completed':
        return PaymentStatus.success;
      case 'pending':
        final expires = expirationDate is String
            ? DateTime.tryParse(expirationDate)
            : null;
        return expires != null && !_now().isBefore(expires)
            ? PaymentStatus.expired
            : PaymentStatus.pending;
      default:
        return PaymentStatus.unknown;
    }
  }

  /// Extracts `payment_ref` from a Konnect webhook call
  /// (`GET <webhook>?payment_ref=...`), or returns `null`.
  ///
  /// TODO(doc): no webhook signature is documented. Treat the call as a
  /// hint only and always confirm with [verifyPayment].
  static String? paymentRefFromWebhook(Uri url) {
    final ref = url.queryParameters['payment_ref'];
    return ref == null || ref.isEmpty ? null : ref;
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }

  Map<String, String> _headers({bool json = false}) => {
    'x-api-key': credentials.apiKey,
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
  };

  Uri _endpoint(List<String> segments) => baseUrl.replace(
    pathSegments: [
      ...baseUrl.pathSegments.where((s) => s.isNotEmpty),
      ...segments,
    ],
  );

  /// Documented error statuses: 401 ("Invalid Authentication") and 404
  /// ("Payment Not Found"). TODO(doc): error bodies are not documented, so
  /// only the HTTP status is relied on.
  Map<String, Object?> _decodeOrThrow(
    http.Response response, {
    String? paymentId,
  }) {
    final status = response.statusCode;
    if (status == 401 || status == 403) {
      throw PaymentAuthException(
        'Konnect rejected the API key (HTTP $status)',
        statusCode: status,
      );
    }
    if (status == 404 && paymentId != null) {
      throw PaymentNotFoundException(
        'Konnect payment not found',
        paymentId: paymentId,
      );
    }
    if (status < 200 || status >= 300) {
      throw PaymentGatewayException(
        'Konnect error (HTTP $status)',
        statusCode: status,
        responseBody: truncateBody(response.body),
      );
    }
    final json = tryDecodeObject(response.body);
    if (json == null) {
      throw PaymentGatewayException(
        'Konnect returned a non-JSON response',
        statusCode: status,
        responseBody: truncateBody(response.body),
      );
    }
    return json;
  }
}
