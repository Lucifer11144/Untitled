import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/settings_provider.dart';

/// One ray of the Voyager mark: a line from the centre outward with a
/// ruler-like dashed texture.
class _Ray {
  const _Ray(this.angleDeg, this.length, this.solidInner, this.seed);

  /// Screen-space angle in degrees: 0 = right, 90 = down.
  final double angleDeg;

  /// Length as a multiple of the base radius.
  final double length;

  /// Fraction of the ray drawn as one solid stroke before dashing starts.
  final double solidInner;

  /// Deterministic dash-pattern variation.
  final int seed;
}

/// The Voyager starburst, hand-tuned to echo the brand mark: long solid
/// spines with finer dashed rays between them.
const List<_Ray> _rays = <_Ray>[
  _Ray(90, 1.62, 0.62, 1), // long spine, straight down
  _Ray(-90, 0.95, 0.18, 2), // up
  _Ray(-135, 0.85, 0.22, 3), // up-left
  _Ray(180, 1.05, 0.45, 4), // left
  _Ray(0, 1.00, 0.38, 5), // right
  _Ray(45, 0.78, 0.3, 6), // down-right
  _Ray(135, 0.72, 0.26, 7), // down-left
  _Ray(-45, 0.50, 0.2, 8), // up-right
  _Ray(-110, 0.45, 0.15, 9),
  _Ray(110, 0.50, 0.15, 10),
  _Ray(70, 0.42, 0.12, 11),
  _Ray(-70, 0.38, 0.12, 12),
  _Ray(-20, 0.30, 0.1, 13),
  _Ray(20, 0.32, 0.1, 14),
  _Ray(160, 0.35, 0.1, 15),
  _Ray(-160, 0.33, 0.1, 16),
  _Ray(100, 0.28, 0.1, 17),
  _Ray(80, 0.30, 0.1, 18),
  _Ray(-100, 0.26, 0.1, 19),
  _Ray(-80, 0.28, 0.1, 20),
  _Ray(55, 0.30, 0.1, 21),
  _Ray(125, 0.26, 0.1, 22),
  _Ray(-55, 0.24, 0.1, 23),
  _Ray(-125, 0.22, 0.1, 24),
  _Ray(30, 0.18, 0.08, 25),
  _Ray(150, 0.20, 0.08, 26),
];

/// Paints the Voyager mark. [progress] (0..1) grows the rays outward with a
/// per-ray stagger, so a dot can expand into the full logo.
class VoyagerMarkPainter extends CustomPainter {
  const VoyagerMarkPainter({
    required this.color,
    this.progress = 1.0,
    this.strokeScale = 1.0,
  });

  final Color color;
  final double progress;
  final double strokeScale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final base = math.min(size.width, size.height) / 2;
    if (base <= 0) return;

    final strokeWidth = math.max(0.8, base * 0.012) * strokeScale;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square
      ..strokeWidth = strokeWidth;

    // Centre dot (always present; the splash starts as just this dot).
    canvas.drawCircle(
      center,
      math.max(1.2, base * 0.014),
      Paint()..color = color,
    );

    if (progress <= 0) return;

    for (var i = 0; i < _rays.length; i++) {
      final ray = _rays[i];
      // Stagger: each ray starts at a fraction of the timeline.
      final start = (i / _rays.length) * 0.35;
      final local = ((progress - start) / 0.65).clamp(0.0, 1.0);
      if (local <= 0) continue;
      _drawRay(canvas, center, ray, ray.length * base * local, paint);
    }
  }

  void _drawRay(Canvas canvas, Offset center, _Ray ray, double length, Paint paint) {
    final angle = ray.angleDeg * math.pi / 180;
    final dir = Offset(math.cos(angle), math.sin(angle));

    final solidLen = length * ray.solidInner;
    if (solidLen > 0) {
      canvas.drawLine(center, center + dir * solidLen, paint);
    }

    var pos = solidLen;
    var k = 0;
    while (pos < length) {
      final dash = (2 + ((ray.seed * 7 + k * 5) % 9)) * paint.strokeWidth * 1.7;
      final gap = (1.5 + ((ray.seed * 3 + k * 7) % 4)) * paint.strokeWidth * 1.3;
      final end = math.min(pos + dash, length);
      canvas.drawLine(center + dir * pos, center + dir * end, paint);
      pos = end + gap;
      k++;
    }
  }

  @override
  bool shouldRepaint(covariant VoyagerMarkPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.strokeScale != strokeScale;
}

/// The Voyager mark as a widget. White by default (for dark surfaces).
class VoyagerMark extends StatelessWidget {
  const VoyagerMark({
    super.key,
    this.size = 120,
    this.color = Colors.white,
    this.progress = 1.0,
  });

  final double size;
  final Color color;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: VoyagerMarkPainter(color: color, progress: progress),
      ),
    );
  }
}

/// The startup animation: a white dot on black that expands into the mark,
/// then fades away to reveal the app.
class VoyagerSplash extends StatefulWidget {
  const VoyagerSplash({
    super.key,
    required this.onDone,
    this.duration = const Duration(milliseconds: 2600),
  });

  final VoidCallback onDone;
  final Duration duration;

  @override
  State<VoyagerSplash> createState() => _VoyagerSplashState();
}

class _VoyagerSplashState extends State<VoyagerSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          // Rays grow from 12% to 72% of the timeline.
          final growth = ((t - 0.12) / 0.60).clamp(0.0, 1.0);
          // Fade out over the last 15%.
          final fade = ((t - 0.85) / 0.15).clamp(0.0, 1.0);
          // Dot pulses in first, mark scales up while fading.
          final dotIn = (t / 0.12).clamp(0.0, 1.0);
          final scale = 1.0 + 0.06 * fade;
          final size = MediaQuery.sizeOf(context);
          final markSize = math.min(size.width, size.height) * 0.82;

          return Opacity(
            opacity: 1.0 - fade,
            child: Transform.scale(
              scale: scale,
              child: Center(
                child: Transform.scale(
                  scale: 0.4 + 0.6 * dotIn,
                  child: Opacity(
                    opacity: dotIn,
                    child: VoyagerMark(
                      size: markSize,
                      progress: growth,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Shows [VoyagerSplash] over [child] once, then removes it.
///
/// Honours the Reduce-motion setting by shortening the splash.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.child});

  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _done = false;
  Duration? _duration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _duration ??= _resolveDuration(context);
  }

  Duration _resolveDuration(BuildContext context) {
    try {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      if (settings.settings.reduceMotion) {
        return const Duration(milliseconds: 500);
      }
    } catch (_) {
      // No settings provider (tests / previews): use the default.
    }
    return const Duration(milliseconds: 2600);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        VoyagerSplash(
          duration: _duration ?? const Duration(milliseconds: 2600),
          onDone: () {
            if (mounted) setState(() => _done = true);
          },
        ),
      ],
    );
  }
}
