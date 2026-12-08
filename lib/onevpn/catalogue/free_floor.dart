// The free tier's catalogue: the build's free locations, then the 69 compiled
// teasers.
//
// The 69 teasers have no servers. They route to the paywall, so the free branch
// never filters them out. That decision lives in [OneVpnCatalogue]. The
// teasers run in English country-name order, with South Korea under K. A test
// pins the list order.
//
// The free locations arrive at build time through the `ONEVPN_FREE_NODES`
// define, in the format [OneVpnFreeNodes.parse] reads. The free REALITY
// triple arrives by `--dart-define` too. A free city that shares a code with
// a teaser hides that teaser wherever the teasers are read:
// [OneVpnCatalogue.teasers] and the location picker both drop it.

import 'package:flutter/foundation.dart';
import 'package:onexray/onevpn/account/session.dart';
import 'package:onexray/onevpn/catalogue/free_nodes.dart';
import 'package:onexray/onevpn/model/user_data.dart';

/// The free tier a session dials: its locations, teasers included, and the
/// REALITY triple its nodes take.
typedef OneVpnFreeFloor = ({
  List<OneVpnApiLocation> locations,
  OneVpnCredentials credentials,
});

/// The free tier for [session].
///
/// A signed-in session without a premium entitlement takes the free tier its
/// user data carries when that tier is complete. Its connectable locations
/// replace the build's free locations, and the compiled teasers follow them.
/// Its triple replaces [kOneVpnFreeCredentials].
///
/// The user data's tier is complete with a complete triple and at least one
/// connectable location that is not a teaser. Each such location carries a
/// city code, and each of its servers an IP literal. Any other session,
/// signed out included, takes [kOneVpnFreeCatalogue] and
/// [kOneVpnFreeCredentials]. Sign-out returns the provisioned floor rows to
/// the build's set.
OneVpnFreeFloor oneVpnFreeFloor(OneVpnSession? session) {
  final OneVpnFreeFloor compiled = (
    locations: kOneVpnFreeCatalogue,
    credentials: kOneVpnFreeCredentials,
  );
  if (session == null ||
      session.isPremiumEntitled ||
      !session.credentials.isComplete) {
    return compiled;
  }
  final served = [
    for (final location in session.locations)
      if (location.isConnectable && !location.isPremium) location,
  ];
  final complete =
      served.isNotEmpty &&
      served.every(
        (location) =>
            (location.cityCode?.isNotEmpty ?? false) &&
            location.servers!.every(
              (server) => server.ip != null || server.ip6 != null,
            ),
      );
  if (!complete) return compiled;
  return (
    locations: List<OneVpnApiLocation>.unmodifiable([
      ...served,
      for (final location in kOneVpnFreeCatalogue)
        if (!location.isConnectable) location,
    ]),
    credentials: session.credentials,
  );
}

/// The build-time free-tier REALITY triple.
///
/// Empty by default. The values arrive at build time via `--dart-define`
/// (`ONEVPN_UUID`, `ONEVPN_PBK`, `ONEVPN_SID`), so git history holds no
/// credential. An unconfigured triple reports `isComplete` false. The
/// provisioner then skips the floor's nodes and records the reason instead of
/// building a dead config.
const kOneVpnFreeCredentials = OneVpnCredentials(
  uuid: String.fromEnvironment('ONEVPN_UUID'),
  publicKey: String.fromEnvironment('ONEVPN_PBK'),
  shortId: String.fromEnvironment('ONEVPN_SID'),
);

/// The build-time free nodes, parsed once per isolate.
///
/// Empty by default, like the triple. The value arrives at build time via
/// `--dart-define` (`ONEVPN_FREE_NODES`). A value the parse refuses yields no
/// free location, and the provision log names its findings.
final kOneVpnFreeNodes = OneVpnFreeNodes.parse(
  const String.fromEnvironment('ONEVPN_FREE_NODES'),
);

/// The free tier's locations: the build's free locations in value order, then
/// the compiled teasers in the pinned order.
///
/// Without a value, or with a refused one, it holds the teasers alone.
List<OneVpnApiLocation> get kOneVpnFreeCatalogue =>
    _freeCatalogueOverride ?? _freeCatalogueBuilt;

final List<OneVpnApiLocation> _freeCatalogueBuilt = _withTeasers(
  kOneVpnFreeNodes.locations,
);

List<OneVpnApiLocation>? _freeCatalogueOverride;

/// Replaces the build's free locations in [kOneVpnFreeCatalogue] with
/// [locations] in a test. The compiled teasers still follow them. Null
/// restores the build's catalogue.
@visibleForTesting
set debugOneVpnFreeLocations(List<OneVpnApiLocation>? locations) =>
    _freeCatalogueOverride = locations == null ? null : _withTeasers(locations);

List<OneVpnApiLocation> _withTeasers(List<OneVpnApiLocation> free) =>
    List<OneVpnApiLocation>.unmodifiable(<OneVpnApiLocation>[
      ...free,
      ..._compiledIn,
    ]);

/// The free tier's teasers as compiled in, in the pinned order.
const _compiledIn = <OneVpnApiLocation>[
  OneVpnApiLocation(
    city: 'Buenos Aires',
    cityCode: 'eze',
    country: 'Argentina',
    countryCode: 'ar',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Melbourne',
    cityCode: 'mel',
    country: 'Australia',
    countryCode: 'au',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Sydney',
    cityCode: 'syd',
    country: 'Australia',
    countryCode: 'au',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Vienna',
    cityCode: 'vie',
    country: 'Austria',
    countryCode: 'at',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Baku',
    cityCode: 'gyd',
    country: 'Azerbaijan',
    countryCode: 'az',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Brussels',
    cityCode: 'bru',
    country: 'Belgium',
    countryCode: 'be',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Sao Paulo',
    cityCode: 'sao',
    country: 'Brazil',
    countryCode: 'br',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Sofia',
    cityCode: 'sof',
    country: 'Bulgaria',
    countryCode: 'bg',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Toronto',
    cityCode: 'yto',
    country: 'Canada',
    countryCode: 'ca',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Montreal',
    cityCode: 'yul',
    country: 'Canada',
    countryCode: 'ca',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Santiago',
    cityCode: 'scl',
    country: 'Chile',
    countryCode: 'cl',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Bogota',
    cityCode: 'bog',
    country: 'Colombia',
    countryCode: 'co',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Zagreb',
    cityCode: 'zag',
    country: 'Croatia',
    countryCode: 'hr',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Limassol',
    cityCode: 'qli',
    country: 'Cyprus',
    countryCode: 'cy',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Prague',
    cityCode: 'prg',
    country: 'Czechia',
    countryCode: 'cz',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Copenhagen',
    cityCode: 'cph',
    country: 'Denmark',
    countryCode: 'dk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Tallinn',
    cityCode: 'tll',
    country: 'Estonia',
    countryCode: 'ee',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Helsinki',
    cityCode: 'hel',
    country: 'Finland',
    countryCode: 'fi',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Paris',
    cityCode: 'cdg',
    country: 'France',
    countryCode: 'fr',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Frankfurt',
    cityCode: 'fra',
    country: 'Germany',
    countryCode: 'de',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Hong Kong',
    cityCode: 'hkg',
    country: 'Hong Kong',
    countryCode: 'hk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Budapest',
    cityCode: 'bud',
    country: 'Hungary',
    countryCode: 'hu',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Reykjavik',
    cityCode: 'rek',
    country: 'Iceland',
    countryCode: 'is',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Delhi',
    cityCode: 'del',
    country: 'India',
    countryCode: 'in',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Mumbai',
    cityCode: 'bom',
    country: 'India',
    countryCode: 'in',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Jakarta',
    cityCode: 'cgk',
    country: 'Indonesia',
    countryCode: 'id',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Dublin',
    cityCode: 'dub',
    country: 'Ireland',
    countryCode: 'ie',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Tel Aviv',
    cityCode: 'tlv',
    country: 'Israel',
    countryCode: 'il',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Milan',
    cityCode: 'mxp',
    country: 'Italy',
    countryCode: 'it',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Osaka',
    cityCode: 'itm',
    country: 'Japan',
    countryCode: 'jp',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Tokyo',
    cityCode: 'nrt',
    country: 'Japan',
    countryCode: 'jp',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Almaty',
    cityCode: 'ala',
    country: 'Kazakhstan',
    countryCode: 'kz',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Nairobi',
    cityCode: 'nbo',
    country: 'Kenya',
    countryCode: 'ke',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Seoul',
    cityCode: 'icn',
    country: 'South Korea',
    countryCode: 'kr',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Riga',
    cityCode: 'rix',
    country: 'Latvia',
    countryCode: 'lv',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Vilnius',
    cityCode: 'vno',
    country: 'Lithuania',
    countryCode: 'lt',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Luxembourg',
    cityCode: 'lux',
    country: 'Luxembourg',
    countryCode: 'lu',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Kuala Lumpur',
    cityCode: 'kul',
    country: 'Malaysia',
    countryCode: 'my',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Mexico City',
    cityCode: 'mex',
    country: 'Mexico',
    countryCode: 'mx',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Chisinau',
    cityCode: 'rmo',
    country: 'Moldova',
    countryCode: 'md',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Lagos',
    cityCode: 'los',
    country: 'Nigeria',
    countryCode: 'ng',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Skopje',
    cityCode: 'skp',
    country: 'North Macedonia',
    countryCode: 'mk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Oslo',
    cityCode: 'osl',
    country: 'Norway',
    countryCode: 'no',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Lima',
    cityCode: 'lim',
    country: 'Peru',
    countryCode: 'pe',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Warsaw',
    cityCode: 'waw',
    country: 'Poland',
    countryCode: 'pl',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Bucharest',
    cityCode: 'otp',
    country: 'Romania',
    countryCode: 'ro',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Moscow',
    cityCode: 'mow',
    country: 'Russia',
    countryCode: 'ru',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Belgrade',
    cityCode: 'beg',
    country: 'Serbia',
    countryCode: 'rs',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Bratislava',
    cityCode: 'bts',
    country: 'Slovakia',
    countryCode: 'sk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Ljubljana',
    cityCode: 'lju',
    country: 'Slovenia',
    countryCode: 'si',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Johannesburg',
    cityCode: 'jnb',
    country: 'South Africa',
    countryCode: 'za',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Madrid',
    cityCode: 'mad',
    country: 'Spain',
    countryCode: 'es',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Stockholm',
    cityCode: 'sto',
    country: 'Sweden',
    countryCode: 'se',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Zurich',
    cityCode: 'zrh',
    country: 'Switzerland',
    countryCode: 'ch',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Dar es Salaam',
    cityCode: 'dar',
    country: 'Tanzania',
    countryCode: 'tz',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Bangkok',
    cityCode: 'bkk',
    country: 'Thailand',
    countryCode: 'th',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Istanbul',
    cityCode: 'ist',
    country: 'Turkey',
    countryCode: 'tr',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Kyiv',
    cityCode: 'kbp',
    country: 'Ukraine',
    countryCode: 'ua',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Dubai',
    cityCode: 'dxb',
    country: 'United Arab Emirates',
    countryCode: 'ae',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'London',
    cityCode: 'lhr',
    country: 'United Kingdom',
    countryCode: 'uk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Manchester',
    cityCode: 'man',
    country: 'United Kingdom',
    countryCode: 'uk',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Chicago',
    cityCode: 'ord',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Dallas',
    cityCode: 'dfw',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Seattle',
    cityCode: 'sea',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'San Francisco',
    cityCode: 'sjc',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Miami',
    cityCode: 'mia',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Honolulu',
    cityCode: 'hnl',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'New York',
    cityCode: 'ewr',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
  OneVpnApiLocation(
    city: 'Atlanta',
    cityCode: 'atl',
    country: 'United States',
    countryCode: 'us',
    isPremium: true,
  ),
];
