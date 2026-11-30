// The format of the build-time failover domain list.
//
// The define is a comma-separated list of bare hostnames in priority order.
// The first entry is the primary. The parse trims whitespace around the whole
// value and around each entry, and lower-cases each entry. Every other
// deviation rejects the whole value. This file imports no Flutter library, so
// the build guard and the app read the value with the same parse.

/// A parsed failover domain list: the domains, or the reasons it was rejected.
class OneVpnFailoverDomainList {
  const OneVpnFailoverDomainList._({
    required this.domains,
    required this.rejected,
  });

  /// Parses [raw]. Never throws.
  ///
  /// A value that is empty after trimming yields no domain and no rejection.
  /// Any rejected entry yields no domain at all. Each entry must be a bare
  /// hostname of at least two labels, at most 253 characters long. Each label
  /// holds letters, digits and inner hyphens, at most 63 characters. The last
  /// label starts with a letter, so an IP literal never passes. An empty
  /// entry, a duplicate, a scheme, a path, a port and a wildcard each reject
  /// the entry.
  static OneVpnFailoverDomainList parse(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return const OneVpnFailoverDomainList._(domains: [], rejected: []);
    }
    final domains = <String>[];
    final rejected = <String>[];
    for (final (index, part) in value.split(',').indexed) {
      final entry = part.trim().toLowerCase();
      final position = 'entry ${index + 1}';
      if (entry.isEmpty) {
        rejected.add('$position is empty');
      } else if (!_isHostname(entry)) {
        rejected.add('$position is not a bare hostname');
      } else if (domains.contains(entry)) {
        rejected.add('$position repeats entry ${domains.indexOf(entry) + 1}');
      } else {
        domains.add(entry);
      }
    }
    return OneVpnFailoverDomainList._(
      domains: List<String>.unmodifiable(rejected.isEmpty ? domains : []),
      rejected: List<String>.unmodifiable(rejected),
    );
  }

  /// The domains in priority order. Empty when the value is empty or
  /// [rejected] names any entry.
  final List<String> domains;

  /// One line per rejected entry. Each line names the entry by its position,
  /// never by its text.
  final List<String> rejected;

  static bool _isHostname(String entry) =>
      entry.length <= 253 &&
      _hostname.hasMatch(entry) &&
      entry.split('.').every((label) => label.length <= 63);
}

/// A lowercase hostname of two or more labels. The last label starts with a
/// letter.
final _hostname = RegExp(
  r'^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z](?:[a-z0-9-]*[a-z0-9])?$',
);
