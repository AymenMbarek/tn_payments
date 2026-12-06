import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tn_payments/tn_payments.dart';

/// Calls the example merchant backend (example/backend). The app never
/// talks to the gateway API and never holds a key.
class BackendClient {
  /// Creates a client for [baseUrl].
  BackendClient(this.baseUrl, {http.Client? client})
    : _client = client ?? http.Client();

  /// Backend base URL.
  final Uri baseUrl;
  final http.Client _client;

  /// Asks the backend to create a payment with [gateway] (backend default
  /// if `null`).
  Future<PaymentSession> createPayment(
    Money amount, {
    TnGateway? gateway,
    String? orderId,
  }) async {
    final response = await _send(
      () => _client.post(
        baseUrl.resolve('/payments'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'amountMillimes': amount.millimes,
          'orderId': ?orderId,
          'gateway': ?gateway?.wireName,
        }),
      ),
    );
    return PaymentSession.fromJson(_decode(response, 201));
  }

  /// Asks the backend for the verified status of a payment.
  Future<PaymentResult> verifyPayment(String paymentId) async {
    final response = await _send(
      () => _client.get(
        baseUrl.resolve('/payments/${Uri.encodeComponent(paymentId)}'),
      ),
    );
    return PaymentResult.fromJson(_decode(response, 200));
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 20));
    } on Exception catch (e) {
      throw PaymentNetworkException(
        'Backend unreachable at $baseUrl',
        cause: e,
      );
    }
  }

  Map<String, Object?> _decode(http.Response response, int expected) {
    if (response.statusCode != expected) {
      throw PaymentGatewayException(
        'Backend answered HTTP ${response.statusCode}',
        statusCode: response.statusCode,
        responseBody: response.body,
      );
    }
    return jsonDecode(response.body) as Map<String, Object?>;
  }
}
