import 'package:flutter/material.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

import 'payment_flow.dart';
import 'redirect_matcher.dart';
import 'tn_payment_view.dart';

/// Entry point of the mobile payment flow.
abstract final class TnPayments {
  /// Opens [session] in a full-screen WebView and completes when the payer
  /// reaches the success/fail URL or closes the page.
  ///
  /// ```dart
  /// final session = await myBackend.createPayment(amount);  // your API
  /// final result = await TnPayments.pay(
  ///   context,
  ///   session: session,
  ///   verify: myBackend.verifyPayment,                       // your API
  /// );
  /// if (result.isPaid) showReceipt();
  /// ```
  ///
  /// Without [verify], the result is unverified (`verified: false`): never
  /// deliver goods on it. With [verify], see [finalizeResult] for how the
  /// two answers are combined. Exceptions thrown by [verify] propagate.
  static Future<PaymentResult> pay(
    BuildContext context, {
    required PaymentSession session,
    PaymentVerifier? verify,
    String title = 'Payment',
    String? userAgent,
  }) async {
    final observed = await Navigator.of(context).push<PaymentResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) =>
            _PaymentPage(session: session, title: title, userAgent: userAgent),
      ),
    );
    return finalizeResult(
      observed ?? observedResult(session, RedirectOutcome.none),
      verify,
    );
  }
}

class _PaymentPage extends StatelessWidget {
  const _PaymentPage({
    required this.session,
    required this.title,
    required this.userAgent,
  });

  final PaymentSession session;
  final String title;
  final String? userAgent;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ),
    body: TnPaymentView(
      session: session,
      userAgent: userAgent,
      onResult: (result) => Navigator.of(context).pop(result),
    ),
  );
}
