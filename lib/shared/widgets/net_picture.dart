import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/media/media_url.dart';
import '../../core/theme/theme.dart';

/// A picture of a question or an answer, from a `pictureLink`.
///
/// It is found on the device whatever its link's signature, says that it is loading, tries once
/// more by itself with a lasting link when the first load fails, and then offers a button that
/// loads it again. The button also comes when a load takes too long.
class NetPicture extends StatefulWidget {
  const NetPicture(this.link, {super.key, this.fit = BoxFit.cover, this.width, this.height});

  final String link;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// The pause before the load this widget repeats by itself.
  static const retryAfter = Duration(milliseconds: 600);

  /// A load longer than this offers the button too.
  static const slowAfter = Duration(seconds: 7);

  @override
  State<NetPicture> createState() => _NetPictureState();
}

class _NetPictureState extends State<NetPicture> {
  int _attempt = 0;
  bool _failed = false;
  bool _slow = false;
  Timer? _retryTimer;
  Timer? _slowTimer;

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(NetPicture old) {
    super.didUpdateWidget(old);
    if (pictureCacheKey(old.link) == pictureCacheKey(widget.link)) return;
    _retryTimer?.cancel();
    _attempt = 0;
    _failed = false;
    _watch();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _slowTimer?.cancel();
    super.dispose();
  }

  void _watch() {
    _slow = false;
    _slowTimer?.cancel();
    _slowTimer = Timer(NetPicture.slowAfter, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  void _onError(int attempt) {
    if (!mounted || attempt != _attempt || _failed) return;
    _slowTimer?.cancel();
    if (attempt == 0) {
      _retryTimer?.cancel();
      _retryTimer = Timer(NetPicture.retryAfter, _load);
    } else {
      setState(() => _failed = true);
    }
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _attempt++;
      _failed = false;
      _watch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    final key = pictureCacheKey(widget.link);
    Widget sized(Widget child) =>
        SizedBox(width: widget.width, height: widget.height, child: child);
    if (_failed) return sized(_RetryPicture(_load));
    return CachedNetworkImage(
      // A new widget per load, under a new name: a load that hangs is not joined again.
      key: ValueKey((key, attempt)),
      imageUrl: attempt == 0
          ? pictureUrl(widget.link)
          : (lastingPictureUrl(widget.link) ?? pictureUrl(widget.link)),
      cacheKey: attempt == 0 ? key : '$key~$attempt',
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      placeholder: (_, _) => sized(_slow ? _RetryPicture(_load) : const _LoadingPicture()),
      errorWidget: (_, _, _) =>
          sized(_FailureNotice(onShown: () => _onError(attempt), child: const _LoadingPicture())),
    );
  }
}

/// Tells of a failed load once it is on the screen. The image's own `errorListener` hears only
/// loads it started itself, not one a preload began.
class _FailureNotice extends StatefulWidget {
  const _FailureNotice({required this.onShown, required this.child});

  final VoidCallback onShown;
  final Widget child;

  @override
  State<_FailureNotice> createState() => _FailureNoticeState();
}

class _FailureNoticeState extends State<_FailureNotice> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LoadingPicture extends StatelessWidget {
  const _LoadingPicture();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.surfaceRaised,
      child: Center(
        child: Semantics(
          label: context.l10n.pictureLoading,
          child: SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(strokeWidth: 3, color: c.saffron),
          ),
        ),
      ),
    );
  }
}

/// Loads the picture again: a labelled button where there is room, its icon in a small box.
class _RetryPicture extends StatelessWidget {
  const _RetryPicture(this.onTap);

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = context.l10n.pictureRetry;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ColoredBox(
          color: c.surfaceRaised,
          child: LayoutBuilder(
            builder: (context, box) {
              final icon = Icon(LammaIcons.refresh, color: c.saffronText, size: LammaIconSize.lg);
              if (box.maxWidth < 150 || box.maxHeight < 72) return Center(child: icon);
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    icon,
                    const SizedBox(height: LammaSpace.xs),
                    Text(
                      label,
                      style: LammaType.labelLg.copyWith(color: c.saffronText),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
