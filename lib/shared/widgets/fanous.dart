import 'package:flutter/material.dart';

import '../../gen/assets.gen.dart';

/// An Egyptian Ramadan lantern, Lamma's own drawing (`tool/art/fanous.svg`): the lantern among
/// the emoji is a paper one from elsewhere. [glow] is how lit it is, from 0 to 1.
class Fanous extends StatelessWidget {
  const Fanous({required this.size, super.key, this.glow = 1});

  final double size;
  final double glow;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: glow,
    child: Assets.images.fanous.image(width: size, height: size, excludeFromSemantics: true),
  );
}
