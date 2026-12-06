/// Flutter SDK for Tunisian payment gateways.
///
/// Flow: your backend creates the payment with its secret keys (see
/// `package:tn_payments_core`) and returns a [PaymentSession]; the app opens
/// it with [TnPayments.pay] or [TnPaymentView], then asks the backend to
/// verify the result.
///
/// This library re-exports `package:tn_payments_core`, but the gateway
/// clients it contains (e.g. `FlouciGateway`) need secret keys: never use
/// them in the app.
library;

export 'package:tn_payments_core/tn_payments_core.dart';

export 'src/payment_flow.dart' show PaymentVerifier, finalizeResult;
export 'src/redirect_matcher.dart';
export 'src/tn_payment_view.dart';
export 'src/tn_payments.dart';
