// Whether the routing in use reads the default geodata pair. The automatic
// geodata refresh runs only when it does.

import 'package:onexray/service/connect/compiler.dart';
import 'package:onexray/service/connect/coordinator.dart';
import 'package:onexray/service/connect/routing/region_catalog.dart';
import 'package:onexray/service/connect/settings.dart';

/// Whether [connection] compiles routing that names a geoip or geosite
/// category.
///
/// All via VPN names none. Smart names one when it carries a direct region
/// or any of its built-in rules. Custom and Raw routing read as naming one,
/// since their rules can name any category.
bool oneVpnRoutingUsesGeoData(ConnectionSettings connection) {
  if (connection.expert) return true;
  return switch (connection.trafficMode) {
    TrafficMode.allVpn => false,
    TrafficMode.smart =>
      connection.smart.directRegions.isNotEmpty ||
          ConnectionCompiler.smartRules(
            connection.smart,
            const RegionCatalog.empty(),
          ).isNotEmpty,
    TrafficMode.custom => true,
  };
}

/// Whether the routing in use names a geoip or geosite category.
///
/// The routing in use is the running tunnel's configuration, or the stored
/// one when no runtime is known. [coordinator] defaults to the shared one.
/// An unreadable configuration reads as naming one.
Future<bool> oneVpnRoutingInUseUsesGeoData({
  ConnectionCoordinator? coordinator,
}) async {
  final source = coordinator ?? ConnectionCoordinator.instance;
  try {
    final configuration =
        source.state.value.runtime?.configuration ?? await source.configuration;
    return oneVpnRoutingUsesGeoData(configuration.connection);
  } catch (_) {
    return true;
  }
}
