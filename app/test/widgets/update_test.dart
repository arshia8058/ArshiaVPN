// The in-app update on screen: the home card and its states, × closing it,
// and Settings › Updates, in English and Persian, on a small phone.
import 'package:arshia_vpn/engine/app_update.dart';
import 'package:arshia_vpn/engine/app_updater.dart';
import 'package:arshia_vpn/ui/update_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

class _Platform implements UpdatePlatform {
  int downloads = 0;
  @override
  set onInstallResult(void Function(String status, String? message) f) {}
  @override
  Future<String> abi() async => 'arm64-v8a';
  @override
  Future<String> downloadDir() async => '/nonexistent/updates';
  @override
  Future<bool> canInstall() async => true;
  @override
  Future<void> openInstallSettings() async {}
  @override
  Future<void> install(String path) async {}
  @override
  Future<String?> verify(String path, {String? sha256, int size = 0}) async =>
      null;
  @override
  Future<void> downloadNotice({
    required bool on,
    int received = 0,
    int total = 0,
  }) async {}
}

AppRelease release(String v) => releaseFromGitHub({
  'tag_name': 'v$v',
  'name': 'ArshiaVPN v$v',
  'html_url': 'https://github.com/arshia8058/ArshiaVPN/releases/tag/v$v',
  'published_at': '2026-12-04T10:00:00Z',
  'body':
      '## $v\n\n- **en:** Updates inside the app\n'
      '- **fa:** به‌روزرسانی داخل برنامه\n',
  'assets': [
    {
      'name': 'ArshiaVPN-$v-arm64-v8a.apk',
      'size': 21 * 1024 * 1024,
      'browser_download_url':
          'https://github.com/arshia8058/ArshiaVPN/releases/download/v$v/ArshiaVPN-$v-arm64-v8a.apk',
    },
  ],
})!;

AppUpdater updater({String? latest}) {
  final u = AppUpdater(platform: _Platform(), current: '2.3.1');
  if (latest != null) {
    u
      ..latest = release(latest)
      ..stage = UpdateStage.available;
  }
  return u;
}

Future<void> pumpHome(WidgetTester tester, {String lang = 'en'}) async {
  final h = Harness(demoApi(state: 'off'), lang: lang);
  await h.pump(tester, size: const Size(720, 1520), ratio: 2);
}

void main() {
  tearDown(() => AppUpdater.instance = null);

  testWidgets('no newer version: no card', (tester) async {
    AppUpdater.instance = updater();
    await pumpHome(tester);
    expect(find.text('A new ArshiaVPN is out'), findsNothing);
  });

  testWidgets('a newer version: the card, × closes it', (tester) async {
    final u = AppUpdater.instance = updater(latest: '2.4.0');
    await pumpHome(tester);
    expect(find.text('A new ArshiaVPN is out'), findsOneWidget);
    expect(find.text('Version 2.4.0 · you have 2.3.1'), findsOneWidget);
    expect(find.text('Download and install'), findsOneWidget);
    expect(find.textContaining('Updates inside the app'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('A new ArshiaVPN is out'), findsNothing);
    expect(u.dismissed, '2.4.0');
    // A newer version shows again.
    u.latest = release('2.5.0');
    u.stage = UpdateStage.available;
    u.changed();
    await tester.pumpAndSettle();
    expect(find.text('Version 2.5.0 · you have 2.3.1'), findsOneWidget);
  });

  testWidgets('its date, and Later puts it off', (tester) async {
    final u = AppUpdater.instance = updater(latest: '2.4.0');
    await pumpHome(tester);
    expect(find.text('Released Dec 4, 2026'), findsOneWidget);
    await tester.ensureVisible(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('A new ArshiaVPN is out'), findsNothing);
    expect(u.snoozed, '2.4.0');
    expect(u.dismissed, isEmpty, reason: 'put off, not skipped');
  });

  testWidgets('the card in Persian', (tester) async {
    AppUpdater.instance = updater(latest: '2.4.0');
    await pumpHome(tester, lang: 'fa');
    expect(find.text('نسخه جدید ArshiaVPN منتشر شد'), findsOneWidget);
    expect(find.text('دانلود و نصب'), findsOneWidget);
    expect(find.text('منتشرشده در ۱۳ آذر ۱۴۰۵'), findsOneWidget);
    expect(find.text('بعداً یادآوری کن'), findsOneWidget);
    expect(find.textContaining('به‌روزرسانی داخل برنامه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each step of the download on the card', (tester) async {
    final u = AppUpdater.instance = updater(latest: '2.4.0');
    await pumpHome(tester);
    void go(UpdateStage s) {
      u.stage = s;
      u.changed();
    }

    u
      ..received = 8 * 1024 * 1024
      ..total = 21 * 1024 * 1024;
    go(UpdateStage.downloading);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Downloading: 38% · 8.0 MB of 21.0 MB'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
    go(UpdateStage.verifying);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Checking the file…'), findsOneWidget);
    u.readyPath = '/x.apk';
    go(UpdateStage.ready);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Checked and ready to install'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
    go(UpdateStage.needsPermission);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Allow installing the update'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    go(UpdateStage.cancelled);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Resume download'), findsOneWidget);
    u
      ..error = UpdateError.hash
      ..failedOnCheck = false;
    go(UpdateStage.failed);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Download failed'), findsOneWidget);
    expect(find.textContaining('SHA-256'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings › Updates: up to date and the automatic check', (
    tester,
  ) async {
    final u = updater()
      ..latest = release('2.3.1')
      ..stage = UpdateStage.upToDate
      ..lastCheck = DateTime.now().subtract(const Duration(hours: 2));
    await tester.pumpWidget(MaterialApp(home: UpdatesPage(updater: u)));
    expect(find.text('ArshiaVPN is up to date'), findsOneWidget);
    expect(find.text('2 h ago'), findsOneWidget);
    expect(find.text('Check for updates'), findsOneWidget);
    await tester.tap(find.text('Check for updates automatically'));
    await tester.pump();
    expect(u.autoCheck, isFalse);
    expect(find.text('Released'), findsOneWidget);
    expect(find.text('Dec 4, 2026'), findsOneWidget);
    expect(find.text('Offer test versions'), findsOneWidget);
    expect(u.beta, isFalse);
  });

  testWidgets('Settings › Updates: a new version and its notes', (
    tester,
  ) async {
    final u = updater(latest: '2.4.0');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa'),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: UpdatesPage(updater: u),
      ),
    );
    expect(find.text('نسخه نصب‌شده'), findsOneWidget);
    expect(find.text('۲٫۴٫۰'), findsOneWidget);
    expect(find.text('دانلود و نصب'), findsOneWidget);
    expect(find.text('تغییرات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
