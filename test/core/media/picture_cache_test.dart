import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/media/picture_cache.dart';

void main() {
  // A `Future<List<void>>` handed out as a `Future<void>` throws here: `onTimeout` is checked
  // against the type the future really has.
  test('the pictures can be waited for with a limit', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await const PictureCache().warm(const []).timeout(const Duration(seconds: 1), onTimeout: () {});
  });
}
