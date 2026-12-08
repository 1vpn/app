// Localized place names: catalogue country codes resolve through their ISO
// alias, city names resolve by display code, and every miss falls back to
// the API's own string. A miss falls back the same way in a locale whose
// table wraps the code in direction marks.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/onevpn/catalogue/free_floor.dart';
import 'package:onexray/onevpn/catalogue/location.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations_ar.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations_de.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations_en.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations_ja.dart';
import 'package:onexray/onevpn/l10n/generated/onevpn_localizations_ur.dart';
import 'package:onexray/onevpn/location/flag.dart';
import 'package:onexray/onevpn/location/place_names.dart';
import 'package:onexray/onevpn/model/user_data.dart';

/// The case codes of the `onevpnCityName` select in [path].
List<String> _cityCases(String path) {
  final arb = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  final message = arb['onevpnCityName'] as String;
  return [
    for (final match in RegExp(
      r'(?:, select, |\} )([a-z]+) \{',
    ).allMatches(message))
      if (match.group(1) != 'other') match.group(1)!,
  ];
}

String _city(OneVpnLocalizations l, OneVpnLocation location) =>
    OneVpnPlaceNames.city(
      l,
      displayCode: location.displayCode,
      countryCode: location.countryCode,
      city: location.city,
    );

OneVpnLocation _location({
  required String code,
  required String city,
  required String country,
  required String countryCode,
}) => OneVpnLocation(
  code: code,
  city: city,
  country: country,
  countryCode: countryCode,
  servers: const [],
);

void main() {
  final en = OneVpnLocalizationsEn();
  final ja = OneVpnLocalizationsJa();
  final de = OneVpnLocalizationsDe();
  final ar = OneVpnLocalizationsAr();
  final ur = OneVpnLocalizationsUr();

  group('the country name', () {
    test('maps the catalogue aliases to their ISO code', () {
      expect(OneVpnPlaceNames.isoCode('uk'), 'GB');
      expect(OneVpnPlaceNames.isoCode('use'), 'US');
      expect(OneVpnPlaceNames.isoCode('USS'), 'US');
      expect(OneVpnPlaceNames.isoCode('usw'), 'US');
      expect(OneVpnPlaceNames.isoCode('ch'), 'CH');
      // Anti-vacuity: an alias reads the aliased name, not the raw code.
      expect(
        OneVpnPlaceNames.country(de, countryCode: 'uk', country: 'UK'),
        'Vereinigtes Königreich',
      );
      expect(
        OneVpnPlaceNames.country(ja, countryCode: 'use', country: 'US East'),
        'アメリカ合衆国',
      );
    });

    test('a known code takes the locale name in two locales', () {
      expect(
        OneVpnPlaceNames.country(ja, countryCode: 'ch', country: 'Switzerland'),
        'スイス',
      );
      expect(
        OneVpnPlaceNames.country(de, countryCode: 'ch', country: 'Switzerland'),
        'Schweiz',
      );
    });

    test('an unknown code falls back to the API name in four locales', () {
      for (final l in [ja, de, ar, ur]) {
        expect(
          OneVpnPlaceNames.country(l, countryCode: 'zz', country: 'Atlantis'),
          'Atlantis',
          reason: l.localeName,
        );
      }
    });

    test('a catalogue code the table lacks reads the API name under ar and '
        'ur', () {
      for (final l in [ar, ur]) {
        // Anti-vacuity: the table wraps the bare code in direction marks.
        final raw = l.onevpnCountryRegionName('USC');
        expect(raw, isNot('USC'), reason: l.localeName);
        expect(raw, contains('USC'), reason: l.localeName);
        expect(
          OneVpnPlaceNames.country(
            l,
            countryCode: 'usc',
            country: 'United States',
          ),
          'United States',
          reason: l.localeName,
        );
      }
    });

    test('CN reads China', () {
      expect(
        OneVpnPlaceNames.country(en, countryCode: 'cn', country: 'PRC'),
        en.onevpnRegionChina,
      );
    });
  });

  group('the city name', () {
    final tokyo = _location(
      code: 'nrt',
      city: 'Tokyo',
      country: 'Japan',
      countryCode: 'jp',
    );
    final zurich = _location(
      code: 'zrh',
      city: 'Zurich',
      country: 'Switzerland',
      countryCode: 'ch',
    );

    test('a v2 city takes the seeded name in three locales', () {
      expect(_city(ja, tokyo), '東京');
      expect(_city(de, tokyo), 'Tokio');
      expect(_city(ar, tokyo), 'طوكيو');
    });

    test('a new city takes its name in three locales', () {
      expect(_city(ja, zurich), 'チューリッヒ');
      expect(_city(de, zurich), 'Zürich');
      expect(_city(ar, zurich), 'زيورخ');
    });

    test('a later city takes its name in three locales', () {
      final vienna = _location(
        code: 'vie',
        city: 'Vienna',
        country: 'Austria',
        countryCode: 'at',
      );
      expect(_city(en, vienna), 'Vienna');
      expect(_city(ja, vienna), 'ウィーン');
      expect(_city(de, vienna), 'Wien');
      expect(_city(ar, vienna), 'فيينا');
    });

    test('Copenhagen takes its name in four locales', () {
      final copenhagen = _location(
        code: 'cph',
        city: 'Copenhagen',
        country: 'Denmark',
        countryCode: 'dk',
      );
      expect(_city(en, copenhagen), 'Copenhagen');
      expect(_city(ja, copenhagen), 'コペンハーゲン');
      expect(_city(de, copenhagen), 'Kopenhagen');
      expect(_city(ar, copenhagen), 'كوبنهاغن');
    });

    test('every served city and country has a name in every locale', () {
      // City and country codes of served locations.
      const served = {
        'otp': 'ro', 'mxp': 'it', 'hkg': 'hk', 'dxb': 'ae', 'ala': 'kz', //
        'hel': 'fi', 'ist': 'tr', 'lux': 'lu', 'gyd': 'az', 'tas': 'uz', //
        'led': 'ru', 'tll': 'ee', 'bru': 'be', 'zrh': 'ch', 'ath': 'gr', //
        'sof': 'bg', 'vie': 'at', 'nbo': 'ke', 'dub': 'ie', 'yul': 'ca', //
        'tpe': 'tw', 'mnl': 'ph', 'jhb': 'my', 'zag': 'hr', 'bog': 'co', //
        'qli': 'cy', 'cph': 'dk', 'bud': 'hu', 'rek': 'is', 'rmo': 'md', //
        'vno': 'lt', 'osl': 'no', 'mow': 'ru', 'beg': 'rs', 'rix': 'lv', //
        'skp': 'mk', 'lju': 'si', 'bts': 'sk', 'prg': 'cz', 'lim': 'pe', //
        'dar': 'tz',
      };
      const miss = 'API name';
      for (final locale in OneVpnLocalizations.supportedLocales) {
        final l = lookupOneVpnLocalizations(locale);
        for (final MapEntry(key: city, value: country) in served.entries) {
          expect(
            l.onevpnCityName(city, miss),
            isNot(contains(miss)),
            reason: '${l.localeName} $city',
          );
          expect(
            OneVpnPlaceNames.country(l, countryCode: country, country: miss),
            isNot(miss),
            reason: '${l.localeName} $country',
          );
        }
      }
    });

    test('every incoming city code reads its name in every locale in any '
        'letter case', () {
      const codes = [
        'zag', 'bog', 'qli', 'cph', 'bud', 'rek', 'rmo', 'vno', 'osl', //
        'mow', 'beg', 'rix', 'skp', 'lju', 'bts', 'prg', 'lim', 'dar',
      ];
      const miss = 'API name';
      for (final locale in OneVpnLocalizations.supportedLocales) {
        final l = lookupOneVpnLocalizations(locale);
        for (final lower in codes) {
          final name = OneVpnPlaceNames.city(
            l,
            displayCode: lower,
            countryCode: 'zz',
            city: miss,
          );
          expect(name, isNot(contains(miss)), reason: '${l.localeName} $lower');
          for (final code in [
            lower.toUpperCase(),
            lower[0].toUpperCase() + lower.substring(1),
          ]) {
            expect(
              OneVpnPlaceNames.city(
                l,
                displayCode: code,
                countryCode: 'zz',
                city: miss,
              ),
              name,
              reason: '${l.localeName} $code',
            );
          }
        }
      }
    });

    test('Moscow and Reykjavik read one name under the city code and the '
        'airport code', () {
      const miss = 'API name';
      for (final locale in OneVpnLocalizations.supportedLocales) {
        final l = lookupOneVpnLocalizations(locale);
        for (final (cityCode, airportCode) in [
          ('mow', 'svo'),
          ('rek', 'kef'),
        ]) {
          final name = l.onevpnCityName(airportCode, miss);
          expect(
            name,
            isNot(contains(miss)),
            reason: '${l.localeName} $airportCode',
          );
          expect(
            l.onevpnCityName(cityCode, miss),
            name,
            reason: '${l.localeName} $cityCode',
          );
        }
      }
    });

    test('Buenos Aires, Jakarta and Kyiv read one name under the city code '
        'and the airport code', () {
      const miss = 'API name';
      for (final locale in OneVpnLocalizations.supportedLocales) {
        final l = lookupOneVpnLocalizations(locale);
        for (final (cityCode, airportCode) in [
          ('bue', 'eze'),
          ('jkt', 'cgk'),
          ('iev', 'kbp'),
        ]) {
          final name = l.onevpnCityName(airportCode, miss);
          expect(
            name,
            isNot(contains(miss)),
            reason: '${l.localeName} $airportCode',
          );
          expect(
            l.onevpnCityName(cityCode, miss),
            name,
            reason: '${l.localeName} $cityCode',
          );
        }
      }
    });

    test('a city code in any letter case reads the same name', () {
      for (final l in [ja, de, ar]) {
        for (final (lower, others) in [
          ('vie', ['VIE', 'Vie']),
          ('gyd', ['GYD', 'Gyd']),
          ('yul', ['YUL', 'Yul']),
        ]) {
          final expected = OneVpnPlaceNames.city(
            l,
            displayCode: lower,
            countryCode: 'zz',
            city: 'API name',
          );
          expect(expected, isNot('API name'), reason: '${l.localeName} $lower');
          for (final code in others) {
            expect(
              OneVpnPlaceNames.city(
                l,
                displayCode: code,
                countryCode: 'zz',
                city: 'API name',
              ),
              expected,
              reason: '${l.localeName} $code',
            );
          }
        }
      }
      // A served location as the API sends it, codes in upper case.
      final vienna = OneVpnLocation.fromApi(
        const OneVpnApiLocation(
          city: 'Vienna',
          cityCode: 'VIE',
          country: 'Austria',
          countryCode: 'AT',
        ),
        freeTier: false,
      );
      expect(_city(ja, vienna), 'ウィーン');
      expect(_city(de, vienna), 'Wien');
    });

    test('an upper-case country code with no city code reads the country '
        'name', () {
      final hongKong = OneVpnLocation.fromApi(
        const OneVpnApiLocation(country: 'Hong Kong', countryCode: 'HK'),
        freeTier: false,
      );
      expect(hongKong.displayCode, 'HK');
      expect(_city(de, hongKong), 'Hongkong');
      expect(_city(ja, hongKong), ja.onevpnCountryRegionName('HK'));
      expect(_city(ja, hongKong), isNot('Hong Kong'));
    });

    test('an unseeded city falls back to the API name', () {
      final unseen = _location(
        code: 'xyz',
        city: 'Atlantis City',
        country: 'Atlantis',
        countryCode: 'zz',
      );
      expect(_city(ja, unseen), 'Atlantis City');
      expect(_city(de, unseen), 'Atlantis City');
      // The Arabic fallback isolates the Latin name.
      expect(_city(ar, unseen), contains('Atlantis City'));
    });

    test('a city with no city code keeps the API name', () {
      // Osaka under jp: displayCode is null and the country is never shown.
      final osaka = _location(
        code: 'jp',
        city: 'Osaka',
        country: 'Japan',
        countryCode: 'jp',
      );
      expect(osaka.displayCode, isNull);
      expect(_city(ja, osaka), 'Osaka');
    });

    test('a country-named location takes the country name', () {
      final hongKong = _location(
        code: 'hk',
        city: 'Hong Kong',
        country: 'Hong Kong',
        countryCode: 'hk',
      );
      expect(hongKong.displayCode, 'hk');
      expect(_city(de, hongKong), 'Hongkong');
    });

    test('a country-named location the table lacks reads the API name '
        'under ar and ur', () {
      final usc = _location(
        code: 'usc',
        city: 'United States',
        country: 'United States',
        countryCode: 'usc',
      );
      expect(usc.displayCode, 'usc');
      for (final l in [ar, ur]) {
        expect(_city(l, usc), 'United States', reason: l.localeName);
      }
    });

    test('a disambiguated code falls back to the API name', () {
      final second = _location(
        code: 'jp-2',
        city: 'Sapporo',
        country: 'Japan',
        countryCode: 'jp',
      );
      expect(_city(ja, second), 'Sapporo');
    });

    test('every compiled free entry draws a flag and reads its city and '
        'country in every locale', () {
      const miss = 'API name';
      expect(kOneVpnFreeCatalogue, isNotEmpty);
      for (final api in kOneVpnFreeCatalogue) {
        final location = OneVpnLocation.fromApi(api, freeTier: true);
        expect(OneVpnFlag.has(api.countryCode), isTrue, reason: api.city);
        // The English tables read the entry's own names, so a wrong code
        // fails here.
        expect(_city(en, location), api.city, reason: api.cityCode);
        expect(
          OneVpnPlaceNames.country(
            en,
            countryCode: api.countryCode,
            country: miss,
          ),
          api.country,
          reason: api.countryCode,
        );
        for (final locale in OneVpnLocalizations.supportedLocales) {
          final l = lookupOneVpnLocalizations(locale);
          expect(
            OneVpnPlaceNames.city(
              l,
              displayCode: location.displayCode,
              countryCode: api.countryCode,
              city: miss,
            ),
            isNot(contains(miss)),
            reason: '${l.localeName} ${api.cityCode}',
          );
          expect(
            OneVpnPlaceNames.country(
              l,
              countryCode: api.countryCode,
              country: miss,
            ),
            isNot(miss),
            reason: '${l.localeName} ${api.countryCode}',
          );
        }
      }
    });

    test('every locale carries the same city cases as the template', () {
      final template = _cityCases('lib/onevpn/l10n/onevpn_en.arb');
      // 32 v2 cities and 64 later cities.
      expect(template, hasLength(96));
      expect(template.toSet(), hasLength(96));
      final files = Directory('lib/onevpn/l10n')
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.arb'))
          .toList();
      expect(files.length, greaterThanOrEqualTo(19));
      for (final file in files) {
        expect(_cityCases(file.path), template, reason: file.path);
      }
    });
  });
}
