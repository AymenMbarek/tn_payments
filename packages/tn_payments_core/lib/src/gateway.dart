import 'models/payment_request.dart';
import 'models/payment_result.dart';
import 'models/payment_session.dart';
import 'models/payment_status.dart';

/// Server-side access to one payment gateway.
///
/// Implementations hold secret credentials: use them in a backend, never in
/// a mobile or web app.
abstract interface class PaymentGateway {
  /// Which gateway this is.
  TnGateway get id;

  /// Creates a payment and returns what the app needs to open it.
  ///
  /// Throws a `TnPaymentException` subtype on failure.
  Future<PaymentSession> createPayment(PaymentRequest request);

  /// Asks the gateway for the authoritative status of a payment.
  ///
  /// The result has `verified: true`. Throws a `TnPaymentException` subtype
  /// on failure.
  Future<PaymentResult> verifyPayment(String paymentId);

  /// Releases resources (the HTTP client, if owned by the gateway).
  void close();
}
