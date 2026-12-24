import 'dart:typed_data';

/// What WhatsApp accepts in a sticker pack (github.com/WhatsApp/stickers). One file that
/// breaks a rule makes it refuse the whole pack, so every file is checked on the way in.
abstract final class StickerLimits {
  static const int minPack = 3;
  static const int maxPack = 30;
  static const int side = 512;
  static const int maxImageBytes = 500 * 1000;
  static const int minFrameMs = 8;
  static const int maxMs = 10 * 1000;
  static const int maxSoundBytes = 256 * 1000;
}

enum StickerProblem {
  /// Not a WebP picture of 512 by 512, the only kind of sticker WhatsApp has.
  notASticker,

  /// Over WhatsApp's 500 KB or 10 seconds.
  tooBig,

  /// Not a sound WhatsApp plays, or longer than 10 seconds.
  badSound,
}

class StickerRefused implements Exception {
  const StickerRefused(this.problem);

  final StickerProblem problem;

  @override
  String toString() => 'StickerRefused(${problem.name})';
}

/// The bytes of a sticker WhatsApp will take in an animated pack. A pack is all animated or
/// all still, and Lamma's own stickers move, so a still sticker becomes one of two equal
/// frames. Throws [StickerRefused].
Uint8List stickerForPack(Uint8List bytes) {
  final webp = _Webp.read(bytes);
  if (webp == null || webp.width != StickerLimits.side || webp.height != StickerLimits.side) {
    throw const StickerRefused(StickerProblem.notASticker);
  }
  final out = webp.frameMs.length > 1 ? bytes : webp.twice();
  final frames = webp.frameMs.length > 1 ? webp.frameMs : const [_Webp._stillMs, _Webp._stillMs];
  if (out.length > StickerLimits.maxImageBytes ||
      frames.any((ms) => ms < StickerLimits.minFrameMs) ||
      frames.fold(0, (a, b) => a + b) > StickerLimits.maxMs) {
    throw const StickerRefused(StickerProblem.tooBig);
  }
  return out;
}

class _Webp {
  _Webp(this.width, this.height, this.frameMs, this._picture);

  static const int _stillMs = 500;

  final int width;
  final int height;

  /// How long each frame shows; empty for a still picture.
  final List<int> frameMs;

  /// A still picture's own chunks (its alpha and its pixels), ready to sit inside a frame.
  final Uint8List _picture;

  static _Webp? read(Uint8List b) {
    if (b.length < 20 || _tag(b, 0) != 'RIFF' || _tag(b, 8) != 'WEBP') return null;
    final data = ByteData.sublistView(b);
    // A half-downloaded file says it is longer than it is.
    final whole = 8 + data.getUint32(4, Endian.little);
    if (whole > b.length) return null;
    int? width;
    int? height;
    final frames = <int>[];
    final picture = BytesBuilder();
    var drawn = false;
    for (var at = 12; at + 8 <= whole;) {
      final tag = _tag(b, at);
      final size = data.getUint32(at + 4, Endian.little);
      final body = at + 8;
      final end = body + size;
      if (end > whole) return null;
      switch (tag) {
        case 'VP8X' when size >= 10:
          width = _u24(b, body + 4) + 1;
          height = _u24(b, body + 7) + 1;
        case 'ANMF' when size >= 16:
          frames.add(_u24(b, body + 12));
        case 'VP8 ' when size >= 10:
          width ??= data.getUint16(body + 6, Endian.little) & 0x3fff;
          height ??= data.getUint16(body + 8, Endian.little) & 0x3fff;
        case 'VP8L' when size >= 5:
          final bits = data.getUint32(body + 1, Endian.little);
          width ??= (bits & 0x3fff) + 1;
          height ??= ((bits >> 14) & 0x3fff) + 1;
      }
      final next = end + (size.isOdd ? 1 : 0);
      if (tag == 'VP8 ' || tag == 'VP8L') drawn = true;
      if (tag == 'ALPH' || tag == 'VP8 ' || tag == 'VP8L') {
        picture.add(Uint8List.sublistView(b, at, end));
        if (size.isOdd) picture.addByte(0);
      }
      at = next;
    }
    if (width == null || height == null || (frames.isEmpty && !drawn)) return null;
    return _Webp(width, height, frames, picture.takeBytes());
  }

  /// The still picture as an animation that shows it twice.
  Uint8List twice() {
    final body = BytesBuilder()
      ..add('WEBP'.codeUnits)
      ..add(
        _chunk('VP8X', [
          0x02 | 0x10, // animated, may be see-through
          0, 0, 0,
          ..._le24(width - 1),
          ..._le24(height - 1),
        ]),
      )
      ..add(_chunk('ANIM', const [0, 0, 0, 0, 0, 0]));
    final frame = _chunk('ANMF', [
      0, 0, 0, 0, 0, 0, // at the top left
      ..._le24(width - 1),
      ..._le24(height - 1),
      ..._le24(_stillMs),
      0x02, // drawn over nothing, not over the frame before
      ..._picture,
    ]);
    body
      ..add(frame)
      ..add(frame);
    return _chunk('RIFF', body.takeBytes());
  }

  static Uint8List _chunk(String tag, List<int> body) {
    final out = BytesBuilder()
      ..add(tag.codeUnits)
      ..add((ByteData(4)..setUint32(0, body.length, Endian.little)).buffer.asUint8List())
      ..add(body);
    if (body.length.isOdd) out.addByte(0);
    return out.takeBytes();
  }

  static List<int> _le24(int v) => [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff];

  static int _u24(Uint8List b, int at) => b[at] | (b[at + 1] << 8) | (b[at + 2] << 16);
}

/// A sound WhatsApp will play with a sticker: its bytes and the file name ending they need.
typedef StickerSound = ({Uint8List bytes, String extension});

/// Checks [bytes] the way WhatsApp does and returns what to put in the pack. An Opus file
/// (a WhatsApp voice note is one) goes in as it is; an M4A loses its edit list, which most
/// recorders write and WhatsApp refuses. Throws [StickerRefused].
StickerSound soundForPack(Uint8List bytes) {
  const refused = StickerRefused(StickerProblem.badSound);
  if (bytes.length < 47 || bytes.length > StickerLimits.maxSoundBytes) throw refused;
  if (_tag(bytes, 0) == 'OggS') {
    final ms = _opusMs(bytes);
    if (ms == null || ms <= 0 || ms > StickerLimits.maxMs) throw refused;
    return (bytes: bytes, extension: 'opus');
  }
  if (_tag(bytes, 4) == 'ftyp') {
    final out = Uint8List.fromList(bytes);
    final ms = _m4aMs(out);
    if (ms == null || ms <= 0 || ms > StickerLimits.maxMs) throw refused;
    return (bytes: out, extension: 'm4a');
  }
  throw refused;
}

/// Milliseconds of an Ogg Opus file, or null when it is not one or its timestamps have a
/// gap: WhatsApp on iPhone refuses those.
int? _opusMs(Uint8List b) {
  final data = ByteData.sublistView(b);
  int? preSkip;
  int? granule;
  var page = 0;
  var open = <int>[];
  for (var at = 0; at < b.length; page++) {
    if (at + 27 > b.length || _tag(b, at) != 'OggS') return null;
    final last = b[at + 5] & 4 != 0;
    // Two 32-bit halves: a 64-bit read is not available on every platform Dart runs on.
    final position =
        data.getUint32(at + 6, Endian.little) +
        data.getUint32(at + 10, Endian.little) * 0x100000000;
    final segments = b[at + 26];
    var body = at + 27 + segments;
    if (body > b.length) return null;
    var samples = 0;
    for (var s = 0; s < segments; s++) {
      final size = b[at + 27 + s];
      if (body + size > b.length) return null;
      open.addAll(b.getRange(body, body + size));
      body += size;
      if (size == 255) continue; // the packet goes on in the next segment
      if (page == 0) {
        if (open.length < 19 || String.fromCharCodes(open.take(8)) != 'OpusHead') return null;
        preSkip = open[10] | (open[11] << 8);
      } else if (String.fromCharCodes(open.take(8)) != 'OpusTags') {
        samples += _opusSamples(open);
      }
      open = [];
    }
    if (samples > 0) {
      final expected = (granule ?? position - samples) + samples;
      // Only the last page may be cut short, to end the sound mid-packet.
      if (position > expected || (position < expected && !last)) return null;
      granule = position;
    }
    at = body;
  }
  if (preSkip == null || granule == null) return null;
  return (granule - preSkip) * 1000 ~/ 48000;
}

/// Samples at 48 kHz in one Opus packet (RFC 6716, section 3.1).
int _opusSamples(List<int> packet) {
  if (packet.isEmpty) return 0;
  final config = packet[0] >> 3;
  final frame = config < 12
      ? const [480, 960, 1920, 2880][config & 3]
      : config < 16
      ? const [480, 960][config & 1]
      : const [120, 240, 480, 960][config & 3];
  final frames = switch (packet[0] & 3) {
    0 => 1,
    3 => packet.length > 1 ? packet[1] & 0x3f : 0,
    _ => 2,
  };
  return frame * frames;
}

/// Milliseconds of an M4A, or null when it holds no AAC. Any edit list in [b] is blanked in
/// place, so nothing else in the file moves.
int? _m4aMs(Uint8List b) {
  final data = ByteData.sublistView(b);
  final moov = _boxes(b, 0, b.length).where((x) => x.tag == 'moov').firstOrNull;
  if (moov == null) return null;
  int? ms;
  var aac = false;
  for (final box in _boxes(b, moov.start, moov.end)) {
    if (box.tag == 'mvhd') {
      final wide = b[box.start] == 1;
      final scale = data.getUint32(box.start + (wide ? 20 : 12));
      final length = wide
          ? data.getUint32(box.start + 24) * 0x100000000 + data.getUint32(box.start + 28)
          : data.getUint32(box.start + 16);
      if (scale > 0) ms = length * 1000 ~/ scale;
    } else if (box.tag == 'trak') {
      if (String.fromCharCodes(b, box.start, box.end).contains('mp4a')) aac = true;
      for (final inner in _boxes(b, box.start, box.end)) {
        if (inner.tag == 'edts') b.setAll(inner.start - 4, 'free'.codeUnits);
      }
    }
  }
  return aac ? ms : null;
}

Iterable<({String tag, int start, int end})> _boxes(Uint8List b, int from, int to) sync* {
  final data = ByteData.sublistView(b);
  for (var at = from; at + 8 <= to;) {
    final size = data.getUint32(at);
    // Long boxes (size 1) and open-ended ones (size 0) are only ever the sound data itself.
    final end = size == 0
        ? to
        : size == 1 && at + 16 <= to
        ? at + data.getUint32(at + 8) * 0x100000000 + data.getUint32(at + 12)
        : at + size;
    if (end <= at || end > to) return;
    yield (tag: _tag(b, at + 4), start: at + 8, end: end);
    at = end;
  }
}

String _tag(Uint8List b, int at) => at + 4 <= b.length ? String.fromCharCodes(b, at, at + 4) : '';
