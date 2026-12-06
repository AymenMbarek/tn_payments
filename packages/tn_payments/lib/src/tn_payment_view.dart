import 'package:flutter/material.dart';
import 'package:tn_payments_core/tn_payments_core.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'payment_flow.dart';
import 'redirect_matcher.dart';

/// Builds the error view shown when the payment page cannot be loaded.
typedef TnPaymentErrorBuilder =
    Widget Function(BuildContext context, String message, VoidCallback retry);

/// Displays a gateway payment page and reports when the payer reaches the
/// success or fail URL of [session].
///
/// The navigation to those URLs is intercepted and **not loaded**: they do
/// not need to exist. [onResult] is called at most once, with an
/// unverified [PaymentResult] (`verified: false`). Verify it on your backend
/// before delivering anything — see [TnPayments.pay], which can do it for
/// you.
///
/// Supported platforms: those of `webview_flutter` (Android, iOS, macOS).
class TnPaymentView extends StatefulWidget {
  /// Creates the view.
  const TnPaymentView({
    super.key,
    required this.session,
    required this.onResult,
    this.errorBuilder,
    this.userAgent,
  });

  /// The payment created by your backend.
  final PaymentSession session;

  /// Called once when the payer reaches the success or fail URL.
  final ValueChanged<PaymentResult> onResult;

  /// Custom error view; defaults to a message with a retry button.
  final TnPaymentErrorBuilder? errorBuilder;

  /// Optional user agent for the WebView.
  final String? userAgent;

  @override
  State<TnPaymentView> createState() => _TnPaymentViewState();
}

class _TnPaymentViewState extends State<TnPaymentView> {
  late final RedirectMatcher _matcher;
  late final WebViewController _controller;
  var _progress = 0;
  String? _error;
  var _done = false;

  @override
  void initState() {
    super.initState();
    _matcher = RedirectMatcher(
      successUrl: widget.session.successUrl,
      failUrl: widget.session.failUrl,
    );
    _controller = WebViewController()
      // Gateway payment pages require JavaScript.
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame) return NavigationDecision.navigate;
            return _handle(request.url)
                ? NavigationDecision.prevent
                : NavigationDecision.navigate;
          },
          // Fallbacks: some platforms report server-side redirects only
          // through these callbacks.
          onPageStarted: _handle,
          onUrlChange: (change) => _handle(change.url),
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onWebResourceError: (error) {
            if (_done || error.isForMainFrame == false) return;
            if (mounted) setState(() => _error = error.description);
          },
        ),
      );
    if (widget.userAgent != null) _controller.setUserAgent(widget.userAgent);
    _load();
  }

  void _load() {
    _controller.loadRequest(widget.session.paymentUrl);
  }

  /// Returns `true` when [url] is a success/fail URL (and reports it).
  bool _handle(String? url) {
    final outcome = _matcher.matchString(url);
    if (outcome == RedirectOutcome.none) return false;
    if (!_done) {
      _done = true;
      widget.onResult(observedResult(widget.session, outcome));
    }
    return true;
  }

  void _retry() {
    setState(() {
      _error = null;
      _progress = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      return widget.errorBuilder?.call(context, error, _retry) ??
          _DefaultError(message: error, onRetry: _retry);
    }
    return Stack(
      children: [
        WebViewWidget(controller: _controller),
        if (_progress < 100)
          LinearProgressIndicator(
            value: _progress == 0 ? null : _progress / 100,
          ),
      ],
    );
  }
}

class _DefaultError extends StatelessWidget {
  const _DefaultError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, size: 48),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
