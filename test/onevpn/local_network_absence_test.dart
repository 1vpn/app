// Pins three absences across every Kotlin and Java source of the Android
// app, generated sources included. No source names or asks for a
// local-network permission, so no start, status read or stop can report
// one. No source gives the tunnel an IPv4 or an IPv6 default route, so
// local traffic stays out of the tunnel. Comments count as text, so a
// comment can trip the scan and never hide a statement from it.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _root = 'android/app/src/main';

/// Every Kotlin and Java source under [_root], in path order, as path and
/// text with whitespace runs collapsed to single spaces.
List<(String, String)> _sources() {
  final files =
      Directory(_root)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.kt') || f.path.endsWith('.java'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final file in files)
      (
        file.path.replaceAll(r'\', '/'),
        file.readAsStringSync().replaceAll(RegExp(r'\s+'), ' '),
      ),
  ];
}

/// The permission names that grant local-network access.
const _permissionNames = ['ACCESS_LOCAL_NETWORK', 'NEARBY_WIFI_DEVICES'];

/// A permission check or request whose statement names the local network.
final _permissionCall = RegExp(
  r'(checkSelfPermission|checkCallingOrSelfPermission|checkPermission'
  r'|requestPermissions|shouldShowRequestPermissionRationale'
  r'|RequestPermission|XXPermissions|PermissionChecker)[^;{}]*'
  r'(LOCAL_NETWORK|NEARBY_WIFI)',
);

/// The local-network hits in [text]: a permission name, the reported kind,
/// or a check or request that names the local network.
List<String> _permissionHits(String text) => [
  for (final name in _permissionNames)
    if (text.contains(name)) name,
  if (text.contains('PlatformPermissionKind.ANDROID_LOCAL_NETWORK'))
    'PlatformPermissionKind.ANDROID_LOCAL_NETWORK',
  for (final match in _permissionCall.allMatches(text)) match.group(0)!,
];

/// An IPv4 default route as a prefix string: `0.0.0.0/0`.
final _defaultPrefix = RegExp(r'0\.0\.0\.0/0(?![\d.])');

/// The unspecified IPv4 address and prefix length 0 as a pair of
/// arguments or a Kotlin pair: `"0.0.0.0", 0` or `"0.0.0.0" to 0`.
final _defaultPair = RegExp(r'"0\.0\.0\.0"\s*(,|to)\s*0(?![\d.xX])');

/// The spellings of the unspecified IPv4 address an `addRoute` argument
/// can carry.
final _unspecified = RegExp(
  r'0\.0\.0\.0|Inet4Address\.ANY|INADDR_ANY|byteArrayOf\(0,0,0,0\)'
  r'|ByteArray\(4\)',
);

/// The argument text of each `addRoute(` call in [text], through its
/// matching parenthesis, with spaces removed.
List<String> _addRouteArguments(String text) {
  final arguments = <String>[];
  for (final match in RegExp(r'addRoute\(').allMatches(text)) {
    var depth = 1;
    var index = match.end;
    while (index < text.length && depth > 0) {
      final char = text[index];
      if (char == '(') depth++;
      if (char == ')') depth--;
      index++;
    }
    arguments.add(
      text.substring(match.end, index - 1).replaceAll(RegExp(r'\s'), ''),
    );
  }
  return arguments;
}

/// The IPv4 default-route hits in [text].
List<String> _defaultRouteHits(String text) => [
  for (final match in _defaultPrefix.allMatches(text)) match.group(0)!,
  for (final match in _defaultPair.allMatches(text)) match.group(0)!,
  for (final arguments in _addRouteArguments(text))
    if (_unspecified.hasMatch(arguments) &&
        RegExp(r',0\)*$').hasMatch(arguments))
      'addRoute($arguments)',
];

/// The text spellings of the unspecified IPv6 address.
const _unspecified6Text = r'(::|::0|0:0:0:0:0:0:0:0)';

/// An IPv6 default route as a prefix string: `::/0`.
final _defaultPrefix6 = RegExp(
  '(?<![0-9A-Fa-f:])$_unspecified6Text/0(?![\\d])',
);

/// The unspecified IPv6 address and prefix length 0 as a pair of
/// arguments or a Kotlin pair: `"::", 0` or `"::" to 0`.
final _defaultPair6 = RegExp('"$_unspecified6Text"\\s*(,|to)\\s*0(?![\\d.xX])');

/// The spellings of the unspecified IPv6 address an `addRoute` argument
/// can carry.
final _unspecified6 = RegExp(
  '"$_unspecified6Text"|Inet6Address\\.ANY|in6addr_any|ByteArray\\(16\\)',
);

/// The IPv6 default-route hits in [text].
List<String> _defaultRoute6Hits(String text) => [
  for (final match in _defaultPrefix6.allMatches(text)) match.group(0)!,
  for (final match in _defaultPair6.allMatches(text)) match.group(0)!,
  for (final arguments in _addRouteArguments(text))
    if (_unspecified6.hasMatch(arguments) &&
        RegExp(r',0\)*$').hasMatch(arguments))
      'addRoute($arguments)',
];

void main() {
  late List<(String, String)> sources;

  setUpAll(() => sources = _sources());

  test('the scan reads every Android source, generated and Java included', () {
    final paths = [for (final (path, _) in sources) path];
    expect(paths.length, greaterThanOrEqualTo(20));
    expect(
      paths,
      containsAll([
        '$_root/kotlin/net/yuandev/onexray/pigeon/HostApi.kt',
        '$_root/kotlin/net/yuandev/onexray/pigeon/Messages.g.kt',
        '$_root/kotlin/net/yuandev/onexray/vpn/OneVpnService.kt',
        '$_root/kotlin/net/yuandev/onexray/onevpn/OneVpnRoutes.kt',
        '$_root/java/io/flutter/plugins/GeneratedPluginRegistrant.java',
      ]),
    );
  });

  test('the detectors catch each spelling they guard', () {
    // Anti-vacuity: each sample must hit, and the shipped spellings must not.
    for (final sample in [
      'context.checkSelfPermission(Manifest.permission.ACCESS_LOCAL_NETWORK)',
      'XXPermissions.with(context).permission(Permission.NEARBY_WIFI_DEVICES)',
      'return PlatformPermissionResult(PlatformPermissionKind.ANDROID_LOCAL_NETWORK, s, null)',
      'requestPermissions(arrayOf(LOCAL_NETWORK_GRANT), 1)',
    ]) {
      expect(_permissionHits(sample), isNotEmpty, reason: sample);
    }
    expect(_permissionHits('ANDROID_LOCAL_NETWORK(4);'), isEmpty);
    expect(
      _permissionHits(
        'checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)',
      ),
      isEmpty,
    );
    for (final sample in [
      'builder.addRoute("0.0.0.0", 0)',
      'builder.addRoute( "0.0.0.0" ,\n 0 )',
      'listOf("0.0.0.0/0")',
      'IpPrefix("0.0.0.0/0")',
      'Pair("0.0.0.0", 0)',
      '"0.0.0.0" to 0',
      'builder.addRoute(InetAddress.getByName("0.0.0.0"), 0)',
      'builder.addRoute(Inet4Address.ANY, 0)',
      'builder.addRoute(IpPrefix(InetAddress.getByAddress(byteArrayOf(0, 0, 0, 0)), 0))',
    ]) {
      expect(
        _defaultRouteHits(sample.replaceAll(RegExp(r'\s+'), ' ')),
        isNotEmpty,
        reason: sample,
      );
    }
    for (final sample in [
      '"0.0.0.0/5"',
      'builder.addRoute("::", 0)',
      'builder.addRoute(address, length.toInt())',
      'builder.addRoute("0.0.0.0", 5)',
    ]) {
      expect(_defaultRouteHits(sample), isEmpty, reason: sample);
    }
  });

  test('no Android source names or asks for a local-network permission', () {
    final hits = [
      for (final (path, text) in sources)
        for (final hit in _permissionHits(text)) '$path: $hit',
    ];
    expect(hits, isEmpty);
  });

  test('no Android source gives the tunnel an IPv4 default route', () {
    final hits = [
      for (final (path, text) in sources)
        for (final hit in _defaultRouteHits(text)) '$path: $hit',
    ];
    expect(hits, isEmpty);
  });

  test('the IPv6 default-route detector catches each spelling it guards', () {
    // Anti-vacuity: each sample must hit, and the shipped spellings must not.
    for (final sample in [
      'builder.addRoute("::", 0)',
      'builder.addRoute( "::" ,\n 0 )',
      'listOf("::/0")',
      'IpPrefix("::/0")',
      'Pair("::", 0)',
      '"::" to 0',
      '"0:0:0:0:0:0:0:0/0"',
      'builder.addRoute(InetAddress.getByName("::"), 0)',
      'builder.addRoute(Inet6Address.getByAddress(ByteArray(16)), 0)',
      '.addAddress(IPV6_ADDRESS, 64) .addRoute("::0", 0)',
    ]) {
      expect(
        _defaultRoute6Hits(sample.replaceAll(RegExp(r'\s+'), ' ')),
        isNotEmpty,
        reason: sample,
      );
    }
    for (final sample in [
      '"::/1"',
      '"fc00::/31"',
      'builder.addRoute("::", 1)',
      'builder.addRoute(address, length.toInt())',
      'builder.addAddress(IPV6_ADDRESS, 64)',
    ]) {
      expect(_defaultRoute6Hits(sample), isEmpty, reason: sample);
    }
  });

  test('no Android source gives the tunnel an IPv6 default route', () {
    final hits = [
      for (final (path, text) in sources)
        for (final hit in _defaultRoute6Hits(text)) '$path: $hit',
    ];
    expect(hits, isEmpty);
  });
}
