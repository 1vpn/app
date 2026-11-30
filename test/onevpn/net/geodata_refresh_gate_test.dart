// Pins the geodata refresh gate. The automatic refresh runs only while the
// routing in use names a geoip or geosite category. All via VPN compiles
// none, so it fetches nothing, at the first connect or at the interval. A
// picked region compiles them, and it refreshes as before. A switch from All
// via VPN to a region applies without a download, from the installed files.
// The next scheduled check then refreshes. The shared backoff carries the
// gate, and the manual tray update stays outside it.

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/core/db/database/database.dart';
import 'package:onexray/core/pigeon/messages.g.dart';
import 'package:onexray/onevpn/app/held_tunnel.dart';
import 'package:onexray/onevpn/handover/handover.g.dart';
import 'package:onexray/onevpn/net/geodata_refresh_backoff.dart';
import 'package:onexray/onevpn/net/geodata_refresh_gate.dart';
import 'package:onexray/onevpn/routing/direct_regions_apply.dart';
import 'package:onexray/service/connect/compiler.dart';
import 'package:onexray/service/connect/coordinator.dart';
import 'package:onexray/service/connect/runtime.dart';
import 'package:onexray/service/connect/runtime_host.dart';
import 'package:onexray/service/connect/settings.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/compiler_fixtures.dart';
import '../support/reload_fakes.dart';

final _geoData = RegExp(r'geo(ip|site):', caseSensitive: false);

ConnectionConfiguration _allVpn() => ConnectionConfiguration(
  connection: ConnectionSettings(trafficMode: TrafficMode.allVpn),
);

ConnectionConfiguration _region(String code) =>
    OneVpnDirectRegionsApplyService.nextConfiguration(_allVpn(), code);

String _compile(ConnectionSettings settings) => ConnectionCompiler.compile(
  settings: settings,
  entries: [compilerNode(1)],
  regions: compilerCatalog,
  options: compilerOptions(),
).xrayJson;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime.utc(2026, 11, 25, 9);
  late DateTime now;
  late int refreshes;

  Future<void> refresh() async => refreshes++;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    now = start;
    refreshes = 0;
  });

  group('the gate follows the compiled routing on Android', () {
    final cases = <String, (ConnectionSettings, bool)>{
      'All via VPN': (_allVpn().connection, false),
      'a picked region': (_region('CN').connection, true),
      'smart with no region and the stored switches': (
        ConnectionSettings(trafficMode: TrafficMode.smart),
        true,
      ),
      'smart with no region and every switch off': (
        ConnectionSettings(
          trafficMode: TrafficMode.smart,
          smart: SmartRoutingSettings(
            directPrivate: false,
            directApple: false,
            directWindows: false,
          ),
        ),
        false,
      ),
    };
    for (final MapEntry(key: name, value: (settings, uses)) in cases.entries) {
      test(name, () {
        expect(_geoData.hasMatch(_compile(settings)), uses);
        expect(oneVpnRoutingUsesGeoData(settings), uses);
      });
    }

    test('a picked region compiles its own geosite and geoip categories', () {
      final json = _compile(_region('CN').connection);
      expect(json, contains('geosite:CN'));
      expect(json, contains('geoip:CN'));
    });

    test('custom and Raw routing read as naming geodata', () {
      expect(
        oneVpnRoutingUsesGeoData(
          ConnectionSettings(trafficMode: TrafficMode.custom),
        ),
        isTrue,
      );
      expect(
        oneVpnRoutingUsesGeoData(ConnectionSettings(expert: true)),
        isTrue,
      );
    });
  });

  group('the automatic refresh', () {
    test('All via VPN fetches nothing at the first connect or at the '
        'interval', () async {
      final backoff = OneVpnGeoDataBackoff(
        now: () => now,
        usesGeoData: () async => oneVpnRoutingUsesGeoData(_allVpn().connection),
      );
      for (final later in const [
        Duration.zero,
        Duration(hours: 1),
        Duration(hours: 72),
        Duration(hours: 144),
      ]) {
        now = start.add(later);
        await backoff.run(refresh);
      }
      expect(refreshes, 0);
      expect(
        await SharedPreferencesAsync().getInt(
          OneVpnGeoDataBackoff.notBeforeKey,
        ),
        isNull,
      );
    });

    test('a picked region refreshes at the first connect and at the '
        'interval, as before', () async {
      final backoff = OneVpnGeoDataBackoff(
        now: () => now,
        usesGeoData: () async =>
            oneVpnRoutingUsesGeoData(_region('CN').connection),
      );
      await backoff.run(refresh);
      now = start.add(const Duration(hours: 72));
      await backoff.run(refresh);
      expect(refreshes, 2);
    });

    test('a picked region keeps the failure backoff', () async {
      final backoff = OneVpnGeoDataBackoff(
        now: () => now,
        usesGeoData: () async => true,
      );
      await expectLater(
        backoff.run(() async {
          refreshes++;
          throw const SocketException('unreachable');
        }),
        throwsA(isA<SocketException>()),
      );
      now = start.add(const Duration(hours: 23));
      await backoff.run(refresh);
      expect(refreshes, 1);
    });

    test('the shared backoff gates on the routing in use', () {
      expect(
        identical(
          OneVpnGeoDataBackoff.instance.usesGeoData,
          oneVpnRoutingInUseUsesGeoData,
        ),
        isTrue,
      );
    });

    test('the manual tray update runs outside the gate', () {
      final tray = File('lib/service/shared/menu/tray/service.dart')
          .readAsStringSync();
      expect(tray, contains('await GeoDataService().updateDefaults();'));
      expect(tray, isNot(contains('OneVpnGeoDataBackoff')));
    });
  });

  group('the routing in use', () {
    late AppDatabase db;
    late ConnectionCoordinator coordinator;
    late FakeReloadHost host;
    ConnectionRuntime? running;
    ConnectionRuntime? prepared;
    var status = VpnStatus.connected;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      running = reloadRuntime(_allVpn(), metricsPort: '18001');
      prepared = null;
      status = VpnStatus.connected;
      host = FakeReloadHost();
      coordinator = ConnectionCoordinator(
        database: db,
        readRuntime: () async => running,
        inspect: (_) async => HostConnection(status, runtime: running),
      );
      addTearDown(coordinator.dispose);
      await coordinator.initialize(observe: false);
      await db.connectionConfigDao.commit(
        configurationJson: _allVpn().encode(),
      );
    });

    Future<bool> inUse() =>
        oneVpnRoutingInUseUsesGeoData(coordinator: coordinator);

    test('is the running tunnel over the store', () async {
      await db.connectionConfigDao.commit(
        configurationJson: _region('CN').encode(),
      );
      expect(coordinator.state.value.runtime, isNotNull);
      expect(await inUse(), isFalse);
    });

    test('is the store when no tunnel runs', () async {
      running = null;
      status = VpnStatus.disconnected;
      await coordinator.refresh();
      expect(coordinator.state.value.runtime, isNull);
      expect(await inUse(), isFalse);
      await db.connectionConfigDao.commit(
        configurationJson: _region('CN').encode(),
      );
      expect(await inUse(), isTrue);
    });

    test('a switch from All via VPN to a region applies with no download, '
        'and the next check refreshes', () async {
      final backoff = OneVpnGeoDataBackoff(now: () => now, usesGeoData: inUse);
      // The first connect under All via VPN fetches nothing.
      await backoff.run(refresh);
      expect(refreshes, 0);

      host.onReload = (_) async {
        running = prepared;
        return ReloadResult.applied;
      };
      final outcome =
          await OneVpnDirectRegionsApplyService(
            coordinator: coordinator,
            held: OneVpnHeldTunnel(read: () async => false, supported: true),
            reloadPolicy: fakeReloadPolicy(
              host: host,
              prepare: (next) =>
                  prepared = reloadRuntime(next, metricsPort: '18002'),
            ),
          ).apply(
            regionCode: 'CN',
            confirmReconnect: () async => throw StateError('no reconnect'),
          );

      // The switch lands in place and waits on no download.
      expect(outcome, OneVpnDirectRegionsOutcome.applied);
      expect(host.requests, hasLength(1));
      expect(refreshes, 0);
      final connection =
          coordinator.state.value.runtime!.configuration.connection;
      expect(connection.smart.directRegions, ['CN']);
      // The picked region compiles its categories with no refresh run.
      expect(_compile(connection), contains('geosite:CN'));

      // The next scheduled check refreshes on the usual schedule.
      now = start.add(const Duration(hours: 1));
      await backoff.run(refresh);
      expect(refreshes, 1);
    });
  });
}
