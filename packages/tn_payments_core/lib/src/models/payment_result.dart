import 'package:meta/meta.dart';

import '../exceptions.dart';
import '../money/money.dart';
import 'payment_status.dart';

/// Outcome of a payment.
///
/// Two kinds of results exist:
/// - **observed** ([verified] is `false`): the app saw the WebView reach the
///   success or fail URL. A redirect can be forged or misread, so this is
///   only a hint for the UI.
/// - **verified** ([verified] is `true`): the merchant backend asked the
///   gateway (e.g. Flouci `verify_payment`). Only deliver goods on a
///   verified [PaymentStatus.success].
@immutable
final class PaymentResult {
  /// Creates a result.
  const PaymentResult({
    required this.gateway,
    required this.paymentId,
    required this.status,
    required this.verified,
    this.amount,
    this.rawStatus,
    this.orderId,
  });

  /// Decodes the JSON produced by [toJson].
  factory PaymentResult.fromJson(Map<String, Object?> json) {
    try {
      final amount = json['amountMillimes'];
      return PaymentResult(
        gateway: TnGateway.fromWireName(json['gateway']! as String),
        paymentId: json['paymentId']! as String,
        status: PaymentStatus.values.byName(json['status']! as String),
        verified: json['verified']! as bool,
        amount: amount == null ? null : Money.millimes(amount as int),
        rawStatus: json['rawStatus'] as String?,
        orderId: json['orderId'] as String?,
      );
    } on Object catch (e) {
      throw PaymentValidationException('Invalid PaymentResult JSON', cause: e);
    }
  }

  /// The gateway of the payment.
  final TnGateway gateway;

  /// Gateway identifier of the payment.
  final String paymentId;

  /// Normalized status.
  final PaymentStatus status;

  /// Whether [status] comes from a server-side verification.
  final bool verified;

  /// Amount reported by the gateway, when known.
  final Money? amount;

  /// Status exactly as returned by the gateway (e.g. `PREAUTH_SUCCESS`).
  final String? rawStatus;

  /// Merchant reference echoed by the gateway.
  final String? orderId;

  /// `true` only for a verified success: the condition to deliver goods.
  bool get isPaid => verified && status == PaymentStatus.success;

  /// Copy with some fields replaced.
  PaymentResult copyWith({PaymentStatus? status, bool? verified}) =>
      PaymentResult(
        gateway: gateway,
        paymentId: paymentId,
        status: status ?? this.status,
        verified: verified ?? this.verified,
        amount: amount,
        rawStatus: rawStatus,
        orderId: orderId,
      );

  /// JSON representation, for the backend → app hand-off.
  Map<String, Object?> toJson() => {
    'gateway': gateway.wireName,
    'paymentId': paymentId,
    'status': status.name,
    'verified': verified,
    if (amount != null) 'amountMillimes': amount!.millimes,
    if (rawStatus != null) 'rawStatus': rawStatus,
    if (orderId != null) 'orderId': orderId,
  };

  @override
  bool operator ==(Object other) =>
      other is PaymentResult &&
      other.gateway == gateway &&
      other.paymentId == paymentId &&
      other.status == status &&
      other.verified == verified &&
      other.amount == amount &&
      other.rawStatus == rawStatus &&
      other.orderId == orderId;

  @override
  int get hashCode => Object.hash(
    gateway,
    paymentId,
    status,
    verified,
    amount,
    rawStatus,
    orderId,
  );

  @override
  String toString() =>
      'PaymentResult(${gateway.wireName}, $paymentId, '
      '${status.name}, verified: $verified)';
}
