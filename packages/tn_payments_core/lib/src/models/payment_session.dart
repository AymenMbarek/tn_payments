import 'package:meta/meta.dart';

import '../exceptions.dart';
import 'payment_status.dart';

/// A payment created by the backend, ready to be opened by the mobile app.
///
/// It contains no secret: the backend sends it to the app as JSON
/// ([toJson] / [PaymentSession.fromJson]).
@immutable
final class PaymentSession {
  /// Creates a session.
  const PaymentSession({
    required this.gateway,
    required this.paymentId,
    required this.paymentUrl,
    required this.successUrl,
    required this.failUrl,
  });

  /// Decodes the JSON produced by [toJson].
  ///
  /// Throws [PaymentValidationException] when a field is missing or invalid.
  factory PaymentSession.fromJson(Map<String, Object?> json) {
    String read(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) {
        throw PaymentValidationException(
          'PaymentSession JSON: "$key" must be a non-empty string',
        );
      }
      return value;
    }

    try {
      return PaymentSession(
        gateway: TnGateway.fromWireName(read('gateway')),
        paymentId: read('paymentId'),
        paymentUrl: Uri.parse(read('paymentUrl')),
        successUrl: Uri.parse(read('successUrl')),
        failUrl: Uri.parse(read('failUrl')),
      );
    } on FormatException catch (e) {
      throw PaymentValidationException(
        'PaymentSession JSON: ${e.message}',
        cause: e,
      );
    } on ArgumentError catch (e) {
      throw PaymentValidationException(
        'PaymentSession JSON: ${e.message}',
        cause: e,
      );
    }
  }

  /// The gateway that created the payment.
  final TnGateway gateway;

  /// Gateway identifier of the payment (Flouci `payment_id`).
  final String paymentId;

  /// Page where the payer pays (Flouci `link`).
  final Uri paymentUrl;

  /// Success redirect URL given when the payment was created.
  final Uri successUrl;

  /// Failure redirect URL given when the payment was created.
  final Uri failUrl;

  /// JSON representation, for the backend → app hand-off.
  Map<String, Object?> toJson() => {
    'gateway': gateway.wireName,
    'paymentId': paymentId,
    'paymentUrl': paymentUrl.toString(),
    'successUrl': successUrl.toString(),
    'failUrl': failUrl.toString(),
  };

  @override
  String toString() =>
      'PaymentSession(${gateway.wireName}, $paymentId, $paymentUrl)';
}
