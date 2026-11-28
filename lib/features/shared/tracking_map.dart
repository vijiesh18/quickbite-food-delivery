import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models.dart';

/// Stylised live map: restaurant → customer route with the rider moving along
/// it. Needs no map API key; swap in google_maps_flutter or flutter_map later
/// by feeding real coordinates.
class TrackingMap extends StatelessWidget {
  const TrackingMap({super.key, required this.order, this.height = 230});

  final FoodOrder order;
  final double height;

  @override
  Widget build(BuildContext context) {
    final showRider = order.riderId != null && order.status != OrderStatus.cancelled;
    final progress = switch (order.status) {
      OrderStatus.pickedUp => order.riderProgress,
      OrderStatus.delivered => 1.0,
      _ => 0.0,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: progress),
          duration: const Duration(milliseconds: 950),
          curve: Curves.easeInOut,
          builder: (context, p, _) => CustomPaint(
            painter: _MapPainter(
              seed: order.id.hashCode,
              progress: p,
              showRider: showRider,
              restaurantEmoji: order.restaurantEmoji,
            ),
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.seed,
    required this.progress,
    required this.showRider,
    required this.restaurantEmoji,
  });

  final int seed;
  final double progress;
  final bool showRider;
  final String restaurantEmoji;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);

    // Streets.
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);

    // City blocks, parks and a little water.
    const cell = 62.0;
    const gap = 12.0;
    final offX = -rnd.nextDouble() * cell;
    final offY = -rnd.nextDouble() * cell;
    for (var x = offX; x < size.width; x += cell) {
      for (var y = offY; y < size.height; y += cell) {
        final r = rnd.nextDouble();
        final color = r < 0.12
            ? const Color(0xFFD7F1DE)
            : r < 0.16
                ? const Color(0xFFD5E9FA)
                : const Color(0xFFEFF1F5);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + gap / 2, y + gap / 2, cell - gap, cell - gap),
            const Radius.circular(10),
          ),
          Paint()..color = color,
        );
      }
    }

    // Route: restaurant (bottom-left) → customer (top-right).
    final a = Offset(size.width * (0.13 + rnd.nextDouble() * 0.06), size.height * (0.70 + rnd.nextDouble() * 0.1));
    final b = Offset(size.width * (0.80 + rnd.nextDouble() * 0.07), size.height * (0.20 + rnd.nextDouble() * 0.1));
    final m1 = Offset(size.width * (0.40 + rnd.nextDouble() * 0.15), a.dy);
    final m2 = Offset(m1.dx, b.dy);
    final path = _roundedPath([a, m1, m2, b], 20);
    final metric = path.computeMetrics().first;
    final len = metric.length;
    final p = progress.clamp(0.0, 1.0);

    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dash = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var d = len * p; d < len; d += 14) {
      canvas.drawPath(metric.extractPath(d, math.min(d + 7, len)), dash);
    }
    if (p > 0) {
      canvas.drawPath(
        metric.extractPath(0, len * p),
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    _pin(canvas, a, restaurantEmoji);
    _pin(canvas, b, '🏠');

    if (showRider) {
      final pos = metric.getTangentForOffset(len * p)?.position ?? a;
      canvas.drawCircle(pos, 25, Paint()..color = AppColors.primary.withValues(alpha: 0.18));
      canvas.drawCircle(pos.translate(0, 3), 18, Paint()..color = const Color(0x33000000));
      canvas.drawCircle(pos, 18, Paint()..color = AppColors.primary);
      canvas.drawCircle(
        pos,
        18,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      _emoji(canvas, pos, '🛵', 18);
    }
  }

  Path _roundedPath(List<Offset> pts, double radius) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final prev = pts[i - 1];
      final cur = pts[i];
      final next = pts[i + 1];
      final v1 = cur - prev;
      final v2 = next - cur;
      if (v1.distance == 0 || v2.distance == 0) {
        path.lineTo(cur.dx, cur.dy);
        continue;
      }
      final r1 = math.min(radius, v1.distance / 2);
      final r2 = math.min(radius, v2.distance / 2);
      final p1 = cur - v1 / v1.distance * r1;
      final p2 = cur + v2 / v2.distance * r2;
      path
        ..lineTo(p1.dx, p1.dy)
        ..quadraticBezierTo(cur.dx, cur.dy, p2.dx, p2.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  void _pin(Canvas canvas, Offset at, String emoji) {
    canvas.drawCircle(at.translate(0, 4), 22, Paint()..color = const Color(0x26000000));
    canvas.drawCircle(at, 22, Paint()..color = Colors.white);
    _emoji(canvas, at, emoji, 20);
  }

  void _emoji(Canvas canvas, Offset center, String emoji, double size) {
    final tp = TextPainter(
      text: TextSpan(text: emoji, style: TextStyle(fontSize: size, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.progress != progress || old.showRider != showRider || old.seed != seed || old.restaurantEmoji != restaurantEmoji;
}
