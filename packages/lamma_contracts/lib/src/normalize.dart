import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Options of [normalize]; a quiz overrides them in `settings.typedMatching`.
class NormalizeOptions {
  const NormalizeOptions({
    this.stripArticle = true,
    this.unifyHamza = true,
    this.foldTaaMarbuta = true,
    this.foldAlefMaqsura = true,
  });

  factory NormalizeOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return defaults;
    return NormalizeOptions(
      stripArticle: json['stripArticle'] as bool? ?? true,
      unifyHamza: json['unifyHamza'] as bool? ?? true,
      foldTaaMarbuta: json['foldTaaMarbuta'] as bool? ?? true,
      foldAlefMaqsura: json['foldAlefMaqsura'] as bool? ?? true,
    );
  }

  static const NormalizeOptions defaults = NormalizeOptions();

  /// Strip a leading Arabic definite article and leading Latin articles.
  final bool stripArticle;

  /// Fold hamza-on-waw/yaa (ؤ ئ) to their bare letters.
  final bool unifyHamza;

  /// Fold taa marbuta (ة) to haa (ه).
  final bool foldTaaMarbuta;

  /// Fold alef maqsura (ى) to yaa (ي).
  final bool foldAlefMaqsura;

  NormalizeOptions copyWith({
    bool? stripArticle,
    bool? unifyHamza,
    bool? foldTaaMarbuta,
    bool? foldAlefMaqsura,
  }) {
    return NormalizeOptions(
      stripArticle: stripArticle ?? this.stripArticle,
      unifyHamza: unifyHamza ?? this.unifyHamza,
      foldTaaMarbuta: foldTaaMarbuta ?? this.foldTaaMarbuta,
      foldAlefMaqsura: foldAlefMaqsura ?? this.foldAlefMaqsura,
    );
  }

  Map<String, dynamic> toJson() => {
    'stripArticle': stripArticle,
    'unifyHamza': unifyHamza,
    'foldTaaMarbuta': foldTaaMarbuta,
    'foldAlefMaqsura': foldAlefMaqsura,
  };
}

String _ch(int codePoint) => String.fromCharCode(codePoint);

String _cls(List<int> codePoints) => '[${codePoints.map(_ch).join()}]';

// U+064B..U+0652 tashkeel, U+0670 superscript alef, U+0640 tatweel.
final RegExp _tashkeel = RegExp('[${_ch(0x064B)}-${_ch(0x0652)}${_ch(0x0670)}${_ch(0x0640)}]');
// آ أ إ ٱ
final RegExp _alefVariants = RegExp(_cls(const [0x0622, 0x0623, 0x0625, 0x0671]));
final RegExp _latinDiacritics = RegExp('[${_ch(0x0300)}-${_ch(0x036F)}]');
// ' ’ ʼ ‘ ` ´
final RegExp _apostrophes = RegExp(_cls(const [0x0027, 0x2019, 0x02BC, 0x2018, 0x0060, 0x00B4]));
final RegExp _punct = RegExp(r'[\p{P}\p{S}]', unicode: true);
final RegExp _latinArticles = RegExp(
  r'^(the|a|an|el|al|la|le|les|los|las|il|lo|der|die|das)\s+',
  caseSensitive: false,
);
final RegExp _arabicLetters = RegExp('[${_ch(0x0600)}-${_ch(0x06FF)}]');
final RegExp _arabicArticle = RegExp('^${_ch(0x0627)}${_ch(0x0644)}(?=\\S{2,})');
final RegExp _whitespace = RegExp(r'\s+');

/// Normalizes a typed, handwritten or spoken answer exactly like the server
/// (`contracts/answer-match.md`). Idempotent.
String normalize(String raw, [NormalizeOptions opts = NormalizeOptions.defaults]) {
  if (raw.isEmpty) return '';
  var s = unorm.nfkc(raw);
  s = s.replaceAll(_tashkeel, '');
  s = s.replaceAll(_alefVariants, 'ا');
  if (opts.foldTaaMarbuta) s = s.replaceAll('ة', 'ه');
  if (opts.foldAlefMaqsura) s = s.replaceAll('ى', 'ي');
  if (opts.unifyHamza) {
    s = s.replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');
  }
  s = _foldDigits(s);
  // Latin: case and diacritics.
  s = unorm.nfd(s.toLowerCase()).replaceAll(_latinDiacritics, '');
  // Apostrophes vanish ("don't" → "dont"); other punctuation and symbols
  // become spaces so "al-ahly" and "al ahly" agree.
  s = s.replaceAll(_apostrophes, '');
  s = s.replaceAll(_punct, ' ');
  s = s.replaceAll(_whitespace, ' ').trim();
  if (opts.stripArticle) {
    if (_arabicLetters.hasMatch(s)) {
      // Only strip the article from the first word when something remains.
      s = s.replaceFirst(_arabicArticle, '');
    } else {
      s = s.replaceFirst(_latinArticles, '');
    }
  }
  return s.trim();
}

/// Arabic-Indic (٠–٩) and Persian (۰–۹) digits to ASCII.
String _foldDigits(String s) {
  StringBuffer? out;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    int? ascii;
    if (c >= 0x0660 && c <= 0x0669) {
      ascii = 0x30 + (c - 0x0660);
    } else if (c >= 0x06F0 && c <= 0x06F9) {
      ascii = 0x30 + (c - 0x06F0);
    }
    if (ascii != null) {
      out ??= StringBuffer(s.substring(0, i));
      out.writeCharCode(ascii);
    } else {
      out?.writeCharCode(c);
    }
  }
  return out?.toString() ?? s;
}
