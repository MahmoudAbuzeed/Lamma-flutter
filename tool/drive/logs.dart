// Prints the running app's `developer.log` lines (the API log among them).
// Usage: dart run tool/drive/logs.dart <vm-service-ws-url>
import 'dart:convert';
import 'dart:io';

import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

Future<void> main(List<String> argv) async {
  final service = await vmServiceConnectUri(argv.first);
  service.onLoggingEvent.listen((e) {
    final r = e.logRecord!;
    String text(InstanceRef? ref) => ref?.valueAsString ?? '';
    stdout.writeln('[${text(r.loggerName)}] ${text(r.message)} ${text(r.error)}'.trim());
  });
  await service.streamListen(EventStreams.kLogging);
  stdout.writeln(jsonEncode({'listening': true}));
}
