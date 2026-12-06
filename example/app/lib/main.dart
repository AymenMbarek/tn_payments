import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:tn_payments/tn_payments.dart';

import 'backend_client.dart';

/// Backend URL: `--dart-define=BACKEND_URL=...`; by default the host
/// machine as seen from the Android emulator or the iOS simulator.
Uri _backendUrl() {
  const fromDefine = String.fromEnvironment('BACKEND_URL');
  if (fromDefine.isNotEmpty) return Uri.parse(fromDefine);
  return Uri.parse(
    Platform.isAndroid ? 'http://10.0.2.2:8080' : 'http://localhost:8080',
  );
}

void main() => runApp(const ExampleApp());

/// Example app.
class ExampleApp extends StatelessWidget {
  /// Creates the app.
  const ExampleApp({super.key, this.backend});

  /// Injected in tests.
  final BackendClient? backend;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'tn_payments example',
    theme: ThemeData(colorSchemeSeed: const Color(0xFF1A7F37)),
    home: CheckoutPage(backend: backend ?? BackendClient(_backendUrl())),
  );
}

/// Amount entry, payment and result.
class CheckoutPage extends StatefulWidget {
  /// Creates the page.
  const CheckoutPage({super.key, required this.backend});

  /// Merchant backend.
  final BackendClient backend;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _amount = TextEditingController(text: '40,300');
  var _gateway = TnGateway.flouci;
  var _busy = false;
  PaymentResult? _result;
  String? _error;

  Money? get _parsed {
    try {
      final money = Money.parse(_amount.text);
      return money.isPositive ? money : null;
    } on PaymentValidationException {
      return null;
    }
  }

  Future<void> _pay() async {
    final amount = _parsed;
    if (amount == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final session = await widget.backend.createPayment(
        amount,
        gateway: _gateway,
        orderId: 'demo-${DateTime.now().millisecondsSinceEpoch}',
      );
      if (!mounted) return;
      final result = await TnPayments.pay(
        context,
        session: session,
        verify: widget.backend.verifyPayment,
        // tn_payments has no Material dependency: wrap its view in our own
        // Material page.
        pageBuilder: (context, paymentView, close) => Scaffold(
          appBar: AppBar(
            title: Text('Paiement ${_names[_gateway]} (mock)'),
            leading: CloseButton(onPressed: close),
          ),
          body: paymentView,
        ),
      );
      setState(() => _result = result);
    } on TnPaymentException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amount = _parsed;
    return Scaffold(
      appBar: AppBar(title: const Text('tn_payments · démo')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Card(
            child: ListTile(
              leading: Icon(Icons.science_outlined),
              title: Text('Mode mock'),
              subtitle: Text(
                'Aucun paiement réel : le backend parle au mock gateway local.',
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Montant (DT)',
              helperText: 'Ex. 40,300 — 3 décimales maximum (millimes)',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (amount != null) ...[
            const SizedBox(height: 12),
            Text(
              amount.format(),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(AmountInWords.french(amount)),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text(AmountInWords.arabic(amount)),
            ),
          ],
          const SizedBox(height: 20),
          SegmentedButton<TnGateway>(
            segments: [
              for (final g in _names.keys)
                ButtonSegment(value: g, label: Text(_names[g]!)),
            ],
            selected: {_gateway},
            onSelectionChanged: _busy
                ? null
                : (s) => setState(() => _gateway = s.single),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || amount == null ? null : _pay,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.lock_outline),
            label: Text('Payer avec ${_names[_gateway]}'),
          ),
          const SizedBox(height: 20),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_result != null) _ResultCard(result: _result!),
        ],
      ),
    );
  }
}

/// Gateways offered by the example backend.
const _names = {TnGateway.flouci: 'Flouci', TnGateway.konnect: 'Konnect'};

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final PaymentResult result;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (result.status) {
      PaymentStatus.success => (Icons.check_circle, 'Paiement confirmé'),
      PaymentStatus.failed => (Icons.cancel, 'Paiement refusé'),
      PaymentStatus.expired => (Icons.timer_off, 'Session expirée'),
      PaymentStatus.cancelled => (Icons.close, 'Paiement abandonné'),
      PaymentStatus.pending => (Icons.hourglass_top, 'En attente'),
      PaymentStatus.unknown => (Icons.help, 'Statut inconnu'),
    };
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(
          [
            'Réf. ${result.paymentId}',
            if (result.amount != null) result.amount!.format(),
            result.verified ? 'vérifié par le serveur' : 'NON vérifié',
            if (result.rawStatus != null) 'statut brut : ${result.rawStatus}',
          ].join('\n'),
        ),
        isThreeLine: true,
      ),
    );
  }
}
