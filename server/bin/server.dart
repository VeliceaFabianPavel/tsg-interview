import 'dart:async';
import 'dart:io';

import 'package:dispatch_server/dispatch_server.dart';

/// Starts the server with settings from the environment.
///
///     dart run bin/server.dart
///
/// See the "Server" chapter of the user manual for every setting.
Future<void> main() async {
  final ServerConfig config;
  try {
    config = ServerConfig.fromEnvironment(Platform.environment)..validateFileSystem();
  } on ConfigException catch (e) {
    stderr.writeln(e);
    exitCode = 64; // EX_USAGE
    return;
  }

  final server = DispatchServer.create(config);
  final http = await server.serve();
  stdout
    ..writeln('Dispatch server listening on http://${http.address.host}:${http.port}')
    ..writeln(config.summary);

  // Stop cleanly on Ctrl+C or `docker stop`, so SQLite closes its journal.
  late final StreamSubscription<ProcessSignal> sigint;
  StreamSubscription<ProcessSignal>? sigterm;
  Future<void> shutdown(ProcessSignal signal) async {
    stdout.writeln('Received $signal, shutting down.');
    await sigint.cancel();
    await sigterm?.cancel();
    await server.close();
  }

  sigint = ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) sigterm = ProcessSignal.sigterm.watch().listen(shutdown);
}
