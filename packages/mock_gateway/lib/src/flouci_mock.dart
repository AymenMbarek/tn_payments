import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'common.dart';
import 'config.dart';

/// A payment held by the Flouci mock.
class FlouciMockPayment {
  FlouciMockPayment({
    required this.id,
    required this.amount,
    required this.successLink,
    required this.failLink,
    required this.acceptCard,
    required this.expiresAt,
    this.webhook,
    this.webhookVersion = 1,
    this.trackingId,
  });

  final String id;

  /// Millimes.
  final int amount;
  final Uri successLink;
  final Uri failLink;
  final bool acceptCard;
  final DateTime expiresAt;
  final Uri? webhook;
  final int webhookVersion;
  final String? trackingId;

  /// SUCCESS, PENDING, EXPIRED or FAILURE.
  String status = 'PENDING';

  /// card, wallet or NA (verify `type`).
  String type = 'NA';
}

/// Mock of the Flouci API v2, mounted under `/flouci`.
///
/// Built from https://docs.flouci.com (pages: generate-transaction,
/// verify-transaction, payment-webhooks, payment-step, testing). Behaviour
/// the documentation does not describe is marked `MOCK CHOICE` and listed
/// in the README.
class FlouciMock {
  FlouciMock(this.config);

  final MockGatewayConfig config;
  final Map<String, FlouciMockPayment> payments = {};

  /// Webhook deliveries in flight (awaited by tests).
  final List<Future<void>> pendingWebhooks = [];

  Router get router => Router()
    ..post('/api/v2/generate_payment', _generate)
    ..get('/api/v2/verify_payment/<id>', _verify)
    ..get('/checkout/<id>', _checkout)
    ..post('/checkout/<id>/pay', (Request r, String id) => _complete(id, true))
    ..post(
      '/checkout/<id>/fail',
      (Request r, String id) => _complete(id, false),
    );

  // Documented error body shape: {"result": {"status": 400, "message": ...}}.
  Response _error(int status, String message) => jsonResponse({
    'result': {'status': status, 'message': message},
  }, status: status);

  bool _authorized(Request request) =>
      request.headers['authorization'] ==
      'Bearer ${config.flouciPublicKey}:${config.flouciPrivateKey}';

  Future<Response> _generate(Request request) async {
    // MOCK CHOICE: the HTTP status for bad keys is not documented.
    if (!_authorized(request)) return _error(401, 'Unauthorized');
    final body = await readJsonObject(request);
    if (body == null) return _error(400, 'Bad Request');

    // "amount (string, required): The amount to be paid in millimes."
    final amountText = body['amount'];
    final amount = amountText is String && RegExp(r'^\d+$').hasMatch(amountText)
        ? int.parse(amountText)
        : null;
    if (amount == null || amount <= 0) return _error(400, 'Bad Request');
    if (!isHttpUrl(body['success_link']) || !isHttpUrl(body['fail_link'])) {
      return _error(400, 'Bad Request');
    }
    final webhook = body['webhook'];
    if (webhook != null && !isHttpUrl(webhook)) {
      return _error(400, 'Bad Request');
    }
    // "webhook_version (integer, default 1) ... Any other value is rejected
    // with 400."
    final webhookVersion = body['webhook_version'] ?? 1;
    if (webhookVersion != 1 && webhookVersion != 2) {
      return _error(400, 'Bad Request');
    }
    // "session_timeout_secs (integer, optional, default 1200)".
    final timeout = body['session_timeout_secs'] ?? 1200;
    if (timeout is! int || timeout <= 0) return _error(400, 'Bad Request');
    final acceptCard = body['accept_card'] ?? false;
    if (acceptCard is! bool) return _error(400, 'Bad Request');
    final trackingId = body['developer_tracking_id'];

    final payment = FlouciMockPayment(
      id: flouciLikeId(),
      amount: amount,
      successLink: Uri.parse(body['success_link']! as String),
      failLink: Uri.parse(body['fail_link']! as String),
      acceptCard: acceptCard,
      expiresAt: config.now().add(Duration(seconds: timeout)),
      webhook: webhook is String ? Uri.parse(webhook) : null,
      webhookVersion: webhookVersion as int,
      trackingId: trackingId is String ? trackingId : null,
    );
    payments[payment.id] = payment;
    config.log('[flouci] created ${payment.id} ${formatTnd(amount)}');

    // Response shape from generate-transaction.
    return jsonResponse({
      'result': {
        'success': true,
        'payment_id': payment.id,
        'link': config.link('/flouci/checkout/${payment.id}').toString(),
        'developer_tracking_id': payment.trackingId,
      },
      'name': 'developers',
      'code': 0,
      'version': 'v2',
    });
  }

  void _expireIfNeeded(FlouciMockPayment p) {
    if (p.status == 'PENDING' && !config.now().isBefore(p.expiresAt)) {
      p.status = 'EXPIRED';
    }
  }

  Response _verify(Request request, String id) {
    if (!_authorized(request)) return _error(401, 'Unauthorized');
    final p = payments[id];
    // Documented: {"result": {"status": 404, "message": "Payment not found"}}.
    if (p == null) return _error(404, 'Payment not found');
    _expireIfNeeded(p);
    // Response shape from verify-transaction.
    return jsonResponse({
      'success': true,
      'result': {
        'type': p.type,
        'amount': p.amount,
        'status': p.status,
        'details': {
          'order_number': p.id,
          'name': 'Mock Payer',
          'approval_code': p.status == 'SUCCESS' ? '000000' : '',
          'phone_number': '',
          'email': '',
          'destination': <Object>[],
        },
        'developer_tracking_id': p.trackingId,
        // MOCK CHOICE: which settlement_status a fresh payment has is not
        // documented.
        'settlement_status': p.status == 'SUCCESS'
            ? 'PROCESSING'
            : 'NOT_APPLICABLE',
      },
      'status_code': 200,
      'name': 'developers',
      'code': 0,
      'version': '2.0.0',
    });
  }

  Response _checkout(Request request, String id) {
    final p = payments[id];
    if (p == null) {
      return htmlResponse(
        page(
          gateway: 'Flouci',
          title: 'Introuvable',
          body: '<p>Paiement introuvable.</p>',
        ),
        status: 404,
      );
    }
    _expireIfNeeded(p);
    if (p.status != 'PENDING') {
      return htmlResponse(
        page(
          gateway: 'Flouci',
          title: p.status,
          body: '<p>Ce paiement est déjà traité : <b>${esc(p.status)}</b>.</p>',
        ),
      );
    }
    final methods = p.acceptCard
        ? 'Carte bancaire ou wallet Flouci'
        : 'Wallet Flouci';
    return htmlResponse(
      page(
        gateway: 'Flouci',
        title: 'Paiement',
        body:
            '''
<div class="amount">${formatTnd(p.amount)}</div>
<p class="meta">Réf. ${esc(p.id)}${p.trackingId == null ? '' : ' · commande ${esc(p.trackingId!)}'}</p>
<p class="meta">$methods</p>
<form method="post" action="${config.link('/flouci/checkout/${p.id}/pay')}"><button class="pay" type="submit">Payer</button></form>
<form method="post" action="${config.link('/flouci/checkout/${p.id}/fail')}"><button class="fail" type="submit">Échouer</button></form>''',
      ),
    );
  }

  Response _complete(String id, bool success) {
    final p = payments[id];
    if (p == null) return htmlResponse('Not found', status: 404);
    _expireIfNeeded(p);
    if (p.status != 'PENDING') {
      return _checkout(Request('GET', config.link('/')), id);
    }
    p
      ..status = success ? 'SUCCESS' : 'FAILURE'
      ..type = success ? (p.acceptCard ? 'card' : 'wallet') : 'NA';
    config.log('[flouci] ${p.id} -> ${p.status}');
    if (p.webhook != null) pendingWebhooks.add(_sendWebhook(p, success));
    // payment-step: "the user is redirected to the merchant's site using the
    // success_link or fail_link". TODO(doc): query parameters added by the
    // real gateway are not documented, so the mock adds none.
    return seeOther(success ? p.successLink : p.failLink);
  }

  /// Signature header as documented: `t=<ts>,v1=<hex HMAC-SHA256>` over
  /// `"<t>.<signed content>"` with the private key. Implemented separately
  /// from tn_payments_core on purpose, so that each checks the other.
  String signature(List<int> content, int timestamp) {
    final mac = Hmac(
      sha256,
      utf8.encode(config.flouciPrivateKey),
    ).convert([...utf8.encode('$timestamp.'), ...content]);
    return 't=$timestamp,v1=$mac';
  }

  Future<void> _sendWebhook(FlouciMockPayment p, bool success) async {
    final timestamp = config.now().millisecondsSinceEpoch ~/ 1000;
    try {
      if (p.webhookVersion == 1) {
        // v1: GET <webhook>?payment_id=<id>&success=<True|False>
        final successText = success ? 'True' : 'False';
        final url = p.webhook!.replace(
          queryParameters: {
            ...p.webhook!.queryParameters,
            'payment_id': p.id,
            'success': successText,
          },
        );
        final res = await config.webhookClient.get(
          url,
          headers: {
            'X-Flouci-Signature': signature(
              utf8.encode('payment_id=${p.id}&success=$successText'),
              timestamp,
            ),
          },
        );
        config.log('[flouci] webhook v1 ${p.id} -> HTTP ${res.statusCode}');
      } else {
        // v2: POST JSON, signed over the raw body.
        final event = success ? 'payment.succeeded' : 'payment.failed';
        final body = utf8.encode(
          jsonEncode({
            'amount': p.amount,
            'created': config.now().toUtc().toIso8601String(),
            'currency': 'TND',
            'developer_tracking_id': p.trackingId,
            'event': event,
            'event_id': uuid4(),
            'payment_id': p.id,
            'payment_method': success
                ? (p.acceptCard ? 'card' : 'flouci')
                : 'NA',
          }),
        );
        final res = await config.webhookClient.post(
          p.webhook!,
          body: body,
          headers: {
            'Content-Type': 'application/json',
            'X-Flouci-Event': event,
            'X-Flouci-Signature': signature(body, timestamp),
          },
        );
        config.log('[flouci] webhook v2 ${p.id} -> HTTP ${res.statusCode}');
      }
      // MOCK CHOICE: Flouci retries 5 times with backoff on non-2xx; the
      // mock makes a single attempt.
    } on Object catch (e) {
      config.log('[flouci] webhook ${p.id} failed: $e');
    }
  }
}
