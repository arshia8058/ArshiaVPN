import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/remote_flags.dart';
import 'format.dart';
import 'strings.dart';
import 'theme.dart';

part 'brand_mark.dart';

/// The glyphs of ArshiaVPN's own icon set, drawn with hairline strokes.
enum Glyph {
  home,
  servers,
  shield,
  stats,
  settings,
  globe,
  star,
  starFull,
  bolt,
  map,
  list,
}

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 24, this.color});

  final Glyph glyph;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _GlyphPainter(
        glyph,
        color ?? IconTheme.of(context).color ?? Palette.textSoft,
      ),
    ),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.scale(s);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case Glyph.home:
        canvas.drawPath(
          Path()
            ..moveTo(4, 10.5)
            ..lineTo(12, 4)
            ..lineTo(20, 10.5)
            ..lineTo(20, 19)
            ..quadraticBezierTo(20, 20, 19, 20)
            ..lineTo(14.5, 20)
            ..lineTo(14.5, 14.5)
            ..lineTo(9.5, 14.5)
            ..lineTo(9.5, 20)
            ..lineTo(5, 20)
            ..quadraticBezierTo(4, 20, 4, 19)
            ..close(),
          p,
        );
      case Glyph.servers:
        for (final y in [4.5, 13.5]) {
          canvas.drawRRect(
            RRect.fromLTRBR(4, y, 20, y + 6, const Radius.circular(3)),
            p,
          );
          canvas.drawCircle(
            Offset(8, y + 3),
            0.9,
            p..style = PaintingStyle.fill,
          );
          p.style = PaintingStyle.stroke;
          canvas.drawLine(Offset(12, y + 3), Offset(16.5, y + 3), p);
        }
      case Glyph.shield:
        canvas.drawPath(_shield(), p);
        canvas.drawPath(
          Path()
            ..moveTo(8.8, 12.2)
            ..lineTo(11.2, 14.5)
            ..lineTo(15.4, 9.8),
          p,
        );
      case Glyph.stats:
        canvas.drawRRect(
          RRect.fromLTRBR(4, 4, 20, 20, const Radius.circular(4)),
          p,
        );
        canvas.drawLine(const Offset(8.5, 16), const Offset(8.5, 12), p);
        canvas.drawLine(const Offset(12, 16), const Offset(12, 8), p);
        canvas.drawLine(const Offset(15.5, 16), const Offset(15.5, 10.5), p);
      case Glyph.settings:
        final c = const Offset(12, 12);
        final path = Path();
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8;
          final r = i.isEven ? 8.4 : 6.6;
          final pt = c + Offset(math.cos(a) * r, math.sin(a) * r);
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        canvas.drawPath(path, p);
        canvas.drawCircle(c, 2.8, p);
      case Glyph.globe:
        canvas.drawCircle(const Offset(12, 12), 8, p);
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(12, 12), width: 7, height: 16),
          p,
        );
        canvas.drawLine(const Offset(4, 12), const Offset(20, 12), p);
      case Glyph.star:
      case Glyph.starFull:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = i.isEven ? 8.0 : 3.6;
          final pt = Offset(12 + math.cos(a) * r, 12.6 + math.sin(a) * r);
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        path.close();
        if (glyph == Glyph.starFull) {
          canvas.drawPath(path, Paint()..color = color);
        }
        canvas.drawPath(path, p);
      case Glyph.bolt:
        canvas.drawPath(
          Path()
            ..moveTo(13, 3.5)
            ..lineTo(6.5, 13)
            ..lineTo(11.5, 13)
            ..lineTo(10.5, 20.5)
            ..lineTo(17.5, 10.5)
            ..lineTo(12.5, 10.5)
            ..close(),
          p,
        );
      case Glyph.map:
        canvas.drawPath(
          Path()
            ..moveTo(4, 6.5)
            ..lineTo(9, 4.5)
            ..lineTo(15, 6.5)
            ..lineTo(20, 4.5)
            ..lineTo(20, 17.5)
            ..lineTo(15, 19.5)
            ..lineTo(9, 17.5)
            ..lineTo(4, 19.5)
            ..close(),
          p,
        );
        canvas.drawLine(const Offset(9, 4.5), const Offset(9, 17.5), p);
        canvas.drawLine(const Offset(15, 6.5), const Offset(15, 19.5), p);
      case Glyph.list:
        for (final y in [7.0, 12.0, 17.0]) {
          canvas.drawCircle(Offset(5.5, y), 0.9, p..style = PaintingStyle.fill);
          p.style = PaintingStyle.stroke;
          canvas.drawLine(Offset(9, y), Offset(19.5, y), p);
        }
    }
  }

  static Path _shield() => Path()
    ..moveTo(12, 3.5)
    ..lineTo(19, 6.2)
    ..lineTo(19, 11.5)
    ..cubicTo(19, 15.8, 16, 18.8, 12, 20.5)
    ..cubicTo(8, 18.8, 5, 15.8, 5, 11.5)
    ..lineTo(5, 6.2)
    ..close();

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

/// ArshiaVPN's mark: a geometric "A" of two emerald strokes with a keyhole
/// in its crossbar, softly glowing (the app icon's mark; geometry from
/// tool/arshia_icons.py). [glow] off for small or busy places.
class ArshiaLogo extends StatelessWidget {
  const ArshiaLogo({super.key, this.size = 34, this.glow = true});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _LogoPainter(glow: glow)),
  );
}

/// The mark's outline in its 1024-unit box.
Path arshiaMarkPath() {
  final path = Path()..fillType = PathFillType.evenOdd;
  for (final ring in _markRings) {
    path.moveTo(ring[0], ring[1]);
    for (var i = 2; i < ring.length; i += 2) {
      path.lineTo(ring[i], ring[i + 1]);
    }
    path.close();
  }
  return path;
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({required this.glow});
  final bool glow;

  static const emerald = Color(0xFF10B981);
  static const emeraldLight = Color(0xFF5CF2BE);
  static const emeraldDark = Color(0xFF0B8A5F);
  static const neon = Color(0xFF39FF14);
  static final Path _mark = arshiaMarkPath();

  @override
  void paint(Canvas canvas, Size size) {
    const b = _markBounds;
    // The mark's longer side fills 86% of the box, centred.
    final k = size.shortestSide * 0.86 / math.max(b.width, b.height);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    canvas.translate(-b.center.dx, -b.center.dy);
    if (glow) {
      canvas.drawPath(
        _mark,
        Paint()
          ..color = neon.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.4 / k),
      );
      canvas.drawPath(
        _mark,
        Paint()
          ..color = emerald.withValues(alpha: 0.6)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.9 / k),
      );
    }
    canvas.drawPath(
      _mark,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [emeraldLight, emerald, emeraldDark],
          stops: [0, 0.45, 1],
        ).createShader(b),
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.glow != glow;
}

/// "Arshia" with "VPN" in a quieter tone.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 21});
  final double size;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text: 'Arshia',
            style: TextStyle(color: Palette.text),
          ),
          TextSpan(
            text: 'VPN',
            style: TextStyle(color: Palette.textMuted),
          ),
        ],
      ),
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
      ),
    ),
  );
}

/// A surface with a hairline border and a soft top light.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.radius = 18,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context).accent;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: highlight ? accent.withValues(alpha: 0.55) : Palette.hairline,
      ),
    );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B1F25), Color(0xFF14171B)],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A small uppercase-like section label.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 18, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Palette.textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A page title for the tabs.
class TabTitle extends StatelessWidget {
  const TabTitle(this.text, {super.key, this.trailing, this.inList = false});
  final String text;
  final Widget? trailing;

  /// Inside a list that has its own side padding.
  final bool inList;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(
      inList ? 4 : 20,
      14,
      inList ? 0 : 12,
      6,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: Palette.text,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A pill with a dot: the Protected chip and the check levels.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = true,
  });

  final String label;
  final Color color;
  final Widget? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: filled ? color.withValues(alpha: 0.12) : Colors.transparent,
      borderRadius: BorderRadius.circular(40),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon ??
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A country's flag in a circle, as on the Home favorites; Mozilla's
/// recommended pseudo-location shows a spark.
class FlagDisk extends StatelessWidget {
  const FlagDisk({
    super.key,
    required this.code,
    this.size = 40,
    this.ring = false,
  });

  final String code;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final c = code.toLowerCase();
    final accent = AccentScope.of(context).accent;
    final fallback = ColoredBox(
      color: Palette.steel,
      child: Center(
        child: Text(
          code.toUpperCase(),
          style: TextStyle(
            fontSize: size * 0.3,
            fontWeight: FontWeight.w700,
            color: Palette.textSoft,
          ),
        ),
      ),
    );
    Widget flag;
    if (c == 'rec' || c.isEmpty) {
      flag = ColoredBox(
        color: Palette.graphiteHigh,
        child: Center(
          child: GlyphIcon(Glyph.bolt, size: size * 0.55, color: accent),
        ),
      );
    } else if (bundledFlags.contains(c)) {
      flag = SvgPicture.asset(
        'assets/flags/$c.svg',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      );
    } else {
      flag = FutureBuilder(
        future: RemoteFlags.load(c),
        builder: (context, snap) => snap.data == null
            ? fallback
            : SvgPicture.memory(snap.data!, fit: BoxFit.cover),
      );
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A4048), Color(0xFF15181C)],
        ),
        border: Border.all(
          color: ring ? accent : Palette.hairlineStrong,
          width: ring ? 1.4 : 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(child: SizedBox.expand(child: flag)),
    );
  }
}

/// A small line chart of recent values with a soft fill.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    required this.color,
    this.height = 26,
  });

  final List<double> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: height,
      child: CustomPaint(
        painter: SparkPainter([values], [color]),
        size: Size.infinite,
      ),
    ),
  );
}

/// Draws one or more series on a shared scale.
class SparkPainter extends CustomPainter {
  SparkPainter(this.series, this.colors, {this.grid = false, this.fill = true});

  final List<List<double>> series;
  final List<Color> colors;
  final bool grid;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (grid) {
      final g = Paint()
        ..color = Palette.hairline
        ..strokeWidth = 1;
      for (var i = 1; i < 4; i++) {
        final y = size.height * i / 4;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
      }
    }
    var top = 1.0;
    for (final s in series) {
      for (final v in s) {
        top = math.max(top, v);
      }
    }
    for (var k = 0; k < series.length; k++) {
      final s = series[k];
      if (s.length < 2) continue;
      final path = Path();
      for (var i = 0; i < s.length; i++) {
        final x = size.width * i / (s.length - 1);
        final y = size.height - (s[i] / top) * (size.height - 3) - 1.5;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          final px = size.width * (i - 1) / (s.length - 1);
          final py = size.height - (s[i - 1] / top) * (size.height - 3) - 1.5;
          final mx = (px + x) / 2;
          path.cubicTo(mx, py, mx, y, x, y);
        }
      }
      if (fill) {
        final area = Path.from(path)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                colors[k].withValues(alpha: 0.28),
                colors[k].withValues(alpha: 0),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[k]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(SparkPainter old) => true;
}

/// A rate in the screen's words: "18.4" and "Mbps"-style units of bytes.
({String value, String unit}) rateParts(S s, int bytesPerSecond) {
  final text = formatBytes(bytesPerSecond)
      .replaceAll(RegExp('[\u2066\u2069]'), '');
  final i = text.indexOf(' ');
  return (
    value: s.n(text.substring(0, i)),
    unit: '${text.substring(i + 1)}${s.perSecond}',
  );
}

String bytesText(S s, int bytes) =>
    ltr(s.n(formatBytes(bytes).replaceAll(RegExp('[\u2066\u2069]'), '')));

/// HH:MM:SS.
String clockText(S s, Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return s.n(
    '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}',
  );
}

/// A light tap where the user asked for feedback.
void tapFeedback(bool enabled) {
  if (enabled) HapticFeedback.selectionClick();
}

/// A switch row in a GlassCard list.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    value: value,
    onChanged: onChanged,
    contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 10),
    title: Text(title, style: const TextStyle(fontSize: 15)),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
          ),
  );
}

/// A navigation row: title, optional value and a chevron.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.title,
    this.value,
    this.leading,
    this.onTap,
  });

  final String title;
  final String? value;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: leading,
    contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
    title: Text(title, style: const TextStyle(fontSize: 15)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              value!,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Palette.textMuted, fontSize: 13.5),
            ),
          ),
        const SizedBox(width: 4),
        const Icon(
          Icons.chevron_right_rounded,
          color: Palette.textMuted,
          size: 20,
        ),
      ],
    ),
  );
}

/// Rows separated by hairlines inside one card.
class CardList extends StatelessWidget {
  const CardList({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GlassCard(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(indent: 16, endIndent: 16),
          children[i],
        ],
      ],
    ),
  );
}
