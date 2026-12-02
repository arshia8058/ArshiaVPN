import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../servers/geo.dart';
import '../servers/world_dots.dart';
import 'theme.dart';

/// A pin: one city of a location, where the table puts it.
class MapPin {
  const MapPin(this.location, this.city, this.point, this.exact);
  final Location location;
  final String city;
  final GeoPoint point;

  /// The city itself is in the table; otherwise the pin stands at its
  /// country's point.
  final bool exact;
}

/// The pins for [locations]: one per city, or one per country when the
/// core lists no cities (an older core).
List<MapPin> pinsFor(Iterable<Location> locations) {
  final pins = <MapPin>[];
  for (final l in locations) {
    if (l.recommended || l.code.toUpperCase() == 'REC') continue;
    final cities = l.cities.isNotEmpty ? l.cities : [l.city];
    final seen = <String>{};
    for (final city in cities) {
      final p = locate(l.code, city);
      if (p == null) continue;
      final key = '${p.lat},${p.lon}';
      if (!seen.add(key)) continue;
      pins.add(MapPin(l, city, p, knowsCity(city)));
    }
  }
  return pins;
}

/// Equirectangular projection onto [size], matching the dot grid.
Offset project(GeoPoint p, Size size) => Offset(
  (p.lon + 180) / 360 * size.width,
  (worldDotsNorth - p.lat) / (worldDotsNorth - worldDotsSouth) * size.height,
);

/// The offline world map: land as a grid of dots, Mozilla's cities as
/// pins colored by their location's measured delay. Pinch to zoom; a tap
/// reports the nearest pin.
class WorldMap extends StatefulWidget {
  const WorldMap({
    super.key,
    required this.locations,
    required this.selected,
    required this.onPin,
  });

  final List<Location> locations;

  /// The location in use (upper-case code), drawn with a ring.
  final String selected;
  final ValueChanged<MapPin> onPin;

  @override
  State<WorldMap> createState() => _WorldMapState();
}

class _WorldMapState extends State<WorldMap> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    final pins = pinsFor(widget.locations);
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final height = width * worldDotsRows / worldDotsCols;
        final size = Size(width, height);
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: height.clamp(0, box.maxHeight).toDouble(),
            decoration: BoxDecoration(
              border: Border.all(color: Palette.hairline),
              borderRadius: BorderRadius.circular(18),
              gradient: const RadialGradient(
                colors: [Color(0xFF151A1F), Color(0xFF0B0D10)],
                radius: 1.1,
              ),
            ),
            child: InteractiveViewer(
              transformationController: _transform,
              minScale: 1,
              maxScale: 5,
              boundaryMargin: EdgeInsets.zero,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final scale = _transform.value.getMaxScaleOnAxis();
                  MapPin? best;
                  var bestD = 28 / scale;
                  for (final p in pins) {
                    final dist =
                        (project(p.point, size) - d.localPosition).distance;
                    if (dist < bestD) {
                      bestD = dist;
                      best = p;
                    }
                  }
                  if (best != null) widget.onPin(best);
                },
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: size,
                    painter: _MapPainter(
                      pins,
                      widget.selected,
                      accent.accent,
                      accent.bright,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.pins, this.selected, this.accent, this.bright);

  final List<MapPin> pins;
  final String selected;
  final Color accent;
  final Color bright;

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / worldDotsCols;
    final ch = size.height / worldDotsRows;
    final r = (cw < ch ? cw : ch) * 0.28;
    final points = <Offset>[];
    for (var y = 0; y < worldDotsRows; y++) {
      final row = worldDots[y];
      for (var x = 0; x < worldDotsCols; x++) {
        if (row.codeUnitAt(x) == 0x23) {
          points.add(Offset((x + 0.5) * cw, (y + 0.5) * ch));
        }
      }
    }
    canvas.drawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = const Color(0xFF3A424C)
        ..strokeWidth = r * 2
        ..strokeCap = StrokeCap.round,
    );
    for (final p in pins) {
      final o = project(p.point, size);
      final l = p.location;
      final color = l.answered && l.pingError.isEmpty
          ? pingColor(l.pingMs, bright)
          : l.pingError.isNotEmpty
          ? Palette.danger
          : const Color(0xFF9AA3AD);
      final mine = l.code.toUpperCase() == selected;
      canvas.drawCircle(
        o,
        mine ? 9 : 6,
        Paint()..color = color.withValues(alpha: 0.16),
      );
      canvas.drawCircle(o, 3.1, Paint()..color = color);
      if (mine) {
        canvas.drawCircle(
          o,
          6.5,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.pins != pins || old.selected != selected || old.accent != accent;
}
