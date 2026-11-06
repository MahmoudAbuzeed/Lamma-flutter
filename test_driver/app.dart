import 'package:flutter_driver/driver_extension.dart';

import 'package:lamma/app/bootstrap.dart';

/// Entry point for scripted UI runs (`tool/drive`, `flutter run -t test_driver/app.dart`): same app, driver enabled.
void main() {
  enableFlutterDriverExtension();
  bootstrap();
}
