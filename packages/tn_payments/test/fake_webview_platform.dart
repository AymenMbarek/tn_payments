import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// In-memory WebView platform: records loads and lets tests fire navigation
/// callbacks as if the gateway page redirected.
class FakeWebViewPlatform extends WebViewPlatform {
  FakeWebViewController? controller;
  FakeNavigationDelegate? delegate;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => controller = FakeWebViewController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = FakeNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => FakeWebViewWidget(params);
}

class FakeWebViewController extends PlatformWebViewController {
  FakeWebViewController(super.params) : super.implementation();

  final List<Uri> loaded = [];
  JavaScriptMode? javaScriptMode;
  String? userAgent;

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      loaded.add(params.uri);

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async =>
      this.javaScriptMode = javaScriptMode;

  @override
  Future<void> setUserAgent(String? userAgent) async =>
      this.userAgent = userAgent;

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageStarted;
  UrlChangeCallback? onUrlChange;
  ProgressCallback? onProgress;
  WebResourceErrorCallback? onWebResourceError;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback c) async =>
      onNavigationRequest = c;

  @override
  Future<void> setOnPageStarted(PageEventCallback c) async => onPageStarted = c;

  @override
  Future<void> setOnPageFinished(PageEventCallback c) async {}

  @override
  Future<void> setOnUrlChange(UrlChangeCallback c) async => onUrlChange = c;

  @override
  Future<void> setOnProgress(ProgressCallback c) async => onProgress = c;

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback c) async =>
      onWebResourceError = c;

  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback c) async {}

  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback c) async {}

  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback c) async {}

  /// Simulates a main-frame navigation; returns the decision.
  Future<NavigationDecision> navigate(String url) async =>
      await onNavigationRequest!(
        NavigationRequest(url: url, isMainFrame: true),
      );
}

class FakeWebViewWidget extends PlatformWebViewWidget {
  FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(key: ValueKey('fake-webview'));
}
