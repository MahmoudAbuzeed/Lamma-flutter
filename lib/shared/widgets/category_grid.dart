import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../core/router/routes.dart';
import '../../core/theme/theme.dart';
import '../../features/discover/domain/discover.dart';
import '../motion/motion.dart';
import 'glass_pane.dart';
import 'pack_icon.dart';
import 'quiz_style.dart';

/// The category grid, as a sliver. Shows a skeleton while [categories] is null.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({required this.categories, super.key, this.crossAxisCount = 3, this.onPick});

  final List<Category>? categories;
  final int crossAxisCount;

  /// Replaces the default navigation to the category page.
  final ValueChanged<Category>? onPick;

  static final _placeholder = List.generate(
    6,
    (i) => Category(id: 'skeleton-$i', slug: 'skeleton', name: 'Category', icon: '🎲'),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final loading = categories == null;
    final list = categories ?? _placeholder;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
      sliver: Skeletonizer.sliver(
        enabled: loading,
        effect: ShimmerEffect(baseColor: c.surface, highlightColor: c.surfaceRaised),
        child: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: LammaSpace.sm,
            crossAxisSpacing: LammaSpace.sm,
            mainAxisExtent: CategoryTile.extent(MediaQuery.textScalerOf(context)),
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => CategoryTile(category: list[i], index: i, onPick: onPick),
            childCount: list.length,
          ),
        ),
      ),
    );
  }
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({required this.category, super.key, this.index = 0, this.onPick});

  static const double iconSize = 36;

  // Fixed row heights: the emoji font's line box is taller than its size and Arabic labels
  // carry tall marks, so the tile's height is set from these rows rather than an aspect
  // ratio, which overflowed by a few pixels.
  static double _iconRow(TextScaler s) => iconSize + 4;
  static double _labelRow(TextScaler s) => s.scale(LammaType.labelMd.fontSize!) * 1.7;

  /// Tile height at the given text scale (padding, border, emoji row, gap, label row).
  static double extent(TextScaler s) =>
      2 * LammaSpace.md + 2 + _iconRow(s) + LammaSpace.sm + _labelRow(s);

  final Category category;
  final int index;
  final ValueChanged<Category>? onPick;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(categoryHue(category.slug));
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final scaler = MediaQuery.textScalerOf(context);
    return StaggerIn(
      index: index,
      child: Skeleton.leaf(
        child: GlassPane(
          hue: categoryHue(category.slug),
          lattice: false,
          glowAt: const Alignment(0, -0.4),
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.md),
          onTap: onPick == null
              ? () => context.push(Routes.category(category.id))
              : () => onPick!(category),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: _iconRow(scaler),
                child: Center(
                  child: PackIconView(
                    PackIcon.ofCategory(category.slug),
                    color: pane.on,
                    size: iconSize,
                  ),
                ),
              ),
              const SizedBox(height: LammaSpace.sm),
              SizedBox(
                height: _labelRow(scaler),
                child: Center(
                  child: Text(
                    category.localized(arabic),
                    style: LammaType.labelMd.copyWith(color: pane.on, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
