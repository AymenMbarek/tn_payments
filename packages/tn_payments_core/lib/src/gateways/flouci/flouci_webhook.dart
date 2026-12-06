import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../../exceptions.dart';
import '../../money/money.dart';

/// Verifies the `X-Flouci-Signature` header of Flouci payment webhooks.
///
/// Source: https://docs.flouci.com/api-reference/payment-webhooks
/// - Header: `X-Flouci-Signature: t=<unix timestamp>,v1=<hex HMAC-SHA256>`.
/// - Key: the app private token.
/// - Signature: `HMAC-SHA256(private_token, "<t>.<signed content>")`.
/// - Signed content, v1: `payment_id=<payment_id>&success=<success>` with
///   both values exactly as received (`success` is `True` or `False`).
/// - Signed content, v2: the raw request body, byte for byte — do not
///   re-serialize the JSON.
/// - "Reject timestamps older than a few minutes to block replays"; the
///   official samples use 300 seconds, the default [tolerance] here.
/// - Compare in constant time.
///
/// A valid signature only proves the call comes from Flouci: still call
/// `verifyPayment` before delivering goods, as the documentation advises.
final class FlouciWebhookVerifier {
  /// Creates a verifier for the app whose private key is [privateKey].
  FlouciWebhookVerifier({
    required String privateKey,
    this.tolerance = const Duration(seconds: 300),
    DateTime Function()? now,
  }) : _key = utf8.encode(privateKey),
       _now = now ?? DateTime.now {
    if (privateKey.isEmpty) {
      throw const PaymentValidationException('privateKey must not be empty');
    }
  }

  /// Name of the signature header.
  static const String signatureHeader = 'X-Flouci-Signature';

  /// Name of the event header sent with v2 webhooks.
  static const String eventHeader = 'X-Flouci-Event';

  /// Maximum accepted age (and clock skew) of the signature timestamp.
  final Duration tolerance;

  final List<int> _key;
  final DateTime Function() _now;

  /// Verifies a v1 webhook (`GET ?payment_id=...&success=...`).
  ///
  /// Pass the query values exactly as received.
  bool verifyV1({
    required String? signature,
    required String paymentId,
    required String success,
  }) =>
      _verify(signature, utf8.encode('payment_id=$paymentId&success=$success'));

  /// Verifies a v2 webhook (`POST`, JSON body) from its raw bytes.
  bool verifyV2({required String? signature, required List<int> rawBody}) =>
      _verify(signature, rawBody);

  /// Computes the header value for [content] at [timestamp]. Used by the
  /// mock gateway and tests to produce signed webhooks.
  String sign(List<int> content, {required int timestamp}) =>
      't=$timestamp,v1=${_hmac(timestamp, content)}';

  bool _verify(String? header, List<int> content) {
    if (header == null) return false;
    final parsed = _parseHeader(header);
    if (parsed == null) return false;
    final (timestamp, signatures) = parsed;
    final nowSeconds = _now().millisecondsSinceEpoch ~/ 1000;
    if ((nowSeconds - timestamp).abs() > tolerance.inSeconds) return false;
    final expected = _hmac(timestamp, content);
    return signatures.any(
      (s) => _constantTimeEquals(s.toLowerCase(), expected),
    );
  }

  String _hmac(int timestamp, List<int> content) {
    final message = [...utf8.encode('$timestamp.'), ...content];
    return Hmac(sha256, _key).convert(message).toString();
  }

  static (int, List<String>)? _parseHeader(String header) {
    int? timestamp;
    final signatures = <String>[];
    for (final part in header.split(',')) {
      final index = part.indexOf('=');
      if (index <= 0) continue;
      final key = part.substring(0, index).trim();
      final value = part.substring(index + 1).trim();
      if (key == 't') timestamp = int.tryParse(value);
      if (key == 'v1' && value.isNotEmpty) signatures.add(value);
    }
    if (timestamp == null || signatures.isEmpty) return null;
    return (timestamp, signatures);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

/// Body of a Flouci v2 payment webhook.
///
/// Source: https://docs.flouci.com/api-reference/payment-webhooks (v2).
@immutable
final class FlouciWebhookEvent {
  /// Creates an event.
  const FlouciWebhookEvent({
    required this.event,
    required this.eventId,
    required this.paymentId,
    required this.amount,
    required this.currency,
    this.created,
    this.developerTrackingId,
    this.paymentMethod,
  });

  /// Decodes a verified v2 body. Throws [PaymentValidationException] when a
  /// required field is missing.
  factory FlouciWebhookEvent.fromJson(Map<String, Object?> json) {
    final event = json['event'];
    final eventId = json['event_id'];
    final paymentId = json['payment_id'];
    final amount = json['amount'];
    if (event is! String ||
        eventId is! String ||
        paymentId is! String ||
        amount is! int) {
      throw const PaymentValidationException('Invalid Flouci webhook body');
    }
    final created = json['created'];
    return FlouciWebhookEvent(
      event: event,
      eventId: eventId,
      paymentId: paymentId,
      amount: Money.millimes(amount),
      currency: json['currency'] as String? ?? Money.currencyCode,
      created: created is String ? DateTime.tryParse(created) : null,
      developerTrackingId: json['developer_tracking_id'] as String?,
      paymentMethod: json['payment_method'] as String?,
    );
  }

  /// `payment.succeeded` or `payment.failed`.
  final String event;

  /// Unique event id: use it to ignore duplicate deliveries (retries).
  final String eventId;

  /// Flouci payment id.
  final String paymentId;

  /// Amount (`amount`, integer millimes).
  final Money amount;

  /// Always `TND` according to the documentation.
  final String currency;

  /// Event creation time.
  final DateTime? created;

  /// Merchant tracking id given at creation.
  final String? developerTrackingId;

  /// `card`, `flouci`, `mpayment`, or `NA` when the session expired.
  final String? paymentMethod;

  /// Whether the event reports a successful payment.
  bool get succeeded => event == 'payment.succeeded';

  /// JSON body, as Flouci sends it.
  Map<String, Object?> toJson() => {
    'event': event,
    'event_id': eventId,
    if (created != null) 'created': created!.toUtc().toIso8601String(),
    'payment_id': paymentId,
    'developer_tracking_id': developerTrackingId,
    'amount': amount.millimes,
    'currency': currency,
    if (paymentMethod != null) 'payment_method': paymentMethod,
  };
}
