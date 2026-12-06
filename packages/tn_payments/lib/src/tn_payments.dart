import 'package:flutter/widgets.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

import 'payment_flow.dart';
import 'redirect_matcher.dart';
import 'tn_payment_view.dart';

/// Wraps the payment view in your own page (app bar, theme, ...).
///
/// [paymentView] is the [TnPaymentView] to place in the page body. Call
/// [close] from your close button: it cancels the payment, like the system
/// back button. Example with Material:
///
/// ```dart
/// pageBuilder: (context, paymentView, close) => Scaffold(
///   appBar: AppBar(
///     title: const Text('Paiement'),
///     leading: CloseButton(onPressed: close),
///   ),
///   body: paymentView,
/// ),
/// ```
typedef TnPaymentPageBuilder =
    Widget Function(
      BuildContext context,
      Widget paymentView,
      VoidCallback close,
    );

/// Entry point of the mobile payment flow.
abstract final class TnPayments {
  /// Opens [session] in a full-screen page and completes when the payer
  /// reaches the success/fail URL or leaves the page (close button or system
  /// back button), which gives [PaymentStatus.cancelled].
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
  ///
  /// The default page only depends on `package:flutter/widgets.dart`: a top
  /// bar with [title] and a close button labelled [closeLabel]. Pass
  /// [pageBuilder] to use your own design system (Material, Cupertino...).
  static Future<PaymentResult> pay(
    BuildContext context, {
    required PaymentSession session,
    PaymentVerifier? verify,
    String title = 'Payment',
    String closeLabel = 'Close',
    String? userAgent,
    TnPaymentPageBuilder? pageBuilder,
  }) async {
    final observed = await Navigator.of(context).push<PaymentResult>(
      PageRouteBuilder<PaymentResult>(
        fullscreenDialog: true,
        pageBuilder: (context, _, _) {
          void close() => Navigator.of(context).maybePop();
          final view = TnPaymentView(
            session: session,
            userAgent: userAgent,
            onResult: (result) => Navigator.of(context).pop(result),
          );
          return pageBuilder?.call(context, view, close) ??
              _DefaultPaymentPage(
                title: title,
                closeLabel: closeLabel,
                onClose: close,
                child: view,
              );
        },
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
      ),
    );
    return finalizeResult(
      observed ?? observedResult(session, RedirectOutcome.none),
      verify,
    );
  }
}

/// Minimal page without Material: safe-area top bar (title + close button)
/// above the payment view, on a white background.
class _DefaultPaymentPage extends StatelessWidget {
  const _DefaultPaymentPage({
    required this.title,
    required this.closeLabel,
    required this.onClose,
    required this.child,
  });

  final String title;
  final String closeLabel;
  final VoidCallback onClose;
  final Widget child;

  static const _ink = Color(0xFF1F1F1F);
  static const _divider = Color(0xFFE0E0E0);

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 16, color: _ink),
      child: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Container(
              height: 56,
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _divider)),
              ),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: closeLabel,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: const ValueKey('tn-payments-close'),
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: const SizedBox.square(
                        dimension: 56,
                        child: Center(
                          child: Text(
                            '✕',
                            style: TextStyle(fontSize: 22, color: _ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
          ),
          Expanded(child: SafeArea(top: false, child: child)),
        ],
      ),
    ),
  );
}
