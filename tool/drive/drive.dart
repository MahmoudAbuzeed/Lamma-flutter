// Drives the running app (started with `flutter run -t test_driver/app.dart`)
// through the Dart VM service. Usage:
//   dart run tool/drive/drive.dart <vm-service-url> <command> [args]
// Commands: tap <text|key:k|tooltip:t|label:semantics> · type <text> · screenshot <file> · wait <text> · scroll <key> <dy>
// · swipe <WidgetType> <dy> (first scrollable of that type) · field <label> (focus the LammaTextField with that label)
// · tapin <WidgetType> <text|label:semantics> (inside the first widget of that type)
// · longpress <text|key:k|tooltip:t|label:semantics>
// · data <message> (to the app's driver handler; the offline previews in tool/preview take switches this way)
// Several commands can be chained with `--`.
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';

Future<void> main(List<String> argv) async {
  final url = argv.first;
  final driver = await FlutterDriver.connect(dartVmServiceUrl: url, printCommunication: false);
  final commands = <List<String>>[[]];
  for (final a in argv.skip(1)) {
    if (a == '--') {
      commands.add([]);
    } else {
      commands.last.add(a);
    }
  }
  try {
    // The mascot animates forever, so frames never "settle": run unsynchronized.
    await driver.runUnsynchronized(() async {
      for (final cmd in commands.where((c) => c.isNotEmpty)) {
        final name = cmd[0];
        final arg = cmd.length > 1 ? cmd[1] : '';
        // `label:` finds by semantics label: the way to reach a control whose text is
        // clipped away or absent (an unselected nav item, an icon button).
        if (arg.startsWith('label:')) await driver.setSemantics(true);
        SerializableFinder finder() => arg.startsWith('key:')
            ? find.byValueKey(arg.substring(4))
            : arg.startsWith('tooltip:')
            ? find.byTooltip(arg.substring(8))
            : arg.startsWith('label:')
            ? find.bySemanticsLabel(arg.substring(6))
            : find.text(arg);
        switch (name) {
          case 'tap':
            await driver.tap(finder(), timeout: const Duration(seconds: 10));
            stdout.writeln('tapped $arg');
          case 'longpress':
            await driver.scroll(finder(), 0, 0, const Duration(milliseconds: 900));
            stdout.writeln('long-pressed $arg');
          case 'type':
            await driver.enterText(arg);
            stdout.writeln('typed $arg');
          case 'wait':
            await driver.waitFor(finder(), timeout: const Duration(seconds: 15));
            stdout.writeln('found $arg');
          case 'absent':
            await driver.waitForAbsent(finder(), timeout: const Duration(seconds: 15));
            stdout.writeln('gone $arg');
          case 'scroll':
            await driver.scroll(
              find.byValueKey(arg),
              0,
              double.parse(cmd[2]),
              const Duration(milliseconds: 400),
            );
            stdout.writeln('scrolled $arg');
          case 'screenshot':
            final bytes = await driver.screenshot();
            File(arg).writeAsBytesSync(bytes);
            stdout.writeln('screenshot $arg (${bytes.length} bytes)');
          case 'tapin':
            if (cmd[2].startsWith('label:')) await driver.setSemantics(true);
            await driver.tap(
              find.descendant(
                of: find.byType(arg),
                matching: cmd[2].startsWith('label:')
                    ? find.bySemanticsLabel(cmd[2].substring(6))
                    : find.text(cmd[2]),
                firstMatchOnly: true,
              ),
              timeout: const Duration(seconds: 10),
            );
            stdout.writeln('tapped ${cmd[2]} in $arg');
          case 'field':
            await driver.tap(
              find.descendant(
                of: find.ancestor(
                  of: find.text(arg),
                  matching: find.byType('LammaTextField'),
                  firstMatchOnly: true,
                ),
                matching: find.byType('TextFormField'),
                firstMatchOnly: true,
              ),
              timeout: const Duration(seconds: 10),
            );
            stdout.writeln('focused $arg');
          case 'tapfirst':
            await driver.tap(
              find.descendant(
                of: find.byType(arg),
                matching: find.byType(cmd[2]),
                firstMatchOnly: true,
              ),
              timeout: const Duration(seconds: 10),
            );
            stdout.writeln('tapped first ${cmd[2]} in $arg');
          case 'swipe':
            await driver.scroll(
              find.descendant(
                of: find.byType('MaterialApp'),
                matching: find.byType(arg),
                firstMatchOnly: true,
              ),
              0,
              double.parse(cmd[2]),
              const Duration(milliseconds: 400),
            );
            stdout.writeln('swiped $arg ${cmd[2]}');
          case 'into':
            await driver.scrollIntoView(finder(), timeout: const Duration(seconds: 10));
            stdout.writeln('scrolled into view $arg');
          case 'sleep':
            await Future<void>.delayed(Duration(milliseconds: int.parse(arg)));
          case 'data':
            stdout.writeln('$arg: ${await driver.requestData(arg)}');
          case 'tree':
            stdout.writeln(await driver.getRenderTree());
          default:
            stderr.writeln('unknown command $name');
        }
      }
    });
  } finally {
    await driver.close();
  }
}
