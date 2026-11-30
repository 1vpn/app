// The app-build guard for the failover domains.
//
// A release build needs a clean, non-empty list. Any app build fails on a list
// the app's parse rejects. The guard reads the define file alone, the one
// source the build passes to Flutter. Fixtures use reserved names. No fixture
// reads env/local.json.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/check_failover_domains.dart' as guard;

const _name = 'ONEVPN_FAILOVER_DOMAINS';

void main() {
  late Directory dir;
  late StringBuffer out;
  late StringBuffer err;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('failover_domains_guard');
    addTearDown(() => dir.deleteSync(recursive: true));
    out = StringBuffer();
    err = StringBuffer();
  });

  /// Writes [defines] as the define file and returns its path.
  String file(Map<String, String> defines) {
    final path = '${dir.path}/local.json';
    File(path).writeAsStringSync(jsonEncode(defines));
    return path;
  }

  int run(String path, String mode) =>
      guard.run([path, mode], out: out, err: err);

  test('a debug build without the value passes and says so', () {
    for (final mode in const ['--apk', '--ios']) {
      expect(run('${dir.path}/absent.json', mode), 0, reason: mode);
      expect(run(file({_name: ''}), mode), 0, reason: mode);
      expect(run(file({'ONEVPN_UUID': 'test-uuid'}), mode), 0, reason: mode);
    }
    expect(out.toString(), contains('$_name not set'));
    expect(err.toString(), isEmpty);
  });

  test('a release build without the value fails', () {
    expect(run('${dir.path}/absent.json', '--aab'), 1);
    expect(err.toString(), contains('$_name is empty'));
    for (final value in const ['', ' \n\t']) {
      err.clear();
      expect(run(file({_name: value}), '--aab'), 1, reason: value);
      expect(err.toString(), contains('$_name is empty'), reason: value);
    }
  });

  test('a release build with a clean list passes and counts it', () {
    final path = file({
      _name: ' Example.com,backup.example.net ,\nmirror.example.org\n',
    });

    expect(run(path, '--aab'), 0);
    expect(out.toString(), contains('$_name names 3 domains'));
    expect(err.toString(), isEmpty);
  });

  test('a rejected list fails every app build and prints no entry', () {
    final path = file({
      _name: 'secret.example.com,https://secret.example.net,secret.example.com',
    });

    for (final mode in const ['--apk', '--ios', '--aab']) {
      err.clear();
      expect(run(path, mode), 1, reason: mode);
      expect(err.toString(), contains('$_name rejects entry 2'), reason: mode);
      expect(
        err.toString(),
        contains('$_name rejects entry 3 repeats entry 1'),
        reason: mode,
      );
    }
    expect('$out$err', isNot(contains('secret')));
  });

  test('the guard never reads the environment', () {
    // The build passes the define file alone to Flutter. A value set only in
    // the environment never reaches the app, so it never counts here.
    final source = File('tool/check_failover_domains.dart').readAsStringSync();

    expect(source, isNot(contains('Platform.environment')));
    expect(source, isNot(contains('environment:')));
  });

  test('a define file that is not JSON fails without echoing it', () {
    final path = '${dir.path}/local.json';
    File(path).writeAsStringSync('$_name=secret.example.com');

    expect(run(path, '--aab'), 1);
    expect(err.toString(), contains('is not a JSON object'));
    expect('$out$err', isNot(contains('secret')));
  });
}
