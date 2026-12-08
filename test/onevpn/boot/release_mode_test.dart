// The release bundle mode of tool/build.sh, its signing script, and the
// version every app build carries.
//
// Every app build takes its version label from tool/release.env and its build
// number from RELEASE_BUILD in the environment, which `--aab` requires. `--aab`
// takes its defines from the environment. It refuses a bad store key, an empty
// connection or AdMob value, Google's sample AdMob ids and a malformed AdMob
// id before any tool starts. `--apk` and `--ios` keep the empty and sample
// fallbacks. A release signs with the upload config or stays unsigned. Only a
// release-type build that names `debug` signs with the debug config, and
// `--aab` refuses it. The bundle check counts signature entries from a whole
// listing, and a bundle that unzip cannot list stops the build. A tag push and
// a dispatch of one release candidate share one concurrency group.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _keystore = 'android/keystore/keystore.properties';

/// The release values `--aab` refuses when empty, each set to a placeholder.
/// The `test-` values pass the scrub.
const _required = <String, String>{
  'ONEVPN_UUID': 'test-uuid',
  'ONEVPN_PBK': 'test-pbk',
  'ONEVPN_SID': 'test-sid',
  'ONEVPN_FREE_NODES': 'test-nodes',
  'ONEVPN_FAILOVER_DOMAINS': 'example.com,example.net',
  'ONEVPN_ADMOB_APP_ID_ANDROID': 'test-app-id',
  'ONEVPN_ADMOB_INTERSTITIAL_ANDROID': 'test-unit',
};

/// Google's published AdMob test ids, which carry the sample publisher id.
const _sampleIds = <String, String>{
  'ONEVPN_ADMOB_APP_ID_ANDROID': 'ca-app-pub-3940256099942544~3347511713',
  'ONEVPN_ADMOB_INTERSTITIAL_ANDROID': 'ca-app-pub-3940256099942544/1033173712',
};

/// Runs `tool/build.sh` with [args], the store key [key], a build number and
/// the extra environment [env].
///
/// Each case here fails in the input checks, before any tool starts.
ProcessResult _build(
  List<String> args, {
  required String key,
  Map<String, String> env = const {},
}) => Process.runSync(
  'bash',
  ['tool/build.sh', ...args],
  environment: {'ONEVPN_RC_SDK_KEY': key, 'RELEASE_BUILD': '3000101', ...env},
);

/// [path] with `//` and `#` comment lines dropped.
String _code(String path) =>
    File(path)
        .readAsLinesSync()
        .where((line) => !RegExp(r'^\s*(//|#)').hasMatch(line))
        .join('\n');

/// Whether zip and unzip are installed. The bundle check cases build bundles
/// with zip, and the check lists them with unzip.
final _hasZipTools = ['zip', 'unzip'].every(
  (tool) => Process.runSync('bash', ['-c', 'command -v $tool']).exitCode == 0,
);

/// Runs the bundle check of tool/build.sh under the signing [signing], on a
/// bundle that holds [entries]. Null [entries] stands for a file that unzip
/// cannot list. [shims] is a directory put first on PATH.
ProcessResult _checkBundle(
  String signing,
  List<String>? entries, {
  String? shims,
}) {
  final build = File('tool/build.sh').readAsStringSync();
  const open = '  # A signature block entry marks a signed bundle.';
  const close = '  echo "built \$AAB';
  final start = build.indexOf(open);
  final end = build.indexOf(close, start);
  expect(start, isNonNegative, reason: 'the start of the bundle check');
  expect(end, greaterThan(start), reason: 'the end of the bundle check');
  final dir = Directory.systemTemp.createTempSync('bundle_check_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final aab = File('${dir.path}/app-release.aab');
  if (entries == null) {
    aab.writeAsStringSync('not a zip archive');
  } else {
    final tree = Directory('${dir.path}/tree')..createSync();
    for (final entry in entries) {
      File('${tree.path}/$entry')
        ..createSync(recursive: true)
        ..writeAsStringSync(entry);
    }
    final zip = Process.runSync('zip', [
      '-q',
      '-r',
      aab.path,
      '.',
    ], workingDirectory: tree.path);
    expect(zip.exitCode, 0, reason: '${zip.stderr}');
  }
  final script = File('${dir.path}/check.sh')
    ..writeAsStringSync(
      'set -euo pipefail\n'
      'SIGNING=$signing\n'
      "AAB='${aab.path}'\n"
      '${build.substring(start, end)}'
      'echo "checked \$SIGNATURES"\n',
    );
  final path = Platform.environment['PATH'] ?? '';
  return Process.runSync(
    'bash',
    [script.path],
    environment: {'PATH': shims == null ? path : '$shims:$path'},
  );
}

void main() {
  group('release inputs', () {
    test('tool/release.env holds the version label and the two certificate '
        'pins, the environment the build number', () {
      final values = {
        for (final line in File('tool/release.env').readAsLinesSync())
          if (line.contains('=') && !line.startsWith('#'))
            line.split('=').first: line.split('=').last,
      };
      expect(values.keys.toSet(), {
        'RELEASE_VERSION',
        'UPLOAD_CERT_SHA256',
        'PLAY_CERT_SHA256',
      });
      expect(values['RELEASE_VERSION'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
      // The upload certificate's fingerprint is public: 64 lowercase hex
      // characters, never all zeros. The empty value stays accepted until a
      // maintainer commits the fingerprint; the sign job refuses it, and the
      // pattern tightens to require the value in that commit.
      expect(
        values['UPLOAD_CERT_SHA256'],
        matches(RegExp(r'^([0-9a-f]{64})?$')),
      );
      expect(values['UPLOAD_CERT_SHA256'], isNot(matches(RegExp(r'^0{64}$'))));
      // The Play app signing certificate's fingerprint, the same form. The
      // play job refuses the empty value.
      expect(values['PLAY_CERT_SHA256'], matches(RegExp(r'^([0-9a-f]{64})?$')));
      expect(values['PLAY_CERT_SHA256'], isNot(matches(RegExp(r'^0{64}$'))));
      // The release mode refuses to start without the build number.
      final result = _build(
        ['--aab'],
        key: 'goog_placeholder',
        env: {..._required, 'RELEASE_BUILD': ''},
      );
      expect(result.exitCode, 2);
      expect(result.stderr, contains('RELEASE_BUILD is not set'));
      // A RELEASE_BUILD line in tool/release.env stops the build, so it never
      // replaces the number from the environment. The input checks run on a
      // scratch tree whose release.env carries the line.
      final build = File('tool/build.sh').readAsStringSync();
      final start = build.indexOf('ENV_RELEASE_BUILD="\${RELEASE_BUILD:-}"\n');
      expect(start, isNonNegative, reason: 'the start of the input checks');
      final end = build.indexOf('\nfi\n', start);
      expect(
        build.indexOf('. tool/release.env', start),
        lessThan(build.indexOf('RELEASE_BUILD="\$ENV_RELEASE_BUILD"', start)),
      );
      final tree = Directory.systemTemp.createTempSync('release_env_');
      addTearDown(() => tree.deleteSync(recursive: true));
      File('${tree.path}/tool/release.env')
        ..createSync(recursive: true)
        ..writeAsStringSync('RELEASE_VERSION=3.0.1\nRELEASE_BUILD=1003\n');
      final script = File('${tree.path}/check.sh')
        ..writeAsStringSync(
          'set -euo pipefail\nMODE=--aab\n'
          '${build.substring(start, end + 4)}'
          'echo "build \$RELEASE_BUILD"\n',
        );
      final stale = Process.runSync(
        'bash',
        [script.path],
        workingDirectory: tree.path,
        environment: {'RELEASE_BUILD': '3000101'},
      );
      expect(stale.exitCode, 2);
      expect(stale.stdout, isEmpty);
      expect(stale.stderr, contains('tool/release.env sets RELEASE_BUILD'));
      File('${tree.path}/tool/release.env')
          .writeAsStringSync('RELEASE_VERSION=3.0.1\n');
      final clean = Process.runSync(
        'bash',
        [script.path],
        workingDirectory: tree.path,
        environment: {'RELEASE_BUILD': '3000101'},
      );
      expect(clean.exitCode, 0, reason: '${clean.stderr}');
      expect(clean.stdout, 'build 3000101\n');
    });

    test('the mode never reads env/local.json', () {
      final build = File('tool/build.sh').readAsStringSync();
      // The define file is replaced before the read, inside the mode guard.
      expect(
        build,
        contains(
          'if [ "\$MODE" = "--aab" ]; then\n'
          '  DEFINE_FILE="\$SCRATCH/release-defines.json"\n'
          '  write_release_defines > "\$DEFINE_FILE"\n'
          'fi\n'
          'if [ -f "\$DEFINE_FILE" ]; then',
        ),
      );
      expect(build, contains('{"ONEVPN_FAKE_PURCHASES":false'));
      for (final name in const [
        'ONEVPN_RC_SDK_KEY',
        'ONEVPN_UUID',
        'ONEVPN_PBK',
        'ONEVPN_SID',
        'ONEVPN_FREE_NODES',
        'ONEVPN_FAILOVER_DOMAINS',
        'ONEVPN_ADMOB_APP_ID_ANDROID',
        'ONEVPN_ADMOB_INTERSTITIAL_ANDROID',
      ]) {
        expect(build, contains(name));
      }
    });

    test('the failover list sheds whitespace before the checks', () {
      // The statement runs alone in bash with the value in its environment.
      final build = File('tool/build.sh').readAsStringSync();
      const open = '  ONEVPN_FAILOVER_DOMAINS="\$(printf';
      final start = build.indexOf(open);
      expect(start, isNonNegative, reason: 'the start of the statement');
      final end = build.indexOf(')"\n', start) + 3;
      expect(
        start,
        lessThan(build.indexOf('for name in ONEVPN_UUID ONEVPN_PBK')),
        reason: 'the trim runs before the empty refusal',
      );
      for (final (value, trimmed) in const [
        (' a.example.com , b.example.net\n', 'a.example.com,b.example.net'),
        (
          '\ta.example.com,\r\nb.example.net\n\n',
          'a.example.com,b.example.net',
        ),
        ('A.example.com,b.example.net', 'A.example.com,b.example.net'),
        ('a.exam ple.test', 'a.exam ple.test'),
        (' \n\t', ''),
      ]) {
        final result = Process.runSync(
          'bash',
          [
            '-c',
            'set -euo pipefail\n${build.substring(start, end)}'
                r'printf "[%s]" "$ONEVPN_FAILOVER_DOMAINS"',
          ],
          environment: {'ONEVPN_FAILOVER_DOMAINS': value},
        );
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, '[$trimmed]', reason: value);
      }
      // A value of whitespace alone is refused as empty.
      final refused = _build(
        ['--aab'],
        key: 'goog_placeholder',
        env: {..._required, 'ONEVPN_FAILOVER_DOMAINS': ' \n\t'},
      );
      expect(refused.exitCode, 4);
      expect(refused.stderr, contains('ONEVPN_FAILOVER_DOMAINS is empty'));
    });

    test('the free nodes value sheds spaces, tabs and line breaks before the '
        'checks', () {
      // The statement runs alone in bash with the value in its environment.
      final build = File('tool/build.sh').readAsStringSync();
      const open = '  free_nodes="\$(printf';
      // The assignment back to the release name ends the statements.
      const close = '="\$free_nodes"\n';
      final start = build.indexOf(open);
      expect(start, isNonNegative, reason: 'the start of the statements');
      final end = build.indexOf(close, start) + close.length;
      expect(end, greaterThan(close.length), reason: 'the assignment');
      expect(
        end,
        lessThan(build.indexOf('for name in ONEVPN_UUID ONEVPN_PBK')),
        reason: 'the strip runs before the empty refusal',
      );
      for (final (value, stripped) in const [
        ('dGVzdC1ub2Rlcw==', 'dGVzdC1ub2Rlcw=='),
        (' dGVzdC1u\nb2Rlcw==\n', 'dGVzdC1ub2Rlcw=='),
        ('\tdGVzdC1u\r\nb2Rl cw==', 'dGVzdC1ub2Rlcw=='),
        (' \n\t', ''),
      ]) {
        final result = Process.runSync(
          'bash',
          [
            '-c',
            'set -euo pipefail\n${build.substring(start, end)}'
                r'printf "[%s]" "$ONEVPN_FREE_NODES"',
          ],
          environment: {'ONEVPN_FREE_NODES': value},
        );
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, '[$stripped]', reason: value);
      }
      // A value of whitespace alone is refused as empty. The name stays
      // apart from the value, so the scrub reads no labelled value here.
      const name = 'ONEVPN_FREE_NODES';
      final refused = _build(
        ['--aab'],
        key: 'goog_placeholder',
        env: {..._required, name: ' \n\t'},
      );
      expect(refused.exitCode, 4);
      expect(refused.stderr, contains('$name is empty'));
    });
  });

  group('version', () {
    test('one reader takes tool/release.env for every app build', () {
      final build = File('tool/build.sh').readAsStringSync();
      expect(
        build,
        contains(
          'if [ "\$MODE" = "--apk" ] || [ "\$MODE" = "--ios" ] || '
          '[ "\$MODE" = "--aab" ]; then\n'
          '  . tool/release.env\n',
        ),
      );
      expect(
        RegExp(r'tool/release\.env\n').allMatches(_code('tool/build.sh')),
        hasLength(1),
      );
    });

    test('every app build passes the version from tool/release.env', () {
      final lines = File('tool/build.sh').readAsLinesSync();
      for (final command in const [
        'build apk',
        'build ios',
        'build appbundle',
      ]) {
        final start = lines.indexWhere(
          (line) =>
              line.trim().startsWith('flutter ') &&
              line.contains(command) &&
              !line.contains('--config-only'),
        );
        expect(start, isNonNegative, reason: command);
        var end = start;
        while (lines[end].endsWith('\\')) {
          end++;
        }
        final invocation = lines.sublist(start, end + 1).join('\n');
        expect(
          invocation,
          contains('--build-name "\$RELEASE_VERSION"'),
          reason: command,
        );
        expect(
          invocation,
          contains('--build-number "\$RELEASE_BUILD"'),
          reason: command,
        );
      }
    });

    test('the debug apk stays a debug build', () {
      final line = File('tool/build.sh').readAsLinesSync().firstWhere(
        (line) =>
            line.trim().startsWith('flutter ') &&
            line.contains('build apk') &&
            !line.contains('--config-only'),
      );
      expect(line, contains('--debug'));
      expect(line, isNot(contains('--release')));
    });
  });

  group('refusals', () {
    test('an empty store key fails the build', () {
      final result = _build(['--aab'], key: '');
      expect(result.exitCode, 4);
      expect(result.stderr, contains('ONEVPN_RC_SDK_KEY is empty'));
    });

    test('a test store key fails the build', () {
      final result = _build(['--aab'], key: 'test_placeholder');
      expect(result.exitCode, 4);
      expect(result.stderr, contains('ONEVPN_RC_SDK_KEY is a test key'));
    });

    test('an empty connection or AdMob value fails and names it', () {
      for (final name in _required.keys) {
        final result = _build(
          ['--aab'],
          key: 'goog_placeholder',
          env: {..._required, name: ''},
        );
        expect(result.exitCode, 4, reason: name);
        expect(result.stderr, contains('$name is empty'), reason: name);
      }
    });

    test('an AdMob id with the sample publisher id fails and names it', () {
      for (final MapEntry(key: name, value: id) in _sampleIds.entries) {
        final result = _build(
          ['--aab'],
          key: 'goog_placeholder',
          env: {..._required, name: id},
        );
        expect(result.exitCode, 4, reason: name);
        expect(
          result.stderr,
          contains("$name is Google's sample id"),
          reason: name,
        );
      }
    });

    test('an AdMob id of the wrong shape fails and names it', () {
      // Shaped like a real publisher's ids. The digits are made up. The ids
      // are built at run time, so this file never holds one for the scrub.
      final publisher = '1' * 16;
      final appId = 'ca-app-pub-$publisher~${'2' * 10}';
      final unitId = 'ca-app-pub-$publisher/${'3' * 10}';
      for (final (name, value, message) in [
        ('ONEVPN_ADMOB_APP_ID_ANDROID', unitId, 'not an AdMob app id'),
        ('ONEVPN_ADMOB_INTERSTITIAL_ANDROID', appId, 'not an AdMob ad unit id'),
      ]) {
        final result = _build(
          ['--aab'],
          key: 'goog_placeholder',
          env: {
            ..._required,
            'ONEVPN_ADMOB_APP_ID_ANDROID': appId,
            'ONEVPN_ADMOB_INTERSTITIAL_ANDROID': unitId,
            name: value,
          },
        );
        expect(result.exitCode, 4, reason: name);
        expect(result.stderr, contains('$name is $message'), reason: name);
      }
    });

    test(
      'only the release mode refuses an empty, sample or malformed value',
      () {
        final build = File('tool/build.sh').readAsStringSync();
        const open = 'if [ "\$MODE" = "--aab" ]; then\n  # The store SDK';
        final start = build.indexOf(open);
        expect(start, isNonNegative);
        final guard = build.substring(start, build.indexOf('\nfi\n', start));
        final code = _code('tool/build.sh');
        for (final refusal in const [
          r'echo "refusing the release build: $name is empty"',
          'ca-app-pub-3940256099942544*)',
          'is not an AdMob app id',
          'is not an AdMob ad unit id',
        ]) {
          // The one refusal sits in the `--aab` guard, so `--apk` and `--ios`
          // stay lenient.
          expect(guard, contains(refusal));
          expect(refusal.allMatches(code), hasLength(1), reason: refusal);
        }
        for (final name in _required.keys) {
          expect(guard, contains(name));
        }
      },
    );

    test(
      'a signed build without the keystore properties fails',
      () {
        final result = _build(['--aab', '--signed'], key: 'goog_placeholder');
        expect(result.exitCode, 4);
        expect(result.stderr, contains('$_keystore is missing'));
      },
      // With the file present, this case would run a full build.
      skip: File(_keystore).existsSync() ? '$_keystore is present' : false,
    );

    test('an argument naming the signing fails the build', () {
      final result = _build([
        '--aab',
        '-Ponevpn-release-signing=debug',
      ], key: 'goog_placeholder');
      expect(result.exitCode, 2);
      expect(result.stderr, contains('only --aab takes --signed'));
    });

    test('the debug signing from the environment fails the build', () {
      for (final (name, value) in const [
        ('ORG_GRADLE_PROJECT_onevpn-release-signing', 'debug'),
        ('GRADLE_OPTS', '-Dorg.gradle.project.onevpn-release-signing=debug'),
        ('JAVA_OPTS', '-Dorg.gradle.project.onevpn-release-signing=debug'),
        (
          'JAVA_TOOL_OPTIONS',
          '-Dorg.gradle.project.onevpn-release-signing=debug',
        ),
      ]) {
        final result = _build(
          ['--aab'],
          key: 'goog_placeholder',
          env: {name: value},
        );
        expect(result.exitCode, 4, reason: name);
        expect(
          result.stderr,
          contains('$name sets onevpn-release-signing'),
          reason: name,
        );
      }
    });

    test('the debug signing from the user gradle.properties fails', () {
      final home = Directory.systemTemp.createTempSync('gradle-home');
      addTearDown(() => home.deleteSync(recursive: true));
      final properties = File('${home.path}/gradle.properties')
        ..writeAsStringSync('onevpn-release-signing=debug\n');
      final result = _build(
        ['--aab'],
        key: 'goog_placeholder',
        env: {'GRADLE_USER_HOME': home.path},
      );
      expect(result.exitCode, 4);
      expect(
        result.stderr,
        contains('${properties.path} sets onevpn-release-signing'),
      );
    });

    test('only the release mode takes --signed', () {
      final result = _build(['--apk', '--signed'], key: '');
      expect(result.exitCode, 2);
      expect(result.stderr, contains('only --aab takes --signed'));
    });
  });

  group('signing', () {
    test('the app module applies the release signing script last', () {
      final gradle = _code('android/app/build.gradle.kts');
      const apply = 'apply(from = "../../tool/release_signing.gradle")';
      expect(gradle, contains(apply));
      expect(gradle.indexOf(apply), greaterThan(gradle.indexOf('buildTypes')));
    });

    test('the release signing script selects debug only by name', () {
      final script = _code('tool/release_signing.gradle');
      expect(script, contains('release.signingConfig = upload'));
      expect(script, contains('release.signingConfig = null'));
      // The one debug selection sits under the `debug` case.
      expect(
        script,
        contains(
          "    case 'debug':\n"
          "        release.signingConfig = android.signingConfigs.getByName('debug')\n"
          '        break\n',
        ),
      );
      expect(RegExp('debug').allMatches(script), hasLength(3));
      // Absent keeps the upload-or-unsigned default.
      expect(
        script,
        contains("    case '':\n        release.signingConfig = upload\n"),
      );
      expect(script, contains('default:\n        throw new GradleException('));
    });

    test('the mode never passes the debug signing', () {
      final build = File('tool/build.sh').readAsStringSync();
      expect(build, contains('  SIGNING=none\n'));
      expect(build, contains('  [ "\$SIGNED" = "true" ] && SIGNING=upload\n'));
      expect(_code('tool/build.sh'), isNot(contains('SIGNING=debug')));
    });

    test('the mode passes the signing to Gradle and checks the bundle', () {
      final build = File('tool/build.sh').readAsStringSync();
      expect(
        build,
        contains('--android-project-arg "onevpn-release-signing=\$SIGNING"'),
      );
      expect(build, contains('the unsigned build carries a signature'));
      expect(build, contains('the signed build carries no signature'));
    });

    test('the script runs under errexit, nounset and pipefail', () {
      // The bundle check stops on a failed count only under errexit.
      final first = File('tool/build.sh').readAsLinesSync().firstWhere(
        (line) => line.trim().isNotEmpty && !line.startsWith('#'),
      );
      expect(first, 'set -euo pipefail');
    });

    group('the bundle check', () {
      const content = [
        'META-INF/MANIFEST.MF',
        'base/manifest/AndroidManifest.xml',
      ];
      const signed = [...content, 'META-INF/UPLOAD.RSA'];

      test('passes an unsigned bundle without a signature', () {
        final result = _checkBundle('none', content);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, 'checked 0\n');
      });

      test('passes a signed bundle with a signature', () {
        final result = _checkBundle('upload', signed);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, 'checked 1\n');
      });

      test('fails an unsigned bundle with a signature', () {
        final result = _checkBundle('none', signed);
        expect(result.exitCode, 1);
        expect(
          result.stderr,
          contains('the unsigned build carries a signature'),
        );
      });

      test('fails a signed bundle without a signature', () {
        final result = _checkBundle('upload', content);
        expect(result.exitCode, 1);
        expect(
          result.stderr,
          contains('the signed build carries no signature'),
        );
      });

      test('stops on a bundle that unzip cannot list, for either signing', () {
        for (final signing in const ['none', 'upload']) {
          final result = _checkBundle(signing, null);
          expect(result.exitCode, 1, reason: signing);
          expect(result.stdout, isEmpty, reason: signing);
          expect(
            result.stderr,
            contains('cannot list the entries of the bundle: '),
            reason: signing,
          );
        }
      });

      test('stops when grep fails while it counts', () {
        final shims = Directory.systemTemp.createTempSync('bundle_check_bin_');
        addTearDown(() => shims.deleteSync(recursive: true));
        final grep = File('${shims.path}/grep')
          ..writeAsStringSync('#!/bin/sh\nexit 2\n');
        Process.runSync('chmod', ['+x', grep.path]);
        final result = _checkBundle('none', content, shims: shims.path);
        expect(result.exitCode, isNot(0));
        expect(result.stdout, isEmpty);
        expect(result.stderr, isNot(contains('cannot list')));
      });
    }, skip: _hasZipTools ? false : 'zip or unzip is not installed');
  });

  // .github/workflows/release.yml is not in the exported public tree.
  final releaseWorkflowSkip = File('.github/workflows/release.yml').existsSync()
      ? false
      : '.github/workflows/release.yml is not in this tree';

  group('release workflow', () {
    test(
      'a push and a dispatch of one candidate share one group',
      skip: releaseWorkflowSkip,
      () {
        final workflow = File('.github/workflows/release.yml')
            .readAsStringSync();
        // A tag push names the candidate by its tag name. A dispatch names it in
        // the tag input. Both key the group on the bare tag. A dry run takes a
        // group of its own, so it never replaces a pending tag-push run.
        expect(
          workflow,
          contains(
            'concurrency:\n'
            "  group: \${{ inputs.dry_run && format('release-dry-run-{0}', "
            "inputs.tag) || format('release-{0}', inputs.tag || "
            'github.ref_name) }}\n'
            '  cancel-in-progress: false\n',
          ),
        );
      },
    );
  });
}
