// Build-time configuration: the names, the template, and the ignore rules.
//
// Every value the app reads at build time is a --dart-define. A developer
// supplies them from env/local.json, and the free nodes from
// env/free-nodes.json. The app builds pick those files up when they exist. CI
// has no such file and passes no defines, so its builds read the
// empty-string fallbacks. The suite never reads either file, on any machine.
//
// This suite pins seven silent breaks:
//
// - a template that drifts from the names the code reads
// - an app build that stops passing the file
// - a local app build that stops passing the free nodes file
// - a test run that starts passing the file
// - an app build that skips the free nodes guard
// - an app build that skips the failover domain guard
// - an ignore rule that lets a real file with a key be committed

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Whether git excludes [path]. The check asks git rather than reading the
/// ignore file. The pattern shape holds, not the names spelled out in it.
bool _ignores(String path) =>
    Process.runSync('git', ['check-ignore', '-q', path]).exitCode == 0;

/// The build script's flutter and dart call prefixes.
const _flutter = 'flutter --suppress-analytics --no-version-check';
const _dart = 'dart --suppress-analytics';

/// Whether [line] is the app build that starts with [command]. The
/// `--config-only` call writes the Gradle wrapper and builds no app.
bool _appBuild(String line, String command) =>
    line.trim().startsWith(command) && !line.contains('--config-only');

/// The defines the app reads, and the file each one is read in.
const _defineSites = <String, String>{
  'ONEVPN_RC_SDK_KEY': 'lib/onevpn/purchase/purchase_config.dart',
  'ONEVPN_UUID': 'lib/onevpn/catalogue/free_floor.dart',
  'ONEVPN_PBK': 'lib/onevpn/catalogue/free_floor.dart',
  'ONEVPN_SID': 'lib/onevpn/catalogue/free_floor.dart',
  'ONEVPN_FREE_NODES': 'lib/onevpn/catalogue/free_floor.dart',
  'ONEVPN_FAILOVER_DOMAINS': 'lib/onevpn/net/failover_domains.dart',
  'ONEVPN_FAKE_PURCHASES': 'lib/onevpn/purchase/purchase_backend.dart',
  'ONEVPN_ADMOB_APP_ID_ANDROID': 'tool/admob.gradle',
  'ONEVPN_ADMOB_INTERSTITIAL_ANDROID': 'lib/onevpn/ads/admob_ad_gateway.dart',
};

/// The template entries that carry Google's published AdMob test ids. They
/// are public sample values, never secrets.
const _testIds = <String, String>{
  'ONEVPN_ADMOB_APP_ID_ANDROID': 'ca-app-pub-3940256099942544~3347511713',
  'ONEVPN_ADMOB_INTERSTITIAL_ANDROID': 'ca-app-pub-3940256099942544/1033173712',
};

void main() {
  late String build;
  late Map<String, dynamic> template;
  // The env/ directory is not in the exported public tree.
  final templateSkip = File('env/local.example.json').existsSync()
      ? false
      : 'env/local.example.json is not in this tree';

  setUpAll(() {
    build = File('tool/build.sh').readAsStringSync();
    final file = File('env/local.example.json');
    template = file.existsSync()
        ? jsonDecode(file.readAsStringSync()) as Map<String, dynamic>
        : <String, dynamic>{};
  });

  test(
    'every define the app reads is named in the template',
    skip: templateSkip,
    () {
      for (final entry in _defineSites.entries) {
        final source = File(entry.value).readAsStringSync();
        // Anti-vacuity: the name is really read where the map says it is.
        expect(
          source,
          contains("'${entry.key}'"),
          reason: '${entry.key} is no longer read in ${entry.value}',
        );
        expect(
          template.keys,
          contains(entry.key),
          reason: '${entry.key} is missing from env/local.example.json',
        );
      }
    },
  );

  test(
    'the template names keys and carries no secrets',
    skip: templateSkip,
    () {
      // A committed template that grew a real key would publish it. Only the
      // toggle, the explanatory field, and Google's AdMob test ids carry
      // content.
      for (final entry in template.entries) {
        if (entry.key == '_readme' || entry.key == 'ONEVPN_FAKE_PURCHASES') {
          continue;
        }
        if (_testIds.containsKey(entry.key)) {
          expect(entry.value, _testIds[entry.key], reason: entry.key);
          continue;
        }
        expect(
          entry.value,
          '',
          reason: '${entry.key} carries a value in the committed template',
        );
      }
      expect(template['_readme'], isA<String>());
      expect(template.keys, containsAll(_defineSites.keys));
    },
  );

  test('the app builds pass the define file when it exists', () {
    expect(build, contains('DEFINE_FILE=env/local.json'));
    expect(build, contains('--dart-define-from-file="\$DEFINE_FILE"'));
    // The build reads the file only when it exists. A checkout without the
    // file still builds.
    expect(build, contains('if [ -f "\$DEFINE_FILE" ]; then'));
  });

  test('a local app build passes the free nodes file in base64 after the '
      'define file', () {
    // The release build takes the value from its environment. Only --apk
    // and --ios read the developer file.
    expect(
      build,
      contains(
        'if { [ "\$MODE" = "--apk" ] || [ "\$MODE" = "--ios" ]; } && '
        '[ -f env/free-nodes.json ]; then\n'
        '  FREE_DEFINE_FILE="\$SCRATCH/free-nodes-define.json"\n'
        '  printf \'{"%s":"%s"}\\n\' ONEVPN_FREE_NODES '
        '"\$(base64 < env/free-nodes.json | tr -d \'\\n\')" \\\n'
        '    > "\$FREE_DEFINE_FILE"\n'
        '  DART_DEFINES+=(--dart-define-from-file="\$FREE_DEFINE_FILE")\n',
      ),
    );
    // A later file wins a key, so the free nodes file follows env/local.json.
    expect(
      build.indexOf('DART_DEFINES=(--dart-define-from-file="\$DEFINE_FILE")'),
      lessThan(build.indexOf('DART_DEFINES+=(')),
    );
  });

  test('the define file is passed ahead of the entry point', () {
    // The file flag comes first, so the explicit flags read last. Ordering
    // does not decide precedence.
    for (final command in const [
      '$_flutter build apk',
      '$_flutter build ios',
      '$_flutter build appbundle',
    ]) {
      final line = build
          .split('\n')
          .firstWhere((line) => _appBuild(line, command));
      expect(
        line.indexOf('DART_DEFINES'),
        lessThan(line.indexOf('-t ')),
        reason: '$command must pass the define file before the entry point',
      );
    }
  });

  test('the suite never takes the define file', () {
    // A developer's env/local.json can carry a real store key. Forwarding
    // it into the suite would make the gate answer differently on their
    // machine than on CI.
    final line = build
        .split('\n')
        .firstWhere((line) => line.trim().startsWith('$_flutter test'));

    expect(line, isNot(contains('DART_DEFINES')));
    expect(line, isNot(contains('dart-define')));
  });

  test('the app builds run the free nodes guard before they build', () {
    final lines = build.split('\n').map((line) => line.trim()).toList();
    final guard = lines.indexOf(
      '$_dart run tool/check_free_nodes.dart "\$DEFINE_FILE" '
      '\${FREE_DEFINE_FILE:+"\$FREE_DEFINE_FILE"} "\$MODE"',
    );

    expect(guard, greaterThan(1));
    // The guard runs for the three app builds and never for the suite. It
    // reads every define file the build passes, and the mode tells it
    // whether the build is the release.
    expect(
      lines[guard - 2],
      'if [ "\$MODE" = "--apk" ] || [ "\$MODE" = "--ios" ] || '
      '[ "\$MODE" = "--aab" ]; then',
    );
    for (final command in const [
      '$_flutter build apk',
      '$_flutter build ios',
      '$_flutter build appbundle',
    ]) {
      expect(
        lines.indexWhere((line) => _appBuild(line, command)),
        greaterThan(guard),
        reason: '$command must run after the free nodes guard',
      );
    }
  });

  test('the app builds run the failover domain guard before they build', () {
    final lines = build.split('\n').map((line) => line.trim()).toList();
    final guard = lines.indexOf(
      '$_dart run tool/check_failover_domains.dart "\$DEFINE_FILE" "\$MODE"',
    );

    expect(guard, greaterThan(1));
    // The guard runs for the three app builds and never for the suite. The
    // mode tells it whether the build is the release.
    expect(
      lines[guard - 2],
      'if [ "\$MODE" = "--apk" ] || [ "\$MODE" = "--ios" ] || '
      '[ "\$MODE" = "--aab" ]; then',
    );
    for (final command in const [
      '$_flutter build apk',
      '$_flutter build ios',
      '$_flutter build appbundle',
    ]) {
      expect(
        lines.indexWhere((line) => _appBuild(line, command)),
        greaterThan(guard),
        reason: '$command must run after the failover domain guard',
      );
    }
  });

  // The ignore rule lives in env/.gitignore, and env/ is not in the exported
  // public tree.
  test(
    'a real define file can never be committed',
    skip: File('env/.gitignore').existsSync()
        ? false
        : 'env/.gitignore is not in this tree',
    () {
      // The rule is a shape: deny everything under env/ and re-admit the one
      // template. A name nobody has thought of yet lands ignored with no
      // .gitignore edit.
      for (final name in const [
        'env/local.json',
        'env/free-nodes.json',
        'env/sandbox.json',
        'env/prod.json',
        'env/prod-ios.json',
        'env/whatever-the-next-one-is.json',
      ]) {
        expect(_ignores(name), isTrue, reason: '$name is not ignored');
      }
      // The names-only template is the one file that stays tracked.
      expect(_ignores('env/local.example.json'), isFalse);
      expect(File('env/local.example.json').existsSync(), isTrue);
    },
  );
}
