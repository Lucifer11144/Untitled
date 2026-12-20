import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:voyager/core/services/ar_sensor_controller.dart';

/// Paints the AR navigation HUD over the live camera feed.
///
/// Draws a ground-projected path ribbon in the lower half, a floating
/// directional arrow toward the next waypoint, an edge indicator when the
/// turn is behind the user, and exposes nothing else (text banners are
/// painted by the surrounding widget for easier theming).
class AROverlayPainter extends CustomPainter {
  const AROverlayPainter({
    required this.fix,
    required this.devicePitch, // degrees; positive = looking down
  });

  final ARFix fix;
  final double devicePitch;

  // Visual constants.
  static const double _ribbonWidth = 90.0;
  static const double _ribbonBaseY = 0.82; // fraction of screen height
  static const double _ribbonTipY = 0.55;
  static const double _edgeIndicatorSize = 26.0;
  static const double _arrowSize = 64.0;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final bottomY = size.height * _ribbonBaseY;

    _drawPathRibbon(canvas, size, centerX, bottomY);
    _drawDirectionalArrow(canvas, size, centerX);
    _drawEdgeIndicator(canvas, size);
  }

  /// Ground-projected ribbon of chevrons that curves toward [fix.relativeAngle].
  void _drawPathRibbon(Canvas canvas, Size size, double centerX, double bottomY) {
    final relative = fix.relativeAngle.clamp(-90.0, 90.0);
    // Project the turn angle onto screen X: ±relative maps to ±30% of width.
    final tipX = centerX + (relative / 90.0) * (size.width * 0.28);
    final tipY = size.height * _ribbonTipY;

    final paint = Paint()
      ..color = fix.hasRoute
          ? const Color(0xFF00E5FF).withValues(alpha: 0.85)
          : const Color(0xFF9E9E9E).withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _ribbonWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(centerX, bottomY)
      ..quadraticBezierTo(tipX, (bottomY + tipY) / 2, tipX, tipY);

    // Draw the ribbon with a slight outer glow for depth.
    canvas.drawPath(path, paint..color = Colors.black.withValues(alpha: 0.45));
    canvas.drawPath(path, paint);

    // Chevrons along the ribbon.
    final chevronPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;
    final segments = 5;
    for (var i = 1; i <= segments; i++) {
      final t = i / segments;
      final point = _pointOnCubic(path, t);
      final tangent = _tangentOnCubic(path, t);
      _drawChevron(canvas, chevronPaint, point.dx, point.dy, tangent);
    }
  }

  /// Floating 3D-style arrow pointing toward [fix.relativeAngle].
  void _drawDirectionalArrow(Canvas canvas, Size size, double centerX) {
    final relative = fix.relativeAngle;
    // Arrow sits in the upper-middle, offset horizontally by the turn angle.
    final offsetX = (relative / 180.0) * (size.width * 0.22);
    final arrowX = centerX + offsetX.clamp(-size.width * 0.25, size.width * 0.25);
    final arrowY = size.height * 0.30;

    // Shadow / depth layer.
    _drawArrowHead(
      canvas,
      arrowX + 3,
      arrowY + 3,
      relative,
      Colors.black.withValues(alpha: 0.4),
      _arrowSize,
    );
    // Main arrow.
    _drawArrowHead(
      canvas,
      arrowX,
      arrowY,
      relative,
      fix.hasRoute ? const Color(0xFF00E5FF) : const Color(0xFF9E9E9E),
      _arrowSize,
    );
  }

  void _drawArrowHead(
    Canvas canvas,
    double cx,
    double cy,
    double angleDegrees,
    Color color,
    double size,
  ) {
    final paint = Paint()..color = color;
    final angle = angleDegrees * pi / 180.0;
    final r = size / 2;

    final path = Path();
    // Arrowhead triangle pointing in the direction of travel.
    path.moveTo(cx + r * cos(angle), cy + r * sin(angle));
    path.lineTo(
      cx + r * 0.55 * cos(angle + 2.4),
      cy + r * 0.55 * sin(angle + 2.4),
    );
    path.lineTo(
      cx + r * 0.55 * cos(angle - 2.4),
      cy + r * 0.55 * sin(angle - 2.4),
    );
    path.close();

    canvas.drawPath(path, paint..style = PaintingStyle.fill);

    // Center dot (the "you are here" marker).
    canvas.drawCircle(Offset(cx, cy), size * 0.14, paint);
  }

  /// Edge indicator when the turn is behind the user (|relativeAngle| > 60°).
  void _drawEdgeIndicator(Canvas canvas, Size size) {
    if (!fix.isBehind) return;

    final relative = fix.relativeAngle;
    final paint = Paint()
      ..color = const Color(0xFFFF6F00).withValues(alpha: 0.9)
      ..style = PaintingStyle.fill;

    // Place at left or right edge depending on sign.
    final isLeft = relative < 0;
    final x = isLeft ? _edgeIndicatorSize * 0.6 : size.width - _edgeIndicatorSize * 0.6;
    final y = size.height * 0.10;

    final path = Path();
    // Small chevron pointing toward the turn direction.
    final sign = isLeft ? -1.0 : 1.0;
    path.moveTo(x - sign * _edgeIndicatorSize * 0.35, y + _edgeIndicatorSize * 0.45);
    path.lineTo(x, y - _edgeIndicatorSize * 0.15);
    path.lineTo(x - sign * _edgeIndicatorSize * 0.35, y - _edgeIndicatorSize * 0.45);
    path.close();
    canvas.drawPath(path, paint);
  }

  // ---- cubic-curve sampling helpers for chevron placement ----

  Offset _pointOnCubic(Path path, double t) {
    // Approximate by subdividing the quadratic into line segments.
    // We walk the path's metrics if available; fallback to direct eval.
    final metrics = path.computeMetrics();
    for (final m in metrics) {
      final length = m.length;
      final point = m.getTangentForOffset(length * t)?.position ?? Offset.zero;
      return point;
    }
    return Offset.zero;
  }

  Offset _tangentOnCubic(Path path, double t) {
    final metrics = path.computeMetrics();
    for (final m in metrics) {
      final tangent = m.getTangentForOffset(m.length * t);
      if (tangent != null) return tangent.position;
    }
    return const Offset(0, -1);
  }

  void _drawChevron(Canvas canvas, Paint paint, double cx, double cy, Offset tangent) {
    final angle = atan2(tangent.dy, tangent.dx);
    final r = 14.0;
    final path = Path();
    path.moveTo(cx + r * cos(angle), cy + r * sin(angle));
    path.lineTo(
      cx + r * 0.5 * cos(angle + 2.6),
      cy + r * 0.5 * sin(angle + 2.6),
    );
    path.lineTo(
      cx + r * 0.5 * cos(angle - 2.6),
      cy + r * 0.5 * sin(angle - 2.6),
    );
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant AROverlayPainter old) {
    return old.fix != fix || old.devicePitch != devicePitch;
  }
}
