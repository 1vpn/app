// The app-build guard for the failover domains.
//
// A release build must carry a clean, non-empty failover domain list. Any app
// build fails on a value the parse rejects. The guard reads the value from the
// define file alone, the one source the build passes to Flutter. It prints
// counts and entry positions only, never a domain.

import 'dart:convert';
import 'dart:io';

import 'package:onexray/onevpn/net/failover_domain_list.dart';

const _name = 'ONEVPN_FAILOVER_DOMAINS';

/// Runs the guard and returns its exit code.
///
/// [args] holds the define file path, then the build mode. A missing file
/// reads as empty. The mode `--aab` requires a value. The environment plays
/// no part. The status goes to [out] and each finding to [err].
int run(List<String> args, {StringSink? out, StringSink? err}) {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final path = args.isEmpty ? null : args.first;
  final release = args.length > 1 && args[1] == '--aab';
  final Map<String, Object?> file;
  try {
    file = _readDefines(path);
  } on FormatException {
    errSink.writeln('$path is not a JSON object');
    return 1;
  }
  final value = file[_name];
  final findings = failoverDomainsFindings(
    value is String ? value : '',
    release: release,
  );
  if (findings.isEmpty) {
    final count = OneVpnFailoverDomainList.parse(value is String ? value : '')
        .domains
        .length;
    outSink.writeln(
      count == 0
          ? '$_name not set: the account API has no domain to dial'
          : '$_name names $count domains',
    );
    return 0;
  }
  findings.forEach(errSink.writeln);
  return 1;
}

/// The guard's findings for [raw], one line each. An empty list passes.
///
/// An empty value passes unless [release] is true. Each line names an entry
/// position, never a domain.
List<String> failoverDomainsFindings(String raw, {required bool release}) {
  final list = OneVpnFailoverDomainList.parse(raw);
  if (list.rejected.isNotEmpty) {
    return <String>[
      for (final line in list.rejected) '$_name rejects $line',
      'a failover domain list is bare hostnames separated by commas',
    ];
  }
  if (release && list.domains.isEmpty) {
    return <String>['$_name is empty: a release build needs the list'];
  }
  return const <String>[];
}

/// The defines in the JSON object at [path], or none when no file is there.
///
/// Throws a [FormatException] when the file is not a JSON object.
Map<String, Object?> _readDefines(String? path) {
  if (path == null) return const <String, Object?>{};
  final file = File(path);
  if (!file.existsSync()) return const <String, Object?>{};
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, Object?>) throw const FormatException();
  return decoded;
}

void main(List<String> args) {
  exitCode = run(args);
}
