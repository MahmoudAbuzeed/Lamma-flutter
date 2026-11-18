import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/utils/cache_for.dart';
import 'globe_data.dart';

part 'globe_loader.g.dart';

/// Subdivision sets drawn over the world base (`assets/maps/globe/<slug>.bin`).
const Set<String> kGlobeOverlaySlugs = {'egypt-governorates', 'saudi-regions'};

/// Which globe files a map asset needs. The slug falls back to the seed
/// convention (`map-<slug>`) so an unreachable `/maps/:ref` still gets a world.
({String base, String? overlay}) globeBundleFor({required String mapAssetId, String? slug}) {
  final s = slug ?? (mapAssetId.startsWith('map-') ? mapAssetId.substring(4) : mapAssetId);
  return (base: 'world', overlay: kGlobeOverlaySlugs.contains(s) ? s : null);
}

@Riverpod(keepAlive: true)
Future<GlobeData> globeData(Ref ref, String slug) async {
  final bytes = await rootBundle.load('assets/maps/globe/$slug.bin');
  return GlobeData.decode(bytes);
}

/// The sphere shader; null when it cannot be compiled or loaded (the globe then
/// draws its vector ocean and land).
@Riverpod(keepAlive: true)
Future<ui.FragmentProgram?> globeShader(Ref ref) async {
  try {
    return await ui.FragmentProgram.fromAsset('shaders/globe.frag');
  } catch (_) {
    return null;
  }
}

/// The equirectangular texture at [width] px (1024 or 2048); null when missing.
@riverpod
Future<ui.Image?> globeTexture(Ref ref, int width) async {
  ref.cacheFor(const Duration(minutes: 10));
  try {
    final bytes = await rootBundle.load('assets/maps/globe/earth_$width.jpg');
    final image = await decodeImageFromList(bytes.buffer.asUint8List());
    ref.onDispose(image.dispose);
    return image;
  } catch (_) {
    return null;
  }
}
