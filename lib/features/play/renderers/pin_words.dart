import 'package:intl/intl.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/answer_payload.dart';
import '../domain/play_models.dart';

/// Kilometres from a pin to the right place; null while either is not known.
double? pinDistanceKm(AnswerPayload? payload, Reveal? right) {
  final lat = right?.lat;
  final lng = right?.lng;
  if (payload is! PointAnswer || lat == null || lng == null) return null;
  return haversineKm(payload.lat, payload.lng, lat, lng);
}

/// «على بعد 1,240 كم», or that the pin is on the place itself.
String pinDistanceLine(L10n l10n, double? km) {
  if (km == null) return l10n.pinMissing;
  if (km <= mapOnTheSpotKm) return l10n.pinOnTheSpot;
  return l10n.pinKmAway(NumberFormat.decimalPattern('en').format(km.round()));
}

/// How good a pin is, in a word or two.
String pinVerdict(L10n l10n, double? km) => switch (km) {
  null => l10n.timeUp,
  <= mapOnTheSpotKm => l10n.pinOnTheSpot,
  <= 250 => l10n.pinVeryClose,
  <= 900 => l10n.pinNotFar,
  <= 3000 => l10n.pinFar,
  _ => l10n.pinVeryFar,
};
