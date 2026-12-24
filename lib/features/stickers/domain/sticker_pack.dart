import 'package:freezed_annotation/freezed_annotation.dart';

part 'sticker_pack.freezed.dart';
part 'sticker_pack.g.dart';

/// One sticker of the pack: a WebP picture, and the sound WhatsApp plays when it is tapped.
@freezed
abstract class Sticker with _$Sticker {
  const factory Sticker({
    required String id,

    /// File names in the pack's folder.
    required String image,
    String? sound,

    /// WhatsApp finds a sticker by these: one to three.
    @Default(['🎉']) List<String> emojis,

    /// What WhatsApp reads out to someone who cannot see it, in US English as it asks.
    @Default('') String label,

    /// The player added it; the app's own stickers cannot be removed.
    @Default(false) bool mine,
  }) = _Sticker;

  factory Sticker.fromJson(Map<String, dynamic> json) => _$StickerFromJson(json);
}

/// The pack as `pack.json` holds it. The Android provider and the iPhone channel read this
/// same file, so a key renamed here is renamed there too.
@freezed
abstract class StickerPack with _$StickerPack {
  const factory StickerPack({
    /// Names the content: WhatsApp reads the pack again when it changes.
    required String version,
    required List<Sticker> stickers,
    @Default(StickerPack.packId) String id,
    @Default('Lamma لمّة') String name,
    @Default('Lamma') String publisher,
    @Default(StickerPack.trayFile) String tray,
  }) = _StickerPack;

  factory StickerPack.fromJson(Map<String, dynamic> json) => _$StickerPackFromJson(json);

  /// WhatsApp remembers the pack by this: never change it.
  static const String packId = 'lamma_invites';
  static const String trayFile = 'tray.png';
}

/// The stickers that come with the app. The first is the default: it opens the invite sheet,
/// leads the pack, and its picture is the pack's icon.
const List<Sticker> builtInStickers = [
  Sticker(
    id: 'invite_1',
    image: 'invite_1.webp',
    sound: 'invite_1.opus',
    emojis: ['😂', '🍭'],
    label: 'Two people wait beside a cotton candy machine, one in a bright pink jacket.',
  ),
  Sticker(
    id: 'invite_2',
    image: 'invite_2.webp',
    sound: 'invite_2.opus',
    emojis: ['😎', '🚪'],
    label: 'Someone in a long black coat walks in through an old wooden door.',
  ),
  Sticker(
    id: 'invite_3',
    image: 'invite_3.webp',
    sound: 'invite_3.opus',
    emojis: ['🏃', '😂'],
    label: 'An animated character in a yellow vest jogs around a house.',
  ),
];
