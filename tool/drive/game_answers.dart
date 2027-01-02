// Serves the answers of the games with no quiz to `integration_test/games_test.dart`: they are
// in the backend's repository and no phone is ever sent them.
//
//   dart run tool/drive/game_answers.dart ../lamma-backend [port]

import 'dart:io';

Future<void> main(List<String> args) async {
  final boards = Directory('${args.isEmpty ? '../lamma-backend' : args.first}/content/boards');
  if (!boards.existsSync()) {
    stderr.writeln('No ${boards.path}: give the path of the backend repository.');
    exit(2);
  }
  final port = args.length > 1 ? int.parse(args[1]) : 3111;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('Answers on http://127.0.0.1:$port');
  await for (final request in server) {
    final name = request.uri.pathSegments.lastOrNull ?? '';
    final file = File('${boards.path}/$name');
    final response = request.response;
    if (RegExp(r'^[a-z-]+\.json$').hasMatch(name) && file.existsSync()) {
      response.headers.contentType = ContentType.json;
      await response.addStream(file.openRead());
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}
