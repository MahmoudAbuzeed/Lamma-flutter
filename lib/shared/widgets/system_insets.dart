import 'package:flutter/widgets.dart';

/// The window's bottom inset (Android's navigation or gesture bar, the iPhone's home
/// indicator), 0 while the keyboard covers it. A bar drawn in a Scaffold's body when the
/// Scaffold also has a `bottomNavigationBar` needs this: the Scaffold takes the inset out of
/// the body's MediaQuery, so a SafeArea there adds nothing.
double bottomSystemInset(BuildContext context) =>
    MediaQueryData.fromView(View.of(context)).padding.bottom;

/// Whether the keyboard is up and leaves a screen's body, laid out in [box], too little
/// height for anything but what is being typed and the buttons that go with it. Read in a
/// LayoutBuilder of the body: the body's own MediaQuery never hears of the keyboard.
bool keyboardLeavesLittle(BuildContext context, BoxConstraints box) =>
    box.maxHeight < 480 && MediaQueryData.fromView(View.of(context)).viewInsets.bottom > 0;
