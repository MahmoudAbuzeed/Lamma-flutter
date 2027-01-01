import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../discover/data/discover_repository.dart';
import '../../quiz/domain/quiz_document.dart';

part 'globe_quiz_board.g.dart';

/// How a tap on a tappable region answers.
enum GlobeTapMode { immediate, confirm }

/// Decided with Mahmoud (2026-11-17): a tap answers at once, as on the flat map.
const GlobeTapMode kGlobeTapMode = GlobeTapMode.immediate;

/// Where each keyed board left its camera, so the board built for the next
/// question of a live match opens there instead of flying in again. A few
/// entries only: one per match and map.
class GlobeCameraMemory {
  static const _capacity = 8;

  final _cameras = <String, GlobeCamera>{};

  GlobeCamera? operator [](String key) => _cameras[key];

  void operator []=(String key, GlobeCamera camera) {
    _cameras
      ..remove(key)
      ..[key] = camera;
    if (_cameras.length > _capacity) _cameras.remove(_cameras.keys.first);
  }
}

@Riverpod(keepAlive: true)
GlobeCameraMemory globeCameraMemory(Ref ref) => GlobeCameraMemory();

/// The globe with the quiz's regions highlighted and a small dock under it
/// (the picked name, or the pin hint with its Confirm button). Shared by solo
/// play and live matches: it knows nothing about the engine or the socket.
/// Falls back to [fallback] when the map asset has no globe data.
class GlobeQuizBoard extends ConsumerStatefulWidget {
  const GlobeQuizBoard({
    required this.mapAssetId,
    required this.regions,
    required this.fallback,
    super.key,
    this.answered = const {},
    this.enabled = true,
    this.pointMode = false,
    this.itemKey,
    this.revealPoint,
    this.pins = const [],
    this.initialPin,
    this.onRegionTap,
    this.onConfirmPoint,
    this.onPinMoved,
    this.showDock = true,
    this.tapMode = kGlobeTapMode,
    this.cameraKey,
  });

  final String mapAssetId;
  final List<Region> regions;

  /// Region id → verdict; null = pending or merely picked (live match).
  final Map<String, bool?> answered;
  final bool enabled;

  /// The current prompt wants a pin (`point_map`) instead of a region.
  final bool pointMode;

  /// Changes with the prompt; resets the pin and the selection.
  final String? itemKey;

  /// The right place, once it is known: the globe turns to show it with every pin.
  final GlobePoint? revealPoint;

  /// Everyone's pins, for a room's reveal.
  final List<GlobePin> pins;

  /// The pin the board opens with (one already sent, seen again after a reconnect).
  final GlobePoint? initialPin;
  final ValueChanged<String>? onRegionTap;
  final void Function(double lat, double lng)? onConfirmPoint;

  /// The pin was dropped or moved, and not confirmed yet.
  final void Function(double lat, double lng)? onPinMoved;

  /// The line under the globe, with its button.
  final bool showDock;
  final WidgetBuilder fallback;
  final GlobeTapMode tapMode;

  /// Boards with the same key open where the last one on the same map was
  /// left. A live match builds a new board for every question; solo play
  /// keeps one board for the whole quiz and needs none.
  final String? cameraKey;

  @override
  ConsumerState<GlobeQuizBoard> createState() => _GlobeQuizBoardState();
}

class _GlobeQuizBoardState extends ConsumerState<GlobeQuizBoard> {
  final _controller = GlobeController();
  late final GlobeCameraMemory _memory;
  String? _memoryKey;
  String? _framedFor;
  String? _selectedId;
  late GlobePoint? _pin = widget.initialPin;
  GlobeCamera? _opening;
  String? _flash;
  Timer? _flashTimer;
  bool _tracked = false;

  @override
  void initState() {
    super.initState();
    _memory = ref.read(globeCameraMemoryProvider);
    _controller.addListener(_remember);
  }

  /// Mid-flight cameras are skipped: a board replaced during its fly-in
  /// leaves the opening view, not a point halfway to it.
  void _remember() {
    final key = _memoryKey;
    if (key != null && !_controller.isFlying) _memory[key] = _controller.camera;
  }

  @override
  void didUpdateWidget(GlobeQuizBoard old) {
    super.didUpdateWidget(old);
    // The prompt moved on; the flash stays, it names the tap that was just made.
    if (old.itemKey != widget.itemKey) {
      _pin = null;
      _selectedId = null;
      // The next place can be anywhere: back to the whole world.
      if (widget.pointMode && _opening != null) _fly(_opening!);
    }
    if (widget.revealPoint != null && old.revealPoint != widget.revealPoint) _showReveal();
  }

  /// Turns the globe until the right place and every pin are in view.
  void _showReveal() {
    final right = widget.revealPoint;
    if (right == null) return;
    _fly(
      GlobeCamera.framing(
        GlobeBounds.around([
          (right.lat, right.lng),
          if (_pin case final own?) (own.lat, own.lng),
          for (final p in widget.pins) (p.at.lat, p.at.lng),
        ]),
        fill: 0.7,
      ),
    );
  }

  void _fly(GlobeCamera to) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _controller.flyTo(to, animate: context.motion.structure);
  });

  /// How far in a pin can be placed: 25 km is a fingertip there.
  static const double _pinZoom = 24;

  @override
  void dispose() {
    _flashTimer?.cancel();
    _controller
      ..removeListener(_remember)
      ..dispose();
    super.dispose();
  }

  void _track(String base, String? overlay, {required bool fallback}) {
    if (_tracked) return;
    _tracked = true;
    ref
        .read(analyticsProvider)
        .track(
          'map_globe_shown',
          props: {'slug': base, 'overlay': overlay ?? '', 'fallback': fallback},
        );
  }

  void _showFlash(String name) {
    _flashTimer?.cancel();
    setState(() => _flash = name);
    _flashTimer = Timer(Motion.reveal, () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final asset = ref.watch(mapAssetProvider(widget.mapAssetId)).value;
    final bundle = globeBundleFor(mapAssetId: widget.mapAssetId, slug: asset?.slug);
    final base = ref.watch(globeDataProvider(bundle.base));
    final overlaySlug = bundle.overlay;
    final overlay = overlaySlug == null ? null : ref.watch(globeDataProvider(overlaySlug));
    if (base.hasError || (overlay?.hasError ?? false)) {
      _track(bundle.base, overlaySlug, fallback: true);
      return widget.fallback(context);
    }
    final data = base.value;
    final ov = overlay?.value;
    if (data == null || (overlay != null && ov == null)) {
      return const Center(child: CircularProgressIndicator());
    }
    GlobeRegion? resolve(String svgId) => ov?.byId[svgId] ?? data.byId[svgId];
    final svgOf = {for (final r in widget.regions) r.id: r.svgId ?? r.id};
    final idOf = {for (final r in widget.regions) r.svgId ?? r.id: r.id};
    final svgIds = idOf.keys.toSet();
    if (!svgIds.every((id) => resolve(id) != null)) {
      _track(bundle.base, overlaySlug, fallback: true);
      return widget.fallback(context);
    }
    _track(bundle.base, overlaySlug, fallback: false);

    final frameKey = '${widget.mapAssetId}:${svgIds.join(',')}';
    if (_framedFor != frameKey) {
      _framedFor = frameKey;
      final bounds =
          GlobeData.boundsOf([for (final id in svgIds) resolve(id)!]) ??
          const GlobeBounds(lat: 20, lng: 20, radiusDeg: 90);
      final opening = GlobeCamera.framing(bounds);
      _opening = opening;
      _controller.maxZoom = widget.pointMode ? _pinZoom : GlobeCamera.zoomLimitFor(opening.zoom);
      final cameraKey = widget.cameraKey;
      final memoryKey = cameraKey == null ? null : '$cameraKey|$frameKey';
      _memoryKey = memoryKey;
      final kept = memoryKey == null ? null : _memory[memoryKey];
      if (kept != null) {
        _controller.set(kept);
      } else {
        if (memoryKey != null) _memory[memoryKey] = opening;
        final animate = context.motion.structure;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.flyTo(opening, animate: animate);
        });
      }
      // Built for a reveal (a live match makes a new board for it).
      if (widget.revealPoint != null) _showReveal();
    }

    final program = ref.watch(globeShaderProvider).value;
    final lowTier = ref.watch(deviceTierProvider) == DeviceTier.low;
    GlobeSurface? surface;
    if (program != null) {
      final hi = ref.watch(globeTextureProvider(lowTier ? 1024 : 2048)).value;
      final low = lowTier ? null : ref.watch(globeTextureProvider(1024)).value;
      if (hi != null) surface = GlobeSurface(program: program, texture: hi, textureLow: low);
    }

    final arabic = ref.watch(localeControllerProvider).isArabic;
    // The globe files carry no names: land outside the quiz and the asset's
    // name table has none.
    String? knownName(String svgId) {
      final meta = asset?.regions?[svgId];
      if (meta is Map) {
        final n = (arabic ? meta['nameAr'] : meta['nameEn'])?.toString();
        if (n != null && n.isNotEmpty) return n;
      }
      for (final r in widget.regions) {
        if ((r.svgId ?? r.id) == svgId) return r.label ?? svgId;
      }
      return null;
    }

    String nameOf(String svgId) => knownName(svgId) ?? svgId;

    final marks = GlobeMarks(
      tappable: svgIds,
      answered: {
        for (final e in widget.answered.entries)
          // A wrong pick outside the quiz arrives under its globe id.
          if (svgOf[e.key] ?? (resolve(e.key) != null ? e.key : null) case final String svg)
            svg: e.value,
      },
      selectedId: _selectedId,
      pin: _pin,
      revealPoint: widget.revealPoint,
      pins: widget.pins,
    );

    void onRegionTap(String svgId) {
      if (!widget.enabled) return;
      final regionId = idOf[svgId] ?? svgId;
      if (widget.answered.containsKey(regionId)) return;
      if (widget.tapMode == GlobeTapMode.immediate) {
        widget.onRegionTap?.call(regionId);
        if (knownName(svgId) case final String name) _showFlash(name);
      } else {
        setState(() => _selectedId = svgId);
      }
    }

    void onPointTap(double lat, double lng) {
      if (!widget.enabled) return;
      setState(() => _pin = GlobePoint(lat, lng));
      widget.onPinMoved?.call(lat, lng);
    }

    VoidCallback? confirm;
    final pin = _pin;
    final selected = _selectedId;
    if (widget.pointMode) {
      if (pin != null && widget.enabled) {
        confirm = () => widget.onConfirmPoint?.call(pin.lat, pin.lng);
      }
    } else if (widget.tapMode == GlobeTapMode.confirm && selected != null && widget.enabled) {
      confirm = () {
        widget.onRegionTap?.call(idOf[selected] ?? selected);
        setState(() => _selectedId = null);
      };
    }

    final String dockText;
    if (widget.pointMode) {
      dockText = pin == null ? l10n.globeTapToDropPin : l10n.globeMovePin;
    } else if (selected != null) {
      dockText = l10n.globeSelected(nameOf(selected));
    } else if (_flash != null) {
      dockText = l10n.globeSelected(_flash!);
    } else {
      // An overlay map asks for provinces or governorates, not countries.
      dockText = overlaySlug == null ? l10n.globeTapCountry : l10n.globeTapPlace;
    }
    final showConfirm = widget.pointMode || widget.tapMode == GlobeTapMode.confirm;

    return Column(
      children: [
        Expanded(
          // Zoomed in, the sphere is far bigger than its box: kept in it, it never
          // draws under the HUD and the status bar.
          child: ClipRect(
            child: GlobeView(
              data: data,
              overlay: ov,
              controller: _controller,
              marks: marks,
              surface: surface,
              onRegionTap: widget.pointMode ? null : onRegionTap,
              tapAnyRegion: true,
              onPointTap: widget.pointMode ? onPointTap : null,
            ),
          ),
        ),
        if (widget.showDock)
          Padding(
            padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 4, LammaSpace.gutter, 8),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Motion.fast,
                    child: Text(
                      dockText,
                      key: ValueKey(dockText),
                      style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (showConfirm) ...[
                  const SizedBox(width: LammaSpace.sm),
                  LammaButton(
                    label: l10n.confirmAnswer,
                    size: LammaButtonSize.md,
                    expand: false,
                    onPressed: confirm,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
