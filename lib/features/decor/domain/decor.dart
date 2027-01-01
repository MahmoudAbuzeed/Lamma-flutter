import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/decor/avatar_frame.dart';
import '../../../shared/decor/table_top.dart';
import '../../../shared/decor/win_show.dart';

part 'decor.freezed.dart';
part 'decor.g.dart';

enum DecorKind { frame, table, celebration, other }

/// One thing coins buy. Its name and price are the server's; its drawing is
/// this build's, by [key].
@freezed
abstract class Decor with _$Decor {
  const factory Decor({
    required String key,
    @JsonKey(unknownEnumValue: DecorKind.other) @Default(DecorKind.other) DecorKind kind,
    @Default('') String name,
    @Default(0) int price,
    @Default(false) bool owned,
  }) = _Decor;

  const Decor._();

  factory Decor.fromJson(Map<String, dynamic> json) => _$DecorFromJson(json);

  AvatarFrame? get frame => kind == DecorKind.frame ? AvatarFrame.of(key) : null;
  TableDecor? get table => kind == DecorKind.table ? TableDecor.of(key) : null;
  WinDecor? get win => kind == DecorKind.celebration ? WinDecor.of(key) : null;

  /// A newer server may sell what this build cannot draw: it is left out.
  bool get drawable => frame != null || table != null || win != null;
}

/// What a player has on, by the decor's key.
@freezed
abstract class Wearing with _$Wearing {
  const factory Wearing({String? frame, String? table, String? celebration}) = _Wearing;

  const Wearing._();

  factory Wearing.fromJson(Map<String, dynamic> json) => _$WearingFromJson(json);

  bool has(Decor decor) => switch (decor.kind) {
    DecorKind.frame => frame == decor.key,
    DecorKind.table => table == decor.key,
    DecorKind.celebration => celebration == decor.key,
    DecorKind.other => false,
  };
}

/// The shop (`GET /decor`, contracts 0.48.0). Coins are earned by missions and
/// are not sold.
@freezed
abstract class DecorShop with _$DecorShop {
  const factory DecorShop({
    @Default(0) int coins,
    @Default(<Decor>[]) List<Decor> items,
    @Default(Wearing()) Wearing wearing,
  }) = _DecorShop;

  const DecorShop._();

  factory DecorShop.fromJson(Map<String, dynamic> json) => _$DecorShopFromJson(json);

  List<Decor> of(DecorKind kind) => [
    for (final l in items)
      if (l.kind == kind && l.drawable) l,
  ];
}
