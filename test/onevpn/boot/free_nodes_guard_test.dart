// The app-build guard for the free nodes.
//
// Every app build fails on a value the app's parse refuses and on a value set
// in two define files. A build that carries the free triple needs a value. A
// release build refuses a reserved address. The guard reads the define files
// alone, the sources the build passes to Flutter. Fixtures use placeholder
// triples, reserved names and documentation literals. No fixture reads
// env/local.json.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/check_free_nodes.dart' as guard;
import '../support/free_nodes_fixture.dart';

const _name = 'ONEVPN_FREE_NODES';

const _triple = <String, String>{
  'ONEVPN_UUID': 'test-uuid',
  'ONEVPN_PBK': 'test-pbk',
  'ONEVPN_SID': 'test-sid',
};

/// The fixture JSON with every documentation address moved to the
/// benchmarking range 198.18.0.0/15, which reaches nobody and which no rule
/// refuses, and with no IPv6 address.
Map<String, dynamic> _benchmarkJson() {
  var text = jsonEncode(kTestFreeNodesJson);
  for (final (from, to) in const [
    ('192.0.2.', '198.18.0.'),
    ('198.51.100.', '198.18.1.'),
    ('203.0.113.', '198.18.2.'),
  ]) {
    text = text.replaceAll(from, to);
  }
  final json = jsonDecode(text) as Map<String, dynamic>;
  for (final location in json['locations'] as List) {
    for (final server in (location as Map)['servers'] as List) {
      (server as Map).remove('ip6');
    }
  }
  return json;
}

/// The first server of the location at [location] in [json].
Map<String, dynamic> _firstServer(Map<String, dynamic> json, int location) =>
    (((json['locations'] as List)[location] as Map)['servers'] as List).first
        as Map<String, dynamic>;

void main() {
  late Directory dir;
  late StringBuffer out;
  late StringBuffer err;
  var files = 0;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('free_nodes_guard');
    addTearDown(() => dir.deleteSync(recursive: true));
    out = StringBuffer();
    err = StringBuffer();
  });

  /// Writes [defines] as a define file and returns its path.
  String file(Map<String, String> defines) {
    final path = '${dir.path}/defines-${files++}.json';
    File(path).writeAsStringSync(jsonEncode(defines));
    return path;
  }

  int run(List<String> args) => guard.run(args, out: out, err: err);

  /// Expects no line of the output to carry an address or a server name.
  void expectNoValue() {
    for (final fragment in const [
      '192.0.2.',
      '198.51.100.',
      '203.0.113.',
      '2001:db8',
      '198.18.',
      'example',
    ]) {
      expect('$out$err', isNot(contains(fragment)), reason: fragment);
    }
  }

  test('a build without the triple or a value passes and says so', () {
    for (final mode in const ['--apk', '--ios']) {
      expect(run(['${dir.path}/absent.json', mode]), 0, reason: mode);
      expect(
        run([
          file({'ONEVPN_UUID': 'test-uuid', 'ONEVPN_PBK': 'test-pbk'}),
          mode,
        ]),
        0,
        reason: mode,
      );
    }
    expect(out.toString(), contains('free triple not set'));
    expect(err.toString(), isEmpty);
  });

  test('the triple with an empty value fails', () {
    for (final value in const ['', ' \n']) {
      err.clear();
      expect(
        run([
          file({..._triple, _name: value}),
          '--apk',
        ]),
        1,
      );
      expect(
        err.toString(),
        '$_name is empty: an app build with the free triple needs the free '
        'nodes from env/free-nodes.json\n',
        reason: value,
      );
    }
  });

  test('a value the parse refuses fails every app build, triple or not', () {
    final json =
        jsonDecode(jsonEncode(kTestFreeNodesJson)) as Map<String, dynamic>;
    ((json['locations'] as List)[1] as Map<String, dynamic>)['cityCode'] =
        'ams';
    final value = testFreeNodesValue(json);

    for (final defines in [
      {_name: value},
      {..._triple, _name: value},
    ]) {
      for (final mode in const ['--apk', '--ios', '--aab']) {
        err.clear();
        expect(run([file(defines), mode]), 1, reason: mode);
        expect(
          err.toString(),
          '$_name rejects: location 2 repeats the city code of location 1\n'
          '$_name is env/free-nodes.json in base64 on one line: the fault is '
          'in that file or in its encoding\n',
          reason: mode,
        );
      }
    }
    expectNoValue();
  });

  test('a leading-zero address fails every app build', () {
    final json =
        jsonDecode(jsonEncode(kTestFreeNodesJson)) as Map<String, dynamic>;
    _firstServer(json, 0)['ip'] = '192.0.2.011';
    final path = file({..._triple, _name: testFreeNodesValue(json)});

    for (final mode in const ['--apk', '--ios', '--aab']) {
      err.clear();
      expect(run([path, mode]), 1, reason: mode);
      expect(
        err.toString(),
        contains('$_name rejects: ams server 1 has no IPv4 ip'),
        reason: mode,
      );
    }
    expectNoValue();
  });

  test('a value in two define files fails', () {
    final first = file({..._triple, _name: testFreeNodesValue()});
    final second = file({_name: testFreeNodesValue()});

    expect(run([first, second, '--apk']), 1);
    expect(err.toString(), contains('$_name is set in two places'));
    expectNoValue();
  });

  test('an empty value in the first file and a value in the second pass', () {
    // The template carries the name with an empty value. The free nodes file
    // follows it and wins the key.
    final first = file({..._triple, _name: ''});
    final second = file({_name: testFreeNodesValue()});

    expect(run([first, second, '--apk']), 0);
    expect(out.toString(), contains('$_name: 3 cities, 6 servers'));
    expect(err.toString(), isEmpty);
    expectNoValue();
  });

  test('a documentation address passes a debug build and fails the '
      'release', () {
    final path = file({..._triple, _name: testFreeNodesValue()});

    for (final mode in const ['--apk', '--ios']) {
      expect(run([path, mode]), 0, reason: mode);
    }
    expect(err.toString(), isEmpty);
    expect(run([path, '--aab']), 1);
    // Every server's ip, and the ip6 of the second Amsterdam server.
    final lines = err.toString().trim().split('\n');
    expect(lines, hasLength(7));
    expect(
      lines.first,
      '$_name: ams server 1 ip is a loopback, private, link-local or '
      'documentation address',
    );
    expect(
      lines,
      contains(
        '$_name: ams server 2 ip6 is a loopback, private, link-local or '
        'documentation address',
      ),
    );
    expectNoValue();
  });

  test('the release refuses every reserved block and passes any other '
      'address', () {
    int release(Map<String, dynamic> json) => run([
      file({..._triple, _name: testFreeNodesValue(json)}),
      '--aab',
    ]);

    expect(release(_benchmarkJson()), 0);
    expect(out.toString(), contains('$_name: 3 cities, 6 servers'));
    // Octets, so the endpoint sweep reads no address literal here. Each
    // refused IPv4 block gives one address, and the far end of three.
    for (final octets in const [
      [0, 1, 2, 3],
      [10, 0, 0, 1],
      [10, 255, 255, 254],
      [100, 64, 0, 1],
      [100, 127, 255, 254],
      [127, 0, 0, 1],
      [169, 254, 1, 1],
      [172, 16, 0, 1],
      [172, 31, 255, 254],
      [192, 168, 1, 1],
      [192, 0, 2, 1],
      [198, 51, 100, 1],
      [203, 0, 113, 1],
    ]) {
      final address = octets.join('.');
      final json = _benchmarkJson();
      _firstServer(json, 0)['ip'] = address;
      err.clear();
      expect(release(json), 1, reason: address);
      expect(err.toString(), contains('ams server 1 ip is a'), reason: address);
      expect(err.toString(), isNot(contains(address)), reason: address);
    }
    for (final address in const [
      '::1',
      'fc00::1',
      'fd00::1',
      'fe80::1',
      '2001:db8::1',
    ]) {
      final json = _benchmarkJson();
      _firstServer(json, 2)['ip6'] = address;
      err.clear();
      expect(release(json), 1, reason: address);
      expect(
        err.toString(),
        contains('lax server 1 ip6 is a'),
        reason: address,
      );
    }
    // Reserved addresses outside the refused blocks pass.
    for (final octets in const [
      [198, 19, 255, 254],
      [240, 0, 0, 1],
    ]) {
      final json = _benchmarkJson();
      _firstServer(json, 0)['ip'] = octets.join('.');
      expect(release(json), 0, reason: octets.join('.'));
    }
  });

  test('the guard never reads the environment', () {
    // The build passes the define files alone to Flutter. A value set only in
    // the environment never reaches the app, so it never counts here.
    final source = File('tool/check_free_nodes.dart').readAsStringSync();

    expect(source, isNot(contains('Platform.environment')));
    expect(source, isNot(contains('environment:')));
  });

  test('a define file that is not JSON fails without echoing it', () {
    final path = '${dir.path}/local.json';
    File(path).writeAsStringSync('ONEVPN_UUID=test-secret-value');

    expect(run([path, '--apk']), 1);
    expect(err.toString(), contains('is not a JSON object'));
    expect('$out$err', isNot(contains('test-secret-value')));
  });
}
