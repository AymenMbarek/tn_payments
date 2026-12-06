/// Gateway-independent status of a payment.
enum PaymentStatus {
  /// The payment is confirmed as paid.
  success,

  /// Not finished yet: the payer can still pay, or the outcome is not known.
  pending,

  /// The payment failed (refused card, insufficient balance...).
  failed,

  /// The payment session expired before being paid.
  expired,

  /// The payer closed the payment page before reaching a result.
  cancelled,

  /// The gateway returned a status whose meaning is not documented.
  /// See `PaymentResult.rawStatus`.
  unknown;

  /// Whether no further change is expected for this status.
  bool get isFinal => switch (this) {
    success || failed || expired => true,
    pending || cancelled || unknown => false,
  };
}

/// Supported payment gateways.
enum TnGateway {
  /// Flouci — https://docs.flouci.com
  flouci('flouci'),

  /// Konnect — https://docs.konnect.network (not implemented yet).
  konnect('konnect'),

  /// ClicToPay (not implemented yet: no public documentation available).
  clictopay('clictopay');

  const TnGateway(this.wireName);

  /// Stable identifier used in JSON.
  final String wireName;

  /// Parses [wireName]; throws [ArgumentError] when unknown.
  static TnGateway fromWireName(String name) => values.firstWhere(
    (g) => g.wireName == name,
    orElse: () => throw ArgumentError.value(name, 'name', 'Unknown gateway'),
  );
}
