import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'widgets.dart';

/// ArshiaVPN's look: pure black, neon green accents, soft glow.
abstract final class Neon {
  static const green = Color(0xFF39FF14);
  static const greenSoft = Color(0xFF7CFF5C);
  static const greenDeep = Color(0xFF1F9E0A);
  static const black = Color(0xFF000000);
  static const surface = Color(0xFF070B07);
  static const surfaceHigh = Color(0xFF0D140D);
  static const border = Color(0x2E39FF14);
  static const borderStrong = Color(0x6639FF14);
  static const text = Color(0xFFF2FFF0);
  static const muted = Color(0xFF8DA58A);
  static const idle = Color(0xFF64735F);
  static const amber = Color(0xFFFFC53D);
  static const red = Color(0xFFFF4D6A);
  static const teal = Color(0xFF00E5A8);

  static const radius = 20.0;

  /// A soft green glow around a widget of [color].
  static List<BoxShadow> glow(Color color, {double strength = 1}) => [
    BoxShadow(
      color: color.withValues(alpha: 0.35 * strength),
      blurRadius: 24 * strength,
      spreadRadius: 1,
    ),
  ];
}

/// The app's single theme: dark, pure black, neon green, with the app's
/// fonts (Inter, Vazirmatn for Persian/Arabic).
ThemeData neonTheme(Locale locale) {
  final font = languageFont(locale.languageCode);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Neon.green,
        brightness: Brightness.dark,
      ).copyWith(
        primary: Neon.green,
        onPrimary: Neon.black,
        secondary: Neon.greenSoft,
        onSecondary: Neon.black,
        tertiary: Neon.teal,
        surface: Neon.black,
        onSurface: Neon.text,
        onSurfaceVariant: Neon.muted,
        surfaceContainerLowest: Neon.black,
        surfaceContainerLow: Neon.surface,
        surfaceContainer: Neon.surface,
        surfaceContainerHigh: Neon.surfaceHigh,
        surfaceContainerHighest: const Color(0xFF142014),
        primaryContainer: const Color(0xFF0F3A08),
        onPrimaryContainer: Neon.greenSoft,
        secondaryContainer: const Color(0x2639FF14),
        onSecondaryContainer: Neon.green,
        outline: const Color(0xFF3B4A38),
        outlineVariant: const Color(0xFF1E2A1C),
        error: Neon.red,
      );
  final base = ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    fontFamily: font,
    scaffoldBackgroundColor: Neon.black,
    canvasColor: Neon.black,
    splashFactory: InkSparkle.splashFactory,
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Neon.radius),
    side: const BorderSide(color: Neon.border),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Neon.black,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Neon.text,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Neon.surface,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Neon.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Neon.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: Neon.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Neon.black,
      surfaceTintColor: Colors.transparent,
      indicatorColor: const Color(0x2639FF14),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: font,
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? Neon.green
              : Neon.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Neon.green
              : Neon.muted,
        ),
      ),
    ),
    listTileTheme: const ListTileThemeData(iconColor: Neon.green),
    dividerTheme: const DividerThemeData(color: Color(0xFF162015)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Neon.black : Neon.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Neon.green
            : const Color(0xFF1A2418),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Neon.green,
        foregroundColor: Neon.black,
        textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w700),
        shape: const StadiumBorder(),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Neon.surfaceHigh,
      contentTextStyle: TextStyle(color: Neon.text),
      behavior: SnackBarBehavior.floating,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Neon.green,
      linearTrackColor: Color(0xFF142014),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}

/// A card in the app's style: near-black, a thin green border, rounded.
class NeonCard extends StatelessWidget {
  const NeonCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.highlight = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// A brighter border and a glow, for the selected or active item.
  final bool highlight;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 250),
    decoration: BoxDecoration(
      color: Neon.surface,
      borderRadius: BorderRadius.circular(Neon.radius),
      border: Border.all(color: highlight ? Neon.borderStrong : Neon.border),
      boxShadow: highlight ? Neon.glow(Neon.green, strength: 0.5) : null,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(Neon.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// A small section title in green capitals.
class NeonSectionTitle extends StatelessWidget {
  const NeonSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 18, 4, 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Neon.green,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// The subtle animated background: a faint dotted grid and two slow
/// drifting green lights. One cheap painter in a [RepaintBoundary]; it stops
/// animating when [animate] is false (and when the route is not visible,
/// through [TickerMode]).
class NeonBackground extends StatefulWidget {
  const NeonBackground({
    super.key,
    required this.child,
    this.accent = Neon.green,
    this.animate = true,
  });

  final Widget child;
  final Color accent;
  final bool animate;

  @override
  State<NeonBackground> createState() => _NeonBackgroundState();
}

class _NeonBackgroundState extends State<NeonBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(NeonBackground old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.repeat();
    if (!widget.animate && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(painter: _BackgroundPainter(_c, widget.accent)),
        ),
      ),
      widget.child,
    ],
  );
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.t, this.accent) : super(repaint: t);

  final Animation<double> t;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Neon.black);
    final a = t.value * 2 * math.pi;
    void light(Offset c, double r, double alpha) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              accent.withValues(alpha: alpha),
              accent.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    light(
      Offset(
        size.width * (0.25 + 0.12 * math.sin(a)),
        size.height * (0.22 + 0.06 * math.cos(a)),
      ),
      size.width * 0.75,
      0.10,
    );
    light(
      Offset(
        size.width * (0.8 + 0.1 * math.cos(a * 2)),
        size.height * (0.78 + 0.05 * math.sin(a)),
      ),
      size.width * 0.6,
      0.06,
    );
    // The grid: dots every 28 px, brighter near the top.
    final dot = Paint()..color = accent.withValues(alpha: 0.07);
    const step = 28.0;
    final shift = (t.value * step * 4) % step;
    for (var y = shift; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.9, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => old.accent != accent;
}

/// What the big button shows. Always derived from the core's state by the
/// caller; the button itself never decides it is connected.
enum ConnectVisual { off, connecting, connected, error }

/// The large central connect button: a raised glossy disc with a neon rim
/// and glow, a pulse and a running arc while connecting.
class NeonConnectButton extends StatefulWidget {
  const NeonConnectButton({
    super.key,
    required this.visual,
    required this.onPressed,
    this.busy = false,
    this.scale = 1,
    this.tooltip = '',
    this.autofocus = false,
  });

  final ConnectVisual visual;
  final VoidCallback onPressed;

  /// A switch is in progress: taps are ignored.
  final bool busy;
  final double scale;
  final String tooltip;
  final bool autofocus;

  @override
  State<NeonConnectButton> createState() => _NeonConnectButtonState();
}

class _NeonConnectButtonState extends State<NeonConnectButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  bool _down = false;

  bool get _moving =>
      (widget.visual == ConnectVisual.connecting || widget.busy) &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(NeonConnectButton old) {
    super.didUpdateWidget(old);
    _follow();
  }

  /// Pulses only while connecting, and never with animations turned off.
  void _follow() {
    if (_moving && !_pulse.isAnimating) _pulse.repeat();
    if (!_moving && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Color get _accent => switch (widget.visual) {
    ConnectVisual.connected => Neon.green,
    ConnectVisual.connecting => Neon.amber,
    ConnectVisual.error => Neon.red,
    ConnectVisual.off => Neon.idle,
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final area = 270.0 * s;
    final disc = 168.0 * s;
    final accent = _accent;
    final on = widget.visual != ConnectVisual.off;
    final connected = widget.visual == ConnectVisual.connected;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: SizedBox.square(
          dimension: area,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Pulse rings while connecting; a steady halo when connected.
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => CustomPaint(
                    size: Size.square(area),
                    painter: _RingsPainter(
                      progress: _pulse.value,
                      color: accent,
                      moving: _moving,
                      connected: connected,
                      disc: disc,
                    ),
                  ),
                ),
              ),
              AnimatedScale(
                scale: _down ? 0.94 : 1,
                duration: const Duration(milliseconds: 120),
                child: GestureDetector(
                  onTapDown: widget.busy
                      ? null
                      : (_) => setState(() => _down = true),
                  onTapCancel: () => setState(() => _down = false),
                  onTapUp: (_) => setState(() => _down = false),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    width: disc,
                    height: disc,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      // The raised, glossy face: light from the top left.
                      gradient: RadialGradient(
                        center: const Alignment(-0.35, -0.45),
                        radius: 1.05,
                        colors: on
                            ? [
                                Color.lerp(accent, Colors.white, 0.35)!,
                                accent,
                                Color.lerp(accent, Colors.black, 0.55)!,
                              ]
                            : const [
                                Color(0xFF2A3328),
                                Color(0xFF141A13),
                                Color(0xFF050705),
                              ],
                        stops: const [0, 0.55, 1],
                      ),
                      border: Border.all(
                        color: on
                            ? Colors.white.withValues(alpha: 0.35)
                            : Neon.border,
                        width: 2,
                      ),
                      boxShadow: [
                        // Depth under the disc.
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.9),
                          blurRadius: 24,
                          offset: Offset(0, 14 * s),
                        ),
                        // The neon glow.
                        BoxShadow(
                          color: accent.withValues(alpha: on ? 0.55 : 0.12),
                          blurRadius: on ? 46 : 18,
                          spreadRadius: on ? 4 : 0,
                        ),
                      ],
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        autofocus: widget.autofocus,
                        onTap: widget.busy ? null : widget.onPressed,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // A thin inner bevel.
                            Container(
                              margin: EdgeInsets.all(10 * s),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(
                                    alpha: on ? 0.18 : 0.05,
                                  ),
                                ),
                              ),
                            ),
                            Icon(
                              Icons.power_settings_new_rounded,
                              size: 64 * s,
                              color: on ? Neon.black : Neon.muted,
                              shadows: on
                                  ? [
                                      Shadow(
                                        color: Colors.white.withValues(
                                          alpha: 0.5,
                                        ),
                                        blurRadius: 6,
                                      ),
                                    ]
                                  : [
                                      Shadow(
                                        color: Neon.green.withValues(
                                          alpha: 0.35,
                                        ),
                                        blurRadius: 12,
                                      ),
                                    ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter({
    required this.progress,
    required this.color,
    required this.moving,
    required this.connected,
    required this.disc,
  });

  final double progress;
  final Color color;
  final bool moving;
  final bool connected;
  final double disc;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.width / 2;
    final base = disc / 2 + 14;
    // A static outer rim.
    canvas.drawCircle(
      c,
      base + 8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: connected ? 0.55 : 0.22),
    );
    if (connected) {
      canvas.drawCircle(
        c,
        maxR * 0.92,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: maxR)),
      );
    }
    if (!moving) return;
    // Two expanding pulse rings.
    for (final offset in [0.0, 0.5]) {
      final p = (progress + offset) % 1;
      final r = base + (maxR - base) * p;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: 0.5 * (1 - p)),
      );
    }
    // A running arc around the rim.
    final rect = Rect.fromCircle(center: c, radius: base + 8);
    canvas.drawArc(
      rect,
      progress * 2 * math.pi,
      math.pi * 0.6,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.5
        ..shader = SweepGradient(
          colors: [color.withValues(alpha: 0), color],
          transform: GradientRotation(progress * 2 * math.pi),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingsPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.moving != moving ||
      old.connected != connected;
}

/// Counts up from [since] once a second: the connection's duration.
class ConnectionTimer extends StatefulWidget {
  const ConnectionTimer({super.key, required this.since, this.style});

  final DateTime since;
  final TextStyle? style;

  @override
  State<ConnectionTimer> createState() => _ConnectionTimerState();
}

class _ConnectionTimerState extends State<ConnectionTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var d = DateTime.now().difference(widget.since);
    if (d.isNegative) d = Duration.zero;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(formatClock(d), style: widget.style),
    );
  }
}

/// HH:MM:SS (hours grow past 99 when they must).
String formatClock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}
