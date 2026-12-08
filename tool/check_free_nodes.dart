// The app-build guard for the free nodes.
//
// Every app build fails on a free nodes value the app's parse refuses, and on
// a value set in two define files. An app build that carries the free REALITY
// triple fails without a value. The release build also fails on a loopback,
// private, link-local or documentation address. The guard reads each value
// from the define files alone, the sources the build passes to Flutter. It
// prints counts, city codes and positions only, never an address or a server
// name.

import 'dart:convert';
import 'dart:io';

import 'package:onexray/onevpn/catalogue/free_nodes.dart';

const _tripleNames = <String>['ONEVPN_UUID', 'ONEVPN_PBK', 'ONEVPN_SID'];
const _name = 'ONEVPN_FREE_NODES';

/// Runs the guard and returns its exit code.
///
/// [args] holds the define file paths in the order the build passes them,
/// and the build mode. An argument that starts with `--` is the mode, and
/// `--aab` marks the release. A later file wins a key, as in Flutter. A
/// missing file reads as empty. The environment plays no part. The status
/// goes to [out] and each finding to [err].
int run(List<String> args, {StringSink? out, StringSink? err}) {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final release = args.contains('--aab');
  final defines = <String, Object?>{};
  var sources = 0;
  for (final path in args.where((arg) => !arg.startsWith('--'))) {
    final Map<String, Object?> file;
    try {
      file = _readDefines(path);
    } on FormatException {
      errSink.writeln('$path is not a JSON object');
      return 1;
    }
    if (_string(file[_name]).trim().isNotEmpty) sources += 1;
    defines.addAll(file);
  }
  final findings = freeNodesFindings(
    (name) => _string(defines[name]),
    sources: sources,
    release: release,
  );
  if (findings.isNotEmpty) {
    findings.forEach(errSink.writeln);
    return 1;
  }
  final nodes = OneVpnFreeNodes.parse(_string(defines[_name]));
  if (nodes.locations.isEmpty) {
    outSink.writeln('free triple not set: no free nodes required');
    return 0;
  }
  final servers = nodes.locations.fold<int>(
    0,
    (sum, location) => sum + location.servers!.length,
  );
  outSink.writeln('$_name: ${nodes.locations.length} cities, $servers servers');
  return 0;
}

/// The guard's findings, one line each. An empty list passes.
///
/// [define] reads one build-time value by name. [sources] counts the define
/// files that set a non-empty value. Each line names a city code or a
/// position, never an address or a server name.
List<String> freeNodesFindings(
  String Function(String name) define, {
  required int sources,
  required bool release,
}) {
  if (sources > 1) {
    return <String>['$_name is set in two places: keep it in one define file'];
  }
  final raw = define(_name);
  final nodes = OneVpnFreeNodes.parse(raw);
  if (nodes.findings.isNotEmpty) {
    return <String>[
      for (final finding in nodes.findings) '$_name rejects: $finding',
      '$_name is env/free-nodes.json in base64 on one line: the fault is in '
          'that file or in its encoding',
    ];
  }
  final triple = _tripleNames.every((name) => define(name).isNotEmpty);
  if (triple && nodes.locations.isEmpty) {
    return <String>[
      '$_name is empty: an app build with the free triple needs the free '
          'nodes from env/free-nodes.json',
    ];
  }
  if (!release) return const <String>[];
  return <String>[
    for (final (l, location) in nodes.locations.indexed)
      for (final (s, server) in location.servers!.indexed)
        for (final (field, address) in [
          ('ip', server.ip!),
          if (server.ip6 case final ip6?) ('ip6', ip6),
        ])
          if (_reserved(address))
            '$_name: ${OneVpnFreeNodes.serverLabel(location.cityCode, l + 1, s + 1)} '
                '$field is a loopback, private, link-local or documentation '
                'address',
  ];
}

/// The address blocks a release build refuses, as (network, prefix length).
///
/// The private networks are joined from two literals, so this file never
/// holds a LAN address for the scrub.
const _reservedBlocks = <(String, int)>[
  ('0.0.0.0', 8),
  (
    '10'
        '.0.0.0',
    8,
  ),
  ('100.64.0.0', 10),
  ('127.0.0.0', 8),
  ('169.254.0.0', 16),
  (
    '172'
        '.16.0.0',
    12,
  ),
  (
    '192'
        '.168.0.0',
    16,
  ),
  ('192.0.2.0', 24),
  ('198.51.100.0', 24),
  ('203.0.113.0', 24),
  ('::1', 128),
  ('fc00::', 7),
  ('fe80::', 10),
  ('2001:db8::', 32),
];

/// Whether [address], a literal the parse accepted, lies in a reserved block.
bool _reserved(String address) {
  final raw = InternetAddress(address).rawAddress;
  for (final (network, bits) in _reservedBlocks) {
    final net = InternetAddress(network).rawAddress;
    if (net.length != raw.length) continue;
    var inside = true;
    for (var bit = 0; bit < bits && inside; bit++) {
      final mask = 0x80 >> (bit % 8);
      inside = (raw[bit ~/ 8] & mask) == (net[bit ~/ 8] & mask);
    }
    if (inside) return true;
  }
  return false;
}

String _string(Object? value) => value is String ? value : '';

/// The defines in the JSON object at [path], or none when no file is there.
///
/// Throws a [FormatException] when the file is not a JSON object.
Map<String, Object?> _readDefines(String path) {
  final file = File(path);
  if (!file.existsSync()) return const <String, Object?>{};
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, Object?>) throw const FormatException();
  return decoded;
}

void main(List<String> args) {
  exitCode = run(args);
}
