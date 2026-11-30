/// The product's failover domains, in priority order.
///
/// Several names serve the same infrastructure, because some networks block
/// the service by name. The liveness probe's `/ping/` URLs and the account
/// API's request URLs both derive from this list. The list lives here once,
/// so a new domain reaches both. The account API walks the list in this
/// order.
///
/// The names arrive at build time through the `ONEVPN_FAILOVER_DOMAINS`
/// define, so the source tree holds none of them. The list gives domain
/// diversity against per-name blocking, DNS poisoning, and SNI filtering of a
/// name. It gives no network path diversity.
library;

import 'package:flutter/foundation.dart';
import 'package:onexray/onevpn/net/failover_domain_list.dart';

/// The failover domain list, and the only place lib reads it.
abstract final class OneVpnFailoverDomains {
  /// In priority order. The first entry is the primary. The rest are the
  /// censorship fallbacks and are otherwise identical.
  ///
  /// Empty when the build sets no value or a value that
  /// [OneVpnFailoverDomainList.parse] rejects. The account API then has no
  /// domain to dial and every call ends unreachable. A release build always
  /// carries a clean, non-empty value: the build guard fails it otherwise.
  static List<String> get all => _override ?? _built;

  static final List<String> _built = OneVpnFailoverDomainList.parse(
    const String.fromEnvironment('ONEVPN_FAILOVER_DOMAINS'),
  ).domains;

  static List<String>? _override;

  /// Replaces [all] with [domains] in a test. Null restores the build's list.
  @visibleForTesting
  static set debugDomains(List<String>? domains) =>
      _override = domains == null ? null : List<String>.unmodifiable(domains);
}
