import 'package:flutter/widgets.dart';

import 'gen/l10n.dart';

export 'app_locale.dart';
export 'gen/l10n.dart';

extension L10nContext on BuildContext {
  L10n get l10n => L10n.of(this);
}
