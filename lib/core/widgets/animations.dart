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

  void _onTapDown(_) => _controller.forward();
  void _onTapUp(_) => _controller.reverse();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTap: widget.onTap,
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity =
            0.7 + 0.3 * math.sin(_controller.value * 2 * math.pi);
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
      },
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
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    if (r <= 0) return;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.16
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (type) {
      case 'arrive':
        canvas.drawCircle(center, r * 0.42, stroke);
        canvas.drawCircle(center, r * 0.16, fill);
        return;
      case 'roundabout':
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r * 0.45),
          math.pi * 0.25,
          math.pi * 1.5,
          false,
          stroke,
        );
        _drawHead(
          canvas,
          center + Offset(0, -r * 0.45),
          math.pi / 2, // head points right, following circulation
          r,
          fill,
        );
        return;
      case 'uturn':
        final path = Path()
          ..moveTo(center.dx - r * 0.32, center.dy + r * 0.55)
          ..lineTo(center.dx - r * 0.32, center.dy - r * 0.05)
          ..arcToPoint(
            Offset(center.dx + r * 0.32, center.dy - r * 0.05),
            radius: Radius.circular(r * 0.32),
            clockwise: true,
          )
          ..lineTo(center.dx + r * 0.32, center.dy + r * 0.15);
        canvas.drawPath(path, stroke);
        _drawHead(
          canvas,
          center + Offset(r * 0.32, r * 0.15),
          math.pi, // U-turn ends heading back down
          r,
          fill,
        );
        return;
      case 'depart':
        canvas.drawCircle(center, r * 0.3, fill);
        canvas.drawCircle(center, r * 0.5, stroke);
        return;
    }

    // Directional arrow: rotate an up-pointing arrow.
    final angle = switch (type) {
      'turn_left' => -math.pi / 2,
      'turn_right' => math.pi / 2,
      'slight_left' => -math.pi / 4,
      'slight_right' => math.pi / 4,
      _ => 0.0, // continue / unknown
    };
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -r * 0.62) // tip
      ..lineTo(r * 0.36, -r * 0.16) // head, right
      ..lineTo(r * 0.13, -r * 0.16) // shaft, right top
      ..lineTo(r * 0.13, r * 0.55) // shaft, right bottom
      ..lineTo(-r * 0.13, r * 0.55)
      ..lineTo(-r * 0.13, -r * 0.16)
      ..lineTo(-r * 0.36, -r * 0.16) // head, left
      ..close();
    canvas.drawPath(path, fill);
    canvas.restore();
  }

  void _drawHead(
      Canvas canvas, Offset tip, double angle, double r, Paint fill) {
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(angle);
    final head = Path()
      ..moveTo(0, -r * 0.24)
      ..lineTo(r * 0.18, r * 0.06)
      ..lineTo(-r * 0.18, r * 0.06)
      ..close();
    canvas.drawPath(head, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TurnArrowPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
