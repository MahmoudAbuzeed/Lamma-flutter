import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/media/media_url.dart';
import 'package:lamma/features/play/prompts/prompt_view.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

const _signed = 'https://media.test/catalog/cat-nile/800.webp?X-Amz-Date=1&X-Amz-Signature=aa';
const _signedAgain = 'https://media.test/catalog/cat-nile/800.webp?X-Amz-Date=2&X-Amz-Signature=bb';

/// Records what is downloaded. Every load fails while [failing], else it hangs.
class _Cache extends Fake implements BaseCacheManager {
  bool failing = true;
  final asked = <(String url, String? key)>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    asked.add((url, key));
    return failing
        ? Stream.error(const HttpExceptionWithStatus(403, 'Forbidden'))
        : StreamController<FileResponse>().stream;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Cache cache;
  setUp(() {
    // The real one is never read: it opens its folder on the device at once.
    CachedNetworkImageProvider.defaultCacheManager = cache = _Cache();
    addTearDown(() {
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
    });
  });

  final link = pictureLink(_signed, assetId: 'cat-nile')!;
  const retry = 'Load the picture again';

  Future<void> pump(WidgetTester tester, Widget picture) =>
      pumpScreen(tester, Center(child: picture));

  test('one picture is one name on the device, whatever its signature', () {
    expect(pictureCacheKey(link), pictureCacheKey(pictureLink(_signedAgain)!));
    expect(pictureUrl(link), _signed);
    expect(lastingPictureUrl(link), endsWith('/api/media/cat-nile/cover'));
    expect(lastingPictureUrl(_signed), isNull);
  });

  test('a manifest entry gives a picture its asset, and a sound its plain address', () {
    const picture = PreloadEntry(
      id: 'p',
      assetId: 'cat-nile',
      kind: 'image',
      variants: {'800': _signed},
    );
    expect(picture.mediaLink, link);
    const sound = PreloadEntry(
      id: 's',
      assetId: 'x',
      kind: 'audio',
      variants: {'aac': 'https://media.test/a.m4a'},
    );
    expect(sound.mediaLink, 'https://media.test/a.m4a');
  });

  testWidgets('a failed picture is tried once more by itself, then has a button', (tester) async {
    await pump(tester, NetPicture(link, width: 300, height: 200));
    await tester.pump(NetPicture.retryAfter);
    await settle(tester);
    expect(cache.asked, hasLength(2));
    expect(cache.asked.first, (_signed, pictureCacheKey(link)));
    expect(cache.asked.last.$1, lastingPictureUrl(link), reason: 'the second goes by a fresh link');
    expect(find.text(retry), findsOneWidget);

    await tester.tap(find.text(retry));
    await settle(tester);
    expect(cache.asked, hasLength(3));
    expect(find.text(retry), findsOneWidget, reason: 'it failed again, and can be tried again');
  });

  testWidgets('a picture says it is loading, and one that hangs gets the button', (tester) async {
    cache.failing = false;
    await pump(tester, NetPicture(link, width: 300, height: 200));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(retry), findsNothing);
    await tester.pump(NetPicture.slowAfter);
    await tester.pump();
    expect(find.text(retry), findsOneWidget);
    await tester.tap(find.text(retry));
    await tester.pump();
    expect(cache.asked, hasLength(2));
    expect(cache.asked.last.$2, isNot(cache.asked.first.$2), reason: 'not the load that hangs');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets("the question's picture has the button, and a small one its icon", (tester) async {
    await pump(
      tester,
      Column(
        children: [
          ZoomableImage(url: link),
          NetPicture(link, width: 48, height: 48),
        ],
      ),
    );
    await tester.pump(NetPicture.retryAfter);
    await settle(tester);
    expect(find.text(retry), findsOneWidget);
    expect(find.bySemanticsLabel(retry), findsNWidgets(2));
  });
}
