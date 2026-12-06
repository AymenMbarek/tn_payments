import 'dart:io';

import 'package:args/args.dart';
import 'package:mock_gateway/mock_gateway.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;

/// Starts the mock gateway.
///
///   dart run bin/mock_gateway.dart --port 8090 --public-url http://10.0.2.2:8090
///
/// Every option can also be set with an environment variable (PORT,
/// PUBLIC_URL, FLOUCI_PUBLIC_KEY, FLOUCI_PRIVATE_KEY, KONNECT_API_KEY).
Future<void> main(List<String> arguments) async {
  final env = Platform.environment;
  final parser = ArgParser()
    ..addOption('host', defaultsTo: env['HOST'] ?? '0.0.0.0')
    ..addOption('port', defaultsTo: env['PORT'] ?? '8090')
    ..addOption(
      'public-url',
      help: 'URL the payer device uses to reach the mock (payment links).',
      defaultsTo: env['PUBLIC_URL'],
    )
    ..addOption(
      'flouci-public-key',
      defaultsTo: env['FLOUCI_PUBLIC_KEY'] ?? 'mock_public',
    )
    ..addOption(
      'flouci-private-key',
      defaultsTo: env['FLOUCI_PRIVATE_KEY'] ?? 'mock_private',
    )
    ..addOption(
      'konnect-api-key',
      defaultsTo: env['KONNECT_API_KEY'] ?? 'mock_konnect_key',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final args = parser.parse(arguments);
  if (args.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }

  final host = args.option('host')!;
  // Bind first: with --port 0 the real port is only known afterwards.
  final server = await HttpServer.bind(host, int.parse(args.option('port')!));
  final publicUrl = Uri.parse(
    args.option('public-url') ?? 'http://localhost:${server.port}',
  );

  final mock = MockGateway(
    MockGatewayConfig(
      publicUrl: publicUrl,
      flouciPublicKey: args.option('flouci-public-key')!,
      flouciPrivateKey: args.option('flouci-private-key')!,
      konnectApiKey: args.option('konnect-api-key')!,
    ),
  );
  io.serveRequests(
    server,
    const Pipeline().addMiddleware(logRequests()).addHandler(mock.handler),
  );
  stdout.writeln('mock_gateway listening on http://$host:${server.port}');
  stdout.writeln('payment links use $publicUrl');
  stdout.writeln('Flouci base URL : ${mock.config.link('/flouci')}');
  stdout.writeln('Konnect base URL: ${mock.config.link('/konnect/api/v2')}');
}
