/// Local mock of the Flouci and Konnect payment APIs, for offline tests.
///
/// **Not a real gateway.** It reproduces the documented request/response
/// shapes so that tn_payments can be tested end to end without merchant
/// accounts. Undocumented behaviour is marked `MOCK CHOICE` in the code.
library;

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'src/common.dart';
import 'src/config.dart';
import 'src/flouci_mock.dart';
import 'src/konnect_mock.dart';

export 'src/config.dart';
export 'src/flouci_mock.dart' show FlouciMock, FlouciMockPayment;
export 'src/konnect_mock.dart' show KonnectMock, KonnectMockPayment;

/// The mock server: Flouci under `/flouci`, Konnect under `/konnect`.
class MockGateway {
  /// Creates the mock.
  MockGateway(this.config)
    : flouci = FlouciMock(config),
      konnect = KonnectMock(config);

  /// Settings.
  final MockGatewayConfig config;

  /// Flouci part (state inspectable in tests).
  final FlouciMock flouci;

  /// Konnect part (state inspectable in tests).
  final KonnectMock konnect;

  /// The shelf handler.
  Handler get handler {
    final router = Router()
      ..get('/', _index)
      ..get('/health', (Request _) => jsonResponse({'status': 'ok'}))
      ..mount('/flouci/', flouci.router.call)
      ..mount('/konnect/', konnect.router.call);
    return router.call;
  }

  /// Waits for webhook calls triggered so far (tests).
  Future<void> flushWebhooks() =>
      Future.wait([...flouci.pendingWebhooks, ...konnect.pendingWebhooks]);

  Response _index(Request request) => htmlResponse(
    page(
      gateway: 'tn_payments mock gateway',
      title: 'Index',
      body:
          '''
<p>Flouci: <code>${config.link('/flouci')}</code> (API v2)</p>
<p>Konnect: <code>${config.link('/konnect/api/v2')}</code></p>
<p class="meta">Flouci keys: ${esc(config.flouciPublicKey)} / (private key set) · Konnect x-api-key: (set)</p>''',
    ),
  );
}
