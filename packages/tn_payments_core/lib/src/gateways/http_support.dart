import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../exceptions.dart';

/// Runs an HTTP call, turning transport failures into
/// [PaymentNetworkException].
Future<http.Response> sendGuarded(
  Future<http.Response> Function() send, {
  required Duration timeout,
  required String gatewayName,
}) async {
  try {
    return await send().timeout(timeout);
  } on TimeoutException catch (e) {
    throw PaymentNetworkException(
      '$gatewayName did not answer within ${timeout.inSeconds} s',
      cause: e,
    );
  } on http.ClientException catch (e) {
    throw PaymentNetworkException(
      'Cannot reach $gatewayName: ${e.message}',
      cause: e,
    );
  }
}

/// Decodes [body] as a JSON object, or returns `null`.
Map<String, Object?>? tryDecodeObject(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Keeps error bodies short in exceptions and logs.
String truncateBody(String body, [int max = 500]) =>
    body.length <= max ? body : '${body.substring(0, max)}…';
