import 'package:flutter/widgets.dart';

/// The window's bottom inset (Android's navigation or gesture bar, the iPhone's home
/// indicator), 0 while the keyboard covers it. A bar drawn in a Scaffold's body when the
/// Scaffold also has a `bottomNavigationBar` needs this: the Scaffold takes the inset out of
/// the body's MediaQuery, so a SafeArea there adds nothing.
double bottomSystemInset(BuildContext context) =>
    MediaQueryData.fromView(View.of(context)).padding.bottom;
