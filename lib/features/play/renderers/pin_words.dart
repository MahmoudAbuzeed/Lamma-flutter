import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../quiz/domain/quiz_document.dart';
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

/// How far a pin still scores on a question with [input]: the mode's reach, or the question's
/// own when it is shorter (a pack about one country). The server scores it the same way.
double? pinReachKm(ItemInput input, double? modeReach) {
  final own = input.tolerance?.km;
  if (own == null || own <= 0) return modeReach;
  return modeReach == null ? own : math.min(own, modeReach);
}

/// How good a pin is, in a word or two, out of the [reach] it scores within: 200 km is close
/// on the whole globe, and far off inside one country.
String pinVerdict(L10n l10n, double? km, {double? reach}) {
  final far = reach ?? _worldReach;
  return switch (km) {
    null => l10n.timeUp,
    <= mapOnTheSpotKm => l10n.pinOnTheSpot,
    _ when km <= math.max(far / 12, 50) => l10n.pinVeryClose,
    _ when km <= far * 0.3 => l10n.pinNotFar,
    _ when km <= far => l10n.pinFar,
    _ => l10n.pinVeryFar,
  };
}

const double _worldReach = 3000;
