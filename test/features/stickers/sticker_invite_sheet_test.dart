import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/invite_friends_sheet.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/stickers/data/sticker_pack_controller.dart';
import 'package:lamma/features/stickers/data/sticker_pack_store.dart';
import 'package:lamma/features/stickers/data/sticker_voice.dart';
import 'package:lamma/features/stickers/data/whatsapp_stickers.dart';
import 'package:lamma/features/stickers/domain/sticker_files.dart';
import 'package:lamma/features/stickers/domain/sticker_pack.dart';
import 'package:lamma/features/stickers/presentation/sticker_invite_sheet.dart';

import '../../helpers/pump_screen.dart';

const _link = 'https://lamma.archeticto.com/r/INV123';
const _whatsAppUrl =
    'https://wa.me/?text=%D8%B1%D9%88%D9%85%20%D9%85%D9%86%D9%89%3A%20https%3A%2F%2Flamma.archeticto.com%2Fr%2FINV123';

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(id: 'r1', code: '482913'),
    ),
    invite: RoomInvite(code: 'INV123', link: _link, whatsapp: _whatsAppUrl),
  );

  @override
  Future<RoomInvite?> createInvite({String? toUserId}) async => state.invite;
}

class _WhatsApp extends WhatsAppStickers {
  _WhatsApp({this.installed = true, this.added = false, this.answer = StickerHandOff.added});

  final bool installed;
  bool? added;
  final StickerHandOff answer;
  final List<String> handed = [];
  List<Uint8List> files = const [];

  @override
  Future<WhatsAppState> state(String packId) async => (installed: installed, added: added);

  @override
  Future<StickerHandOff> add({
    required String packId,
    required String name,
    required String folder,
  }) async {
    handed.add(packId);
    if (answer == StickerHandOff.added) added = true;
    return answer;
  }

  @override
  Future<List<Uint8List>> pickStickers() async => files;

  @override
  Future<Uint8List?> pickSound() async => files.firstOrNull;
}

/// The store's answers without a disk: widget tests run on a clock that never waits for files.
class _Store extends StickerPackStore {
  _Store() : super(folder: () async => Directory('nowhere'));

  StickerPack pack = const StickerPack(version: 'v1', stickers: builtInStickers);
  StickerProblem? problem;
  bool full = false;

  @override
  Future<Directory> folder() => SynchronousFuture(Directory('nowhere'));

  @override
  Future<StickerPack> load() async => pack;

  @override
  Future<({StickerPack pack, int added, StickerProblem? problem, bool full})> add(
    List<Uint8List> files,
  ) async {
    final good = problem == null && !full;
    if (good) {
      pack = StickerPack(
        version: 'v2',
        stickers: [
          ...pack.stickers,
          const Sticker(id: 'mine_1', image: 'mine_1.webp', mine: true),
        ],
      );
    }
    return (pack: pack, added: good ? files.length : 0, problem: problem, full: full);
  }

  @override
  Future<StickerPack> setSound(String id, Uint8List file) async {
    soundForPack(file);
    return pack = pack.copyWith(
      version: 'v3',
      stickers: [for (final s in pack.stickers) s.id == id ? s.copyWith(sound: 'mine_1.opus') : s],
    );
  }

  @override
  Future<StickerPack> remove(String id) async => pack = pack.copyWith(
    version: 'v4',
    stickers: [
      for (final s in pack.stickers)
        if (s.id != id) s,
    ],
  );
}

class _Voice extends StickerVoice {
  final List<String> played = [];

  @override
  Future<void> play(Sticker sticker, Directory folder) async {
    if (sticker.sound != null) played.add(sticker.id);
  }

  @override
  Future<void> stop() async {}
}

void main() {
  final opened = <String>[];
  final shared = <String>[];
  late _Voice voice;
  late _Store store;

  void platform(WidgetTester tester, {bool canOpen = true}) {
    opened.clear();
    shared.clear();
    final messenger = tester.binding.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    messenger
      ..setMockMethodCallHandler(launcher, (call) async {
        if (call.method == 'canLaunch') return canOpen;
        opened.add((call.arguments as Map)['url'] as String);
        return true;
      })
      ..setMockMethodCallHandler(share, (call) async {
        shared.add((call.arguments as Map)['text'] as String);
        return 'ok';
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(launcher, null)
        ..setMockMethodCallHandler(share, null);
    });
  }

  Future<void> open(
    WidgetTester tester,
    _WhatsApp whatsApp, {
    Widget? screen,
    bool canOpen = true,
    Locale locale = en,
    Map<String, Object> prefs = const {},
  }) async {
    platform(tester, canOpen: canOpen);
    voice = _Voice();
    store = _Store();
    await pumpScreen(
      tester,
      screen ?? const StickerInviteBody(roomId: 'r1'),
      locale: locale,
      prefs: prefs,
      overrides: [
        roomControllerProvider('r1').overrideWith(_Room.new),
        whatsAppStickersProvider.overrideWithValue(whatsApp),
        stickerPackStoreProvider.overrideWithValue(store),
        stickerVoiceProvider.overrideWithValue(voice),
        friendsProvider.overrideWith((ref) async => const []),
      ],
    );
  }

  /// In the sheet itself: a toast comes up behind it, where nobody reads it.
  Finder said(String words) =>
      find.descendant(of: find.byType(StickerInviteBody), matching: find.textContaining(words));

  String textIn(String url) => Uri.decodeComponent(url.split('?text=').last);

  testWidgets('the pack goes into WhatsApp once, then the link and code are one tap', (
    tester,
  ) async {
    final whatsApp = _WhatsApp();
    await open(tester, whatsApp);
    await tester.tap(find.text('Add the stickers to WhatsApp'));
    await settle(tester);
    expect(whatsApp.handed, [StickerPack.packId]);
    expect(find.text('Add the stickers to WhatsApp'), findsNothing);

    await tester.tap(find.text('Send the link and code'));
    await settle(tester);
    expect(shared, isEmpty);
    expect(opened, hasLength(1));
    expect(opened.single, startsWith('https://wa.me/?text='));
    expect(opened.single, isNot(contains('+')), reason: 'WhatsApp would show it');
    expect(textIn(opened.single), 'روم منى: $_link\nRoom code: 482913');
  });

  testWidgets('without WhatsApp the link and code go through the share sheet', (tester) async {
    final whatsApp = _WhatsApp(installed: false);
    await open(tester, whatsApp);
    expect(find.text('Add the stickers to WhatsApp'), findsNothing);
    expect(find.textContaining('WhatsApp isn’t on this phone'), findsOneWidget);
    await tester.tap(find.text('Send the link and code'));
    await settle(tester);
    expect(opened, isEmpty);
    expect(shared, ['روم منى: $_link\nRoom code: 482913']);
  });

  testWidgets('a WhatsApp that will not open still leaves the share sheet', (tester) async {
    await open(tester, _WhatsApp(added: true), canOpen: false);
    await tester.tap(find.text('Send the link and code'));
    await settle(tester);
    expect(opened, isEmpty);
    expect(shared.single, contains('482913'));
    expect(shared.single, contains(_link));
  });

  testWidgets('a refused pack is said, and the invite can still go', (tester) async {
    await open(tester, _WhatsApp(answer: StickerHandOff.failed));
    await tester.tap(find.text('Add the stickers to WhatsApp'));
    await settle(tester);
    expect(said('WhatsApp didn’t take the stickers'), findsOneWidget);
    await tester.tap(find.text('Send the link and code'));
    await settle(tester);
    expect(opened, hasLength(1));
  });

  testWidgets('closing WhatsApp’s question is no error', (tester) async {
    await open(tester, _WhatsApp(answer: StickerHandOff.cancelled));
    await tester.tap(find.text('Add the stickers to WhatsApp'));
    await settle(tester);
    expect(find.textContaining('didn’t take'), findsNothing);
    expect(find.text('Add the stickers to WhatsApp'), findsOneWidget);
  });

  testWidgets('iPhone never says if the pack is there, so it can be added again', (tester) async {
    final whatsApp = _WhatsApp(added: null, answer: StickerHandOff.opened);
    await open(tester, whatsApp);
    await tester.tap(find.text('Add the stickers to WhatsApp'));
    await settle(tester);
    expect(find.text('Add the stickers to WhatsApp'), findsNothing);
    await tester.tap(find.text('Not in WhatsApp? Add them again'));
    await settle(tester);
    expect(whatsApp.handed, hasLength(2));
  });

  testWidgets('on iPhone a changed pack is offered again', (tester) async {
    await open(tester, _WhatsApp(added: null), prefs: {'sticker_pack_sent': 'older'});
    expect(find.text('Add the stickers to WhatsApp'), findsOneWidget);
  });

  testWidgets('the first sticker is chosen, silent until it is tapped, then heard once', (
    tester,
  ) async {
    await open(tester, _WhatsApp());
    expect(voice.played, isEmpty);
    await tester.tap(find.byKey(const ValueKey('sticker-preview')));
    await settle(tester);
    expect(voice.played, ['invite_1']);
    await tester.tap(find.byKey(const ValueKey('sticker-invite_3')));
    await settle(tester);
    expect(voice.played, ['invite_1', 'invite_3']);
  });

  testWidgets('a sticker of the player’s own goes in, takes a sound and comes out', (tester) async {
    final whatsApp = _WhatsApp(added: true)..files = [Uint8List(1)];
    await open(tester, whatsApp);
    expect(find.text('Remove'), findsNothing, reason: 'the app’s own stay');
    await tester.tap(find.text('Add yours'));
    await settle(tester);
    expect(find.textContaining('keeps your stickers as files'), findsOneWidget);
    await tester.tap(find.text('Pick the files'));
    await settle(tester);
    expect(find.byKey(const ValueKey('sticker-mine_1')), findsOneWidget);

    await tester.tap(find.text('Add a sound'));
    await settle(tester);
    await tester.tap(find.text('Pick a sound file'));
    await settle(tester);
    expect(said('That sound doesn’t work here'), findsOneWidget);

    whatsApp.files = [File('assets/stickers/invite_1.opus').readAsBytesSync()];
    await tester.tap(find.text('Add a sound'));
    await settle(tester);
    await tester.tap(find.text('Pick a sound file'));
    await settle(tester);
    expect(find.text('Change the sound'), findsOneWidget);
    expect(voice.played, ['mine_1']);

    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.byKey(const ValueKey('sticker-mine_1')), findsNothing);
  });

  testWidgets('a file that is no sticker is named, a full pack too', (tester) async {
    final whatsApp = _WhatsApp(added: true)..files = [Uint8List(1)];
    await open(tester, whatsApp);
    for (final (problem, full, words) in [
      (StickerProblem.notASticker, false, 'isn’t a WhatsApp sticker'),
      (StickerProblem.tooBig, false, 'up to 10 seconds and 500 KB'),
      (null, true, '30 stickers at most'),
    ]) {
      store
        ..problem = problem
        ..full = full;
      await tester.tap(find.text('Add yours'));
      await settle(tester);
      await tester.tap(find.text('Pick the files'));
      await settle(tester);
      expect(said(words), findsOneWidget);
    }
  });

  testWidgets('an iPhone is told how to get the file', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await open(tester, _WhatsApp(added: null));
      await tester.tap(find.text('Add yours'));
      await settle(tester);
      expect(find.textContaining('open WhatsApp Web'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the invite sheet offers it beside the text-only WhatsApp, which is as it was', (
    tester,
  ) async {
    await open(
      tester,
      _WhatsApp(),
      screen: Material(
        type: MaterialType.transparency,
        child: InviteFriendsBody(roomId: 'r1', onInvite: (_) async => null),
      ),
    );
    await tester.tap(find.text('WhatsApp'));
    await settle(tester);
    expect(opened, [_whatsAppUrl]);
    await tester.tap(find.text('Share link'));
    await settle(tester);
    expect(shared, [_link]);
    await tester.tap(find.text('WhatsApp + sticker'));
    await settle(tester);
    expect(find.text('Invite with a sticker'), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('a small phone', const Size(320, 568), 1.0),
    ('a small phone with large text', const Size(320, 568), 1.6),
    ('a big phone', const Size(430, 932), 1.0),
  ]) {
    testWidgets('fits $name in Arabic', (tester) async {
      await open(tester, _WhatsApp(), locale: arEG);
      tester.view.physicalSize = size * 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('اعزمهم باستيكر'), findsOneWidget);
    });
  }
}
