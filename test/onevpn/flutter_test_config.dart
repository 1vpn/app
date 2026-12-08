// The setup every test under test/onevpn runs in.

import 'dart:async';

import 'package:onexray/onevpn/catalogue/free_floor.dart';

import 'support/free_nodes_fixture.dart';

/// Installs the free locations fixture, then runs the test file.
///
/// The suite runs keyless, so without the fixture the free catalogue holds
/// the teasers alone. A test of that case clears the fixture itself.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugOneVpnFreeLocations = kTestFreeLocations;
  await testMain();
}
