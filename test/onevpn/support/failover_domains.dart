// The failover list the tests run against. The suite never takes the
// build's defines, so the build's list is empty in every test.

import 'package:flutter_test/flutter_test.dart';
import 'package:onexray/onevpn/net/failover_domains.dart';

/// A failover list for tests: the site's own domain first, then three
/// reserved names.
const kTestFailoverDomains = <String>[
  '1vpn.org',
  'second.test',
  'third.test',
  'fourth.test',
];

/// Sets [OneVpnFailoverDomains.all] to [domains] for every test in the
/// calling file, and restores the build's list after them.
///
/// Must run in `main` before any test reads the list: a transport built
/// earlier keeps the empty list.
void useTestFailoverDomains([List<String> domains = kTestFailoverDomains]) {
  setUpAll(() => OneVpnFailoverDomains.debugDomains = domains);
  tearDownAll(() => OneVpnFailoverDomains.debugDomains = null);
}
