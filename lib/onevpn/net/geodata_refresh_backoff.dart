// The geodata refresh's gate and failure backoff. The routing in use and one
// stored "not before" time are the whole of its state.

import 'package:onexray/core/tools/logger.dart';
import 'package:onexray/onevpn/net/geodata_refresh_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How long the geodata refresh waits after a failed download.
const Duration kOneVpnGeoDataRetryAfter = Duration(hours: 24);

/// Gates the automatic geodata refresh on the routing in use and after a
/// failure.
///
/// A refresh while [usesGeoData] answers false is skipped. A failed refresh
/// stores a "not before" time [retryAfter] ahead. Every refresh before that
/// time is skipped. A refresh that succeeds clears it. The refresh cadence
/// is otherwise the caller's.
class OneVpnGeoDataBackoff {
  OneVpnGeoDataBackoff({
    SharedPreferencesAsync? preferences,
    DateTime Function()? now,
    this.retryAfter = kOneVpnGeoDataRetryAfter,
    this.usesGeoData,
  }) : _preferences = preferences ?? SharedPreferencesAsync(),
       _now = now ?? DateTime.now;

  /// The backoff the data update service consults. It refreshes only while
  /// the routing in use names geodata.
  static final instance = OneVpnGeoDataBackoff(
    usesGeoData: oneVpnRoutingInUseUsesGeoData,
  );

  final SharedPreferencesAsync _preferences;
  final DateTime Function() _now;

  /// The wait after a failed refresh.
  final Duration retryAfter;

  /// Answers whether the routing in use reads geodata, read at each refresh.
  /// A false answer skips the refresh and leaves the stored time as it is.
  /// Null runs every refresh the stored time allows.
  final Future<bool> Function()? usesGeoData;

  /// The fork's own key. It holds the "not before" time in milliseconds
  /// since the epoch in UTC.
  static const notBeforeKey = 'onevpn.geodataRefreshNotBefore';

  /// Runs [refresh] when the routing in use reads geodata and no stored
  /// "not before" time is still ahead.
  ///
  /// A skipped refresh resolves with no call. A [refresh] that throws stores
  /// a "not before" time [retryAfter] from now, then rethrows. A [refresh]
  /// that completes clears the stored time.
  ///
  /// A stored time more than [retryAfter] ahead reads as passed. A device
  /// clock that moved backwards never blocks the refresh for longer.
  /// Storage errors never block the refresh and never replace its error.
  Future<void> run(Future<void> Function() refresh) async {
    if (!(await usesGeoData?.call() ?? true)) {
      ygLogger('Geodata refresh skipped: the routing names no geodata');
      return;
    }
    final now = _now().toUtc();
    final notBefore = await _notBefore();
    if (notBefore != null) {
      final wait = notBefore.difference(now);
      if (wait > Duration.zero && wait <= retryAfter) {
        ygLogger('Geodata refresh skipped until $notBefore');
        return;
      }
    }
    try {
      await refresh();
    } catch (_) {
      await _write(now.add(retryAfter));
      rethrow;
    }
    if (notBefore != null) await _write(null);
  }

  Future<DateTime?> _notBefore() async {
    try {
      final stored = await _preferences.getInt(notBeforeKey);
      return stored == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(stored, isUtc: true);
    } catch (_) {
      // An unreadable time reads as none.
      return null;
    }
  }

  Future<void> _write(DateTime? notBefore) async {
    try {
      if (notBefore == null) {
        await _preferences.remove(notBeforeKey);
      } else {
        await _preferences.setInt(
          notBeforeKey,
          notBefore.millisecondsSinceEpoch,
        );
      }
    } catch (_) {
      // A refused write costs one early retry.
    }
  }
}
