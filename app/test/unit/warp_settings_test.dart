import 'package:arshia_vpn/engine/announcements.dart';
import 'package:arshia_vpn/engine/android_core.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/engine/models_more.dart';
import 'package:arshia_vpn/l10n/app_localizations_en.dart';
import 'package:arshia_vpn/ui/servers_page.dart';
import 'package:arshia_vpn/ui/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WARP field validation follows the core contract', () {
    expect(warpSniValid(''), isTrue);
    expect(warpSniValid('chatgpt.com'), isTrue);
    expect(warpSniValid('www.cloudflare.com'), isTrue);
    expect(warpSniValid('localhost'), isFalse);
    expect(warpSniValid('not a host'), isFalse);
    expect(warpSniValid('-bad.example.com'), isFalse);

    expect(warpEndpointValid(''), isTrue);
    expect(warpEndpointValid('162.159.198.2:443'), isTrue);
    expect(warpEndpointValid('[2606:4700::1]:443'), isTrue);
    expect(warpEndpointValid('162.159.198.2'), isFalse);
    expect(warpEndpointValid('example.com:443'), isFalse);
    expect(warpEndpointValid('162.159.198.2:0'), isFalse);
    expect(warpEndpointValid('162.159.198.2:65536'), isFalse);

    expect(warpMtuValid(''), isTrue);
    expect(warpMtuValid('576'), isTrue);
    expect(warpMtuValid('1280'), isTrue);
    expect(warpMtuValid('1500'), isTrue);
    expect(warpMtuValid('575'), isFalse);
    expect(warpMtuValid('1501'), isFalse);
    expect(warpMtuValid('big'), isFalse);
  });

  test('status carries the WARP ways and SNI names when the core says', () {
    final s = CoreStatus.fromJson({
      'warp': {
        'available': true,
        'ways': ['sni', 'fragment'],
        'sni_names': ['chatgpt.com'],
        'sni': 'chatgpt.com',
      },
      'tun': {'state': 'on', 'upstream_loop': '127.0.0.1:1080'},
    });
    expect(s.warpWays, ['sni', 'fragment']);
    expect(s.warpSniNames, ['chatgpt.com']);
    expect(s.warpSni, 'chatgpt.com');
    expect(s.tun?.upstreamLoop, '127.0.0.1:1080');

    final bare = CoreStatus.fromJson(const {});
    expect(bare.warpWays, isEmpty);
    expect(bare.warpSni, '');
  });

  test('routing info carries missing tags and source regions', () {
    final info = RoutingInfo.fromJson({
      'region': 'ir',
      'missing_tags': ['geosite:ir'],
      'source': 'a',
      'sources': [
        {
          'id': 'a',
          'name': 'A',
          'geosite_url': 'https://example.com/g.dat',
          'geoip_url': 'https://example.com/i.dat',
          'missing_regions': ['ir'],
        },
      ],
    });
    expect(info.region, 'ir');
    expect(info.missingTags, ['geosite:ir']);
    expect(info.sources.single.missingRegions, ['ir']);
  });

  test('no-location message names what was tried', () {
    final l = AppLocalizationsEn();
    expect(
      noLocationMessage(
        l,
        pingedThroughWarp: true,
        warpAvailable: true,
        warpOn: true,
      ),
      l.noLocationAnsweredWarp,
    );
    expect(
      noLocationMessage(
        l,
        pingedThroughWarp: false,
        warpAvailable: false,
        warpOn: false,
      ),
      l.noLocationAnsweredPlain,
    );
    expect(
      noLocationMessage(
        l,
        pingedThroughWarp: false,
        warpAvailable: true,
        warpOn: true,
      ),
      l.noLocationAnsweredWarpLater,
    );
    expect(
      noLocationMessage(
        l,
        pingedThroughWarp: false,
        warpAvailable: true,
        warpOn: false,
      ),
      l.noLocationAnswered,
    );
  });

  test('missing apps are kept but not counted', () {
    final r = AppRouting(
      onlyChosen: false,
      bypass: {'a.app', 'gone.app'},
      only: {'b.app'},
      suggested: const {},
      missing: {'gone.app'},
    );
    expect(r.chosenCount, 1);
    expect(r.bypassCount, 1);
    expect(r.bypass, contains('gone.app'));
  });

  test('announcements come from this project, in either document shape', () {
    for (final url in announcementUrls) {
      expect(url, contains('arshia8058/ArshiaVPN'));
      expect(url, isNot(contains('arman')));
    }
    final item = {
      'id': 'n',
      'enabled': true,
      'title': {'en': 'Hi'},
      'message': {'en': 'Body'},
    };
    expect(parseAnnouncementDocument([item])?.single.id, 'n');
    expect(
      parseAnnouncementDocument({
        'announcements': [item],
      })?.single.id,
      'n',
    );
    expect(parseAnnouncementDocument({'other': 1}), isNull);
    expect(parseAnnouncementDocument('nope'), isNull);
  });
}
