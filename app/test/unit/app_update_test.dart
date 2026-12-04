import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arshia_vpn/engine/app_update.dart';
import 'package:arshia_vpn/engine/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

const repo = 'arshia8058/ArshiaVPN';

/// A release as GitHub's API gives it.
Map<String, Object?> ghRelease(
  String version, {
  bool prerelease = false,
  bool draft = false,
  List<Map<String, Object?>>? assets,
  String body =
      '## Changes\n\n- **en:** Faster connect\n- **fa:** اتصال سریع‌تر',
}) => {
  'tag_name': 'v$version',
  'name': 'ArshiaVPN v$version',
  'html_url': 'https://github.com/$repo/releases/tag/v$version',
  'draft': draft,
  'prerelease': prerelease,
  'published_at': '2026-12-04T10:00:00Z',
  'body': body,
  'assets':
      assets ??
      [
        for (final n in [
          'ArshiaVPN-$version-arm64-v8a.apk',
          'ArshiaVPN-$version-universal.apk',
          'ArshiaVPN-$version-debug.apk',
          'ArshiaVPN.apk',
          'SHA256SUMS.txt',
          'notes.zip',
        ])
          asset(version, n, 100, 'a' * 64),
      ],
};

Map<String, Object?> asset(String v, String name, int size, String? sha) => {
  'name': name,
  'size': size,
  'state': 'uploaded',
  'browser_download_url':
      'https://github.com/$repo/releases/download/v$v/$name',
  if (sha != null) 'digest': 'sha256:$sha',
};

void main() {
  group('versions', () {
    test('compares as numbers, not as text', () {
      expect(isNewer('2.10.0', '2.9.0'), isTrue);
      expect(isNewer('2.9.0', '2.10.0'), isFalse);
      expect(isNewer('v2.4.0', '2.3.1'), isTrue);
      expect(isNewer('2.3.1', '2.3.1'), isFalse);
      expect(isNewer('3.0.0', '2.99.99'), isTrue);
      expect(compareVersions('1.0.0', '1.0.0'), 0);
    });
    test('anything else is not a version', () {
      for (final v in [
        '2.4',
        '2.4.0-beta',
        'latest',
        '',
        'v2.4.0.1',
        'x.y.z',
      ]) {
        expect(parseVersion(v), isNull, reason: v);
        expect(isNewer(v, '0.0.1'), isFalse, reason: v);
      }
    });
  });

  group('release from GitHub', () {
    test('a stable release: its APKs and checksum list only', () {
      final r = releaseFromGitHub(ghRelease('2.4.0'))!;
      expect(r.version, '2.4.0');
      expect(r.tag, 'v2.4.0');
      expect(r.publishedAt, DateTime.utc(2026, 12, 4, 10));
      expect(r.assets.map((a) => a.name), isNot(contains('notes.zip')));
      expect(r.checksums?.name, 'SHA256SUMS.txt');
      expect(r.assets.first.sha256, 'a' * 64);
    });
    test('drafts and pre-releases are never offered', () {
      expect(releaseFromGitHub(ghRelease('2.4.0', prerelease: true)), isNull);
      expect(releaseFromGitHub(ghRelease('2.4.0', draft: true)), isNull);
    });
    test('test versions: offered only when asked, the newest by version', () {
      final pre = releaseFromGitHub(
        ghRelease('2.5.0', prerelease: true),
        prerelease: true,
      )!;
      expect(pre.prerelease, isTrue);
      expect(AppRelease.fromJson(pre.toJson())!.prerelease, isTrue);
      final list = [
        ghRelease('2.6.0', draft: true),
        ghRelease('2.5.0', prerelease: true),
        ghRelease('2.10.0'),
        ghRelease('2.4.0'),
        {'tag_name': 'nonsense'},
      ];
      expect(newestFromGitHubList(list)!.version, '2.10.0');
      expect(
        newestFromGitHubList([
          ghRelease('2.5.0', prerelease: true),
          ghRelease('2.4.0'),
        ], prerelease: true)!.version,
        '2.5.0',
      );
      expect(
        newestFromGitHubList([
          ghRelease('2.5.0', prerelease: true),
          ghRelease('2.4.0'),
        ])!.version,
        '2.4.0',
      );
      expect(newestFromGitHubList([ghRelease('2.6.0', draft: true)]), isNull);
      expect(newestFromGitHubList({'not': 'a list'}), isNull);
    });
    test('incomplete or foreign information is refused without a crash', () {
      expect(releaseFromGitHub(null), isNull);
      expect(releaseFromGitHub('oops'), isNull);
      expect(releaseFromGitHub(<String, Object?>{}), isNull);
      expect(
        releaseFromGitHub({...ghRelease('2.4.0'), 'tag_name': 'nightly'}),
        isNull,
      );
      expect(
        releaseFromGitHub({
          ...ghRelease('2.4.0'),
          'html_url': 'https://evil.example/releases/tag/v2.4.0',
        }),
        isNull,
      );
      expect(
        releaseFromGitHub({...ghRelease('2.4.0'), 'assets': 'x'})!.assets,
        isEmpty,
      );
    });
    test('a file linked from elsewhere is dropped', () {
      final r = releaseFromGitHub(
        ghRelease(
          '2.4.0',
          assets: [
            {
              'name': 'ArshiaVPN-2.4.0-universal.apk',
              'size': 5,
              'browser_download_url': 'https://evil.example/a.apk',
            },
            asset('2.3.0', 'ArshiaVPN-2.4.0-arm64-v8a.apk', 5, null),
          ],
        ),
      )!;
      expect(r.assets, isEmpty);
    });
    test('the APK for the phone', () {
      final r = releaseFromGitHub(ghRelease('2.4.0'))!;
      expect(r.apkFor('arm64-v8a')!.name, 'ArshiaVPN-2.4.0-arm64-v8a.apk');
      // No armeabi-v7a APK in this release: the universal one.
      expect(r.apkFor('armeabi-v7a')!.name, 'ArshiaVPN-2.4.0-universal.apk');
      expect(r.apkFor('mips')!.name, 'ArshiaVPN-2.4.0-universal.apk');
      final only = releaseFromGitHub(
        ghRelease('2.4.0', assets: [asset('2.4.0', 'Arshia.apk', 9, null)]),
      )!;
      expect(only.apkFor('arm64-v8a')!.name, 'Arshia.apk');
      final debugOnly = releaseFromGitHub(
        ghRelease(
          '2.4.0',
          assets: [asset('2.4.0', 'ArshiaVPN-2.4.0-debug.apk', 9, null)],
        ),
      )!;
      expect(debugOnly.apkFor('arm64-v8a'), isNull);
    });
    test('kept and read back', () {
      final r = releaseFromGitHub(ghRelease('2.4.0'))!;
      final back = AppRelease.fromJson(jsonDecode(jsonEncode(r.toJson())))!;
      expect(back.version, r.version);
      expect(back.assets.length, r.assets.length);
      expect(AppRelease.fromJson({...r.toJson(), 'tag': 'v9.9.9'}), isNull);
    });
  });

  group('helpers', () {
    test('checksum list', () {
      final sums =
          '${'ab' * 32}  ArshiaVPN-2.4.0-universal.apk\n'
          '${'CD' * 32} *ArshiaVPN.apk\n';
      expect(sha256From(sums, 'ArshiaVPN-2.4.0-universal.apk'), 'ab' * 32);
      expect(sha256From(sums, 'ArshiaVPN.apk'), 'cd' * 32);
      expect(sha256From(sums, 'other.apk'), isNull);
    });
    test('trusted hosts: GitHub and its storage, over HTTPS', () {
      expect(isTrustedDownloadHost(Uri.parse('https://github.com/a')), isTrue);
      expect(
        isTrustedDownloadHost(
          Uri.parse('https://release-assets.githubusercontent.com/x'),
        ),
        isTrue,
      );
      expect(isTrustedDownloadHost(Uri.parse('http://github.com/a')), isFalse);
      expect(
        isTrustedDownloadHost(Uri.parse('https://github.com.evil.io/a')),
        isFalse,
      );
      expect(
        isTrustedDownloadHost(Uri.parse('https://u:p@github.com/a')),
        isFalse,
      );
    });
    test('notes in the reader language', () {
      const md =
          '## 2.4.0\n\n### Updates / به‌روزرسانی\n\n'
          '- **en:** In-app updates from GitHub\n'
          '  releases, checked and signed.\n'
          '- **fa:** به‌روزرسانی داخل برنامه\n';
      final lines = plainNotes(md);
      expect(lines, [
        '2.4.0',
        'Updates / به‌روزرسانی',
        '• en: In-app updates from GitHub releases, checked and signed.',
        '• fa: به‌روزرسانی داخل برنامه',
      ]);
      expect(notesFor(lines, persian: true).last, '• به‌روزرسانی داخل برنامه');
      expect(
        notesFor(lines, persian: false).last,
        '• In-app updates from GitHub releases, checked and signed.',
      );
      expect(notesFor(['• one', '• two'], persian: true), ['• one', '• two']);
    });
  });

  group('AppUpdater', () {
    late _Server server;
    late Directory tmp;
    late _FakePlatform platform;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('upd');
      server = await _Server.start();
      platform = _FakePlatform('${tmp.path}/dl');
      server.platform = platform;
    });
    tearDown(() async {
      await server.close();
      await tmp.delete(recursive: true);
    });

    AppUpdater make({
      String current = '2.3.1',
      File? state,
      DateTime Function()? clock,
    }) => AppUpdater(
      platform: platform,
      current: current,
      stateFile: state,
      clock: clock,
      apiBase: server.base,
      allowHost: (u) =>
          u.scheme == 'https' &&
          (u.host == 'github.com' || u.host == 'objects.githubusercontent.com'),
      resolveForTest: server.resolve,
    );

    test('no newer version: up to date, no card', () async {
      server.release = ghRelease('2.3.1');
      final u = make();
      await u.check();
      expect(u.stage, UpdateStage.upToDate);
      expect(u.hasUpdate, isFalse);
      expect(u.showCard, isFalse);
      expect(u.lastCheck, isNotNull);
    });

    test('a newer version: the card, closed until a newer one', () async {
      server.release = ghRelease('2.4.0');
      final u = make();
      await u.check();
      expect(u.stage, UpdateStage.available);
      expect(u.showCard, isTrue);
      u.dismiss();
      expect(u.showCard, isFalse);
      await u.check();
      expect(u.showCard, isFalse, reason: 'same version stays closed');
      server.release = ghRelease('2.5.0');
      await u.check();
      expect(u.showCard, isTrue, reason: 'a newer version shows again');
    });

    test(
      'Later: the card comes back after a day, or for a newer version',
      () async {
        var now = DateTime(2026, 12, 4, 12);
        server.release = ghRelease('2.4.0');
        final state = File('${tmp.path}/app_update.json');
        final u = make(state: state, clock: () => now);
        await u.check();
        expect(u.showCard, isTrue);
        u.remindLater();
        expect(u.showCard, isFalse);
        now = now.add(const Duration(hours: 23));
        expect(u.showCard, isFalse);
        // Kept across a restart.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final again = await AppUpdater.load(
          dataDir: tmp.path,
          platform: platform,
          current: '2.3.1',
          clock: () => now,
        );
        expect(again.showCard, isFalse);
        now = now.add(const Duration(hours: 2));
        expect(again.showCard, isTrue, reason: 'a day has passed');
        u.remindLater();
        expect(u.showCard, isFalse);
        server.release = ghRelease('2.5.0');
        await u.check();
        expect(u.showCard, isTrue, reason: 'a newer version shows at once');
      },
    );

    test('test versions: only when turned on, from the release list', () async {
      server.rawRelease = jsonEncode(ghRelease('2.4.0'));
      final state = File('${tmp.path}/app_update.json');
      final u = make(state: state);
      await u.check();
      expect(u.latest!.version, '2.4.0', reason: 'off by default');
      expect(server.paths.last, endsWith('/releases/latest'));
      server.rawRelease = jsonEncode([
        ghRelease('2.5.0', prerelease: true),
        ghRelease('2.4.0'),
      ]);
      await u.setBeta(true);
      expect(server.paths.last, endsWith('/releases'));
      expect(u.latest!.version, '2.5.0');
      expect(u.latest!.prerelease, isTrue);
      expect(u.showCard, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // A test version kept is forgotten at a start with them turned off.
      final kept = jsonDecode(state.readAsStringSync()) as Map<String, Object?>;
      expect(kept['beta'], isTrue);
      state.writeAsStringSync(jsonEncode({...kept, 'beta': false}));
      final restarted = await AppUpdater.load(
        dataDir: tmp.path,
        platform: platform,
        current: '2.3.1',
      );
      expect(restarted.latest, isNull);
      expect(restarted.showCard, isFalse);
      // Turned off: the stable release only.
      server.rawRelease = jsonEncode(ghRelease('2.4.0'));
      await u.setBeta(false);
      expect(server.paths.last, endsWith('/releases/latest'));
      expect(u.latest!.version, '2.4.0');
    });

    test('a pre-release is not offered', () async {
      server.release = ghRelease('2.4.0', prerelease: true);
      final u = make();
      await u.check();
      expect(u.hasUpdate, isFalse);
      expect(u.stage, UpdateStage.failed);
      expect(u.error, UpdateError.badRelease);
    });

    test('incomplete information: no crash', () async {
      server.rawRelease = '{"tag_name": 5';
      final u = make();
      await u.check();
      expect(u.error, UpdateError.badRelease);
      expect(u.hasUpdate, isFalse);
    });

    test('GitHub errors', () async {
      server.status = 500;
      final u = make();
      await u.check();
      expect(u.error, UpdateError.server);
      server.status = 403;
      await u.check();
      expect(u.error, UpdateError.rateLimited);
    });

    test(
      'offline: a manual check says so, an automatic one is quiet',
      () async {
        final u = AppUpdater(
          platform: platform,
          current: '2.3.1',
          apiBase: 'http://127.0.0.1:1',
        );
        await u.check();
        expect(u.stage, UpdateStage.failed);
        expect(u.error, UpdateError.offline);
        await u.check(manual: false);
        expect(u.stage, UpdateStage.failed, reason: 'quiet: nothing changed');
        final quiet = AppUpdater(
          platform: platform,
          current: '2.3.1',
          apiBase: 'http://127.0.0.1:1',
        );
        await quiet.check(manual: false);
        expect(quiet.stage, UpdateStage.idle);
      },
    );

    test('an unchanged release costs a 304', () async {
      server.release = ghRelease('2.4.0');
      final u = make();
      await u.check();
      await u.check();
      expect(server.notModified, 1);
      expect(u.latest!.version, '2.4.0');
    });

    test('the automatic check runs at most every 12 hours', () async {
      server.release = ghRelease('2.4.0');
      final u = make();
      await u.maybeAutoCheck();
      await u.maybeAutoCheck();
      expect(server.apiCalls, 1);
      await u.maybeAutoCheck(
        now: DateTime.now().add(const Duration(hours: 13)),
      );
      expect(server.apiCalls, 2);
      u.setAutoCheck(false);
      await u.maybeAutoCheck(now: DateTime.now().add(const Duration(days: 3)));
      expect(server.apiCalls, 2);
      await u.check();
      expect(server.apiCalls, 3, reason: 'a manual check always runs');
    });

    test('download, check and install, with progress', () async {
      final apk = _bytes(300 * 1024);
      server.serveApk('2.4.0', apk);
      final u = make();
      await u.check();
      final seen = <double>[];
      u.addListener(() {
        if (u.stage == UpdateStage.downloading && u.progress != null) {
          seen.add(u.progress!);
        }
      });
      await u.downloadAndInstall();
      expect(server.redirects, greaterThan(0), reason: 'via GitHub storage');
      expect(platform.verified.last.$2, server.sha('2.4.0'));
      expect(seen, isNotEmpty);
      expect(seen.last, 1.0);
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
      }
      expect(u.stage, UpdateStage.installing);
      expect(platform.installed, isNotEmpty);
      // Android kept the app running for the download, then let it go.
      expect(platform.notices.first, isTrue);
      expect(platform.notices.last, isFalse);
      expect(File(platform.installed.last).readAsBytesSync(), apk);
      // The user cancels Android's confirmation: ready again.
      platform.answer('aborted');
      expect(u.stage, UpdateStage.ready);
    });

    test('no permission to install: the guide, then on by itself', () async {
      server.serveApk('2.4.0', _bytes(5000));
      platform.allowed = false;
      final u = make();
      await u.check();
      await u.downloadAndInstall();
      expect(u.stage, UpdateStage.needsPermission);
      expect(platform.installed, isEmpty);
      platform.allowed = true;
      await u.onResume();
      expect(u.stage, UpdateStage.installing);
      expect(platform.installed, hasLength(1));
    });

    test('a redirect to an unknown host is stopped', () async {
      server.serveApk('2.4.0', _bytes(5000));
      server.redirectTo = 'https://evil.example/x.apk';
      final u = make();
      await u.check();
      await u.download();
      expect(u.stage, UpdateStage.failed);
      expect(u.error, UpdateError.untrustedHost);
    });

    test('a lost connection: failed, then resumed where it stopped', () async {
      final apk = _bytes(200 * 1024);
      server.serveApk('2.4.0', apk);
      server.cutAfter = 70 * 1024;
      final u = make();
      await u.check();
      await u.download();
      expect(u.stage, UpdateStage.failed);
      expect(u.error, UpdateError.network);
      server.cutAfter = null;
      await u.download();
      expect(u.stage, UpdateStage.ready);
      expect(server.ranges.last, startsWith('bytes='));
      expect(server.ranges.last, isNot('bytes=0-'));
      expect(File(u.readyPath!).readAsBytesSync(), apk);
    });

    test('a damaged file is refused and deleted', () async {
      final apk = _bytes(4000);
      server.serveApk('2.4.0', apk);
      server.tamper = true;
      final u = make();
      await u.check();
      await u.downloadAndInstall();
      expect(u.stage, UpdateStage.failed);
      expect(u.error, UpdateError.hash);
      expect(platform.installed, isEmpty);
      expect(
        Directory(platform.dir)
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.apk')),
        isEmpty,
      );
    });

    test('a different signature is never installed', () async {
      server.serveApk('2.4.0', _bytes(4000));
      platform.problem = 'signature';
      final u = make();
      await u.check();
      await u.downloadAndInstall();
      expect(u.error, UpdateError.signature);
      expect(platform.installed, isEmpty);
    });

    test('a file larger than GitHub states is refused', () async {
      server.serveApk('2.4.0', _bytes(4000), declared: 1000);
      final u = make();
      await u.check();
      await u.download();
      expect(u.error, UpdateError.size);
    });

    test('the SHA256SUMS list is used when GitHub gives no digest', () async {
      server.serveApk('2.4.0', _bytes(4000), digest: false);
      final u = make();
      await u.check();
      await u.download();
      expect(u.stage, UpdateStage.ready);
      expect(platform.verified.last.$2, server.sha('2.4.0'));
    });

    test('cancel keeps what came, the next download continues', () async {
      server.serveApk('2.4.0', _bytes(400 * 1024));
      server.slow = true;
      final u = make();
      await u.check();
      final done = u.download();
      while (u.received < 32 * 1024) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      u.cancel();
      await done;
      expect(u.stage, UpdateStage.cancelled);
      server.slow = false;
      await u.download();
      expect(u.stage, UpdateStage.ready);
      expect(u.resumed, isTrue);
    });

    test('kept across starts; a ready APK stays ready', () async {
      server.serveApk('2.4.0', _bytes(4000));
      final state = File('${tmp.path}/app_update.json');
      final u = make(state: state);
      await u.check();
      await u.download();
      u.dismiss();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final loaded = await AppUpdater.load(
        dataDir: tmp.path,
        platform: platform,
        current: '2.3.1',
      );
      expect(loaded.latest!.version, '2.4.0');
      expect(loaded.dismissed, '2.4.0');
      expect(loaded.stage, UpdateStage.ready);
      // After the update the old download goes.
      final updated = await AppUpdater.load(
        dataDir: tmp.path,
        platform: platform,
        current: '2.4.0',
      );
      expect(updated.hasUpdate, isFalse);
      expect(updated.showCard, isFalse);
      expect(Directory(platform.dir).listSync(), isEmpty);
    });

    test('a damaged state file is the same as none', () async {
      File('${tmp.path}/app_update.json').writeAsStringSync('{{{');
      final u = await AppUpdater.load(
        dataDir: tmp.path,
        platform: platform,
        current: '2.3.1',
      );
      expect(u.latest, isNull);
      expect(u.autoCheck, isTrue);
    });
  });
}

Uint8List _bytes(int n) =>
    Uint8List.fromList([for (var i = 0; i < n; i++) (i * 31 + 7) & 0xff]);

class _FakePlatform implements UpdatePlatform {
  _FakePlatform(this.dir);
  final String dir;
  bool allowed = true;
  String? problem;
  final verified = <(String, String?)>[];
  final notices = <bool>[];
  final installed = <String>[];
  void Function(String, String?) _cb = (_, _) {};

  /// The bytes each SHA-256 stands for (what the server published).
  final known = <String, Uint8List>{};

  void answer(String status) => _cb(status, null);

  @override
  set onInstallResult(void Function(String status, String? message) f) =>
      _cb = f;
  @override
  Future<String> abi() async => 'arm64-v8a';
  @override
  Future<String> downloadDir() async => dir;
  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<void> openInstallSettings() async {}
  @override
  Future<void> install(String path) async => installed.add(path);
  @override
  Future<void> downloadNotice({
    required bool on,
    int received = 0,
    int total = 0,
  }) async => notices.add(on);
  @override
  Future<String?> verify(String path, {String? sha256, int size = 0}) async {
    verified.add((path, sha256));
    final f = File(path);
    if (!f.existsSync()) return 'corrupt';
    if (size > 0 && f.lengthSync() != size) return 'size';
    final want = known[sha256];
    if (sha256 != null && (want == null || !_eq(want, f.readAsBytesSync()))) {
      return 'hash';
    }
    return problem;
  }

  static bool _eq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// GitHub's API, its release downloads and its storage, on loopback.
class _Server {
  _Server._(this._http);
  final HttpServer _http;
  _FakePlatform? platform;

  String get base => 'http://127.0.0.1:${_http.port}';

  Object? release;
  String? rawRelease;
  int? status;
  int apiCalls = 0;
  final paths = <String>[];
  int notModified = 0;
  int redirects = 0;
  String? redirectTo;
  int? cutAfter;
  bool tamper = false;
  bool slow = false;
  final ranges = <String>[];
  final _files = <String, Uint8List>{};
  final _shas = <String, String>{};

  String sha(String v) => _shas[v]!;

  static Future<_Server> start() async {
    final s = _Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s._http.listen(s._handle);
    return s;
  }

  /// github.com and its storage, served here.
  Uri resolve(Uri u) => u.replace(
    scheme: 'http',
    host: '127.0.0.1',
    port: _http.port,
    path: '/${u.host}${u.path}',
  );

  void serveApk(
    String v,
    Uint8List bytes, {
    int? declared,
    bool digest = true,
  }) {
    final name = 'ArshiaVPN-$v-arm64-v8a.apk';
    // A stand-in hash: the fake platform knows which bytes it stands for.
    final sha = (bytes.length.toRadixString(16).padLeft(8, '0') * 8).substring(
      0,
      64,
    );
    _shas[v] = sha;
    _files['/github.com/$repo/releases/download/v$v/$name'] = bytes;
    _files['/github.com/$repo/releases/download/v$v/SHA256SUMS.txt'] =
        Uint8List.fromList(utf8.encode('$sha  $name\n'));
    release = ghRelease(
      v,
      assets: [
        asset(v, name, declared ?? bytes.length, digest ? sha : null),
        asset(v, 'SHA256SUMS.txt', 70, null),
      ],
    );
    platform?.known[sha] = bytes;
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    final path = req.uri.path;
    if (path.startsWith('/repos/')) {
      apiCalls++;
      paths.add(path);
      if (status != null) {
        res.statusCode = status!;
        await res.close();
        return;
      }
      final body = rawRelease ?? jsonEncode(release);
      final etag = '"${body.hashCode}"';
      if (req.headers.value(HttpHeaders.ifNoneMatchHeader) == etag) {
        notModified++;
        res.statusCode = 304;
        await res.close();
        return;
      }
      res.headers.set(HttpHeaders.etagHeader, etag);
      res.write(body);
      await res.close();
      return;
    }
    if (path.startsWith('/github.com/') && path.endsWith('.apk')) {
      // GitHub sends a release file to its storage.
      redirects++;
      res.statusCode = 302;
      res.headers.set(
        HttpHeaders.locationHeader,
        redirectTo ?? 'https://objects.githubusercontent.com/store$path',
      );
      await res.close();
      return;
    }
    final key = path.startsWith('/objects.githubusercontent.com/store')
        ? path.substring('/objects.githubusercontent.com/store'.length)
        : path;
    final data = _files[key];
    if (data == null) {
      res.statusCode = 404;
      await res.close();
      return;
    }
    var start = 0;
    final range = req.headers.value(HttpHeaders.rangeHeader);
    if (range != null) {
      ranges.add(range);
      start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      res.statusCode = 206;
      res.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${data.length - 1}/${data.length}',
      );
    }
    var body = Uint8List.fromList(data.sublist(start));
    if (tamper && body.isNotEmpty) body[body.length ~/ 2] ^= 0xff;
    res.contentLength = body.length;
    const chunk = 8 * 1024;
    var sent = 0;
    try {
      for (var i = 0; i < body.length; i += chunk) {
        final end = i + chunk > body.length ? body.length : i + chunk;
        if (cutAfter != null && start + sent >= cutAfter!) {
          // The connection drops: fewer bytes than announced.
          await res.close();
          return;
        }
        res.add(body.sublist(i, end));
        sent += end - i;
        await res.flush();
        if (slow) await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      await res.close();
    } catch (_) {}
  }

  Future<void> close() => _http.close(force: true);
}
