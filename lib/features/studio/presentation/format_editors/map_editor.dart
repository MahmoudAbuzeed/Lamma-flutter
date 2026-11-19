import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../discover/data/discover_repository.dart';

/// MAP builder: choose a map, then tick the regions players must find. Each
/// ticked region becomes one item whose prompt is the region's name.
class MapEditor extends ConsumerStatefulWidget {
  const MapEditor({required this.doc, required this.lang, required this.onChanged, super.key});

  final Map<String, dynamic> doc;

  /// The quiz's content language (`ar-EG`, `ar`, `en`).
  final String lang;
  final VoidCallback onChanged;

  @override
  ConsumerState<MapEditor> createState() => _MapEditorState();
}

class _MapEditorState extends ConsumerState<MapEditor> {
  String? get _mapId => widget.doc['mapAssetId'] as String?;

  Set<String> get _chosen => {
    for (final r in (widget.doc['regions'] as List<dynamic>? ?? const []))
      (r as Map<String, dynamic>)['id'] as String,
  };

  void _setMap(String? id) {
    if (id == null || id == _mapId) return;
    widget.doc
      ..['mapAssetId'] = id
      ..['regions'] = <dynamic>[]
      ..['items'] = <dynamic>[];
    widget.onChanged();
    setState(() {});
  }

  void _toggle(String svgId, String label, bool on) {
    final regions =
        (widget.doc['regions'] as List<dynamic>?) ?? (widget.doc['regions'] = <dynamic>[]);
    final items = (widget.doc['items'] as List<dynamic>?) ?? (widget.doc['items'] = <dynamic>[]);
    regions.removeWhere((r) => (r as Map)['id'] == svgId);
    items.removeWhere((i) => (i as Map)['regionId'] == svgId);
    if (on) {
      regions.add({'id': svgId, 'svgId': svgId, 'label': label});
      items.add({
        'id': 'm$svgId',
        'prompt': {'kind': 'text', 'text': label},
        'input': {'kind': 'tap_region'},
        'regionId': svgId,
      });
    }
    widget.onChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = widget.lang.startsWith('ar');
    final maps = ref.watch(mapsProvider);
    final mapId = _mapId;
    final chosen = _chosen;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl,
      ),
      children: [
        maps.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text(describeError(context, e)),
          data: (list) => DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            initialSelection: mapId,
            leadingIcon: const Padding(
              padding: EdgeInsets.all(LammaSpace.md),
              child: LammaEmoji('🗺', size: LammaIconSize.lg),
            ),
            label: Text(l10n.formatMap),
            dropdownMenuEntries: [
              for (final m in list)
                DropdownMenuEntry(value: m.id, label: arabic ? m.nameAr : m.nameEn),
            ],
            onSelected: _setMap,
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        if (mapId != null)
          ref
              .watch(mapAssetProvider(mapId))
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(describeError(context, e)),
                data: (map) {
                  final regions = (map.regions ?? const <String, dynamic>{}).entries.map((e) {
                    final names = e.value as Map<String, dynamic>? ?? const {};
                    final label = '${names[arabic ? 'nameAr' : 'nameEn'] ?? e.key}';
                    return (id: e.key, label: label);
                  }).toList()..sort((a, b) => a.label.compareTo(b.label));
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(LammaIcons.checkCircle, size: LammaIconSize.sm, color: c.correct),
                          const SizedBox(width: LammaSpace.xs),
                          Text(
                            '${chosen.length} / ${regions.length}',
                            style: LammaType.statMd.copyWith(color: c.textSecondary),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                      const SizedBox(height: LammaSpace.sm),
                      if (regions.isEmpty)
                        Text(l10n.noData, style: LammaType.bodyMd.copyWith(color: c.textMuted)),
                      Wrap(
                        spacing: LammaSpace.sm,
                        runSpacing: LammaSpace.sm,
                        children: [
                          for (final r in regions)
                            FilterChip(
                              label: Text(r.label),
                              selected: chosen.contains(r.id),
                              onSelected: (on) => _toggle(r.id, r.label, on),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
      ],
    );
  }
}
