import 'dart:ui';

/// The three UI locales the backend speaks. `ar-SA` is a legacy alias of `ar`.
enum AppLocale {
  arEG('ar-EG', Locale('ar', 'EG')),
  ar('ar', Locale('ar')),
  en('en', Locale('en'));

  const AppLocale(this.wire, this.locale);

  /// Value sent in `Accept-Language` and `PATCH auth/me { locale }`.
  final String wire;
  final Locale locale;

  bool get isArabic => this != AppLocale.en;

  static AppLocale fromWire(String? wire) => switch (wire) {
    'ar-EG' => AppLocale.arEG,
    'ar' || 'ar-SA' => AppLocale.ar,
    'en' => AppLocale.en,
    _ => AppLocale.arEG,
  };

  /// Device locale → app locale: any Arabic dialect lands on Egyptian.
  static AppLocale fromDevice(Locale device) =>
      device.languageCode == 'ar' ? AppLocale.arEG : AppLocale.en;

  /// Text direction for quiz content in a given content language.
  static TextDirection directionFor(String? lang) =>
      (lang ?? 'ar').startsWith('ar') ? TextDirection.rtl : TextDirection.ltr;
}
