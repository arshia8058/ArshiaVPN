import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The state the orbit shows.
enum OrbitMode { off, connecting, connected }

/// Concentric hairline rings with nodes travelling on them around the
/// Connect button. One AnimationController drives everything; it runs only
/// while connecting or connected, on screen, with the app in front and
/// animations allowed, and the rings repaint inside their own layer.
class OrbitConnect extends StatefulWidget {
  const OrbitConnect({
    super.key,
    required this.mode,
    required this.label,
    required this.onPressed,
    required this.size,
    this.semanticLabel,
  });

  final OrbitMode mode;
  final String label;
  final String? semanticLabel;
  final VoidCallback? onPressed;
  final double size;

  @override
  State<OrbitConnect> createState() => _OrbitConnectState();
}

class _OrbitConnectState extends State<OrbitConnect>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(OrbitConnect old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run =
        widget.mode != OrbitMode.off &&
        _foreground &&
        !MediaQuery.disableAnimationsOf(context);
    if (run && !_c.isAnimating) {
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context);
    final size = widget.size;
    final button = size * 0.44;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(size),
              painter: _OrbitPainter(
                _c,
                widget.mode,
                accent.accent,
                accent.bright,
              ),
            ),
          ),
          _ConnectButton(
            diameter: button,
            mode: widget.mode,
            label: widget.label,
            semanticLabel: widget.semanticLabel ?? widget.label,
            onPressed: widget.onPressed,
            accent: accent.accent,
            bright: accent.bright,
          ),
        ],
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.t, this.mode, this.accent, this.bright)
    : super(repaint: t);

  final Animation<double> t;
  final OrbitMode mode;
  final Color accent;
  final Color bright;

  /// Ring radius (share of half the size), the nodes on it and their speed
  /// in turns per cycle; negative turns the other way.
  static const _rings = [
    (0.97, [0.12, 0.61], 1),
    (0.85, [0.33, 0.83], -2),
    (0.73, [0.05, 0.52], 3),
    (0.62, [0.71], -4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final half = size.width / 2;
    final on = mode == OrbitMode.connected;
    final busy = mode == OrbitMode.connecting;
    final v = t.value;

    // A soft light behind the button.
    canvas.drawCircle(
      c,
      half * 0.62,
      Paint()
        ..shader = RadialGradient(
          colors: [
            (on ? accent : const Color(0xFF8A95A3)).withValues(
              alpha: on ? 0.16 : 0.06,
            ),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: half * 0.62)),
    );

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < _rings.length; i++) {
      final (r, _, _) = _rings[i];
      ring.color = Color.lerp(
        Palette.hairlineStrong,
        accent.withValues(alpha: 0.30),
        on ? 0.5 : 0,
      )!.withValues(alpha: 0.20 + 0.05 * i);
      canvas.drawCircle(c, half * r, ring);
    }

    // Connecting: an arc sweeps the outer ring.
    if (busy) {
      final rect = Rect.fromCircle(center: c, radius: half * 0.97);
      canvas.drawArc(
        rect,
        v * math.pi * 2 * 6,
        math.pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [Colors.transparent, bright],
            transform: GradientRotation(v * math.pi * 2 * 6),
            stops: const [0, 0.15],
          ).createShader(rect),
      );
    }

    final node = Paint();
    for (final (r, starts, speed) in _rings) {
      for (final start in starts) {
        final turns =
            start + (mode == OrbitMode.off ? 0 : v * speed * (busy ? 2 : 1));
        final a = turns * math.pi * 2;
        final p = c + Offset(math.cos(a), math.sin(a)) * half * r;
        if (on || busy) {
          canvas.drawCircle(
            p,
            6,
            Paint()..color = bright.withValues(alpha: 0.10),
          );
        }
        node.color = on
            ? Color.lerp(const Color(0xFF9AA3AD), bright, 0.45)!
            : const Color(0xFF6E7681);
        canvas.drawCircle(p, 3.4, node);
      }
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.mode != mode || old.accent != accent || old.bright != bright;
}

class _ConnectButton extends StatelessWidget {
  const _ConnectButton({
    required this.diameter,
    required this.mode,
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
    required this.accent,
    required this.bright,
  });

  final double diameter;
  final OrbitMode mode;
  final String label;
  final String semanticLabel;
  final VoidCallback? onPressed;
  final Color accent;
  final Color bright;

  @override
  Widget build(BuildContext context) {
    final on = mode == OrbitMode.connected;
    final busy = mode == OrbitMode.connecting;
    final rim = on
        ? bright
        : busy
        ? accent.withValues(alpha: 0.7)
        : const Color(0xFF4A515B);
    final bezel = diameter * 1.16;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: bezel,
          height: bezel,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2E333A), Color(0xFF0C0E11)],
            ),
            border: Border.all(color: Palette.hairlineStrong, width: 0.8),
            boxShadow: [
              const BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 24,
                offset: Offset(0, 12),
              ),
              if (on || busy)
                BoxShadow(
                  color: accent.withValues(alpha: on ? 0.45 : 0.22),
                  blurRadius: on ? 34 : 22,
                  spreadRadius: 1,
                ),
            ],
          ),
          alignment: Alignment.center,
          child: Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: rim, width: on ? 3 : 2),
              boxShadow: [
                if (on)
                  BoxShadow(
                    color: bright.withValues(alpha: 0.55),
                    blurRadius: 14,
                  ),
              ],
              gradient: const RadialGradient(
                center: Alignment(-0.35, -0.55),
                radius: 1.05,
                colors: [
                  Color(0xFF6A727D),
                  Color(0xFF31363E),
                  Color(0xFF15181C),
                ],
                stops: [0, 0.48, 1],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // The gloss.
                Positioned(
                  top: diameter * 0.07,
                  child: Container(
                    width: diameter * 0.62,
                    height: diameter * 0.32,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(
                        Radius.elliptical(diameter * 0.31, diameter * 0.16),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.20),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: diameter * 0.1),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: diameter * 0.15,
                        fontWeight: FontWeight.w500,
                        color: Palette.text,
                        shadows: const [
                          Shadow(color: Color(0x99000000), blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
