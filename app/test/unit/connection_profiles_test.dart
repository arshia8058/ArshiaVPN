import 'package:arshia_vpn/servers/connection_profiles.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an empty config is the engine defaults: Browsing', () {
    expect(currentProfile({}), ProfileId.browsing);
    expect(profileById(ProfileId.browsing).changes({}), isEmpty);
  });

  test('a profile lists exactly what it changes, with the value before', () {
    final config = <String, Object?>{
      'proxy': {'transport': 'h3', 'upstream_connections': 1.0},
    };
    final download = profileById(ProfileId.download);
    final changes = {
      for (final c in download.changes(config)) c.setting.key: c.before,
    };
    expect(changes, {'proxy.transport': 'h3', 'proxy.upstream_connections': 1});
    expect(download.restartsFor(config), isTrue);
  });

  test('applying writes only real config keys and then matches', () {
    final config = <String, Object?>{
      'proxy': {'listen': '127.0.0.1:10810'},
      'routing': {'enabled': true},
    };
    final gaming = profileById(ProfileId.gaming);
    gaming.applyTo(config);
    expect(config['proxy'], {
      'listen': '127.0.0.1:10810',
      'ip_version': 'dual',
      'upstream_connections': 2,
    });
    expect(config['tun'], {'quic': true});
    expect(config['routing'], {'enabled': true});
    expect(currentProfile(config), ProfileId.gaming);
    expect(gaming.smartLocation, isTrue);
  });

  test('only QUIC changing does not restart the engine', () {
    final config = <String, Object?>{
      'tun': {'quic': true},
    };
    final browsing = profileById(ProfileId.browsing);
    expect(browsing.changes(config).single.setting.key, 'tun.quic');
    expect(browsing.restartsFor(config), isFalse);
  });

  test('every profile sets only settings the core knows', () {
    const known = {
      'proxy.transport',
      'proxy.ip_version',
      'proxy.upstream_connections',
      'tun.quic',
    };
    for (final p in connectionProfiles) {
      for (final s in p.settings) {
        expect(known, contains(s.key));
      }
    }
  });
}
