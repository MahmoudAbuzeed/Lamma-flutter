import 'package:freezed_annotation/freezed_annotation.dart';

part 'occasion.freezed.dart';
part 'occasion.g.dart';

/// The days a pack can be dressed for. The server names them so.
enum OccasionKind { birthday, wedding, graduation, farewell, gathering }

/// A pack made for a day and a person, and what the room that plays it is dressed with
/// (`RoomState.occasion`, `GET /occasions/mine`, contracts 0.48.0).
@freezed
abstract class Occasion with _$Occasion {
  const factory Occasion({
    required String quizId,
    @JsonKey(unknownEnumValue: OccasionKind.gathering)
    @Default(OccasionKind.gathering)
    OccasionKind occasion,
    @Default('') String name,

    /// Their picture, for the room's screens only: it never goes on a picture that is shared.
    /// The link lasts an hour, and there may be none.
    String? photoUrl,
  }) = _Occasion;

  const Occasion._();

  factory Occasion.fromJson(Map<String, dynamic> json) => _$OccasionFromJson(json);

  /// The longest name the server takes.
  static const maxName = 40;
}

/// The player's own: the kits bought and not used yet, and the packs dressed so far.
@freezed
abstract class OccasionKits with _$OccasionKits {
  const factory OccasionKits({
    @Default(0) int available,
    @Default(<Occasion>[]) List<Occasion> packs,
  }) = _OccasionKits;

  const OccasionKits._();

  factory OccasionKits.fromJson(Map<String, dynamic> json) => _$OccasionKitsFromJson(json);

  Occasion? of(String quizId) => packs.where((p) => p.quizId == quizId).firstOrNull;
}
