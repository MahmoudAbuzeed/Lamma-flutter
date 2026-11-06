import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Horizontal single-choice chip filter. With [allLabel], a leading chip
/// clears the selection.
class FilterChipRail<T> extends StatelessWidget {
  const FilterChipRail({
    required this.items,
    required this.selected,
    required this.label,
    required this.onSelected,
    super.key,
    this.allLabel,
  });

  final List<T> items;
  final T? selected;
  final String Function(T item) label;
  final ValueChanged<T?> onSelected;
  final String? allLabel;

  @override
  Widget build(BuildContext context) {
    final offset = allLabel == null ? 0 : 1;
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
        itemCount: items.length + offset,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
        itemBuilder: (context, i) {
          if (i < offset) {
            return Center(
              child: FilterChip(
                label: Text(allLabel!),
                selected: selected == null,
                showCheckmark: false,
                onSelected: (_) => onSelected(null),
              ),
            );
          }
          final item = items[i - offset];
          return Center(
            child: FilterChip(
              label: Text(label(item)),
              selected: selected == item,
              showCheckmark: false,
              onSelected: (v) => onSelected(v ? item : null),
            ),
          );
        },
      ),
    );
  }
}
