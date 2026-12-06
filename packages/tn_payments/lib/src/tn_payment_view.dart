import 'package:flutter/widgets.dart';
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
/// Only depends on `package:flutter/widgets.dart`: it works under
/// `MaterialApp`, `CupertinoApp` or a plain `WidgetsApp`.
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
    this.progressColor = const Color(0xFF1A73E8),
  });

  /// The payment created by your backend.
  final PaymentSession session;

  /// Called once when the payer reaches the success or fail URL.
  final ValueChanged<PaymentResult> onResult;

  /// Custom error view; defaults to a message with a retry button.
  final TnPaymentErrorBuilder? errorBuilder;

  /// Optional user agent for the WebView.
  final String? userAgent;

  /// Color of the loading bar shown at the top while the page loads.
  final Color progressColor;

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
          _ProgressBar(progress: _progress, color: widget.progressColor),
      ],
    );
  }
}

/// Thin loading bar; a short segment is shown until progress is reported.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, required this.color});

  final int progress;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    value: '$progress%',
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: FractionallySizedBox(
        key: const ValueKey('tn-payments-progress'),
        widthFactor: progress.clamp(10, 100) / 100,
        child: SizedBox(height: 3, child: ColoredBox(color: color)),
      ),
    ),
  );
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
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            child: GestureDetector(
              onTap: onRetry,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF9E9E9E)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('Retry'),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
