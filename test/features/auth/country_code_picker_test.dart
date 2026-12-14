import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/features/auth/presentation/widgets/country_code_picker.dart';

const _sa = PhoneCountry(code: 'SA', dialCode: '+966', name: 'المملكة العربية السعودية');
const _us = PhoneCountry(code: 'US', dialCode: '+1', name: 'United States');
const _ae = PhoneCountry(code: 'AE', dialCode: '+971', name: 'الإمارات العربية المتحدة');

void main() {
  group('countryMatches', () {
    test('finds a country by part of its name, however its letters were typed', () {
      expect(countryMatches(_sa, 'السعوديه'), isTrue);
      expect(countryMatches(_ae, 'الامارات'), isTrue);
      expect(countryMatches(_us, 'united'), isTrue);
      expect(countryMatches(_us, 'STATES'), isTrue);
      expect(countryMatches(_us, 'egypt'), isFalse);
    });

    test('finds a country by its ISO code', () {
      expect(countryMatches(_sa, 'sa'), isTrue);
      expect(countryMatches(_us, 'US'), isTrue);
    });

    test('finds a country by the start of its dial code, in either kind of digits', () {
      expect(countryMatches(_sa, '+966'), isTrue);
      expect(countryMatches(_sa, '96'), isTrue);
      expect(countryMatches(_sa, '٩٦٦'), isTrue);
      expect(countryMatches(_us, '+1'), isTrue);
      expect(countryMatches(_us, '66'), isFalse);
    });

    test('an empty search keeps everything', () {
      expect(countryMatches(_sa, '  '), isTrue);
    });
  });

  test('a flag is the two regional letters of the code', () {
    expect(CountryFlag.emojiOf('eg'), '\u{1F1EA}\u{1F1EC}');
    expect(CountryFlag.emojiOf('EGY'), '');
  });

  group('PhoneCountries', () {
    const list = PhoneCountries(defaultCountry: 'EG', countries: [PhoneCountry.egypt, _sa, _us]);

    test('opens on the country used last, then the region, then the default', () {
      expect(list.initial(last: 'US', region: 'SA').code, 'US');
      expect(list.initial(last: 'FR', region: 'sa').code, 'SA');
      expect(list.initial(region: 'FR').code, 'EG');
      const noDefault = PhoneCountries(defaultCountry: 'FR', countries: [_us]);
      expect(noDefault.initial().code, 'US');
    });

    test('reads the server list and drops rows it cannot use', () {
      final parsed = PhoneCountries.parse({
        'defaultCountry': 'SA',
        'countries': [
          {'code': 'SA', 'dialCode': '+966', 'name': 'Saudi Arabia'},
          {'code': '', 'dialCode': '+0', 'name': 'Nowhere'},
          'junk',
        ],
      });
      expect(parsed.defaultCountry, 'SA');
      expect(parsed.countries.map((c) => c.code), ['SA']);
    });

    test('reads where codes go, WhatsApp from a server that does not say', () {
      expect(PhoneCountries.parse({'channel': 'sms', 'countries': <Object>[]}).channel, 'sms');
      expect(PhoneCountries.parse({'countries': <Object>[]}).channel, 'whatsapp');
      expect(PhoneCountries.fallback.channel, isNull);
    });

    test('sets the dial code apart from the number, by the longest that fits', () {
      const withAe = PhoneCountries(
        defaultCountry: 'EG',
        countries: [
          PhoneCountry.egypt,
          _sa,
          _us,
          _ae,
          PhoneCountry(code: 'XX', dialCode: '+9', name: 'X'),
        ],
      );
      expect(withAe.spaced('+201001234567'), '+20\u00A01001234567');
      expect(withAe.spaced('+966501234567'), '+966\u00A0501234567');
      expect(withAe.spaced('+971501234567'), '+971\u00A0501234567');
      expect(withAe.spaced('+12025550123'), '+1\u00A02025550123');
      expect(PhoneCountries.fallback.spaced('+966501234567'), '+966501234567');
      expect(list.spaced('+20'), '+20');
    });
  });
}
