import 'dart:io';

import 'package:arshia_vpn/storage/prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'favorites toggle and recents keep the newest first, without repeats',
    () {
      final p = UserPrefs();
      p.toggleFavorite('de');
      p.toggleFavorite('NL');
      p.toggleFavorite('DE');
      expect(p.favorites, ['NL']);
      for (final c in ['a1', 'b2', 'a1', 'c3']) {
        p.addRecent(c);
      }
      expect(p.recents, ['C3', 'A1', 'B2']);
      for (var i = 0; i < 20; i++) {
        p.addRecent('X$i');
      }
      expect(p.recents.length, UserPrefs.maxRecents);
    },
  );

  test('outcomes count and keep at most their limit', () {
    final p = UserPrefs();
    p.recordOutcome('de', ok: true);
    p.recordOutcome('DE', ok: false);
    expect(p.outcomes['DE']!.ok, 1);
    expect(p.outcomes['DE']!.failed, 1);
    final t = DateTime(2026);
    for (var i = 0; i < UserPrefs.maxOutcomes + 5; i++) {
      p.recordOutcome('C$i', ok: true, at: t.add(Duration(minutes: i)));
    }
    expect(p.outcomes.length, UserPrefs.maxOutcomes);
  });

  test('everything is saved and read back from the data folder', () async {
    final dir = await Directory.systemTemp.createTemp('prefs');
    addTearDown(() => dir.delete(recursive: true));
    final p = await UserPrefs.load(dir.path);
    p
      ..toggleFavorite('SE')
      ..addRecent('JP')
      ..recordOutcome('SE', ok: true)
      ..update(
        accent: Accent.aqua,
        haptics: false,
        smart: true,
        autoConnectUntrustedWifi: true,
        trustedSsids: ['Home'],
      );
    await p.flush();
    final back = await UserPrefs.load(dir.path);
    expect(back.favorites, ['SE']);
    expect(back.recents, ['JP']);
    expect(back.accent, Accent.aqua);
    expect(back.haptics, isFalse);
    expect(back.smart, isTrue);
    expect(back.autoConnectUntrustedWifi, isTrue);
    expect(back.autoReconnect, isTrue);
    expect(back.trustedSsids, ['Home']);
    expect(back.outcomes['SE']!.ok, 1);
  });

  test('a damaged file gives the defaults', () async {
    final dir = await Directory.systemTemp.createTemp('prefs');
    addTearDown(() => dir.delete(recursive: true));
    File('${dir.path}/arshia_prefs.json').writeAsStringSync('{not json');
    final p = await UserPrefs.load(dir.path);
    expect(p.favorites, isEmpty);
    expect(p.accent, Accent.emerald);
  });

  test('values of the wrong type never stop the app from starting', () async {
    final dir = await Directory.systemTemp.createTemp('prefs');
    addTearDown(() => dir.delete(recursive: true));
    File('${dir.path}/arshia_prefs.json').writeAsStringSync(
      '{"favorites": ["DE"], "outcomes": {"de": {"ok": "3", "failed": null}}}',
    );
    final p = await UserPrefs.load(dir.path);
    expect(p.favorites, ['DE']);
    expect(p.outcomes['DE']?.ok, 0);
    File('${dir.path}/arshia_prefs.json').writeAsStringSync(
      '{"favorites": ["DE"], "outcomes": {"de": 5}, "accent": 7}',
    );
    final q = await UserPrefs.load(dir.path);
    expect(q.accent, Accent.emerald);
  });
}
