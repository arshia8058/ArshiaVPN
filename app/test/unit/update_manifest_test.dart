import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/app_info.dart';
import 'package:arshia_vpn/app_settings.dart';

Map<String, Object?> record(
  String base, {
  String version = '1.2.3',
  bool mandatory = false,
}) => {
  'version': version,
  'mandatory': mandatory,
  'release_url': '$base/releases/tag/v$version',
  'checksums_url': '$base/checksums',
  'signature_url': '$base/signature',
  'downloads': {
    for (final key in [
      'archive-x64',
      'installer-x64',
      'arm64-v8a',
      'universal',
      'archive',
      'installer',
      'amd64',
      'arm64',
    ])
      key: {
        'file': 'package-$key.zip',
        'url': '$base/download/$key?version=$version',
      },
  },
};

Future<String> fixture(
  Map<String, (int, String)> routes, {
  List<String>? requests,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) {
    final path = '${request.method} ${request.uri.path}';
    requests?.add(path);
    final (status, body) = routes[path] ?? (404, '');
    request.response.statusCode = status;
    if (request.method != 'HEAD') request.response.write(body);
    request.response.close();
  });
  return 'http://127.0.0.1:${server.port}';
}

Map<String, Object?> compactManifest(String base) {
  const files = {
    'android': {
      'universal': 'ArshiaVPN-universal.apk',
      'arm64-v8a': 'ArshiaVPN-arm64-v8a.apk',
      'armeabi-v7a': 'ArshiaVPN-armeabi-v7a.apk',
      'x86_64': 'ArshiaVPN-x86_64.apk',
    },
    'windows': {
      'installer-x64': 'ArshiaVPN-Windows-Setup-x64.exe',
      'archive-x64': 'ArshiaVPN-Windows-x64.zip',
    },
    'linux': {
      'amd64': 'ArshiaVPN-Linux-amd64.tar.gz',
      'arm64': 'ArshiaVPN-Linux-arm64.tar.gz',
    },
    'macos': {
      'installer': 'ArshiaVPN-macOS.dmg',
      'archive': 'ArshiaVPN-macOS.tar.gz',
    },
  };
  Map<String, Object?> platform(String os, String version) => {
    'version': version,
    'mandatory': false,
    'downloads': {
      for (final entry in files[os]!.entries) entry.key: {'file': entry.value},
    },
  };
  return {
    'releases': {
      for (final version in ['1.0.15', '1.0.16'])
        version: {
          'release_url': '$base/releases/tag/v$version',
          'base_url': '$base/v$version/',
          'checksums_file': 'SHA256SUMS.txt',
          'signature_file': 'SHA256SUMS.txt.sig',
        },
    },
    'platforms': {
      for (final os in files.keys)
        os: os == 'android'
            ? {
                'stable': platform(os, '1.0.15'),
                'latest': platform(os, '1.0.16'),
              }
            : platform(os, '1.0.15'),
    },
    'announcements': [
      {
        'id': 'compact-notice',
        'enabled': true,
        'title': {'en': 'App update'},
        'message': {'en': 'Please update the app.'},
      },
    ],
  };
}

void main() {
  test('compact releases resolve each platform and Android channel', () {
    const base = 'https://downloads.example';
    final manifest = compactManifest(base);
    final releases = manifest['releases']! as Map<String, Object?>;
    final platforms = manifest['platforms']! as Map<String, Object?>;
    for (final os in platforms.keys) {
      for (final check in UpdateCheck.values) {
        final release = releaseForCheck(
          platforms[os],
          os: os,
          current: '1.0.14',
          check: check,
          releases: releases,
        )!;
        final version = os == 'android' && check == UpdateCheck.manual
            ? '1.0.16'
            : '1.0.15';
        expect(release.version, version);
        expect(release.url, '$base/releases/tag/v$version');
        expect(release.checksumsUrl, '$base/v$version/SHA256SUMS.txt');
        expect(release.signatureUrl, '$base/v$version/SHA256SUMS.txt.sig');
        for (final download in release.downloads.values) {
          expect(download.url, '$base/v$version/${download.file}');
        }
        final cached = releaseFromJson(
          jsonDecode(jsonEncode(release.toJson())),
        )!;
        expect(cached.toJson(), release.toJson());
        if (os != 'android') {
          final source = cached.installSource(
            os: os,
            platformVersion: 'linux_arm64',
          )!;
          expect(source['checksums_url'], release.checksumsUrl);
          expect(source['signature_url'], release.signatureUrl);
          expect(source['url'], '$base/v$version/${source['file']}');
        }
      }
    }
  });

  test('compact explicit HTTPS URLs override the shared release directory', () {
    final manifest = compactManifest('https://downloads.example');
    final releases = manifest['releases']! as Map<String, Object?>;
    final shared = releases['1.0.15']! as Map<String, Object?>;
    shared.remove('base_url');
    shared['checksums_url'] = 'https://metadata.example/sums?version=15';
    shared['signature_url'] = 'https://metadata.example/signature?version=15';
    final windows =
        (manifest['platforms']! as Map<String, Object?>)['windows']!
            as Map<String, Object?>;
    final downloads = windows['downloads']! as Map<String, Object?>;
    for (final entry in downloads.entries) {
      (entry.value! as Map<String, Object?>)['url'] =
          'https://another-host.example/get/${entry.key}?version=15';
    }
    final release = releaseForCheck(
      windows,
      os: 'windows',
      current: '1.0.14',
      releases: releases,
    )!;
    expect(release.checksumsUrl, shared['checksums_url']);
    expect(release.signatureUrl, shared['signature_url']);
    expect(
      release.installSource(os: 'windows')!['url'],
      'https://another-host.example/get/archive-x64?version=15',
    );
  });

  test('compact invalid references and explicit URLs are not guessed', () {
    for (final change in <String, Object?>{
      'missing-version': null,
      'base_url': 'http://downloads.example/files/',
      'base-query': 'https://downloads.example/files/?token=example',
      'checksums_file': '../SHA256SUMS.txt',
      'signature_file': '',
      'asset-url': 'http://downloads.example/package.zip',
      'asset-file': '../package.zip',
    }.entries) {
      final manifest = compactManifest('https://downloads.example');
      final releases = manifest['releases']! as Map<String, Object?>;
      final shared = releases['1.0.15']! as Map<String, Object?>;
      final windows =
          (manifest['platforms']! as Map<String, Object?>)['windows']!
              as Map<String, Object?>;
      if (change.key == 'missing-version') {
        releases.remove('1.0.15');
      } else if (change.key.startsWith('asset-')) {
        final downloads = windows['downloads']! as Map<String, Object?>;
        (downloads['archive-x64']! as Map<String, Object?>)[change.key ==
                    'asset-url'
                ? 'url'
                : 'file'] =
            change.value;
      } else {
        shared[change.key == 'base-query' ? 'base_url' : change.key] =
            change.value;
      }
      expect(
        releaseForCheck(
          windows,
          os: 'windows',
          current: '1.0.14',
          releases: releases,
        ),
        isNull,
        reason: change.key,
      );
    }
  });

  test('compact mandatory stable updates also apply to manual latest', () {
    final manifest = compactManifest('https://downloads.example');
    final channels =
        (manifest['platforms']! as Map<String, Object?>)['android']!
            as Map<String, Object?>;
    (channels['stable']! as Map<String, Object?>)['mandatory'] = true;
    final releases = manifest['releases']! as Map<String, Object?>;
    for (final current in ['1.0.14', '1.0.15']) {
      final latest = releaseForCheck(
        channels,
        os: 'android',
        current: current,
        check: UpdateCheck.manual,
        releases: releases,
      )!;
      expect(latest.version, '1.0.16');
      expect(latest.mandatory, current == '1.0.14');
    }
  });

  test(
    'Android manual offers retain a required stable update until installed',
    () {
      final channels = {
        'stable': record(
          'https://downloads.example',
          version: '1.0.15',
          mandatory: true,
        ),
        'latest': record('https://downloads.example', version: '1.0.16'),
      };
      expect(
        releaseForCheck(
          channels,
          os: 'android',
          current: '1.0.14',
          check: UpdateCheck.manual,
        )?.mandatory,
        isTrue,
      );
      expect(
        releaseForCheck(
          channels,
          os: 'android',
          current: '1.0.15',
          check: UpdateCheck.manual,
        )?.mandatory,
        isFalse,
      );
    },
  );

  test(
    'flat manifests remain usable during deployment for both Android checks',
    () {
      for (final check in UpdateCheck.values) {
        expect(
          releaseForCheck(
            record('https://downloads.example'),
            os: 'android',
            current: '1.0.0',
            check: check,
          )?.version,
          '1.2.3',
        );
        expect(
          releaseForCheck(
            record('https://downloads.example'),
            os: 'windows',
            current: '1.0.0',
            check: check,
          )?.version,
          '1.2.3',
        );
      }
    },
  );

  test('external URLs and fixed signed filenames survive serialization', () {
    final value = record('https://downloads.example', mandatory: true);
    final release = releaseFromJson(value)!;
    expect(release.mandatory, isTrue);
    final source = release.installSource(os: 'windows');
    expect(source, {
      'file': 'package-archive-x64.zip',
      'url': 'https://downloads.example/download/archive-x64?version=1.2.3',
      'checksums_url': 'https://downloads.example/checksums',
      'signature_url': 'https://downloads.example/signature',
    });
    expect(
      releaseFromJson(jsonDecode(jsonEncode(release.toJson())))!.toJson(),
      release.toJson(),
    );
    expect(
      release.installSource(
        os: 'linux',
        platformVersion: 'linux_arm64',
      )!['file'],
      'package-arm64.zip',
    );
    expect(release.installSource(os: 'macos')!['file'], 'package-archive.zip');
  });

  test('malformed and unsafe manifest entries are rejected', () {
    for (final change in <Map<String, Object?>>[
      {'version': 'v1.2.3'},
      {'mandatory': 'true'},
      {'checksums_url': 'http://downloads.example/checksums'},
      {'signature_url': 'file:///signature'},
      {'release_url': 'javascript:alert(1)'},
      {
        'downloads': {
          'archive-x64': {
            'file': '../package.zip',
            'url': 'https://downloads.example/file',
          },
        },
      },
      {
        'downloads': {
          'archive-x64': {
            'file': 'package.zip',
            'url': 'https://user:pass@downloads.example/file',
          },
        },
      },
    ]) {
      expect(
        releaseFromJson({...record('https://downloads.example'), ...change}),
        isNull,
        reason: '$change',
      );
    }
  });

  test(
    'cached metadata retains links and mandatory status after a restart',
    () async {
      final dir = await Directory.systemTemp.createTemp('update-metadata-');
      addTearDown(() => dir.delete(recursive: true));
      final settings = AppSettings(file: File('${dir.path}/app-settings.json'));
      final release = releaseFromJson(
        record('https://downloads.example', mandatory: true),
      )!;
      settings.update(
        updateVersion: release.version,
        updateUrl: release.url,
        updateDetails: release.toJson(),
      );
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      AppSettings saved;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        saved = await AppSettings.load(dir.path);
      } while (saved.updateDetails.isEmpty &&
          DateTime.now().isBefore(deadline));
      final cached = releaseFromJson(saved.updateDetails)!;
      expect(cached.mandatory, isTrue);
      expect(
        cached.installSource(os: 'windows'),
        release.installSource(os: 'windows'),
      );
    },
  );
}
