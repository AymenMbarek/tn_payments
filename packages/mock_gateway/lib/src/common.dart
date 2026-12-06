import 'dart:convert';
import 'dart:math';

import 'package:shelf/shelf.dart';

/// JSON response helper.
Response jsonResponse(Object body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// HTML response helper.
Response htmlResponse(String body, {int status = 200}) => Response(
  status,
  body: body,
  headers: {'content-type': 'text/html; charset=utf-8'},
);

/// 303 redirect (the browser follows with a GET).
Response seeOther(Uri location) =>
    Response(303, headers: {'location': location.toString()});

/// Reads a JSON object body, or returns `null`.
Future<Map<String, Object?>?> readJsonObject(Request request) async {
  try {
    final decoded = jsonDecode(await request.readAsString());
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Whether [value] is an absolute http(s) URL string.
bool isHttpUrl(Object? value) {
  if (value is! String || value.isEmpty) return false;
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.isAbsolute &&
      (uri.isScheme('http') || uri.isScheme('https'));
}

final _random = Random.secure();

/// Random id shaped like Flouci's examples (22 url-safe characters).
String flouciLikeId() => base64Url
    .encode(List.generate(16, (_) => _random.nextInt(256)))
    .substring(0, 22);

/// Random id shaped like Konnect's examples (24 hex characters).
String hexId([int bytes = 12]) => List.generate(
  bytes,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

/// Random UUID v4 string.
String uuid4() {
  final b = List.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Formats millimes as `12,500 DT` for the HTML pages.
String formatTnd(int millimes) {
  final d = millimes ~/ 1000;
  final m = (millimes % 1000).toString().padLeft(3, '0');
  return '$d,$m DT';
}

/// Escapes text for HTML.
String esc(String text) => const HtmlEscape().convert(text);

/// Shared look of the mock payment pages.
String page({
  required String gateway,
  required String title,
  required String body,
}) =>
    '''<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)} · $gateway (mock)</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 0; background: #f4f5f7; color: #1d1f23; }
  .banner { background: #b3261e; color: #fff; text-align: center; padding: 6px; font-size: 13px; }
  main { max-width: 420px; margin: 24px auto; background: #fff; border-radius: 12px; padding: 24px; box-shadow: 0 1px 4px rgba(0,0,0,.08); }
  h1 { font-size: 20px; margin: 0 0 4px; }
  .amount { font-size: 32px; font-weight: 700; margin: 16px 0; }
  .meta { color: #5f6368; font-size: 14px; word-break: break-all; }
  form { display: inline; }
  button { font-size: 17px; padding: 12px 20px; border-radius: 8px; border: 0; cursor: pointer; margin: 8px 8px 0 0; }
  .pay { background: #1a7f37; color: #fff; }
  .fail { background: #e8eaed; color: #1d1f23; }
</style>
</head>
<body>
<div class="banner">MOCK — aucun paiement réel / no real payment</div>
<main>
<h1>$gateway</h1>
$body
</main>
</body>
</html>''';
