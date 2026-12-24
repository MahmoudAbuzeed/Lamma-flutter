import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'whatsapp_stickers.g.dart';

/// Where WhatsApp stands with the pack. [added] is null when the phone cannot tell:
/// WhatsApp on iPhone never says.
typedef WhatsAppState = ({bool installed, bool? added});

enum StickerHandOff {
  /// WhatsApp has the pack.
  added,

  /// WhatsApp is open on the pack; whether the player kept it is not known (iPhone).
  opened,

  /// The player closed WhatsApp's question.
  cancelled,

  /// WhatsApp refused the pack, or did not open.
  failed,
}

/// The one door to WhatsApp's sticker packs and to the phone's file picker for them. No app
/// can put a sticker into a chat: WhatsApp takes a whole pack, asks the player, and the
/// player sends a sticker from its own tray.
class WhatsAppStickers {
  const WhatsAppStickers();

  static const _channel = MethodChannel('app.lamma/whatsapp_stickers');

  Future<WhatsAppState> state(String packId) async {
    try {
      final reply = await _channel.invokeMapMethod<String, dynamic>('state', {'id': packId});
      return (installed: reply?['installed'] == true, added: reply?['added'] as bool?);
    } on Exception {
      return (installed: false, added: null); // no native side here
    }
  }

  Future<StickerHandOff> add({
    required String packId,
    required String name,
    required String folder,
  }) async {
    try {
      final reply = await _channel.invokeMethod<String>('add', {
        'id': packId,
        'name': name,
        'folder': folder,
      });
      return StickerHandOff.values.asNameMap()[reply] ?? StickerHandOff.failed;
    } on Exception {
      return StickerHandOff.failed;
    }
  }

  /// The files the player picks, empty when they back out. On Android the picker opens in the
  /// folder where WhatsApp keeps its stickers.
  Future<List<Uint8List>> pickStickers() => _pick(sound: false);

  Future<Uint8List?> pickSound() async => (await _pick(sound: true)).firstOrNull;

  Future<List<Uint8List>> _pick({required bool sound}) async =>
      await _channel.invokeListMethod<Uint8List>('pick', {'sound': sound}) ?? const [];
}

@Riverpod(keepAlive: true)
WhatsAppStickers whatsAppStickers(Ref ref) => const WhatsAppStickers();
