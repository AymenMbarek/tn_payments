import 'package:meta/meta.dart';

import '../exceptions.dart';
import '../money/money.dart';

/// Optional information about the payer. Gateways ignore fields they do not
/// support.
@immutable
final class PaymentCustomer {
  /// Creates payer information.
  const PaymentCustomer({
    this.firstName,
    this.lastName,
    this.email,
    this.phoneNumber,
  });

  /// First name.
  final String? firstName;

  /// Last name.
  final String? lastName;

  /// Email address.
  final String? email;

  /// Phone number.
  final String? phoneNumber;
}

/// What the merchant backend asks a gateway to collect. Amounts are in TND.
///
/// Built on the server: it is the input of `PaymentGateway.createPayment`.
@immutable
final class PaymentRequest {
  /// Creates and validates a request.
  ///
  /// Throws [PaymentValidationException] when [amount] is not strictly
  /// positive, when a URL is not absolute http(s), or when [sessionTimeout]
  /// is not positive.
  PaymentRequest({
    required this.amount,
    required this.successUrl,
    required this.failUrl,
    this.orderId,
    this.webhookUrl,
    this.sessionTimeout,
    this.description,
    this.customer,
  }) {
    if (!amount.isPositive) {
      throw PaymentValidationException(
        'amount must be strictly positive, got ${amount.toDecimalString()} TND',
      );
    }
    _checkUrl(successUrl, 'successUrl');
    _checkUrl(failUrl, 'failUrl');
    if (webhookUrl != null) _checkUrl(webhookUrl!, 'webhookUrl');
    if (sessionTimeout != null && sessionTimeout! <= Duration.zero) {
      throw const PaymentValidationException('sessionTimeout must be positive');
    }
  }

  /// Amount to collect, in millimes (TND).
  final Money amount;

  /// Where the gateway sends the payer after a successful payment. The SDK
  /// detects navigation to this URL in the WebView.
  final Uri successUrl;

  /// Where the gateway sends the payer after a failed payment.
  final Uri failUrl;

  /// Merchant reference for this payment (Flouci: `developer_tracking_id`).
  final String? orderId;

  /// Server-to-server notification URL.
  final Uri? webhookUrl;

  /// How long the payer has to pay.
  final Duration? sessionTimeout;

  /// Text shown to the payer, when the gateway supports it.
  final String? description;

  /// Optional payer information.
  final PaymentCustomer? customer;

  static void _checkUrl(Uri url, String name) {
    if (!url.isAbsolute || !(url.isScheme('https') || url.isScheme('http'))) {
      throw PaymentValidationException(
        '$name must be an absolute http(s) URL, got "$url"',
      );
    }
  }
}
