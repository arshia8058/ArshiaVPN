import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/servers/geo.dart';
import 'package:arshia_vpn/servers/world_dots.dart';
import 'package:arshia_vpn/ui/world_map.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('city names in Mozilla form find their points', () {
    expect(cityKey('New York, NY'), 'new york');
    expect(cityKey('São Paulo'), 'sao paulo');
    expect(knowsCity('Frankfurt'), isTrue);
    expect(locate('DE', 'Nowhere')?.lat, countryPoints['DE']!.lat);
    expect(locate('ZZ', 'Nowhere'), isNull);
  });

  test('pins: one per city, none for the recommended pseudo-location', () {
    final pins = pinsFor([
      Location.fromJson({'code': 'REC', 'recommended': true}),
      Location.fromJson({
        'code': 'US',
        'cities': [
          {'name': 'Dallas, TX'},
          {'name': 'Seattle, WA'},
        ],
      }),
      Location.fromJson({'code': 'NL', 'city': 'Amsterdam'}),
    ]);
    expect(pins.map((p) => p.city), ['Dallas, TX', 'Seattle, WA', 'Amsterdam']);
    expect(pins.every((p) => p.exact), isTrue);
  });

  test('the projection matches the land grid', () {
    expect(worldDots.length, worldDotsRows);
    expect(worldDots.every((r) => r.length == worldDotsCols), isTrue);
    const size = Size(360, 144);
    final london = project(cityPoints['london']!, size);
    final col = (london.dx / size.width * worldDotsCols).floor();
    final row = (london.dy / size.height * worldDotsRows).floor();
    // London is on land (or one cell from it, at this coarse grid).
    final near = [
      for (var dy = -1; dy <= 1; dy++)
        for (var dx = -1; dx <= 1; dx++) worldDots[row + dy][col + dx],
    ];
    expect(near, contains('#'));
  });
}
