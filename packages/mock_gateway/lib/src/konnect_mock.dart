import 'dart:async';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'common.dart';
import 'config.dart';

/// A payment held by the Konnect mock.
class KonnectMockPayment {
  KonnectMockPayment({
    required this.id,
    required this.amount,
    required this.token,
    required this.type,
    required this.receiverWalletId,
    required this.acceptedPaymentMethods,
    this.expirationDate,
    this.description,
    this.orderId,
    this.webhook,
    this.successUrl,
    this.failUrl,
    this.silentWebhook = false,
  });

  final String id;

  /// Millimes for TND, centimes for EUR/USD.
  final int amount;
  final String token;
  final String type;
  final String receiverWalletId;
  final List<Object?> acceptedPaymentMethods;
  final DateTime? expirationDate;
  final String? description;
  final String? orderId;
  final Uri? webhook;
  final Uri? successUrl;
  final Uri? failUrl;
  final bool silentWebhook;

  /// `completed` or `pending` (documented values).
  String status = 'pending';
  int reachedAmount = 0;
  final List<Map<String, Object?>> transactions = [];
}

/// Mock of the Konnect API v2, mounted under `/konnect`.
///
/// Built from https://docs.konnect.network (environments, initiate-payment,
/// get-payment-details, webhook). Behaviour the documentation does not
/// describe is marked `MOCK CHOICE` and listed in the README.
class KonnectMock {
  KonnectMock(this.config);

  final MockGatewayConfig config;
  final Map<String, KonnectMockPayment> payments = {};

  /// Webhook deliveries in flight (awaited by tests).
  final List<Future<void>> pendingWebhooks = [];

  Router get router => Router()
    ..post('/api/v2/payments/init-payment', _init)
    ..get('/api/v2/payments/<id>', _details)
    ..get('/pay', _payPage)
    ..post('/pay/<id>/pay', (Request r, String id) => _complete(id, true))
    ..post('/pay/<id>/fail', (Request r, String id) => _complete(id, false));

  // MOCK CHOICE: error bodies are not documented; status codes 401 and 404
  // are ("Invalid Authentication", "Payment Not Found").
  Response _error(int status, String message) =>
      jsonResponse({'message': message}, status: status);

  bool _authorized(Request request) =>
      request.headers['x-api-key'] == config.konnectApiKey;

  Future<Response> _init(Request request) async {
    if (!_authorized(request)) return _error(401, 'Invalid Authentication');
    final body = await readJsonObject(request);
    if (body == null) return _error(400, 'Invalid body');

    final receiver = body['receiverWalletId'];
    final amount = body['amount'];
    if (receiver is! String || receiver.isEmpty) {
      return _error(400, 'receiverWalletId is required');
    }
    // "amount (required, number): Payment amount (in Millimes for TND /
    // Centimes for EUR and USD)". MOCK CHOICE: fractions are rejected.
    if (amount is! int || amount <= 0) {
      return _error(400, 'amount must be a positive integer');
    }
    final token = body['token'] ?? 'TND';
    if (token is! String || !const ['TND', 'EUR', 'USD'].contains(token)) {
      return _error(400, 'token must be TND, EUR or USD');
    }
    final type = body['type'] ?? 'immediate';
    if (type != 'immediate' && type != 'partial') {
      return _error(400, 'type must be immediate or partial');
    }
    for (final key in ['webhook', 'successUrl', 'failUrl']) {
      if (body[key] != null && !isHttpUrl(body[key])) {
        return _error(400, '$key must be an http(s) URL');
      }
    }
    final lifespan = body['lifespan'];
    if (lifespan != null && (lifespan is! int || lifespan <= 0)) {
      return _error(400, 'lifespan must be a positive number of minutes');
    }
    Uri? url(String key) =>
        body[key] is String ? Uri.parse(body[key]! as String) : null;

    final payment = KonnectMockPayment(
      id: hexId(),
      amount: amount,
      token: token,
      type: type as String,
      receiverWalletId: receiver,
      acceptedPaymentMethods: body['acceptedPaymentMethods'] is List
          ? body['acceptedPaymentMethods']! as List<Object?>
          : const ['wallet', 'bank_card', 'e-DINAR'],
      // MOCK CHOICE: without lifespan the payment never expires.
      expirationDate: lifespan is int
          ? config.now().add(Duration(minutes: lifespan))
          : null,
      description: body['description'] as String?,
      orderId: body['orderId'] as String?,
      webhook: url('webhook'),
      successUrl: url('successUrl'),
      failUrl: url('failUrl'),
      silentWebhook: body['silentWebhook'] == true,
    );
    payments[payment.id] = payment;
    config.log(
      '[konnect] created ${payment.id} ${payment.amount} ${payment.token}',
    );

    // Response shape from initiate-payment.
    return jsonResponse({
      'payUrl': config.link('/konnect/pay', {
        'payment_ref': payment.id,
      }).toString(),
      'paymentRef': payment.id,
    });
  }

  bool _expired(KonnectMockPayment p) =>
      p.expirationDate != null && !config.now().isBefore(p.expirationDate!);

  Response _details(Request request, String id) {
    if (!_authorized(request)) return _error(401, 'Invalid Authentication');
    final p = payments[id];
    if (p == null) return _error(404, 'Payment Not Found');
    // Field list from get-payment-details.
    return jsonResponse({
      'payment': {
        'id': p.id,
        'status': p.status,
        'amountDue': p.amount - p.reachedAmount,
        'reachedAmount': p.reachedAmount,
        'amount': p.amount,
        'token': p.token,
        // MOCK CHOICE: no currency conversion.
        'convertedAmount': p.amount,
        'exchangeRate': 1,
        'expirationDate': p.expirationDate?.toUtc().toIso8601String(),
        'shortId': p.id.substring(0, 9),
        'link': config.link('/konnect/pay', {'payment_ref': p.id}).toString(),
        'webhook': p.webhook?.toString(),
        'successUrl': p.successUrl?.toString(),
        'failUrl': p.failUrl?.toString(),
        'orderId': p.orderId,
        'type': p.type,
        'details': p.description,
        'acceptedPaymentMethods': p.acceptedPaymentMethods,
        'receiverWallet': {'id': p.receiverWalletId},
        'transactions': p.transactions,
      },
    });
  }

  Response _payPage(Request request) {
    final id = request.url.queryParameters['payment_ref'];
    final p = id == null ? null : payments[id];
    if (p == null) {
      return htmlResponse(
        page(
          gateway: 'Konnect',
          title: 'Introuvable',
          body: '<p>Paiement introuvable.</p>',
        ),
        status: 404,
      );
    }
    if (p.status == 'completed' || _expired(p)) {
      return htmlResponse(
        page(
          gateway: 'Konnect',
          title: 'Terminé',
          body:
              '<p>${p.status == 'completed' ? 'Paiement déjà effectué.' : 'Lien de paiement expiré.'}</p>',
        ),
      );
    }
    final unit = p.token == 'TND'
        ? formatTnd(p.amount)
        : '${p.amount / 100} ${p.token}';
    return htmlResponse(
      page(
        gateway: 'Konnect',
        title: 'Paiement',
        body:
            '''
<div class="amount">$unit</div>
<p class="meta">Réf. ${esc(p.id)}${p.orderId == null ? '' : ' · commande ${esc(p.orderId!)}'}</p>
${p.description == null ? '' : '<p>${esc(p.description!)}</p>'}
<form method="post" action="${config.link('/konnect/pay/${p.id}/pay')}"><button class="pay" type="submit">Payer</button></form>
<form method="post" action="${config.link('/konnect/pay/${p.id}/fail')}"><button class="fail" type="submit">Échouer</button></form>''',
      ),
    );
  }

  Response _complete(String id, bool success) {
    final p = payments[id];
    if (p == null) return htmlResponse('Not found', status: 404);
    if (p.status == 'completed' || _expired(p)) {
      return _payPage(
        Request('GET', config.link('/konnect/pay', {'payment_ref': id})),
      );
    }
    if (success) {
      p
        ..status = 'completed'
        ..reachedAmount = p.amount;
    }
    // "transactions[].status: success: Transaction was successful. Other
    // statuses indicate various failure or pending states."
    // MOCK CHOICE: a failed attempt is recorded as "failure" and the payment
    // stays "pending" (documented: "pending: Payment has failed or hasn't
    // been attempted yet").
    p.transactions.add({
      'status': success ? 'success' : 'failure',
      'method': 'bank_card',
      'amount': success ? p.amount : 0,
      'createdAt': config.now().toUtc().toIso8601String(),
    });
    config.log(
      '[konnect] ${p.id} -> ${success ? 'completed' : 'failed attempt'}',
    );
    if (p.webhook != null) pendingWebhooks.add(_sendWebhook(p));

    // successUrl/failUrl are DEPRECATED and "ignored if webhook is active
    // and not silent". TODO(doc): what the payer then sees, and which query
    // parameters a redirect carries, is not documented.
    final target = success ? p.successUrl : p.failUrl;
    final redirect = target != null && (p.webhook == null || p.silentWebhook);
    if (redirect) return seeOther(target);
    return htmlResponse(
      page(
        gateway: 'Konnect',
        title: success ? 'Succès' : 'Échec',
        body:
            '<p>${success ? 'Paiement effectué.' : 'Le paiement a échoué.'}</p>',
      ),
    );
  }

  Future<void> _sendWebhook(KonnectMockPayment p) async {
    // Documented: GET <webhook>?payment_ref=<id>, on every status change.
    final url = p.webhook!.replace(
      queryParameters: {...p.webhook!.queryParameters, 'payment_ref': p.id},
    );
    try {
      final res = await config.webhookClient.get(url);
      config.log('[konnect] webhook ${p.id} -> HTTP ${res.statusCode}');
    } on Object catch (e) {
      config.log('[konnect] webhook ${p.id} failed: $e');
    }
  }
}
