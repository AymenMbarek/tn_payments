/// Pure Dart core of tn_payments: typed payment models, money helpers and
/// server-side gateway clients.
///
/// This library has no Flutter dependency, so it runs in a Dart backend.
/// Gateway clients hold secret keys: never use them in a mobile app.
library;

export 'src/banking/tunisian_iban.dart';
export 'src/exceptions.dart';
export 'src/gateway.dart';
export 'src/gateways/flouci/flouci_gateway.dart';
export 'src/gateways/flouci/flouci_webhook.dart';
export 'src/gateways/konnect/konnect_gateway.dart';
export 'src/models/payment_request.dart';
export 'src/models/payment_result.dart';
export 'src/models/payment_session.dart';
export 'src/models/payment_status.dart';
export 'src/money/amount_in_words.dart';
export 'src/money/money.dart';
export 'src/money/tax.dart';
