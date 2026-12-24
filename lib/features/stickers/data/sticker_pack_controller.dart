import 'dart:typed_data';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/sticker_files.dart';
import '../domain/sticker_pack.dart';
import 'sticker_pack_store.dart';

part 'sticker_pack_controller.g.dart';

@Riverpod(keepAlive: true)
StickerPackStore stickerPackStore(Ref ref) => StickerPackStore();

/// The pack on this phone, and the player's changes to it.
@riverpod
class StickerPackController extends _$StickerPackController {
  @override
  Future<StickerPack> build() => ref.watch(stickerPackStoreProvider).load();

  Future<({int added, StickerProblem? problem, bool full})> add(List<Uint8List> files) async {
    final done = await ref.read(stickerPackStoreProvider).add(files);
    if (ref.mounted) state = AsyncData(done.pack);
    return (added: done.added, problem: done.problem, full: done.full);
  }

  /// Throws [StickerRefused] for a sound WhatsApp would not play.
  Future<void> setSound(String id, Uint8List file) async {
    final pack = await ref.read(stickerPackStoreProvider).setSound(id, file);
    if (ref.mounted) state = AsyncData(pack);
  }

  Future<void> remove(String id) async {
    final pack = await ref.read(stickerPackStoreProvider).remove(id);
    if (ref.mounted) state = AsyncData(pack);
  }
}
