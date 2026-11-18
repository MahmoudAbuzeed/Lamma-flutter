// Offline preview of the 3D globe board for the simulator or a device, without the backend:
//   flutter run -d "iPhone 16" -t tool/preview/globe_preview.dart --dart-define-from-file=env/dev.json
// Switch between the Arab-world countries, the Egypt governorates overlay and a pin prompt;
// the scenarios also cycle on their own every few seconds so screenshots need no taps.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/play/renderers/globe_quiz_board.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/shared/motion/motion.dart';

const _assets = {
  'map-arab-world': MapAsset(
    id: 'map-arab-world',
    slug: 'arab-world',
    nameEn: 'Arab world',
    regions: {
      'EG': {'nameAr': 'مصر', 'nameEn': 'Egypt'},
      'SA': {'nameAr': 'السعودية', 'nameEn': 'Saudi Arabia'},
      'MA': {'nameAr': 'المغرب', 'nameEn': 'Morocco'},
      'IQ': {'nameAr': 'العراق', 'nameEn': 'Iraq'},
      'YE': {'nameAr': 'اليمن', 'nameEn': 'Yemen'},
      'TN': {'nameAr': 'تونس', 'nameEn': 'Tunisia'},
      'BH': {'nameAr': 'البحرين', 'nameEn': 'Bahrain'},
    },
  ),
  'map-egypt-governorates': MapAsset(
    id: 'map-egypt-governorates',
    slug: 'egypt-governorates',
    nameEn: 'Egypt',
    regions: {
      'EG-C': {'nameAr': 'القاهرة', 'nameEn': 'Cairo'},
      'EG-ALX': {'nameAr': 'الإسكندرية', 'nameEn': 'Alexandria'},
      'EG-ASN': {'nameAr': 'أسوان', 'nameEn': 'Aswan'},
      'EG-LX': {'nameAr': 'الأقصر', 'nameEn': 'Luxor'},
      'EG-SIN': {'nameAr': 'جنوب سيناء', 'nameEn': 'South Sinai'},
    },
  ),
  'map-world': MapAsset(id: 'map-world', slug: 'world', nameEn: 'World'),
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await Prefs.load();
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        // The board's analytics call reaches the API client, which needs the token store.
        tokenStoreProvider.overrideWithValue(TokenStore()),
        for (final e in _assets.entries)
          mapAssetProvider(e.key).overrideWith((ref) async => e.value),
      ],
      child: const _PreviewApp(),
    ),
  );
}

class _PreviewApp extends StatefulWidget {
  const _PreviewApp();

  @override
  State<_PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<_PreviewApp> {
  static const _order = ['arab', 'egypt', 'pin'];
  String _scenario = 'arab';
  final _answered = <String, bool?>{};
  Timer? _cycle;

  @override
  void initState() {
    super.initState();
    _cycle = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted) return;
      setState(() {
        _scenario = _order[(_order.indexOf(_scenario) + 1) % _order.length];
        _answered.clear();
      });
    });
  }

  @override
  void dispose() {
    _cycle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (mapId, regions, pointMode) = switch (_scenario) {
      'egypt' => (
        'map-egypt-governorates',
        [
          for (final id in _assets['map-egypt-governorates']!.regions!.keys)
            Region(id: id, svgId: id),
        ],
        false,
      ),
      'pin' => ('map-world', const <Region>[], true),
      _ => (
        'map-arab-world',
        [for (final id in _assets['map-arab-world']!.regions!.keys) Region(id: id, svgId: id)],
        false,
      ),
    };
    return MaterialApp(
      theme: buildLammaTheme(Brightness.light),
      darkTheme: buildLammaTheme(Brightness.dark),
      locale: const Locale('en'),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: L10n.localizationsDelegates,
      builder: (context, child) => MotionScope(scale: MotionScale.full, child: child!),
      home: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'arab', label: Text('Arab world')),
                    ButtonSegment(value: 'egypt', label: Text('Egypt')),
                    ButtonSegment(value: 'pin', label: Text('Pin')),
                  ],
                  selected: {_scenario},
                  onSelectionChanged: (s) => setState(() {
                    _cycle?.cancel();
                    _scenario = s.first;
                    _answered.clear();
                  }),
                ),
              ),
              Expanded(
                child: GlobeQuizBoard(
                  key: ValueKey(_scenario),
                  mapAssetId: mapId,
                  regions: regions,
                  answered: Map.of(_answered),
                  pointMode: pointMode,
                  itemKey: _scenario,
                  onRegionTap: (id) => setState(() => _answered[id] = id == 'EG' || id == 'EG-C'),
                  onConfirmPoint: (lat, lng) =>
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('pin $lat, $lng'))),
                  fallback: (_) => const Center(child: Text('no globe data')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
