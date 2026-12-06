import 'package:tn_payments_core/tn_payments_core.dart';

import 'redirect_matcher.dart';

/// Server-side verification callback: typically an HTTP call to **your**
/// backend, which calls `PaymentGateway.verifyPayment` with its secret keys
/// and returns the [PaymentResult] as JSON.
typedef PaymentVerifier = Future<PaymentResult> Function(String paymentId);

/// Builds the unverified result observed in the WebView.
PaymentResult observedResult(PaymentSession session, RedirectOutcome outcome) =>
    PaymentResult(
      gateway: session.gateway,
      paymentId: session.paymentId,
      status: switch (outcome) {
        RedirectOutcome.success => PaymentStatus.success,
        RedirectOutcome.failure => PaymentStatus.failed,
        RedirectOutcome.none => PaymentStatus.cancelled,
      },
      verified: false,
    );

/// Combines what the WebView saw with the server verification.
///
/// - No [verify] callback: returns [observed] unchanged (`verified: false`).
/// - With [verify]: the server answer wins, because a redirect proves
///   nothing. One exception: when the payer closed the page
///   ([PaymentStatus.cancelled]) and the server still reports
///   [PaymentStatus.pending], the result stays `cancelled` (verified) so the
///   UI can tell "left the page" from "still processing".
///
/// Errors thrown by [verify] propagate to the caller.
Future<PaymentResult> finalizeResult(
  PaymentResult observed,
  PaymentVerifier? verify,
) async {
  if (verify == null) return observed;
  final verified = await verify(observed.paymentId);
  if (observed.status == PaymentStatus.cancelled &&
      verified.status == PaymentStatus.pending) {
    return verified.copyWith(status: PaymentStatus.cancelled);
  }
  return verified;
}
