/// Base class of every error thrown by tn_payments.
///
/// It is `sealed`, so a `switch` over it is exhaustive:
///
/// ```dart
/// try {
///   await gateway.createPayment(request);
/// } on TnPaymentException catch (e) {
///   switch (e) {
///     case PaymentValidationException():
///     case PaymentNetworkException():
///     case PaymentAuthException():
///     case PaymentNotFoundException():
///     case PaymentGatewayException():
///   }
/// }
/// ```
sealed class TnPaymentException implements Exception {
  const TnPaymentException(this.message, {this.cause});

  /// Human-readable description. Never contains secrets.
  final String message;

  /// Underlying error, if any.
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

/// Invalid input detected before any network call (amount, URL, IBAN...).
final class PaymentValidationException extends TnPaymentException {
  /// Creates a validation error.
  const PaymentValidationException(super.message, {super.cause});
}

/// The gateway could not be reached (DNS, timeout, connection reset...).
final class PaymentNetworkException extends TnPaymentException {
  /// Creates a network error.
  const PaymentNetworkException(super.message, {super.cause});
}

/// The gateway rejected the credentials (HTTP 401 or 403).
final class PaymentAuthException extends TnPaymentException {
  /// Creates an authentication error.
  const PaymentAuthException(super.message, {required this.statusCode});

  /// HTTP status code returned by the gateway.
  final int statusCode;
}

/// The payment does not exist on the gateway (HTTP 404).
final class PaymentNotFoundException extends TnPaymentException {
  /// Creates a not-found error.
  const PaymentNotFoundException(super.message, {required this.paymentId});

  /// The payment identifier that was looked up.
  final String paymentId;
}

/// Any other error answer from the gateway, or an unexpected response body.
final class PaymentGatewayException extends TnPaymentException {
  /// Creates a gateway error.
  const PaymentGatewayException(
    super.message, {
    this.statusCode,
    this.responseBody,
    super.cause,
  });

  /// HTTP status code, when the error came with an HTTP response.
  final int? statusCode;

  /// Raw response body (truncated), useful for bug reports.
  final String? responseBody;
}
