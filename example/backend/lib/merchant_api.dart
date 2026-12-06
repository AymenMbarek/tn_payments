/// Example merchant backend: the only place that holds gateway keys.
///
/// Routes used by the example app:
/// - `POST /payments` `{"amountMillimes": 40300, "orderId": "A-1",
///   "gateway": "flouci" | "konnect"}` → 201 + `PaymentSession` JSON
/// - `GET /payments/<id>` → 200 + verified `PaymentResult` JSON
///
/// Routes used by the gateways:
/// - `GET /webhooks/flouci` (webhook v1) and `POST /webhooks/flouci` (v2),
///   signed with `X-Flouci-Signature`
/// - `GET /webhooks/konnect?payment_ref=...` (no documented signature)
/// - `GET /payments/return/success|fail`: landing pages of the redirects
///   (the app intercepts them before they load).
library;

import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:tn_payments_core/tn_payments_core.dart';

/// A webhook accepted after server-side verification.
class VerifiedWebhook {
  /// Creates a record.
  VerifiedWebhook(this.result, {required this.source});

  /// Result of `verifyPayment` triggered by the webhook.
  final PaymentResult result;

  /// `flouci-v1`, `flouci-v2` or `konnect`.
  final String source;
}

/// The merchant HTTP API.
class MerchantApi {
  /// Creates the API. The first entry of [gateways] is the default one.
  MerchantApi({
    required this.gateways,
    required this.returnBaseUrl,
    this.webhookBaseUrl,
    this.flouciWebhookVerifier,
    this.log = print,
  }) : assert(gateways.isNotEmpty);

  /// Configured gateway clients (they hold the secret keys).
  final Map<TnGateway, PaymentGateway> gateways;

  /// Base of the success/fail URLs, as seen by the payer's device.
  final Uri returnBaseUrl;

  /// Base of the webhook URLs, as seen by the gateways; `null` disables
  /// webhooks.
  final Uri? webhookBaseUrl;

  /// Checks `X-Flouci-Signature`; Flouci webhooks are refused without it.
  final FlouciWebhookVerifier? flouciWebhookVerifier;

  /// Logger.
  final void Function(String) log;

  /// Webhooks accepted so far (newest last). A real shop would update its
  /// orders here, idempotently.
  final List<VerifiedWebhook> webhooks = [];

  /// Which gateway created each payment (a real shop stores this with the
  /// order).
  final Map<String, TnGateway> _gatewayOf = {};

  /// The shelf handler.
  Handler get handler =>
      (Router()
            ..post('/payments', _create)
            ..get('/payments/return/<outcome>', _returnPage)
            ..get('/payments/<id>', _verify)
            ..get('/webhooks/flouci', _flouciWebhookV1)
            ..post('/webhooks/flouci', _flouciWebhookV2)
            ..get('/webhooks/konnect', _konnectWebhook))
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
    final TnGateway id;
    try {
      id = body['gateway'] is String
          ? TnGateway.fromWireName(body['gateway']! as String)
          : gateways.keys.first;
    } on ArgumentError {
      return _json(400, {'error': 'Unknown gateway'});
    }
    final gateway = gateways[id];
    if (gateway == null) {
      return _json(400, {'error': '${id.wireName} is not configured'});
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
              : _url(webhookBaseUrl!, '/webhooks/${id.wireName}'),
          sessionTimeout: const Duration(minutes: 20),
          description: 'Commande ${orderId ?? ''}'.trim(),
        ),
      );
      _gatewayOf[session.paymentId] = id;
      log('created ${id.wireName} ${session.paymentId}');
      return _json(201, session.toJson());
    } on TnPaymentException catch (e) {
      return _error(e);
    }
  }

  Future<Response> _verify(Request request, String id) async {
    final gateway = gateways[_gatewayOf[id]];
    if (gateway == null) return _json(404, {'error': 'Unknown payment'});
    try {
      return _json(200, (await gateway.verifyPayment(id)).toJson());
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

  Future<Response> _flouciWebhookV1(Request request) async {
    final query = request.url.queryParameters;
    final paymentId = query['payment_id'];
    final success = query['success'];
    final valid =
        paymentId != null &&
        success != null &&
        (flouciWebhookVerifier?.verifyV1(
              signature: request.headers['x-flouci-signature'],
              paymentId: paymentId,
              success: success,
            ) ??
            false);
    if (!valid) return Response(401, body: 'invalid signature');
    return _accept(TnGateway.flouci, paymentId, source: 'flouci-v1');
  }

  Future<Response> _flouciWebhookV2(Request request) async {
    final bytes = await request.read().expand((chunk) => chunk).toList();
    final valid =
        flouciWebhookVerifier?.verifyV2(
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
    return _accept(TnGateway.flouci, event.paymentId, source: 'flouci-v2');
  }

  /// Konnect documents no webhook signature: the call is only a hint, and
  /// the status always comes from `verifyPayment`.
  Future<Response> _konnectWebhook(Request request) async {
    final ref = KonnectGateway.paymentRefFromWebhook(request.requestedUri);
    if (ref == null) return Response(400, body: 'payment_ref is required');
    return _accept(TnGateway.konnect, ref, source: 'konnect');
  }

  /// A webhook is only a notification: ask the gateway for the
  /// authoritative status.
  Future<Response> _accept(
    TnGateway id,
    String paymentId, {
    required String source,
  }) async {
    final gateway = gateways[id];
    if (gateway == null) return Response(404, body: 'gateway not configured');
    try {
      final result = await gateway.verifyPayment(paymentId);
      webhooks.add(VerifiedWebhook(result, source: source));
      log('webhook $source $paymentId -> ${result.status.name}');
      return Response.ok('ok');
    } on PaymentNotFoundException {
      return Response(404, body: 'unknown payment');
    } on TnPaymentException catch (e) {
      log('webhook $source $paymentId: verification failed: ${e.message}');
      // Non-2xx lets the gateway retry later.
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
