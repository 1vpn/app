// The free nodes value: its parse, and the free catalogue it feeds. Fixtures
// use reserved names and the RFC 5737 and RFC 3849 documentation literals.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/onevpn/catalogue/catalogue.dart';
import 'package:onexray/onevpn/catalogue/free_floor.dart';
import 'package:onexray/onevpn/catalogue/free_nodes.dart';
import 'package:onexray/onevpn/model/user_data.dart';

import '../support/free_nodes_fixture.dart';

/// A deep copy of the fixture's JSON that a test may edit.
Map<String, dynamic> _json() =>
    jsonDecode(jsonEncode(kTestFreeNodesJson)) as Map<String, dynamic>;

/// The location at [index] in [json].
Map<String, dynamic> _location(Map<String, dynamic> json, int index) =>
    (json['locations'] as List)[index] as Map<String, dynamic>;

/// The server at [server] of the location at [location] in [json].
Map<String, dynamic> _server(
  Map<String, dynamic> json,
  int location,
  int server,
) =>
    (_location(json, location)['servers'] as List)[server]
        as Map<String, dynamic>;

/// Parses [json] in the define's form.
OneVpnFreeNodes _parse(Map<String, dynamic> json) =>
    OneVpnFreeNodes.parse(testFreeNodesValue(json));

/// Expects [nodes] refused with exactly [findings], and no finding to carry
/// an address or a server name.
void _expectRefused(OneVpnFreeNodes nodes, List<String> findings) {
  expect(nodes.locations, isEmpty);
  expect(nodes.findings, findings);
  for (final finding in nodes.findings) {
    for (final fragment in const [
      '192.0.2.',
      '198.51.100.',
      '203.0.113.',
      '2001:db8',
      'example',
    ]) {
      expect(finding, isNot(contains(fragment)), reason: finding);
    }
  }
}

void main() {
  group('parse', () {
    test('an empty value yields no location and no finding', () {
      for (final raw in const ['', ' ', '\n\t ']) {
        final nodes = OneVpnFreeNodes.parse(raw);
        expect(nodes.locations, isEmpty, reason: raw);
        expect(nodes.findings, isEmpty, reason: raw);
      }
    });

    test('the fixture value reads back as the fixture locations', () {
      final nodes = OneVpnFreeNodes.parse(' ${testFreeNodesValue()}\n');

      expect(nodes.findings, isEmpty);
      expect(
        [for (final location in nodes.locations) location.toJson()],
        [for (final location in kTestFreeLocations) location.toJson()],
      );
      for (final location in nodes.locations) {
        expect(location.isPremium, isFalse);
        for (final server in location.servers!) {
          expect(server.host, isEmpty);
        }
      }
    });

    test('a pretty-printed file reads the same as a compact one', () {
      final pretty = base64.encode(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert(kTestFreeNodesJson),
        ),
      );

      expect(
        [
          for (final location in OneVpnFreeNodes.parse(pretty).locations)
            location.toJson(),
        ],
        [for (final location in kTestFreeLocations) location.toJson()],
      );
    });

    test('a value that is not base64 of a JSON object is refused whole', () {
      for (final raw in [
        'not base64!',
        base64.encode([0xff, 0xfe, 0x00]),
        base64.encode(utf8.encode('{"locations": [')),
      ]) {
        _expectRefused(OneVpnFreeNodes.parse(raw), const [
          'value is not base64 of a UTF-8 JSON document',
        ]);
      }
      _expectRefused(
        OneVpnFreeNodes.parse(base64.encode(utf8.encode('[]'))),
        const ['value is not a JSON object'],
      );
    });

    test('a value with no locations or another top-level key is refused', () {
      _expectRefused(_parse({'locations': <Object>[]}), const [
        'value has no locations',
      ]);
      _expectRefused(_parse({}), const ['value has no locations']);
      _expectRefused(_parse(_json()..['note'] = 'made up'), const [
        'value has a key other than locations',
      ]);
    });

    test('a location missing a field or with an unknown key is refused by '
        'its position', () {
      final json = _json();
      _location(json, 1).remove('city');
      _location(json, 1)['countryCode'] = '';
      _location(json, 2)['flag'] = 'made up';

      _expectRefused(_parse(json), const [
        'location 2 has no city',
        'location 2 has no countryCode',
        'location 3 has an unknown key',
      ]);
    });

    test('a location with no servers is refused', () {
      final json = _json();
      _location(json, 0)['servers'] = <Object>[];
      _location(json, 2).remove('servers');

      _expectRefused(_parse(json), const [
        'location 1 has no servers',
        'location 3 has no servers',
      ]);
    });

    test('a repeated city code is refused', () {
      final json = _json();
      _location(json, 2)['cityCode'] = 'ams';

      _expectRefused(_parse(json), const [
        'location 3 repeats the city code of location 1',
      ]);
    });

    test('a server is refused by its city code and position', () {
      final json = _json();
      _server(json, 0, 0)['ip'] = '2001:db8::1';
      _server(json, 0, 1)['ip6'] = '192.0.2.99';
      _server(json, 1, 0).remove('realityServerName');
      _server(json, 1, 1)['realityServerName'] = '192.0.2.98';
      _server(json, 2, 0)['host'] = 'www.example.net';
      _server(json, 2, 1).remove('ip');

      _expectRefused(_parse(json), const [
        'ams server 1 has no IPv4 ip',
        'ams server 2 has an ip6 that is not IPv6',
        'sgp server 1 has no realityServerName host name',
        'sgp server 2 has no realityServerName host name',
        'lax server 1 has an unknown key',
        'lax server 2 has no IPv4 ip',
      ]);
    });

    test('a repeated address is refused, in any spelling', () {
      final json = _json();
      _server(json, 2, 1)['ip'] = '192.0.2.11';
      _server(json, 1, 0)['ip6'] = '2001:0db8:000a::0012';

      _expectRefused(_parse(json), const [
        'sgp server 1 repeats an address of ams server 2',
        'lax server 2 repeats an address of ams server 1',
      ]);
    });

    test('a city code that could spell an address labels by position', () {
      final json = _json();
      _location(json, 0)['cityCode'] = '192.0.2.1';
      _server(json, 0, 0).remove('ip');

      _expectRefused(_parse(json), const [
        'location 1 server 1 has no IPv4 ip',
      ]);
    });

    test('a city code of digits alone labels by position', () {
      final json = _json();
      _location(json, 0)['cityCode'] = '3221225985';
      _server(json, 0, 0).remove('ip');

      final nodes = _parse(json);
      _expectRefused(nodes, const ['location 1 server 1 has no IPv4 ip']);
      expect(nodes.findings.join('\n'), isNot(contains('3221225985')));
    });

    test('an IPv4 ip with a leading zero is refused', () {
      final json = _json();
      _server(json, 0, 0)['ip'] = '192.0.2.011';

      _expectRefused(_parse(json), const ['ams server 1 has no IPv4 ip']);
    });

    test('an ip6 with a zone is refused', () {
      final json = _json();
      _server(json, 0, 1)['ip6'] = '2001:db8:a::12%1';

      _expectRefused(_parse(json), const [
        'ams server 2 has an ip6 that is not IPv6',
      ]);
    });

    test('an IPv4-mapped ip6 is refused in either spelling', () {
      for (final ip6 in const ['::ffff:192.0.2.13', '::ffff:c000:20d']) {
        final json = _json();
        _server(json, 0, 1)['ip6'] = ip6;

        _expectRefused(_parse(json), const [
          'ams server 2 has an ip6 that is not IPv6',
        ]);
      }
    });

    test('an ip6 with a dotted tail is refused', () {
      for (final ip6 in const ['::192.0.2.13', '2001:db8:a::192.0.2.013']) {
        final json = _json();
        _server(json, 0, 1)['ip6'] = ip6;

        _expectRefused(_parse(json), const [
          'ams server 2 has an ip6 that is not IPv6',
        ]);
      }
    });

    test('an ip6 with a group of five digits is refused', () {
      final json = _json();
      _server(json, 0, 1)['ip6'] = '2001:db8:a::00012';

      _expectRefused(_parse(json), const [
        'ams server 2 has an ip6 that is not IPv6',
      ]);
    });

    test('an address followed by a NUL character is refused', () {
      for (final (server, key, value, finding) in const [
        (
          1,
          'ip6',
          '2001:db8:a::12\u0000',
          'ams server 2 has an ip6 that is not IPv6',
        ),
        (
          1,
          'ip6',
          '2001:db8:a::12\u0000:1',
          'ams server 2 has an ip6 that is not IPv6',
        ),
        (0, 'ip', '192.0.2.11\u0000', 'ams server 1 has no IPv4 ip'),
      ]) {
        final json = _json();
        _server(json, 0, server)[key] = value;
        // The JSON carries the NUL as an escape, so the parsed value holds it.
        final text = utf8.decode(base64.decode(testFreeNodesValue(json)));
        expect(text, contains(r'\u0000'), reason: key);

        _expectRefused(_parse(json), [finding]);
      }
    });

    test('an ip6 in capitals, in full or compressed is accepted, and two '
        'spellings of one address repeat', () {
      for (final ip6 in const [
        '2001:DB8:A::12',
        '2001:0db8:000a:0000:0000:0000:0000:0012',
        '2001:db8:a::12',
      ]) {
        final json = _json();
        _server(json, 0, 1)['ip6'] = ip6;

        final nodes = _parse(json);
        expect(nodes.findings, isEmpty, reason: ip6);
        expect(nodes.locations.first.servers![1].ip6, ip6);
      }
      final json = _json();
      _server(json, 0, 1)['ip6'] = '2001:DB8:A::12';
      _server(json, 1, 0)['ip6'] = '2001:0db8:000a:0000:0000:0000:0000:0012';

      _expectRefused(_parse(json), const [
        'sgp server 1 repeats an address of ams server 2',
      ]);
    });

    test('a name with space around it or of space alone is refused', () {
      for (final key in const ['city', 'cityCode', 'country', 'countryCode']) {
        for (final (value, finding) in [
          (' made up', 'location 2 has space around its $key'),
          ('made up\t', 'location 2 has space around its $key'),
          ('  ', 'location 2 has no $key'),
        ]) {
          final json = _json();
          _location(json, 1)[key] = value;

          _expectRefused(_parse(json), [finding]);
        }
      }
      for (final value in const [' www.example.com', 'www.example.com ', ' ']) {
        final json = _json();
        _server(json, 1, 0)['realityServerName'] = value;

        _expectRefused(_parse(json), const [
          'sgp server 1 has no realityServerName host name',
        ]);
      }
    });

    test('two city codes that differ only in letter case repeat', () {
      final json = _json();
      _location(json, 2)['cityCode'] = 'AMS';

      _expectRefused(_parse(json), const [
        'location 3 repeats the city code of location 1',
      ]);
    });

    test('a location or a server that is not an object is refused', () {
      final json = _json();
      (json['locations'] as List).add('made up');
      (_location(json, 0)['servers'] as List).add(7);

      _expectRefused(_parse(json), const [
        'ams server 3 is not a JSON object',
        'location 4 is not a JSON object',
      ]);
    });
  });

  group('the free catalogue', () {
    test('the fixture locations come first, then the compiled teasers', () {
      expect(kOneVpnFreeCatalogue.take(3), kTestFreeLocations);
      expect(kOneVpnFreeCatalogue.skip(3).every((l) => l.isPremium), isTrue);
    });

    test('with no value, no free entry is connectable and the 69 teasers '
        'remain', () {
      // The build passes no define to the suite, so the build's own free
      // locations are empty. Clearing the fixture shows them. It comes back
      // before the next test.
      debugOneVpnFreeLocations = null;
      try {
        expect(kOneVpnFreeNodes.locations, isEmpty);
        expect(kOneVpnFreeNodes.findings, isEmpty);
        expect(kOneVpnFreeCatalogue, hasLength(69));
        expect(kOneVpnFreeCatalogue.where((l) => l.isConnectable), isEmpty);
        expect(kOneVpnFreeCatalogue.every((l) => l.isPremium), isTrue);
        final catalogue = OneVpnCatalogue.forSession(null);
        expect(catalogue.connectable, isEmpty);
        expect(catalogue.teasers, hasLength(69));
        expect(oneVpnFreeFloor(null).locations, same(kOneVpnFreeCatalogue));
      } finally {
        debugOneVpnFreeLocations = kTestFreeLocations;
      }
    });

    test('a free city on a teaser code hides that teaser', () {
      const frankfurt = OneVpnApiLocation(
        city: 'Frankfurt',
        cityCode: 'fra',
        country: 'Germany',
        countryCode: 'de',
        servers: [
          OneVpnApiServer(
            host: '',
            realityServerName: 'www.example.com',
            ip: '192.0.2.40',
          ),
        ],
      );
      debugOneVpnFreeLocations = [...kTestFreeLocations, frankfurt];
      try {
        final catalogue = OneVpnCatalogue.forSession(null);
        expect(catalogue.connectable, [...kTestFreeLocations, frankfurt]);
        expect(catalogue.teasers, hasLength(68));
        expect(
          catalogue.teasers.map((l) => l.cityCode),
          isNot(contains('fra')),
        );
      } finally {
        debugOneVpnFreeLocations = kTestFreeLocations;
      }
    });
  });
}
