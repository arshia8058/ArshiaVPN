import 'models.dart';

/// Which way the traffic takes, as the core reports it. ArshiaVPN has one
/// engine, Mozilla's: its proxies are always where the traffic leaves. The
/// WARP backup (Cloudflare WARP, run by the Aether engine beside the core)
/// only carries the way *to* Mozilla on a network that blocks Mozilla's
/// servers; it never replaces Mozilla as the exit.
enum EnginePath {
  /// The VPN is off.
  none,

  /// Straight to Mozilla's proxies.
  mozilla,

  /// Mozilla could not be reached directly; the core is bringing the WARP
  /// backup up (a search on a new network can take a minute or two).
  warpStarting,

  /// Mozilla through the WARP backup.
  mozillaViaWarp,
}

/// The path from the core's [status]; never guessed.
EnginePath enginePath(CoreStatus? status) {
  if (status == null || !status.proxyOn) return EnginePath.none;
  if (status.warpActive) return EnginePath.mozillaViaWarp;
  if (status.warpStarting) return EnginePath.warpStarting;
  return EnginePath.mozilla;
}

/// What a connection in the history used (HistoryEntry.engine).
abstract final class EngineUsed {
  /// Mozilla directly.
  static const mozilla = 'mozilla';

  /// Mozilla through the WARP backup, for all or part of the connection.
  static const mozillaViaWarp = 'mozilla_warp';
}
