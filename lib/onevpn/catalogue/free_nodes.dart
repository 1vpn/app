// The format of the build-time free nodes.
//
// The `ONEVPN_FREE_NODES` define is the developer file env/free-nodes.json in
// base64 on one line. The file is a JSON object with one key, `locations`, a
// non-empty list. Each location holds exactly `city`, `cityCode`, `country`
// and `countryCode`, all non-empty strings with no space around them, and
// `servers`, a non-empty list. Each server holds exactly `ip`, an IPv4 literal
// in dotted decimal with no leading zero, an optional `ip6`, an IPv6 literal
// of hex digits and colons only with no group over four digits and no
// IPv4-mapped value, and `realityServerName`, a host name.
// No address appears twice and no city code appears twice in any letter case.
// Server order sets each row's position. This file imports no Flutter
// library, so the build guard and the app read the value with the same parse.

import 'dart:convert';
import 'dart:io';

import 'package:onexray/onevpn/model/user_data.dart';

/// A parsed free nodes value: the free locations, or the reasons it was
/// refused.
class OneVpnFreeNodes {
  const OneVpnFreeNodes._({required this.locations, required this.findings});

  /// Parses [raw]. Never throws.
  ///
  /// A value that is empty after trimming yields no location and no finding.
  /// Any finding yields no location at all. The steps are base64, UTF-8, a
  /// JSON object, then the rules of the format. An unknown key is refused.
  static OneVpnFreeNodes parse(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return const OneVpnFreeNodes._(locations: [], findings: []);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(base64.decode(value)));
    } on FormatException {
      return const OneVpnFreeNodes._(
        locations: [],
        findings: ['value is not base64 of a UTF-8 JSON document'],
      );
    }
    final findings = <String>[];
    final locations = <OneVpnApiLocation>[];
    if (decoded is! Map<String, dynamic>) {
      findings.add('value is not a JSON object');
    } else {
      if (decoded.keys.any((key) => key != 'locations')) {
        findings.add('value has a key other than locations');
      }
      final list = decoded['locations'];
      if (list is! List || list.isEmpty) {
        findings.add('value has no locations');
      } else {
        _readLocations(list, locations, findings);
      }
    }
    return OneVpnFreeNodes._(
      locations: List<OneVpnApiLocation>.unmodifiable(
        findings.isEmpty ? locations : const <OneVpnApiLocation>[],
      ),
      findings: List<String>.unmodifiable(findings),
    );
  }

  /// The free locations in value order, each with `isPremium` false. Every
  /// server carries an empty host. Empty when the value is empty or
  /// [findings] names anything.
  final List<OneVpnApiLocation> locations;

  /// One line per refusal. A line names a location by its position and a
  /// server by its city code and position, never by an address or a server
  /// name.
  final List<String> findings;

  /// The label of server [server] of location [location], both counted
  /// from 1, for a finding or a guard line.
  ///
  /// It names the city code when [cityCode] starts with a lowercase letter
  /// and holds only lowercase letters, digits and hyphens, and the location's
  /// position otherwise. Such a code can spell no address and no host name.
  static String serverLabel(String? cityCode, int location, int server) {
    final where = cityCode != null && _plainCode.hasMatch(cityCode)
        ? cityCode
        : 'location $location';
    return '$where server $server';
  }
}

const _locationKeys = {'city', 'cityCode', 'country', 'countryCode', 'servers'};
const _serverKeys = {'ip', 'ip6', 'realityServerName'};

/// Reads [list] into [locations] and records each refusal in [findings].
void _readLocations(
  List<dynamic> list,
  List<OneVpnApiLocation> locations,
  List<String> findings,
) {
  // The first position of each city code and each address, for the repeat
  // rules. An address keys on its raw bytes, so two spellings of one IPv6
  // address repeat.
  final codes = <String, int>{};
  final addresses = <String, String>{};
  for (final (i, entry) in list.indexed) {
    final position = i + 1;
    final at = 'location $position';
    if (entry is! Map<String, dynamic>) {
      findings.add('$at is not a JSON object');
      continue;
    }
    if (entry.keys.any((key) => !_locationKeys.contains(key))) {
      findings.add('$at has an unknown key');
    }
    String? text(String key) {
      final value = entry[key];
      if (value is! String || value.trim().isEmpty) {
        findings.add('$at has no $key');
        return null;
      }
      if (value.trim() != value) {
        findings.add('$at has space around its $key');
        return null;
      }
      return value;
    }

    final city = text('city');
    final cityCode = text('cityCode');
    final country = text('country');
    final countryCode = text('countryCode');
    if (cityCode != null) {
      // Codes match in any letter case.
      final first = codes.putIfAbsent(cityCode.toLowerCase(), () => position);
      if (first != position) {
        findings.add('$at repeats the city code of location $first');
      }
    }
    final rawServers = entry['servers'];
    if (rawServers is! List || rawServers.isEmpty) {
      findings.add('$at has no servers');
      continue;
    }
    final servers = <OneVpnApiServer>[];
    for (final (s, server) in rawServers.indexed) {
      final label = OneVpnFreeNodes.serverLabel(cityCode, position, s + 1);
      if (server is! Map<String, dynamic>) {
        findings.add('$label is not a JSON object');
        continue;
      }
      if (server.keys.any((key) => !_serverKeys.contains(key))) {
        findings.add('$label has an unknown key');
      }
      final ip = _literal(server['ip'], InternetAddressType.IPv4);
      if (ip == null) findings.add('$label has no IPv4 ip');
      String? ip6;
      if (server.containsKey('ip6')) {
        ip6 = _literal(server['ip6'], InternetAddressType.IPv6);
        if (ip6 == null) findings.add('$label has an ip6 that is not IPv6');
      }
      final sni = server['realityServerName'];
      final hasSni = sni is String && _hostname.hasMatch(sni);
      if (!hasSni) findings.add('$label has no realityServerName host name');
      for (final address in [?ip, ?ip6]) {
        final key = InternetAddress(address).rawAddress.join('.');
        final first = addresses.putIfAbsent(key, () => label);
        if (first != label) findings.add('$label repeats an address of $first');
      }
      if (ip != null && hasSni) {
        servers.add(
          OneVpnApiServer(host: '', realityServerName: sni, ip: ip, ip6: ip6),
        );
      }
    }
    if (city == null ||
        cityCode == null ||
        country == null ||
        countryCode == null) {
      continue;
    }
    locations.add(
      OneVpnApiLocation(
        city: city,
        cityCode: cityCode,
        country: country,
        countryCode: countryCode,
        servers: List<OneVpnApiServer>.unmodifiable(servers),
      ),
    );
  }
}

/// [value] when it is a string that parses as an address of [type] in a
/// spelling the core dials as a literal.
///
/// An IPv4 literal must equal its bytes joined by dots, so a leading zero is
/// refused. An IPv6 literal holds hex digits and colons only, with no group
/// over four digits, so a zone, a dotted tail and any other character are
/// refused. An IPv4-mapped address is refused too. It is an IPv4 address in
/// the ip6 field.
String? _literal(Object? value, InternetAddressType type) {
  if (value is! String) return null;
  // Must run before the platform parse, which can stop short of the end of
  // the string and accept the address before it.
  if (type == InternetAddressType.IPv6 && !_ip6Text.hasMatch(value)) {
    return null;
  }
  final address = InternetAddress.tryParse(value);
  if (address == null || address.type != type) return null;
  final raw = address.rawAddress;
  if (type == InternetAddressType.IPv4) {
    return raw.join('.') == value ? value : null;
  }
  if (value.split(':').any((group) => group.length > 4)) return null;
  final mapped =
      raw.take(10).every((byte) => byte == 0) &&
      raw[10] == 0xff &&
      raw[11] == 0xff;
  return mapped ? null : value;
}

/// The text of an IPv6 literal: hex digits and colons, nothing else.
final _ip6Text = RegExp(r'^[0-9A-Fa-f:]+$');

/// A city code that can spell no address and no host name. It starts with a
/// letter, so no code of digits alone matches.
final _plainCode = RegExp(r'^[a-z][a-z0-9-]*$');

/// A host name of two or more labels. The last label starts with a letter, so
/// an IP literal never matches.
final _hostname = RegExp(
  r'^(?:[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?\.)+'
  r'[A-Za-z](?:[A-Za-z0-9-]*[A-Za-z0-9])?$',
);
