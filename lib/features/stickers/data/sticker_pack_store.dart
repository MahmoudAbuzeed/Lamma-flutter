import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/sticker_files.dart';
import '../domain/sticker_pack.dart';

/// Keeps the pack in one folder of the app's own storage: `pack.json`, the icon and every
/// sticker's files. WhatsApp reads that folder while Lamma may not be running, so
/// `pack.json` is always replaced whole and names only files that are already there.
class StickerPackStore {
  StickerPackStore({Future<Directory> Function()? folder, AssetBundle? bundle})
    : _folder = folder ?? _appFolder,
      _bundle = bundle ?? rootBundle;

  final Future<Directory> Function() _folder;
  final AssetBundle _bundle;

  /// Goes up when a bundled sticker file changes, so an update replaces the copies.
  static const int builtInEdition = 1;

  /// Android's provider looks in this same folder (`StickerContentProvider.kt`).
  static Future<Directory> _appFolder() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/stickers');

  Future<Directory> folder() async => await (await _folder()).create(recursive: true);

  /// The pack as it stands: the app's stickers first, then the player's own.
  Future<StickerPack> load() async {
    final dir = await folder();
    final saved = await _read(dir);
    final mine = [
      for (final s in saved?.stickers ?? const <Sticker>[])
        if (s.mine && File('${dir.path}/${s.image}').existsSync()) s,
    ];
    final edition = File('${dir.path}/edition');
    final current = edition.existsSync() && await edition.readAsString() == '$builtInEdition';
    for (final name in [
      StickerPack.trayFile,
      for (final s in builtInStickers) ...[s.image, ?s.sound],
    ]) {
      final file = File('${dir.path}/$name');
      if (current && file.existsSync()) continue;
      final data = await _bundle.load('assets/stickers/$name');
      await file.writeAsBytes(Uint8List.sublistView(data), flush: true);
    }
    if (!current) await edition.writeAsString('$builtInEdition', flush: true);
    return await _save(dir, [...builtInStickers, ...mine]);
  }

  /// Puts [files] in the pack after what is there. [added] says how many went in; one already
  /// there is counted, since the player has it. The first file WhatsApp would refuse is named
  /// by [problem], and [full] says the pack had no room for all of them.
  Future<({StickerPack pack, int added, StickerProblem? problem, bool full})> add(
    List<Uint8List> files,
  ) async {
    final dir = await folder();
    final stickers = [...(await load()).stickers];
    StickerProblem? problem;
    var added = 0;
    var full = false;
    for (final raw in files) {
      final Uint8List bytes;
      try {
        bytes = stickerForPack(raw);
      } on StickerRefused catch (e) {
        problem ??= e.problem;
        continue;
      }
      // Named by content: the same file picked twice is one sticker.
      final id = 'mine_${_hash(bytes)}';
      if (!stickers.any((s) => s.id == id)) {
        if (stickers.length >= StickerLimits.maxPack) {
          full = true;
          break;
        }
        await File('${dir.path}/$id.webp').writeAsBytes(bytes, flush: true);
        stickers.add(Sticker(id: id, image: '$id.webp', mine: true));
      }
      added++;
    }
    return (pack: await _save(dir, stickers), added: added, problem: problem, full: full);
  }

  /// Gives one of the player's stickers a sound. Throws [StickerRefused].
  Future<StickerPack> setSound(String id, Uint8List file) async {
    final sound = soundForPack(file);
    final dir = await folder();
    final name = '${id}_${_hash(sound.bytes)}.${sound.extension}';
    await File('${dir.path}/$name').writeAsBytes(sound.bytes, flush: true);
    final stickers = (await load()).stickers;
    final before = stickers.where((s) => s.id == id).firstOrNull?.sound;
    final pack = await _save(dir, [
      for (final s in stickers) s.mine && s.id == id ? s.copyWith(sound: name) : s,
    ]);
    if (before != name) await _delete(dir, before);
    return pack;
  }

  /// Takes one of the player's stickers out; the app's own stay.
  Future<StickerPack> remove(String id) async {
    final dir = await folder();
    final stickers = (await load()).stickers;
    final gone = stickers.where((s) => s.mine && s.id == id).firstOrNull;
    final pack = await _save(dir, [
      for (final s in stickers)
        if (s != gone) s,
    ]);
    await _delete(dir, gone?.image);
    await _delete(dir, gone?.sound);
    return pack;
  }

  Future<StickerPack?> _read(Directory dir) async {
    final file = File('${dir.path}/pack.json');
    if (!file.existsSync()) return null;
    try {
      return StickerPack.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } on Object {
      return null; // a damaged file: the app's own stickers are still there
    }
  }

  Future<StickerPack> _save(Directory dir, List<Sticker> stickers) async {
    final names = [
      'edition $builtInEdition',
      for (final s in stickers) '${s.image} ${s.sound} ${s.emojis.join()} ${s.label}',
    ].join('\n');
    final pack = StickerPack(version: _hash(utf8.encode(names)), stickers: stickers);
    if (await _read(dir) == pack) return pack;
    final next = File('${dir.path}/pack.json.new');
    await next.writeAsString(jsonEncode(pack.toJson()), flush: true);
    await next.rename('${dir.path}/pack.json');
    return pack;
  }

  Future<void> _delete(Directory dir, String? name) async {
    if (name == null) return;
    final file = File('${dir.path}/$name');
    if (file.existsSync()) await file.delete();
  }

  static String _hash(List<int> bytes) => sha256.convert(bytes).toString().substring(0, 12);
}
