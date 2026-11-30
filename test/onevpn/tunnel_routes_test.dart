// Pins the Android tunnel's routes. The IPv4 list covers every IPv4 address
// except the three private ranges and multicast, with no overlap. The IPv6
// list covers every IPv6 address except unique-local, link-local and
// multicast, plus the tunnel's own unique-local prefix, with no overlap.
// The builder adds the IPv4 list in place of a default route, adds the IPv6
// list only inside its IPv6 branch, adds no default route and excludes no
// route. The tunnel's interface subnets, the DNS servers the tunnel hands
// the system and the FakeDNS pools lie inside the lists, for every stored
// policy.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/core/model/xray_json.dart';
import 'package:onexray/onevpn/net/dns_resolver.dart';
import 'package:onexray/service/advanced/platform_policy.dart';
import 'package:onexray/service/connect/settings.dart';
import 'package:onexray/service/shared/xray/fake_dns.dart';

import 'support/kotlin_source.dart';

const _routesPath =
    'android/app/src/main/kotlin/net/yuandev/onexray/onevpn/OneVpnRoutes.kt';
const _servicePath =
    'android/app/src/main/kotlin/net/yuandev/onexray/vpn/OneVpnService.kt';

/// [octets] in dotted-quad form with [length] as the prefix length.
String _cidr(List<int> octets, int length) => '${octets.join('.')}/$length';

/// The ranges the tunnel leaves out: the three private ranges of RFC 1918
/// and multicast. The private ranges are built from their octets, so the
/// source spells no private address.
final _excluded = [
  _cidr([10, 0, 0, 0], 8),
  _cidr([172, 16, 0, 0], 12),
  _cidr([192, 168, 0, 0], 16),
  '224.0.0.0/4',
];

const _addressSpace = 1 << 32;

/// [address] in dotted-quad form as an unsigned 32-bit value.
int _ipv4(String address) {
  final parts = address.split('.');
  expect(parts, hasLength(4), reason: address);
  return parts.fold(0, (value, part) {
    final octet = int.parse(part);
    expect(octet, inInclusiveRange(0, 255), reason: address);
    return value * 256 + octet;
  });
}

/// The half-open interval `[start, end)` that [cidr] covers. Fails on a
/// prefix whose address has host bits set.
(int, int) _range(String cidr) {
  final [address, length] = cidr.split('/');
  final prefix = int.parse(length);
  expect(prefix, inInclusiveRange(0, 32), reason: cidr);
  final start = _ipv4(address);
  final size = 1 << (32 - prefix);
  expect(start % size, 0, reason: '$cidr is not a network');
  return (start, start + size);
}

/// The quoted prefixes of the routed list in the fork Kotlin file.
List<String> _routedList() {
  final source = kotlinSource(_routesPath);
  final body = RegExp(
    r'val IPV4: List<String> = listOf\((.*?)\)',
    dotAll: true,
  ).firstMatch(source)?.group(1);
  expect(body, isNotNull, reason: '$_routesPath lacks the IPV4 list');
  return [
    for (final match in RegExp(r'"([^"]*)"').allMatches(body!)) match.group(1)!,
  ];
}

/// Whether the address [value] lies inside one of [routes].
bool _routedValue(List<String> routes, int value) =>
    routes.map(_range).any((r) => r.$1 <= value && value < r.$2);

/// Whether the dotted-quad [address] lies inside one of [routes].
bool _routed(List<String> routes, String address) =>
    _routedValue(routes, _ipv4(address));

/// The IPv6 ranges the tunnel leaves out: unique-local, link-local and
/// multicast.
const _excludedIpv6 = ['fc00::/7', 'fe80::/10', 'ff00::/8'];

/// The unique-local prefix the tunnel routes back in. It holds the IPv6
/// interface subnet, the tunnel's IPv6 DNS address and the app's FakeDNS
/// IPv6 pool.
const _tunnelIpv6 = 'fc00::/31';

/// The core's default FakeDNS IPv6 pool at the pinned core. A Raw
/// configuration that names FakeDNS without a pool of its own gets it.
const _coreFakeDnsIpv6Pool = '2001:2::/48';

final _ipv6Space = BigInt.one << 128;

/// [address] in any IPv6 text form as an unsigned 128-bit value.
BigInt _ipv6(String address) {
  final parsed = InternetAddress.tryParse(address);
  expect(parsed?.type, InternetAddressType.IPv6, reason: address);
  return parsed!.rawAddress.fold(
    BigInt.zero,
    (value, byte) => (value << 8) + BigInt.from(byte),
  );
}

/// The half-open interval `[start, end)` that the IPv6 [cidr] covers. Fails
/// on a prefix whose address has host bits set.
(BigInt, BigInt) _range6(String cidr) {
  final [address, length] = cidr.split('/');
  final prefix = int.parse(length);
  expect(prefix, inInclusiveRange(0, 128), reason: cidr);
  final start = _ipv6(address);
  final size = BigInt.one << (128 - prefix);
  expect(start % size, BigInt.zero, reason: '$cidr is not a network');
  return (start, start + size);
}

/// [intervals] sorted, with touching or overlapping intervals joined.
List<(BigInt, BigInt)> _merged(Iterable<(BigInt, BigInt)> intervals) {
  final sorted = intervals.toList()..sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <(BigInt, BigInt)>[];
  for (final (start, end) in sorted) {
    if (merged.isNotEmpty && start <= merged.last.$2) {
      final last = merged.removeLast();
      merged.add((last.$1, end > last.$2 ? end : last.$2));
    } else {
      merged.add((start, end));
    }
  }
  return merged;
}

/// The quoted prefixes of the routed IPv6 list in the fork Kotlin file.
List<String> _routedIpv6List() {
  final source = kotlinSource(_routesPath);
  final body = RegExp(
    r'val IPV6: List<String> = listOf\((.*?)\)',
    dotAll: true,
  ).firstMatch(source)?.group(1);
  expect(body, isNotNull, reason: '$_routesPath lacks the IPV6 list');
  return [
    for (final match in RegExp(r'"([^"]*)"').allMatches(body!)) match.group(1)!,
  ];
}

/// Whether the IPv6 [value] lies inside one of [cidrs].
bool _inAny6(List<String> cidrs, BigInt value) =>
    cidrs.map(_range6).any((r) => r.$1 <= value && value < r.$2);

/// Whether the whole IPv6 [cidr] lies inside one prefix of [routes].
bool _coveredBy6(List<String> routes, String cidr) {
  final (start, end) = _range6(cidr);
  return routes.map(_range6).any((r) => r.$1 <= start && end <= r.$2);
}

void main() {
  late List<String> routes;
  // Read on first use, so a missing IPv6 list fails each IPv6 test by name
  // and leaves the IPv4 tests to run.
  late final routes6 = _routedIpv6List();

  setUpAll(() => routes = _routedList());

  test('the routed list is IPv4 minus the private ranges and multicast', () {
    expect(routes, hasLength(31));
    expect(routes.toSet(), hasLength(31), reason: 'a prefix repeats');
    // The routed and excluded prefixes, in address order, tile the whole
    // IPv4 space: each starts where the previous one ends.
    final tiles = [
      for (final cidr in routes) (cidr, _range(cidr), true),
      for (final cidr in _excluded) (cidr, _range(cidr), false),
    ]..sort((a, b) => a.$2.$1.compareTo(b.$2.$1));
    var next = 0;
    for (final (cidr, (start, end), _) in tiles) {
      expect(start, next, reason: '$cidr leaves a gap or overlaps');
      next = end;
    }
    expect(next, _addressSpace);
  });

  test('edge addresses fall on the expected side of the list', () {
    // The first and last address of each excluded range stay out. The
    // addresses just outside each one are routed.
    for (final cidr in _excluded) {
      final (start, end) = _range(cidr);
      expect(_routedValue(routes, start), isFalse, reason: '$cidr first');
      expect(_routedValue(routes, end - 1), isFalse, reason: '$cidr last');
      expect(_routedValue(routes, start - 1), isTrue, reason: '$cidr before');
      expect(_routedValue(routes, end), isTrue, reason: '$cidr after');
    }
    // Link-local, the shared address space and limited broadcast.
    for (final address in ['169.254.0.1', '100.64.0.1', '255.255.255.255']) {
      expect(_routed(routes, address), isTrue, reason: address);
    }
  });

  test('the builder adds the routed list and no IPv4 default route', () {
    final setIp = normalizedKotlinMethod(
      _servicePath,
      'private fun setIPAndDns',
    );
    expect(setIp, contains('OneVpnRoutes.addIpv4Routes(builder)'));
    expect(setIp, isNot(contains('addRoute("0.0.0.0"')));
    // Every route comes from the two lists. The method adds none directly.
    expect(RegExp(r'addRoute\(').allMatches(setIp), isEmpty);
    expect(setIp, contains('if (it) { builder.addAddress(IPV6_ADDRESS, 64)'));
    expect(setIp, contains('tun.tunDnsIPv4?.let { builder.addDnsServer(it) }'));
    final add = normalizedKotlinMethod(_routesPath, 'fun addIpv4Routes');
    expect(add, contains('for (route in IPV4)'));
    expect(add, contains('builder.addRoute(address, length.toInt())'));
  });

  test(
    'the tunnel excludes no route and the IPv4 list holds no IPv6 prefix',
    () {
      for (final path in [_routesPath, _servicePath]) {
        expect(
          kotlinSource(path),
          isNot(contains('excludeRoute')),
          reason: path,
        );
      }
      for (final cidr in routes) {
        expect(cidr, isNot(contains(':')), reason: cidr);
      }
    },
  );

  test('the tunnel interface and its DNS server lie inside the list', () {
    // The service gives the interface its address with a /15 prefix. The
    // whole subnet is routed, so both hosts the tunnel answers are too.
    final interface = kotlinLines(_servicePath, 'const val IPV4_ADDRESS');
    expect(interface, ['const val IPV4_ADDRESS = "198.18.0.1"']);
    expect(
      normalizedKotlinMethod(_servicePath, 'private fun setIPAndDns'),
      contains('builder.addAddress(IPV4_ADDRESS, 15)'),
    );
    final (subnetStart, subnetEnd) = _range('198.18.0.0/15');
    expect(
      routes.map(_range).any((r) => r.$1 <= subnetStart && subnetEnd <= r.$2),
      isTrue,
      reason: 'the interface subnet is not inside one routed prefix',
    );
    expect(_routed(routes, PlatformPolicy.tunIpv4Address), isTrue);
    expect(_routed(routes, tunnelDnsIpv4Address), isTrue);
    // A Raw configuration's FakeDNS answers come from this pool.
    final (poolStart, poolEnd) = _range('198.19.0.0/16');
    expect(
      routes.map(_range).any((r) => r.$1 <= poolStart && poolEnd <= r.$2),
      isTrue,
    );

    // Every stored policy hands the tunnel's own resolver: the upstream
    // default, a public value and a private value alike.
    for (final stored in <Map<String, dynamic>>[
      {},
      {'ipv6Enabled': false},
      {'dnsIpv4Address': '1.1.1.1'},
      {'dnsIpv4Address': '192.168.3.1'},
      {'dnsIpv4Address': '10.250.0.1'},
      {'dnsIpv4Address': '172.19.0.1'},
    ]) {
      final tun = PlatformPolicy.fromJson(stored)
          .toTun(ConnectionPlatform.android);
      expect(tun.tunDnsIPv4, tunnelDnsIpv4Address, reason: '$stored');
      expect(_routed(routes, tun.tunDnsIPv4!), isTrue, reason: '$stored');
      expect(tun.tunIPv4, PlatformPolicy.tunIpv4Address, reason: '$stored');
      expect(_routed(routes, tun.tunIPv4!), isTrue, reason: '$stored');
    }
  });

  test(
    'the IPv6 list is IPv6 minus the local ranges plus the tunnel prefix',
    () {
      expect(routes6, isNotEmpty);
      expect(routes6.toSet(), hasLength(routes6.length), reason: 'a repeat');
      // No two routed prefixes overlap.
      final sorted = [for (final cidr in routes6) (cidr, _range6(cidr))]
        ..sort((a, b) => a.$2.$1.compareTo(b.$2.$1));
      for (var i = 1; i < sorted.length; i++) {
        expect(
          sorted[i].$2.$1 >= sorted[i - 1].$2.$2,
          isTrue,
          reason: '${sorted[i].$1} overlaps ${sorted[i - 1].$1}',
        );
      }
      // The routed union equals all of IPv6 minus the left-out ranges, plus
      // the tunnel prefix.
      final out = _merged(_excludedIpv6.map(_range6));
      final expected = <(BigInt, BigInt)>[];
      var next = BigInt.zero;
      for (final (start, end) in out) {
        if (start > next) expected.add((next, start));
        next = end;
      }
      if (next < _ipv6Space) expected.add((next, _ipv6Space));
      expect(
        _merged(routes6.map(_range6)),
        _merged([...expected, _range6(_tunnelIpv6)]),
      );
      // The tunnel prefix lies inside the left-out ranges, so it widens
      // nothing a network uses.
      expect(_inAny6(_excludedIpv6, _range6(_tunnelIpv6).$1), isTrue);
      expect(_coveredBy6(_excludedIpv6, _tunnelIpv6), isTrue);
      expect(routes6, contains(_tunnelIpv6));
      for (final cidr in routes6) {
        expect(cidr, contains(':'), reason: cidr);
        expect(cidr, isNot(endsWith('/0')), reason: cidr);
      }
    },
  );

  test('IPv6 edge addresses fall on the expected side of the list', () {
    // Routed exactly when outside the left-out ranges or inside the tunnel
    // prefix.
    bool expected(BigInt value) =>
        !_inAny6(_excludedIpv6, value) || _inAny6([_tunnelIpv6], value);
    final samples = <BigInt>{};
    for (final cidr in [..._excludedIpv6, _tunnelIpv6]) {
      final (start, end) = _range6(cidr);
      samples.addAll([start, end - BigInt.one]);
      if (start > BigInt.zero) samples.add(start - BigInt.one);
      if (end < _ipv6Space) samples.add(end);
    }
    for (final address in [
      'fd12:3456:789a::1',
      'fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff',
      'fe80::1',
      'ff02::1',
      'fc00:2::',
      'fc00::1',
      'fc00:1:ffff:ffff:ffff:ffff:ffff:ffff',
      '::1',
      '2001:db8::1',
    ]) {
      samples.add(_ipv6(address));
    }
    for (final value in samples) {
      expect(
        _inAny6(routes6, value),
        expected(value),
        reason: value.toRadixString(16),
      );
    }
    // A typical home unique-local address, link-local and multicast stay
    // out under every stance.
    for (final address in ['fd12:3456:789a::1', 'fe80::1', 'ff02::1']) {
      expect(_inAny6(routes6, _ipv6(address)), isFalse, reason: address);
    }
  });

  test('the builder adds the IPv6 list inside the IPv6 branch only', () {
    final setIp = normalizedKotlinMethod(
      _servicePath,
      'private fun setIPAndDns',
    );
    expect(
      setIp,
      contains(
        'tun.enableIPv6?.let { if (it) { '
        'builder.addAddress(IPV6_ADDRESS, 64) '
        'OneVpnRoutes.addIpv6Routes(builder) '
        'tun.tunDnsIPv6?.let { dnsIPv6 -> builder.addDnsServer(dnsIPv6) } '
        '} }',
      ),
    );
    expect(RegExp(r'addIpv6Routes\(').allMatches(setIp), hasLength(1));
    expect(setIp, isNot(contains('"::"')));
    final add = normalizedKotlinMethod(_routesPath, 'fun addIpv6Routes');
    expect(add, contains('for (route in IPV6)'));
    expect(add, contains('builder.addRoute(address, length.toInt())'));
    // Across the fork and upstream Kotlin sources, the two list loops are
    // the only route calls, and the IPv6 list has one caller.
    const root = 'android/app/src/main/kotlin';
    expect(kotlinCensus(root, 'addRoute('), [
      'OneVpnRoutes.kt: builder.addRoute(address, length.toInt())',
      'OneVpnRoutes.kt: builder.addRoute(address, length.toInt())',
    ]);
    expect(kotlinCensus(root, 'addIpv6Routes('), [
      'OneVpnRoutes.kt: fun addIpv6Routes(builder: VpnService.Builder) {',
      'OneVpnService.kt: OneVpnRoutes.addIpv6Routes(builder)',
    ]);
  });

  test('the tunnel IPv6 addresses and FakeDNS pools lie inside the list', () {
    // The service gives the interface its address with a /64 prefix. The
    // whole subnet is routed, so the address and the DNS host are too.
    expect(kotlinLines(_servicePath, 'const val IPV6_ADDRESS'), [
      'const val IPV6_ADDRESS = "fc00::1"',
    ]);
    expect(
      normalizedKotlinMethod(_servicePath, 'private fun setIPAndDns'),
      contains('builder.addAddress(IPV6_ADDRESS, 64)'),
    );
    expect(_coveredBy6(routes6, 'fc00::/64'), isTrue);
    expect(_coveredBy6([_tunnelIpv6], 'fc00::/64'), isTrue);
    for (final address in [
      PlatformPolicy.tunIpv6Address,
      tunnelDnsIpv6Address,
    ]) {
      expect(_inAny6([_tunnelIpv6], _ipv6(address)), isTrue, reason: address);
      expect(_inAny6(routes6, _ipv6(address)), isTrue, reason: address);
    }

    // The app's own FakeDNS IPv6 pool and the core's default pool.
    final pools = FakeDns.poolsFor(
      XrayDns(servers: [XrayDnsServer(address: FakeDns.address)]),
    )!;
    final ipv6Pools = [
      for (final pool in pools)
        if (pool.ipPool!.contains(':')) pool.ipPool!,
    ];
    expect(ipv6Pools, isNotEmpty);
    for (final pool in ipv6Pools) {
      expect(_coveredBy6([_tunnelIpv6], pool), isTrue, reason: pool);
      expect(_coveredBy6(routes6, pool), isTrue, reason: pool);
    }
    expect(_coveredBy6(routes6, _coreFakeDnsIpv6Pool), isTrue);

    // Every stored policy hands the tunnel's own addresses when IPv6 is on,
    // and none when it is off.
    for (final stored in <Map<String, dynamic>>[
      {},
      {'ipv6Enabled': true},
      {'dnsIpv6Address': '2001:db8::53'},
      {'dnsIpv6Address': 'fd12:3456:789a::53'},
      {'dnsIpv6Address': 'fe80::1'},
    ]) {
      final tun = PlatformPolicy.fromJson(stored)
          .toTun(ConnectionPlatform.android);
      expect(tun.enableIPv6, isTrue, reason: '$stored');
      expect(tun.tunDnsIPv6, tunnelDnsIpv6Address, reason: '$stored');
      expect(_inAny6(routes6, _ipv6(tun.tunDnsIPv6!)), isTrue);
      expect(tun.tunIPv6, PlatformPolicy.tunIpv6Address, reason: '$stored');
      expect(_inAny6(routes6, _ipv6(tun.tunIPv6!)), isTrue);
    }
    final off = PlatformPolicy.fromJson({'ipv6Enabled': false})
        .toTun(ConnectionPlatform.android);
    expect(off.enableIPv6, isFalse);
    expect(off.tunIPv6, isNull);
    expect(off.tunDnsIPv6, isNull);
  });
}
