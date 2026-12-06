/// Example merchant backend: the only place that holds gateway keys.
///
/// Routes used by the example app:
/// - `POST /payments` `{"amountMillimes": 40300, "orderId": "A-1"}`
///   → 201 + `PaymentSession` JSON
/// - `GET /payments/<id>` → 200 + verified `PaymentResult` JSON
///
/// Routes used by the gateway:
/// - `GET /webhooks/flouci` (webhook v1) and `POST /webhooks/flouci` (v2)
/// - `GET /payments/return/success|fail`: landing pages of the redirects
///   (the app intercepts them before they load).
library;

import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

/// A webhook that passed signature checking and server verification.
class VerifiedWebhook {
  /// Creates a record.
  VerifiedWebhook(this.result, {required this.version});

  /// Result of `verifyPayment` triggered by the webhook.
  final PaymentResult result;

  /// Webhook format (1 or 2).
  final int version;
}

/// The merchant HTTP API.
class MerchantApi {
  /// Creates the API.
  MerchantApi({
    required this.gateway,
    required this.returnBaseUrl,
    this.webhookBaseUrl,
    this.webhookVerifier,
    this.log = print,
  });

  /// Gateway client (holds the secret keys).
  final PaymentGateway gateway;

  /// Base of the success/fail URLs, as seen by the payer's device.
  final Uri returnBaseUrl;

  /// Base of the webhook URL, as seen by the gateway; `null` disables
  /// webhooks.
  final Uri? webhookBaseUrl;

  /// Checks `X-Flouci-Signature`; required when [webhookBaseUrl] is set.
  final FlouciWebhookVerifier? webhookVerifier;

  /// Logger.
  final void Function(String) log;

  /// Webhooks accepted so far (newest last). A real shop would update its
  /// orders here, idempotently.
  final List<VerifiedWebhook> webhooks = [];

  /// The shelf handler.
  Handler get handler =>
      (Router()
            ..post('/payments', _create)
            ..get('/payments/return/<outcome>', _returnPage)
            ..get('/payments/<id>', _verify)
            ..get('/webhooks/flouci', _webhookV1)
            ..post('/webhooks/flouci', _webhookV2))
          .call;

  Uri _url(Uri base, String path) {
    final prefix = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(path: '$prefix$path');
  }

  Future<Response> _create(Request request) async {
    final Object? body;
    try {
      body = jsonDecode(await request.readAsString());
    } on FormatException {
      return _json(400, {'error': 'Body must be JSON'});
    }
    if (body is! Map<String, Object?> || body['amountMillimes'] is! int) {
      return _json(400, {'error': 'amountMillimes (integer) is required'});
    }
    final orderId = body['orderId'];
    try {
      final session = await gateway.createPayment(
        PaymentRequest(
          amount: Money.millimes(body['amountMillimes']! as int),
          successUrl: _url(returnBaseUrl, '/payments/return/success'),
          failUrl: _url(returnBaseUrl, '/payments/return/fail'),
          orderId: orderId is String ? orderId : null,
          webhookUrl: webhookBaseUrl == null
              ? null
              : _url(webhookBaseUrl!, '/webhooks/flouci'),
          sessionTimeout: const Duration(minutes: 20),
        ),
      );
      log('created ${session.paymentId}');
      return _json(201, session.toJson());
    } on TnPaymentException catch (e) {
      return _error(e);
    }
  }

  Future<Response> _verify(Request request, String id) async {
    try {
      final result = await gateway.verifyPayment(id);
      return _json(200, result.toJson());
    } on TnPaymentException catch (e) {
      return _error(e);
    }
  }

  Response _returnPage(Request request, String outcome) => Response.ok(
    '<!DOCTYPE html><meta charset="utf-8"><title>Retour</title>'
    '<p>Paiement ${outcome == 'success' ? 'terminé' : 'non abouti'} — '
    'vérification côté serveur en cours.</p>',
    headers: {'content-type': 'text/html; charset=utf-8'},
  );

  Future<Response> _webhookV1(Request request) async {
    final query = request.url.queryParameters;
    final paymentId = query['payment_id'];
    final success = query['success'];
    final valid =
        paymentId != null &&
        success != null &&
        (webhookVerifier?.verifyV1(
              signature: request.headers['x-flouci-signature'],
              paymentId: paymentId,
              success: success,
            ) ??
            false);
    if (!valid) return Response(401, body: 'invalid signature');
    return _acceptWebhook(paymentId, version: 1);
  }

  Future<Response> _webhookV2(Request request) async {
    final bytes = await request.read().expand((chunk) => chunk).toList();
    final valid =
        webhookVerifier?.verifyV2(
          signature: request.headers['x-flouci-signature'],
          rawBody: bytes,
        ) ??
        false;
    if (!valid) return Response(401, body: 'invalid signature');
    final FlouciWebhookEvent event;
    try {
      event = FlouciWebhookEvent.fromJson(
        jsonDecode(utf8.decode(bytes)) as Map<String, Object?>,
      );
    } on Object {
      return Response(400, body: 'invalid body');
    }
    return _acceptWebhook(event.paymentId, version: 2);
  }

  /// A signed webhook is only a notification: ask the gateway for the
  /// authoritative status, as the Flouci documentation recommends.
  Future<Response> _acceptWebhook(
    String paymentId, {
    required int version,
  }) async {
    try {
      final result = await gateway.verifyPayment(paymentId);
      webhooks.add(VerifiedWebhook(result, version: version));
      log('webhook v$version $paymentId -> ${result.status.name}');
      return Response.ok('ok');
    } on TnPaymentException catch (e) {
      log('webhook v$version $paymentId: verification failed: ${e.message}');
      // Non-2xx makes the gateway retry later.
      return Response(503, body: 'retry later');
    }
  }

  Response _error(TnPaymentException e) => switch (e) {
    PaymentValidationException() => _json(400, {'error': e.message}),
    PaymentNotFoundException() => _json(404, {'error': e.message}),
    PaymentNetworkException() ||
    PaymentAuthException() ||
    PaymentGatewayException() => _json(502, {'error': e.message}),
  };

  Response _json(int status, Object body) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json'},
  );
}
