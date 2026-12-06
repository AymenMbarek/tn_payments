import 'package:flutter/foundation.dart';

/// What a URL loaded in the payment WebView means.
enum RedirectOutcome {
  /// The gateway sent the payer to the success URL.
  success,

  /// The gateway sent the payer to the fail URL.
  failure,

  /// Any other page (the gateway's own pages).
  none,
}

/// Recognises the merchant success and fail URLs among the pages loaded by
/// the payment WebView.
///
/// A URL matches a configured one when scheme, host, port and path are the
/// same (case-insensitive scheme/host, trailing slash ignored) and every
/// query parameter of the configured URL is present with the same value.
/// Extra query parameters and the fragment are ignored, because the
/// gateway may append parameters on redirect.
///
/// TODO(doc): Flouci does not document which query parameters, if any, it
/// appends to `success_link` / `fail_link`; matching therefore does not
/// rely on any of them.
@immutable
final class RedirectMatcher {
  /// Creates a matcher.
  RedirectMatcher({required this.successUrl, required this.failUrl}) {
    if (_sameTarget(successUrl, failUrl) && _sameTarget(failUrl, successUrl)) {
      throw ArgumentError(
        'successUrl and failUrl must be different, got $successUrl',
      );
    }
  }

  /// The success redirect URL given to the gateway.
  final Uri successUrl;

  /// The fail redirect URL given to the gateway.
  final Uri failUrl;

  /// Classifies [url].
  RedirectOutcome match(Uri url) {
    if (_sameTarget(successUrl, url)) return RedirectOutcome.success;
    if (_sameTarget(failUrl, url)) return RedirectOutcome.failure;
    return RedirectOutcome.none;
  }

  /// Classifies a raw URL string; unparsable URLs give [RedirectOutcome.none].
  RedirectOutcome matchString(String? url) {
    if (url == null) return RedirectOutcome.none;
    final uri = Uri.tryParse(url);
    return uri == null ? RedirectOutcome.none : match(uri);
  }

  static bool _sameTarget(Uri expected, Uri actual) {
    if (expected.scheme.toLowerCase() != actual.scheme.toLowerCase()) {
      return false;
    }
    if (expected.host.toLowerCase() != actual.host.toLowerCase()) return false;
    if (expected.port != actual.port) return false;
    if (_trimSlash(expected.path) != _trimSlash(actual.path)) return false;
    final actualParams = actual.queryParametersAll;
    for (final MapEntry(:key, :value) in expected.queryParametersAll.entries) {
      final candidates = actualParams[key];
      if (candidates == null || !value.every(candidates.contains)) {
        return false;
      }
    }
    return true;
  }

  static String _trimSlash(String path) =>
      path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}
