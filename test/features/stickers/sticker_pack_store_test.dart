import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/stickers/data/sticker_pack_store.dart';
import 'package:lamma/features/stickers/domain/sticker_files.dart';
import 'package:lamma/features/stickers/domain/sticker_pack.dart';

Uint8List _file(String path) => File(path).readAsBytesSync();
final _still = _file('test/fixtures/stickers/still.webp');
final _alpha = _file('test/fixtures/stickers/alpha.webp');
final _sound = _file('test/fixtures/stickers/edit.m4a');

/// A still sticker with one byte of its picture's quality header changed, so it is another one.
Uint8List _another(int n) => Uint8List.fromList(_still)..[_still.length - 1] = n;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late StickerPackStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('stickers');
    store = StickerPackStore(folder: () async => dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Map<String, dynamic> onDisk() =>
      jsonDecode(File('${dir.path}/pack.json').readAsStringSync()) as Map<String, dynamic>;

  /// Every file the pack names is in the folder, as WhatsApp will ask for them.
  void expectWhole() {
    final pack = onDisk();
    for (final name in [
      pack['tray'],
      for (final s in pack['stickers'] as List) ...[(s as Map)['image'], ?s['sound']],
    ]) {
      expect(File('${dir.path}/$name').existsSync(), isTrue, reason: '$name');
    }
  }

  test('starts as the three stickers of the app, each with its sound, the default first', () async {
    final pack = await store.load();
    expect(pack.stickers, builtInStickers);
    expect(pack.stickers.first.id, 'invite_1');
    expect(pack.stickers.every((s) => s.sound != null), isTrue);
    expectWhole();
    expect(_file('${dir.path}/invite_1.webp'), _file('assets/stickers/invite_1.webp'));
  });

  test('writes the keys the Android and iPhone code read', () async {
    await store.load();
    final pack = onDisk();
    expect(pack.keys, containsAll(['id', 'name', 'publisher', 'tray', 'version', 'stickers']));
    final sticker = (pack['stickers'] as List).first as Map<String, dynamic>;
    expect(sticker.keys, containsAll(['image', 'sound', 'emojis', 'label']));
    final kotlin = File('android/app/src/main/kotlin/app/lamma/lamma/StickerContentProvider.kt')
        .readAsStringSync();
    final swift = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    for (final key in ['id', 'name', 'publisher', 'tray', 'stickers', 'image', 'sound']) {
      expect(kotlin, contains('"$key"'), reason: 'Android reads $key');
      expect(swift, contains('"$key"'), reason: 'iPhone reads $key');
    }
    expect(kotlin, contains('"version"'));
  });

  test('a picked sticker goes in after the app’s own, and again after a restart', () async {
    final before = await store.load();
    final done = await store.add([_still, _alpha]);
    expect((done.added, done.problem, done.full), (2, null, false));
    expect(done.pack.stickers.take(3), builtInStickers);
    expect(done.pack.stickers.skip(3).map((s) => (s.mine, s.sound)), [(true, null), (true, null)]);
    expect(done.pack.version, isNot(before.version), reason: 'WhatsApp reads the pack again');
    expect(await StickerPackStore(folder: () async => dir).load(), done.pack);
    expectWhole();
  });

  test('the same file picked twice is one sticker', () async {
    final done = await store.add([_still, _still]);
    expect(done.added, 2);
    expect(done.pack.stickers, hasLength(4));
  });

  test('a file WhatsApp would refuse stays out, and the good ones go in', () async {
    final done = await store.add([_file('assets/stickers/tray.png'), _still]);
    expect((done.added, done.problem), (1, StickerProblem.notASticker));
    expect(done.pack.stickers, hasLength(4));
  });

  test('stops at WhatsApp’s thirty', () async {
    final done = await store.add([for (var i = 0; i < 40; i++) _another(i)]);
    expect(done.full, isTrue);
    expect(done.added, 27);
    expect(done.pack.stickers, hasLength(StickerLimits.maxPack));
  });

  test('a picked sticker takes a sound, then another, and leaves nothing behind', () async {
    final id = (await store.add([_still])).pack.stickers.last.id;
    final first = await store.setSound(id, _sound);
    final m4a = first.stickers.last.sound!;
    expect(m4a, endsWith('.m4a'));
    expectWhole();
    final second = await store.setSound(id, _file('assets/stickers/invite_1.opus'));
    expect(second.stickers.last.sound, endsWith('.opus'));
    expect(second.version, isNot(first.version));
    expect(File('${dir.path}/$m4a').existsSync(), isFalse);

    final gone = await store.remove(id);
    expect(gone.stickers, builtInStickers);
    expect(dir.listSync().where((f) => f.path.contains('mine_')), isEmpty);
  });

  test('a bad sound changes nothing', () async {
    final pack = (await store.add([_still])).pack;
    await expectLater(
      store.setSound(pack.stickers.last.id, _file('assets/stickers/tray.png')),
      throwsA(isA<StickerRefused>()),
    );
    expect(await store.load(), pack);
  });

  test('the app’s own stickers cannot be taken out or given another sound', () async {
    expect((await store.remove('invite_1')).stickers, builtInStickers);
    expect((await store.setSound('invite_1', _sound)).stickers, builtInStickers);
  });

  test('a damaged pack.json or a lost file still leaves a whole pack', () async {
    await store.add([_still]);
    File('${dir.path}/pack.json').writeAsStringSync('{"stickers": [');
    File('${dir.path}/invite_2.webp').deleteSync();
    expect((await store.load()).stickers, builtInStickers);
    expectWhole();
  });
}
