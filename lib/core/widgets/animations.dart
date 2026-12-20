import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A widget that fades in and slides up when it first appears.
/// Mirrors the `.rv` entrance animation from the Voyager website.
class Reveal extends StatefulWidget {
  const Reveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _slide = Tween<double>(begin: 22.0, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(
            offset: Offset(0, _slide.value),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A button with a scale-down press effect and ripple, matching the website's
/// `.liq` / `.btn` style.
class AnimatedPulseButton extends StatefulWidget {
  const AnimatedPulseButton({
    super.key,
    required this.child,
    required this.onTap,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.pill = true,
  });

  final Widget child;
  final VoidCallback onTap;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final bool pill;

  @override
  State<AnimatedPulseButton> createState() => _AnimatedPulseButtonState();
}

class _AnimatedPulseButtonState extends State<AnimatedPulseButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(_) {
    _controller.forward();
    widget.onTap();
  }
  void _onTapUp(_) => _controller.reverse();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) {
          return Transform.scale(
            scale: _scale.value,
            child: child,
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: BorderRadius.circular(widget.pill ? 999 : 12),
            border: Border.all(
              color: widget.borderColor ?? Colors.transparent,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// A shimmer / pulse animation for loading states, matching the website's
/// cursor and loading pulse.
class PulseDot extends StatefulWidget {
  const PulseDot({
    super.key,
    this.size = 10,
    this.color = Colors.white,
  });

  final double size;
  final Color color;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = 0.7 + 0.3 * math.sin(_controller.value * 2 * math.pi);
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// A directional turn arrow widget for navigation cues.
class TurnArrow extends StatelessWidget {
  const TurnArrow({
    super.key,
    required this.type,
    this.size = 48,
    this.color,
  });

  final String type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.inversePrimary;
    return CustomPaint(
      size: Size.square(size),
      painter: _TurnArrowPainter(type, c),
    );
  }
}

class _TurnArrowPainter extends CustomPainter {
  _TurnArrowPainter(this.type, this.color);

  final String type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2;

    switch (type) {
      case 'turn_left':
        canvas.drawPath(_arrowPath(cx, cy, r, -90), paint);
      case 'turn_right':
        canvas.drawPath(_arrowPath(cx, cy, r, 90), paint);
      case 'slight_left':
        canvas.drawPath(_arrowPath(cx, cy, r * 0.6, -45), paint);
      case 'slight_right':
        canvas.drawPath(_arrowPath(cx, cy, r * 0.6, 45), paint);
      case 'uturn':
        canvas.drawPath(_uturnPath(cx, cy, r), paint);
      case 'continue':
        canvas.drawPath(_straightPath(cx, cy, r), paint);
      case 'depart':
        canvas.drawPath(_departPath(cx, cy, r), paint);
      case 'arrive':
        canvas.drawPath(_arrivePath(cx, cy, r), paint);
      case 'roundabout':
        canvas.drawPath(_roundaboutPath(cx, cy, r), paint);
      default:
        canvas.drawPath(_straightPath(cx, cy, r), paint);
    }
  }

  Path _arrowPath(double cx, double cy, double r, double angleDeg) {
    final path = Path();
    final angle = angleDeg * math.pi / 180;
    path.moveTo(cx, cy - r * 0.5);
    path.lineTo(cx + r * 0.866 * math.cos(angle), cy + r * 0.5 * math.sin(angle));
    path.lineTo(cx - r * 0.866 * math.cos(angle), cy + r * 0.5 * math.sin(angle));
    path.close();
    return path;
  }

  Path _straightPath(double cx, double cy, double r) {
    final path = Path();
    path.moveTo(cx, cy - r * 0.6);
    path.lineTo(cx, cy + r * 0.6);
    return path;
  }

  Path _departPath(double cx, double cy, double r) {
    final path = Path();
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.4));
    return path;
  }

  Path _arrivePath(double cx, double cy, double r) {
    final path = Path();
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.4));
    path.moveTo(cx, cy - r * 0.4);
    path.lineTo(cx, cy + r * 0.4);
    return path;
  }

  Path _uturnPath(double cx, double cy, double r) {
    final path = Path();
    path.moveTo(cx, cy - r * 0.5);
    path.arcToPoint(
      Offset(cx, cy + r * 0.5),
      radius: Radius.circular(r * 0.5),
      largeArc: false,
      clockwise: false,
    );
    return path;
  }

  Path _roundaboutPath(double cx, double cy, double r) {
    final path = Path();
    path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.5));
    return path;
  }

  @override
  bool shouldRepaint(covariant _TurnArrowPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
