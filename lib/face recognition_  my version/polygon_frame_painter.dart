import 'package:flutter/material.dart';

class PolygonFramePainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final Rect? faceRect;

  PolygonFramePainter({
    required this.color,
    this.strokeWidth = 2.0,
    this.faceRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    double cx, cy, w, h;

    if (faceRect != null) {
      cx = faceRect!.center.dx;
      cy = faceRect!.center.dy;
      w  = faceRect!.width;
      h  = faceRect!.height;
    } else {
      cx = size.width  / 2;
      cy = size.height / 2;
      w  = size.width  * 0.70;
      h  = size.height * 0.84;
    }

    final List<Offset> pts = [
      _p(cx, cy, w, h,  0.00, -0.46),
      _p(cx, cy, w, h, -0.30, -0.32),
      _p(cx, cy, w, h,  0.30, -0.32),
      _p(cx, cy, w, h, -0.42, -0.05),
      _p(cx, cy, w, h,  0.42, -0.05),
      _p(cx, cy, w, h, -0.20, -0.10),
      _p(cx, cy, w, h,  0.20, -0.10),
      _p(cx, cy, w, h,  0.00,  0.05),
      _p(cx, cy, w, h, -0.14,  0.20),
      _p(cx, cy, w, h,  0.14,  0.20),
      _p(cx, cy, w, h, -0.44,  0.15),
      _p(cx, cy, w, h,  0.44,  0.15),
      _p(cx, cy, w, h, -0.28,  0.38),
      _p(cx, cy, w, h,  0.28,  0.38),
      _p(cx, cy, w, h,  0.00,  0.46),
    ];

    const edges = [
      [0, 1],  [0, 2],  [1, 2],
      [1, 3],  [2, 4],
      [1, 5],  [2, 6],
      [3, 5],  [4, 6],
      [5, 6],  [5, 7],  [6, 7],
      [3, 10], [4, 11],
      [5, 8],  [6, 9],
      [7, 8],  [7, 9],
      [8, 9],
      [8, 12], [9, 13],
      [10, 12],[11, 13],
      [12, 13],[12, 14],[13, 14],
      [3, 12], [4, 13],
    ];

    for (final edge in edges) {
      canvas.drawLine(pts[edge[0]], pts[edge[1]], paint);
    }
    for (final pt in pts) {
      canvas.drawCircle(pt, 3.5, dotPaint);
    }
  }

  Offset _p(double cx, double cy, double w, double h, double fx, double fy) =>
      Offset(cx + w * fx, cy + h * fy);

  @override
  bool shouldRepaint(PolygonFramePainter oldDelegate) =>
      oldDelegate.color != color ||
          oldDelegate.faceRect != faceRect ||
          oldDelegate.strokeWidth != strokeWidth;
}