import 'dart:convert';

/// The in-app updater's pure parts (no network, no files): what a GitHub
/// release says, which of its APKs this phone takes, and which links may be
/// followed. The network and the install are in app_updater.dart and
/// UpdateInstaller.kt.

/// The repository the updates come from: its GitHub Releases are the only
/// source, with no server of ArshiaVPN's own.
const updateRepo = 'arshia8058/ArshiaVPN';

/// A version "major.minor.patch" (an optional leading v), as numbers, so
/// 2.10.0 is newer than 2.9.0 (a string comparison says the opposite).
/// null for anything else: "2.3", "2.3.1-beta", "latest".
List<int>? parseVersion(String? text) {
  if (text == null) return null;
  final m = RegExp(r'^[vV]?(\d{1,6})\.(\d{1,6})\.(\d{1,6})$')
      .firstMatch(text.trim());
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}

/// Compares two versions: below 0 when [a] is older, 0 when the same, above
/// 0 when newer. An unreadable version counts as older than any.
int compareVersions(String a, String b) {
  final x = parseVersion(a), y = parseVersion(b);
  if (x == null || y == null) {
    return (x == null ? 0 : 1) - (y == null ? 0 : 1);
  }
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

/// Whether [candidate] is a newer version than [current].
bool isNewer(String candidate, String current) =>
    parseVersion(candidate) != null && compareVersions(candidate, current) > 0;

/// The processor types the release builds an APK for (android.yml); any
/// other phone takes the universal APK.
const splitAbis = ['arm64-v8a', 'armeabi-v7a', 'x86_64'];

/// One file of a release.
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    required this.size,
    this.sha256,
  });

  final String name;
  final String url;

  /// Its size in bytes, as GitHub states it (0: unknown).
  final int size;

  /// Its SHA-256 (64 lower-case hex digits), from GitHub's own digest of the
  /// uploaded file; null when GitHub did not give one.
  final String? sha256;

  Map<String, Object?> toJson() => {
    'name': name,
    'url': url,
    'size': size,
    if (sha256 != null) 'sha256': sha256,
  };

  static ReleaseAsset? fromJson(Object? j) {
    if (j is! Map) return null;
    final name = j['name'], url = j['url'], size = j['size'];
    if (name is! String || url is! String) return null;
    final sha = j['sha256'];
    return ReleaseAsset(
      name: name,
      url: url,
      size: size is int ? size : 0,
      sha256: sha is String && isSha256(sha) ? sha : null,
    );
  }
}

/// The newest stable release, as the updater keeps it.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.tag,
    required this.name,
    required this.notes,
    required this.pageUrl,
    required this.assets,
    this.publishedAt,
    this.prerelease = false,
  });

  /// "2.4.0".
  final String version;

  /// "v2.4.0".
  final String tag;

  /// The release's title ("ArshiaVPN v2.4.0").
  final String name;

  /// What changed, as the release's description says it (Markdown).
  final String notes;

  /// The release's page on GitHub.
  final String pageUrl;
  final DateTime? publishedAt;

  /// Marked "Pre-release" on GitHub: offered only to who asked for test
  /// versions (Settings › Updates).
  final bool prerelease;

  /// The release's APKs and its checksum list only: other files are never
  /// kept, so they can never be downloaded.
  final List<ReleaseAsset> assets;

  Map<String, Object?> toJson() => {
    'version': version,
    'tag': tag,
    'name': name,
    'notes': notes,
    'page': pageUrl,
    if (publishedAt != null) 'published': publishedAt!.toIso8601String(),
    if (prerelease) 'prerelease': true,
    'assets': [for (final a in assets) a.toJson()],
  };

  /// A release kept earlier; null when anything in it is not as written.
  static AppRelease? fromJson(Object? j, {String repo = updateRepo}) {
    if (j is! Map) return null;
    final version = j['version'], tag = j['tag'], page = j['page'];
    if (version is! String ||
        tag is! String ||
        page is! String ||
        parseVersion(version) == null ||
        tag != 'v$version' ||
        !isReleasePage(page, repo, tag)) {
      return null;
    }
    final list = j['assets'];
    final assets = <ReleaseAsset>[
      if (list is List)
        for (final a in list.map(ReleaseAsset.fromJson))
          if (a != null && isAssetUrl(a.url, repo, tag, a.name)) a,
    ];
    final published = j['published'];
    return AppRelease(
      version: version,
      tag: tag,
      name: j['name'] is String ? j['name']! as String : tag,
      notes: j['notes'] is String ? j['notes']! as String : '',
      pageUrl: page,
      publishedAt: published is String ? DateTime.tryParse(published) : null,
      prerelease: j['prerelease'] == true,
      assets: assets,
    );
  }

  /// The APK for a phone whose processor is [abi]: its own APK when the
  /// release has one, else the universal APK, else the release's only APK.
  /// The debug and unsigned builds are never chosen. null: no APK to take.
  ReleaseAsset? apkFor(String abi) {
    ReleaseAsset? named(String n) {
      for (final a in assets) {
        if (a.name == n) return a;
      }
      return null;
    }

    final prefix = 'ArshiaVPN-$version-';
    if (splitAbis.contains(abi)) {
      final own = named('$prefix$abi.apk');
      if (own != null) return own;
    }
    final universal = named('${prefix}universal.apk') ?? named('ArshiaVPN.apk');
    if (universal != null) return universal;
    final apks = [
      for (final a in assets)
        if (a.name.endsWith('.apk') &&
            !a.name.contains('-debug') &&
            !a.name.contains('-unsigned'))
          a,
    ];
    return apks.length == 1 ? apks.single : null;
  }

  /// The release's checksum list (SHA256SUMS.txt), when it has one.
  ReleaseAsset? get checksums {
    for (final a in assets) {
      if (a.name == 'SHA256SUMS.txt') return a;
    }
    return null;
  }

  /// The notes as plain lines for the screen: headings, emphasis, links and
  /// list marks taken out, empty lines dropped.
  List<String> get noteLines => plainNotes(notes);
}

/// The release GitHub's API returned ([json], from
/// /repos/{repo}/releases/latest); null for a draft, a pre-release (unless
/// [prerelease] allows it), a tag that is not `v<major.minor.patch>`, or
/// links outside the repository's releases.
AppRelease? releaseFromGitHub(
  Object? json, {
  String repo = updateRepo,
  bool prerelease = false,
}) {
  if (json is! Map) return null;
  if (json['draft'] == true) return null;
  final pre = json['prerelease'] == true;
  if (pre && !prerelease) return null;
  final tag = json['tag_name'];
  final page = json['html_url'];
  if (tag is! String || page is! String) return null;
  final v = parseVersion(tag);
  if (v == null || !tag.startsWith('v')) return null;
  final version = v.join('.');
  if (tag != 'v$version' || !isReleasePage(page, repo, tag)) return null;
  final list = json['assets'];
  final assets = <ReleaseAsset>[];
  if (list is List) {
    for (final a in list) {
      if (a is! Map) continue;
      final name = a['name'], url = a['browser_download_url'], size = a['size'];
      if (name is! String || url is! String) continue;
      if (!name.endsWith('.apk') && name != 'SHA256SUMS.txt') continue;
      if (!isAssetUrl(url, repo, tag, name)) continue;
      if (a['state'] is String && a['state'] != 'uploaded') continue;
      final digest = a['digest'];
      String? sha;
      if (digest is String && digest.startsWith('sha256:')) {
        final hex = digest.substring(7).toLowerCase();
        if (isSha256(hex)) sha = hex;
      }
      assets.add(
        ReleaseAsset(
          name: name,
          url: url,
          size: size is int && size > 0 ? size : 0,
          sha256: sha,
        ),
      );
    }
  }
  final published = json['published_at'];
  final name = json['name'];
  final body = json['body'];
  return AppRelease(
    version: version,
    tag: tag,
    name: name is String && name.trim().isNotEmpty ? name.trim() : tag,
    notes: body is String ? body : '',
    pageUrl: page,
    publishedAt: published is String ? DateTime.tryParse(published) : null,
    prerelease: pre,
    assets: assets,
  );
}

/// The newest release in GitHub's list ([json], from
/// /repos/{repo}/releases): stable ones, and pre-releases too when
/// [prerelease]; drafts never. Compared by version, not by date. null when
/// none is usable.
AppRelease? newestFromGitHubList(
  Object? json, {
  String repo = updateRepo,
  bool prerelease = false,
}) {
  if (json is! List) return null;
  AppRelease? best;
  for (final item in json) {
    final r = releaseFromGitHub(item, repo: repo, prerelease: prerelease);
    if (r == null) continue;
    if (best == null || compareVersions(r.version, best.version) > 0) best = r;
  }
  return best;
}

bool isSha256(String s) => RegExp(r'^[0-9a-f]{64}$').hasMatch(s);

/// Whether [url] is exactly the page of release [tag] of [repo].
bool isReleasePage(String url, String repo, String tag) =>
    url == 'https://github.com/$repo/releases/tag/$tag';

/// Whether [url] is exactly the download link of file [name] of release
/// [tag] of [repo], on github.com over HTTPS.
bool isAssetUrl(String url, String repo, String tag, String name) =>
    !name.contains('/') &&
    url == 'https://github.com/$repo/releases/download/$tag/$name';

/// The hosts a download may be sent to: GitHub, and the storage GitHub
/// sends a release file's download to. Over HTTPS only.
bool isTrustedDownloadHost(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
  final h = uri.host.toLowerCase();
  return h == 'github.com' ||
      h == 'objects.githubusercontent.com' ||
      h == 'release-assets.githubusercontent.com' ||
      h == 'github-releases.githubusercontent.com';
}

/// The SHA-256 of [file] in a `sha256sum` list (`<hex>  <name>` or
/// `<hex> *<name>`); null when the list does not name it.
String? sha256From(String sums, String file) {
  for (final raw in const LineSplitter().convert(sums)) {
    final m = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$').firstMatch(raw.trim());
    if (m != null && m.group(2)!.trim() == file) {
      return m.group(1)!.toLowerCase();
    }
  }
  return null;
}

/// Markdown notes as plain lines.
List<String> plainNotes(String markdown) {
  final out = <String>[];
  for (final raw in const LineSplitter().convert(markdown)) {
    var line = raw.trim();
    if (line.isEmpty || RegExp(r'^[-*_]{3,}$').hasMatch(line)) continue;
    // A list item wrapped onto the next lines: one line again.
    final continues =
        raw.startsWith(RegExp(r'\s')) &&
        !RegExp(r'^([-*+]|\d+\.)\s').hasMatch(line) &&
        out.isNotEmpty &&
        out.last.startsWith('•');
    line = line
        .replaceFirst(RegExp(r'^#{1,6}\s*'), '')
        .replaceFirst(RegExp(r'^>\s*'), '')
        .replaceFirst(RegExp(r'^([-*+]|\d+\.)\s+'), '• ')
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'\*\*|__|`'), '');
    if (line.isEmpty || line == '•') continue;
    if (continues) {
      out[out.length - 1] = '${out.last} $line';
    } else {
      out.add(line);
    }
  }
  return out;
}

/// The part of the notes in the reader's language when the notes give both
/// ("**en:**" and "**fa:**" lines, as CHANGELOG.md does); all of them
/// otherwise.
List<String> notesFor(List<String> lines, {required bool persian}) {
  final tagged = RegExp(r'^(•\s*)?(en|fa):\s*', caseSensitive: false);
  if (!lines.any(tagged.hasMatch)) return lines;
  final want = persian ? 'fa' : 'en';
  return [
    for (final l in lines)
      if (tagged.firstMatch(l) case final m?)
        if (m.group(2)!.toLowerCase() == want)
          '• ${l.substring(m.end)}'
        else
          null
      else if (!l.startsWith('•'))
        l,
  ].whereType<String>().toList();
}

/// A size in bytes for the screen: "18.4 MB".
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
