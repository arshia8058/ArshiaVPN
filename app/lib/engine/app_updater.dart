import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_update.dart';

/// Where the updater is: what the home card and Settings › Updates show.
enum UpdateStage {
  /// Nothing known yet, or nothing to do.
  idle,

  /// Asking GitHub for the newest release.
  checking,

  /// This version is the newest.
  upToDate,

  /// A newer version is out: ready to download.
  available,

  /// Its APK is being downloaded ([AppUpdater.received] of [AppUpdater.total]).
  downloading,

  /// The download was cancelled; what came so far is kept to resume.
  cancelled,

  /// The APK is checked: its SHA-256, its signature, its package and version.
  verifying,

  /// Downloaded and checked: ready to install.
  ready,

  /// Android needs the user's permission to install apps from ArshiaVPN.
  needsPermission,

  /// Android's installer asks the user to confirm.
  installing,

  /// Something failed ([AppUpdater.error]).
  failed,
}

/// Why a step failed, in words the screens give each.
enum UpdateError {
  /// No network, or GitHub not reachable.
  offline,

  /// GitHub limits how often a phone may ask (60 an hour).
  rateLimited,

  /// GitHub answered with an error.
  server,

  /// The release's information is incomplete or not as expected.
  badRelease,

  /// The release has no APK for this phone.
  noApk,

  /// The download stopped (network lost, timeout).
  network,

  /// A download was sent somewhere other than GitHub.
  untrustedHost,

  /// The file is not the size GitHub states.
  size,

  /// The file's SHA-256 is not the one GitHub published.
  hash,

  /// The APK is signed with another key than the installed app.
  signature,

  /// The APK is another app.
  package,

  /// The APK is not signed with ArshiaVPN's official release key (the
  /// certificate built into the app), whatever GitHub says about it.
  notOfficial,

  /// The APK does not run on this phone: its Android version is too old,
  /// or the APK has no code for its processor.
  incompatible,

  /// The APK is not newer than the installed app.
  notNewer,

  /// The APK is damaged (Android cannot read it).
  corrupt,

  /// The phone has no room, or the file could not be written.
  storage,

  /// Android's installer failed.
  install,
}

/// The parts that need Android: the processor, a folder, the checks Android
/// alone can make, and its installer. Replaced in tests.
abstract class UpdatePlatform {
  Future<String> abi();

  /// A private folder for the downloads (the app's cache).
  Future<String> downloadDir();

  /// Checks the APK at [path]: its SHA-256 against [sha256] (when given),
  /// its size against [size] (when above 0), and that Android reads it as
  /// this app, newer than the installed one, signed with the same key.
  /// null when it passes; otherwise the reason (an [UpdateError] name).
  Future<String?> verify(String path, {String? sha256, int size = 0});

  /// Whether the user lets ArshiaVPN install apps (Android 8+).
  Future<bool> canInstall();

  /// Opens Android's "Install unknown apps" page for ArshiaVPN.
  Future<void> openInstallSettings();

  /// Hands the APK to Android's installer, which asks the user to confirm.
  /// What happens next comes through [onInstallResult].
  Future<void> install(String path);

  /// The installer's answers: "pending" (the confirmation is shown),
  /// "aborted" (the user cancelled), "success", "signature", "storage",
  /// "failure" (with Android's message).
  set onInstallResult(void Function(String status, String? message) f);

  /// While [on], Android keeps the app running for the download with a
  /// notification showing its progress ([received] of [total] bytes), so
  /// leaving the app does not stop it.
  Future<void> downloadNotice({
    required bool on,
    int received = 0,
    int total = 0,
  });
}

/// The in-app updater: looks for a newer release of ArshiaVPN on GitHub,
/// downloads its APK for this phone, checks it and hands it to Android's
/// installer, which asks the user. GitHub's Releases are the only source.
class AppUpdater extends ChangeNotifier {
  AppUpdater({
    required this.platform,
    required this.current,
    this.stateFile,
    this.repo = updateRepo,
    this.apiBase = 'https://api.github.com',
    String? Function()? proxy,
    this.allowHost = isTrustedDownloadHost,
    this.resolveForTest = _same,
    DateTime Function()? clock,
  }) : _proxy = proxy ?? (() => null),
       _clock = clock ?? DateTime.now {
    platform.onInstallResult = _installResult;
  }

  /// The updater the screens use (null where the app does not update itself).
  static AppUpdater? instance;

  /// How long an automatic check holds before the next one.
  static const autoEvery = Duration(hours: 12);

  /// How long "Remind me later" keeps the home notice away.
  static const remindAfter = Duration(days: 1);

  final UpdatePlatform platform;

  /// The installed version ("2.3.1").
  final String current;

  /// Where the updater keeps what it knows (null: in memory only).
  final File? stateFile;
  final String repo;

  /// GitHub's API (a local server in tests).
  final String apiBase;
  final String? Function() _proxy;

  /// Which hosts a download may go to (GitHub's own in the app).
  final bool Function(Uri) allowHost;

  /// Where a test serves a link from (the link itself in the app).
  final Uri Function(Uri) resolveForTest;
  static Uri _same(Uri u) => u;
  final DateTime Function() _clock;

  // What is kept across starts.
  bool autoCheck = true;
  DateTime? lastCheck;
  String? _etag;

  /// The newest stable release GitHub had at the last check.
  AppRelease? latest;

  /// The version whose notice the user closed (skipped).
  String dismissed = '';

  /// The version whose notice the user put off, and until when.
  String snoozed = '';
  DateTime? snoozedUntil;

  /// Test versions (GitHub's pre-releases) are offered too.
  bool beta = false;

  UpdateStage stage = UpdateStage.idle;
  UpdateError? error;
  String? errorDetail;

  /// The failure was the check's (else the download's or the install's).
  bool failedOnCheck = false;

  /// Bytes downloaded so far, and the file's size (0: unknown).
  int received = 0;
  int total = 0;

  /// The download continues from where it stopped (a part was kept).
  bool resumed = false;

  /// The APK that is downloaded and checked, ready to install.
  String? readyPath;

  HttpClient? _download;
  bool _cancelRequested = false;
  bool _installAfterDownload = false;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastNotice = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _startTimer;

  /// Whether a newer release is known.
  bool get hasUpdate => latest != null && isNewer(latest!.version, current);

  /// Whether a step is running (the buttons wait).
  bool get busy =>
      stage == UpdateStage.checking ||
      stage == UpdateStage.downloading ||
      stage == UpdateStage.verifying ||
      stage == UpdateStage.installing;

  /// Whether the home card shows: a newer version the user did not close,
  /// or one being downloaded or installed (the card shows its progress).
  bool get showCard {
    if (!hasUpdate) return false;
    final v = latest!.version;
    final until = snoozedUntil;
    final putOff = snoozed == v && until != null && _clock().isBefore(until);
    if (dismissed != v && !putOff) return true;
    return stage == UpdateStage.downloading ||
        stage == UpdateStage.verifying ||
        stage == UpdateStage.installing ||
        stage == UpdateStage.needsPermission ||
        stage == UpdateStage.ready;
  }

  /// The download's progress, 0 to 1 (null: size unknown).
  double? get progress =>
      total > 0 ? (received / total).clamp(0.0, 1.0).toDouble() : null;

  // ---------------------------------------------------------------- state

  /// Reads what was kept; a damaged file is the same as none.
  static Future<AppUpdater> load({
    required String dataDir,
    required UpdatePlatform platform,
    required String current,
    String? Function()? proxy,
    DateTime Function()? clock,
  }) async {
    final u = AppUpdater(
      platform: platform,
      current: current,
      clock: clock,
      stateFile: File('$dataDir${Platform.pathSeparator}app_update.json'),
      proxy: proxy,
    );
    await u._read();
    return u;
  }

  Future<void> _read() async {
    try {
      final j = jsonDecode(await stateFile!.readAsString());
      if (j is Map<String, Object?>) {
        autoCheck = j['auto'] != false;
        final last = j['last_check'];
        lastCheck = last is String ? DateTime.tryParse(last) : null;
        final etag = j['etag'];
        _etag = etag is String && etag.isNotEmpty ? etag : null;
        latest = AppRelease.fromJson(j['release'], repo: repo);
        if (latest == null) _etag = null;
        final d = j['dismissed'];
        dismissed = d is String ? d : '';
        final sn = j['snoozed'], su = j['snoozed_until'];
        snoozed = sn is String ? sn : '';
        snoozedUntil = su is String ? DateTime.tryParse(su) : null;
        beta = j['beta'] == true;
        if (latest != null && latest!.prerelease && !beta) {
          latest = null;
          _etag = null;
        }
      }
    } catch (_) {
      // First start, or a damaged file: nothing known.
    }
    if (hasUpdate) {
      stage = UpdateStage.available;
      final apk = await _verifiedFileFor(latest!);
      if (apk != null) {
        readyPath = apk;
        stage = UpdateStage.ready;
      } else if (await _partFor(latest!) != null) {
        stage = UpdateStage.cancelled;
      }
    } else {
      // Updated (or nothing newer): the old downloads go.
      await _clearDownloads();
      if (latest != null) stage = UpdateStage.upToDate;
    }
  }

  /// The state writes, one after another: two at once would share the
  /// .tmp file and could leave an older state renamed over a newer one.
  Future<void> _saving = Future<void>.value();

  /// Completes when every state write asked for so far is on disk.
  Future<void> get saved => _saving;

  Future<void> _save() => _saving = _saving.then((_) => _write());

  Future<void> _write() async {
    final f = stateFile;
    if (f == null) return;
    final body = jsonEncode({
      'auto': autoCheck,
      if (lastCheck != null) 'last_check': lastCheck!.toIso8601String(),
      if (_etag != null) 'etag': _etag,
      if (latest != null) 'release': latest!.toJson(),
      'dismissed': dismissed,
      if (snoozed.isNotEmpty) 'snoozed': snoozed,
      if (snoozedUntil != null)
        'snoozed_until': snoozedUntil!.toIso8601String(),
      if (beta) 'beta': true,
    });
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(body, flush: true);
      await tmp.rename(f.path);
    } catch (_) {
      // Not kept this time; the next change writes it again.
    }
  }

  void _set(UpdateStage s, {UpdateError? err, String? detail}) {
    if (s != UpdateStage.failed) failedOnCheck = false;
    stage = s;
    error = err;
    errorDetail = detail;
    notifyListeners();
  }

  // ------------------------------------------------------------- checking

  /// Checks a little after the start and whenever the app comes back, at
  /// most every [autoEvery]: no timer runs in the background.
  void startAutomatic({Duration after = const Duration(seconds: 8)}) {
    _startTimer?.cancel();
    _startTimer = Timer(after, () => unawaited(maybeAutoCheck()));
  }

  /// The automatic check, when it is on and due.
  Future<void> maybeAutoCheck({DateTime? now}) async {
    if (!autoCheck || busy) return;
    final last = lastCheck;
    if (last != null && (now ?? _clock()).difference(last) < autoEvery) {
      return;
    }
    await check(manual: false);
  }

  /// The app came back to the screen: a permission given meanwhile lets the
  /// install go on, and an automatic check may be due.
  Future<void> onResume() async {
    if (stage == UpdateStage.needsPermission && await platform.canInstall()) {
      await install();
      return;
    }
    if (stage == UpdateStage.installing) {
      // Back from the installer without an answer (some phones give none
      // on Back): ready to try again.
      _set(readyPath != null ? UpdateStage.ready : UpdateStage.available);
    }
    // A notice put off may be due again.
    notifyListeners();
    await maybeAutoCheck();
  }

  /// Offers test versions (pre-releases) too, or stable ones only, and
  /// checks again at once.
  Future<void> setBeta(bool on) async {
    if (beta == on) return;
    beta = on;
    _etag = null;
    notifyListeners();
    await _save();
    if (!busy) await check();
  }

  void setAutoCheck(bool on) {
    autoCheck = on;
    notifyListeners();
    unawaited(_save());
  }

  /// Asks GitHub for the newest stable release (a draft or a pre-release is
  /// never offered). Never throws: a failure becomes [UpdateStage.failed]
  /// when the user asked ([manual]) and is quiet otherwise.
  Future<void> check({bool manual = true}) async {
    if (busy) return;
    final before = stage;
    _set(UpdateStage.checking);
    final client = _client(const Duration(seconds: 15));
    try {
      final req = await client
          .getUrl(
            Uri.parse(
              beta
                  ? '$apiBase/repos/$repo/releases?per_page=20'
                  : '$apiBase/repos/$repo/releases/latest',
            ),
          )
          .timeout(const Duration(seconds: 20));
      req.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set('X-GitHub-Api-Version', '2022-11-28')
        ..set(HttpHeaders.userAgentHeader, 'ArshiaVPN/$current');
      // An unchanged answer (304) costs nothing of GitHub's hourly limit.
      if (_etag != null && latest != null) {
        req.headers.set(HttpHeaders.ifNoneMatchHeader, _etag!);
      }
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await _readSmall(res, 1024 * 1024);
      AppRelease? release;
      switch (res.statusCode) {
        case 200:
          final json = _tryJson(body);
          if (beta) {
            if (json is! List) {
              _failCheck(manual, before, UpdateError.badRelease);
              return;
            }
            release = newestFromGitHubList(json, repo: repo, prerelease: true);
            if (release == null && json.isNotEmpty) {
              _failCheck(manual, before, UpdateError.badRelease);
              return;
            }
            _etag = res.headers.value(HttpHeaders.etagHeader);
            break;
          }
          release = releaseFromGitHub(json, repo: repo);
          if (release == null) {
            _failCheck(manual, before, UpdateError.badRelease);
            return;
          }
          _etag = res.headers.value(HttpHeaders.etagHeader);
        case 304:
          release = latest;
        case 404:
          // No stable release yet.
          release = null;
          _etag = null;
        case 403 || 429:
          _failCheck(manual, before, UpdateError.rateLimited);
          return;
        default:
          _failCheck(
            manual,
            before,
            UpdateError.server,
            'HTTP ${res.statusCode}',
          );
          return;
      }
      final changed = release?.version != latest?.version;
      latest = release;
      lastCheck = _clock();
      if (changed) {
        readyPath = null;
        await _clearDownloads(keep: release);
      }
      if (hasUpdate) {
        final apk = await _verifiedFileFor(latest!);
        if (apk != null) {
          readyPath = apk;
          _set(UpdateStage.ready);
        } else if (await _partFor(latest!) != null) {
          _set(UpdateStage.cancelled);
        } else {
          _set(UpdateStage.available);
        }
      } else {
        _set(UpdateStage.upToDate);
      }
      await _save();
    } on Exception catch (e) {
      _failCheck(
        manual,
        before,
        _isOffline(e) ? UpdateError.offline : UpdateError.server,
        '$e',
      );
    } catch (e) {
      _failCheck(manual, before, UpdateError.badRelease, '$e');
    } finally {
      client.close(force: true);
    }
  }

  void _failCheck(
    bool manual,
    UpdateStage before,
    UpdateError err, [
    String? detail,
  ]) {
    if (manual) {
      failedOnCheck = true;
      _set(UpdateStage.failed, err: err, detail: detail);
    } else {
      // A quiet check that failed changes nothing the user sees.
      _set(before == UpdateStage.checking ? UpdateStage.idle : before);
    }
  }

  /// Closes the notice of the newest version; a later one shows again.
  /// Settings › Updates still offers it.
  void dismiss() {
    final r = latest;
    if (r == null) return;
    dismissed = r.version;
    notifyListeners();
    unawaited(_save());
  }

  /// "Remind me later": the notice comes back after [remindAfter] (at the
  /// next start or return to the app after that), or at once for a newer
  /// version.
  void remindLater() {
    final r = latest;
    if (r == null) return;
    snoozed = r.version;
    snoozedUntil = _clock().add(remindAfter);
    notifyListeners();
    unawaited(_save());
  }

  // ----------------------------------------------------------- downloading

  /// "Download and install": downloads the APK (or what is left of it),
  /// checks it, then installs.
  Future<void> downloadAndInstall() async {
    if (readyPath != null && stage == UpdateStage.ready) {
      await install();
      return;
    }
    _installAfterDownload = true;
    await download();
  }

  /// Downloads this phone's APK of [latest] from the release's own files,
  /// following GitHub's redirect to its storage only, continuing a part
  /// kept from before, then checks it.
  Future<void> download() async {
    final release = latest;
    if (release == null || !hasUpdate || busy) return;
    final asset = release.apkFor(await platform.abi().catchError((_) => ''));
    if (asset == null) {
      _set(UpdateStage.failed, err: UpdateError.noApk);
      return;
    }
    _cancelRequested = false;
    received = 0;
    total = asset.size;
    resumed = false;
    _set(UpdateStage.downloading);
    _notice(true, force: true);

    final client = _client(const Duration(seconds: 20));
    _download = client;
    File? part;
    try {
      final dir = Directory(await platform.downloadDir());
      await dir.create(recursive: true);
      await _clearDownloads(keep: release, asset: asset.name);

      // The published SHA-256: GitHub's digest of the uploaded file, else
      // the release's SHA256SUMS.txt.
      var sha = asset.sha256;
      if (sha == null && release.checksums != null) {
        final sums = await _fetchText(client, release.checksums!);
        sha = sums == null ? null : sha256From(sums, asset.name);
      }

      part = File('${dir.path}/${asset.name}.part');
      final meta = File('${part.path}.json');
      final wanted = jsonEncode({
        'url': asset.url,
        'sha256': sha,
        'size': asset.size,
      });
      var offset = 0;
      if (await part.exists()) {
        final same = await meta.exists() && await meta.readAsString() == wanted;
        final len = await part.length();
        if (same && (asset.size == 0 || len <= asset.size)) {
          offset = len;
        } else {
          await part.delete();
        }
      }
      await meta.writeAsString(wanted, flush: true);

      if (asset.size == 0 || offset < asset.size) {
        offset = await _fetchApk(client, asset, part, offset);
      }
      if (_cancelRequested) throw const _Cancelled();
      if (asset.size > 0 && offset != asset.size) {
        if (offset > asset.size) {
          await part.delete();
          throw const _Failure(UpdateError.size);
        }
        throw const _Failure(UpdateError.network, 'incomplete');
      }
      received = offset;

      // Checked before it is ever called ready.
      _set(UpdateStage.verifying);
      final apk = File('${dir.path}/${asset.name}');
      if (await apk.exists()) await apk.delete();
      await part.rename(apk.path);
      await meta.delete().catchError((_) => meta);
      final problem = await platform.verify(
        apk.path,
        sha256: sha,
        size: asset.size,
      );
      if (problem != null) {
        await apk.delete().catchError((_) => apk);
        throw _Failure(
          UpdateError.values.asNameMap()[problem] ?? UpdateError.corrupt,
        );
      }
      await File(
        '${apk.path}.ok',
      ).writeAsString(jsonEncode({'version': release.version, 'sha256': sha}));
      readyPath = apk.path;
      _set(UpdateStage.ready);
      if (_installAfterDownload) {
        _installAfterDownload = false;
        await install(verified: true);
      }
    } on _Cancelled {
      _installAfterDownload = false;
      _set(UpdateStage.cancelled);
    } on _Failure catch (f) {
      _installAfterDownload = false;
      _set(UpdateStage.failed, err: f.error, detail: f.detail);
    } on FileSystemException catch (e) {
      _installAfterDownload = false;
      _set(
        _cancelRequested ? UpdateStage.cancelled : UpdateStage.failed,
        err: UpdateError.storage,
        detail: '$e',
      );
    } on Exception catch (e) {
      _installAfterDownload = false;
      if (_cancelRequested) {
        _set(UpdateStage.cancelled);
      } else {
        _set(
          UpdateStage.failed,
          err: _isOffline(e) || e is HttpException
              ? UpdateError.network
              : UpdateError.server,
          detail: '$e',
        );
      }
    } finally {
      _download = null;
      client.close(force: true);
      _notice(false);
    }
  }

  /// The download's notification (and Android keeping the app running for
  /// it), at most once a second.
  void _notice(bool on, {bool force = false}) {
    final now = DateTime.now();
    if (on && !force && now.difference(_lastNotice).inMilliseconds < 1000) {
      return;
    }
    _lastNotice = now;
    unawaited(
      platform
          .downloadNotice(on: on, received: received, total: total)
          .catchError((Object _) {}),
    );
  }

  /// Downloads [asset] into [part] from [offset]; the bytes it now holds.
  Future<int> _fetchApk(
    HttpClient client,
    ReleaseAsset asset,
    File part,
    int offset,
  ) async {
    var restarted = false;
    while (true) {
      final res = await _open(client, Uri.parse(asset.url), from: offset);
      if (res.statusCode == 416 && offset > 0 && !restarted) {
        // The part is not of this file: start again.
        await res.drain<void>().catchError((_) {});
        await part.writeAsBytes(const [], flush: true);
        offset = 0;
        restarted = true;
        continue;
      }
      var append = false;
      if (res.statusCode == 206 && offset > 0) {
        final range = res.headers.value(HttpHeaders.contentRangeHeader) ?? '';
        append = range.startsWith('bytes $offset-');
      } else if (res.statusCode != 200) {
        await res.drain<void>().catchError((_) {});
        throw _Failure(UpdateError.server, 'HTTP ${res.statusCode}');
      }
      if (!append) offset = 0;
      resumed = append;
      if (total == 0 && res.contentLength > 0) {
        total = offset + res.contentLength;
      }
      received = offset;
      notifyListeners();
      final sink = part.openWrite(
        mode: append ? FileMode.writeOnlyAppend : FileMode.writeOnly,
      );
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          if (_cancelRequested) throw const _Cancelled();
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 && received > total) {
            throw const _Failure(UpdateError.size);
          }
          final now = DateTime.now();
          if (now.difference(_lastNotify).inMilliseconds >= 120) {
            _lastNotify = now;
            notifyListeners();
            _notice(true);
          }
        }
      } finally {
        await sink.flush().catchError((_) {});
        await sink.close().catchError((_) {});
      }
      notifyListeners();
      return received;
    }
  }

  /// GETs [start], following up to five redirects, each only to a host
  /// [allowHost] accepts; the first link must be the release's own.
  Future<HttpClientResponse> _open(
    HttpClient client,
    Uri start, {
    int from = 0,
  }) async {
    var uri = start;
    for (var hop = 0; hop < 6; hop++) {
      if (!allowHost(uri)) throw const _Failure(UpdateError.untrustedHost);
      final req = await client
          .getUrl(resolveForTest(uri))
          .timeout(const Duration(seconds: 25));
      req
        ..followRedirects = false
        ..headers.set(HttpHeaders.userAgentHeader, 'ArshiaVPN/$current')
        ..headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      if (from > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-');
      final res = await req.close().timeout(const Duration(seconds: 25));
      if (res.isRedirect ||
          const [301, 302, 303, 307, 308].contains(res.statusCode)) {
        final loc = res.headers.value(HttpHeaders.locationHeader);
        await res.drain<void>().catchError((_) {});
        if (loc == null) throw const _Failure(UpdateError.server, 'redirect');
        uri = uri.resolve(loc);
        continue;
      }
      return res;
    }
    throw const _Failure(UpdateError.server, 'too many redirects');
  }

  /// A small text file of the release (the checksum list); null if absent.
  Future<String?> _fetchText(HttpClient client, ReleaseAsset asset) async {
    try {
      final res = await _open(client, Uri.parse(asset.url));
      if (res.statusCode != 200) {
        await res.drain<void>().catchError((_) {});
        return null;
      }
      return await _readSmall(res, 64 * 1024);
    } on _Failure {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  /// Stops the download; the part kept lets the next one continue.
  void cancel() {
    if (stage != UpdateStage.downloading) return;
    _cancelRequested = true;
    _installAfterDownload = false;
    _download?.close(force: true);
  }

  // ------------------------------------------------------------ installing

  /// Hands the checked APK to Android's installer (it is checked again
  /// first unless [verified]); asks for the install permission first.
  Future<void> install({bool verified = false}) async {
    final path = readyPath;
    final release = latest;
    if (path == null || release == null) return;
    if (!await File(path).exists()) {
      readyPath = null;
      _set(UpdateStage.available);
      return;
    }
    if (!verified) {
      _set(UpdateStage.verifying);
      final ok = await _readOk(path);
      final problem = await platform.verify(
        path,
        sha256: ok?['sha256'] as String?,
        size:
            release.apkFor(await platform.abi().catchError((_) => ''))?.size ??
            0,
      );
      if (problem != null) {
        await _clearDownloads();
        readyPath = null;
        _set(
          UpdateStage.failed,
          err: UpdateError.values.asNameMap()[problem] ?? UpdateError.corrupt,
        );
        return;
      }
    }
    if (!await platform.canInstall()) {
      _set(UpdateStage.needsPermission);
      return;
    }
    _set(UpdateStage.installing);
    try {
      await platform.install(path);
    } on PlatformException catch (e) {
      _set(UpdateStage.failed, err: UpdateError.install, detail: e.message);
    } catch (e) {
      _set(UpdateStage.failed, err: UpdateError.install, detail: '$e');
    }
  }

  Future<void> openInstallSettings() => platform.openInstallSettings();

  void _installResult(String status, String? message) {
    switch (status) {
      case 'pending':
        if (stage != UpdateStage.installing) _set(UpdateStage.installing);
      case 'aborted':
        // The user cancelled: back to ready, nothing lost.
        _set(readyPath != null ? UpdateStage.ready : UpdateStage.available);
      case 'success':
        // Android replaces the app now; the new version starts clean.
        break;
      case 'signature':
        _set(UpdateStage.failed, err: UpdateError.signature, detail: message);
      case 'storage':
        _set(UpdateStage.failed, err: UpdateError.storage, detail: message);
      default:
        _set(UpdateStage.failed, err: UpdateError.install, detail: message);
    }
  }

  // ------------------------------------------------------------- the files

  Future<String?> _verifiedFileFor(AppRelease r) async {
    try {
      final dir = Directory(await platform.downloadDir());
      final asset = r.apkFor(await platform.abi().catchError((_) => ''));
      if (asset == null) return null;
      final apk = File('${dir.path}/${asset.name}');
      final ok = await _readOk(apk.path);
      if (ok != null && ok['version'] == r.version && await apk.exists()) {
        return apk.path;
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, Object?>?> _readOk(String apk) async {
    try {
      final j = jsonDecode(await File('$apk.ok').readAsString());
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null;
    }
  }

  Future<File?> _partFor(AppRelease r) async {
    try {
      final dir = await platform.downloadDir();
      final asset = r.apkFor(await platform.abi().catchError((_) => ''));
      if (asset == null) return null;
      final part = File('$dir/${asset.name}.part');
      return await part.exists() ? part : null;
    } catch (_) {
      return null;
    }
  }

  /// Deletes the downloads but those of [keep] (its [asset] when named).
  Future<void> _clearDownloads({AppRelease? keep, String? asset}) async {
    try {
      final dir = Directory(await platform.downloadDir());
      if (!await dir.exists()) return;
      final prefix = keep == null
          ? null
          : asset ?? 'ArshiaVPN-${keep.version}-';
      final single = keep?.apkFor('')?.name;
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.isEmpty
            ? ''
            : f.uri.pathSegments.lastWhere(
                (s) => s.isNotEmpty,
                orElse: () => '',
              );
        final kept =
            prefix != null &&
            (name.startsWith(prefix) ||
                (single != null && name.startsWith(single)));
        if (!kept) await f.delete(recursive: true).catchError((_) => f);
      }
    } catch (_) {}
  }

  // --------------------------------------------------------------- network

  HttpClient _client(Duration connect) {
    final proxy = _proxy();
    return HttpClient()
      ..connectionTimeout = connect
      ..idleTimeout = const Duration(seconds: 15)
      ..findProxy = (_) => proxy == null ? 'DIRECT' : 'PROXY $proxy; DIRECT';
  }

  static bool _isOffline(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is TlsException ||
      (e is HttpException && e.message.contains('Connection closed'));

  static Object? _tryJson(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  static Future<String> _readSmall(HttpClientResponse res, int limit) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      if (bytes.length + chunk.length > limit) {
        throw const FormatException('answer too large');
      }
      bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  /// Shows a state a test set by hand.
  @visibleForTesting
  void changed() => notifyListeners();

  @override
  void dispose() {
    _startTimer?.cancel();
    _download?.close(force: true);
    super.dispose();
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _Failure implements Exception {
  const _Failure(this.error, [this.detail]);
  final UpdateError error;
  final String? detail;
}

/// The Android side (UpdateInstaller.kt), on channel "app/update".
class AndroidUpdatePlatform implements UpdatePlatform {
  AndroidUpdatePlatform() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'installResult') {
        final args = call.arguments;
        final status = args is Map ? args['status'] : null;
        final message = args is Map ? args['message'] : null;
        _onResult(
          status is String ? status : 'failure',
          message is String ? message : null,
        );
      }
      return null;
    });
  }

  static const _channel = MethodChannel('app/update');
  void Function(String, String?) _onResult = (_, _) {};

  @override
  set onInstallResult(void Function(String status, String? message) f) =>
      _onResult = f;

  @override
  Future<String> abi() async =>
      await _channel.invokeMethod<String>('abi') ?? '';

  @override
  Future<String> downloadDir() async =>
      await _channel.invokeMethod<String>('downloadDir') ?? '';

  @override
  Future<String?> verify(String path, {String? sha256, int size = 0}) async {
    try {
      final r = await _channel.invokeMethod<String>('verify', {
        'path': path,
        'sha256': sha256,
        'size': size,
      });
      return r == null || r.isEmpty ? null : r;
    } on PlatformException {
      return 'corrupt';
    }
  }

  @override
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});

  @override
  Future<void> downloadNotice({
    required bool on,
    int received = 0,
    int total = 0,
  }) => _channel.invokeMethod<void>('downloadNotice', {
    'on': on,
    'received': received,
    'total': total,
  });
}
