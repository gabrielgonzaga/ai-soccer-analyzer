import 'package:flutter/material.dart';
import '../models/match_trace.dart';

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

Offset _intersectLine(Offset s, Offset e, Offset m, Offset n) {
  final num = _dot(m - s, n);
  final den = _dot(e - s, n);
  if (den.abs() < 1e-9) return s;
  final u = num / den;
  return s + (e - s) * u;
}

List<Offset> _clipPolygon(List<Offset> polygon, Offset midpoint, Offset normal) {
  if (polygon.isEmpty) return [];
  final List<Offset> output = [];

  Offset s = polygon.last;
  bool sInside = _dot(s - midpoint, normal) <= 0;

  for (final e in polygon) {
    bool eInside = _dot(e - midpoint, normal) <= 0;
    if (eInside) {
      if (!sInside) {
        output.add(_intersectLine(s, e, midpoint, normal));
      }
      output.add(e);
    } else if (sInside) {
      output.add(_intersectLine(s, e, midpoint, normal));
    }
    s = e;
    sInside = eInside;
  }
  return output;
}

List<Offset> _computeConvexHull(List<Offset> points) {
  if (points.length <= 3) return points;

  final sorted = List<Offset>.from(points)
    ..sort((a, b) {
      if (a.dx != b.dx) {
        return a.dx.compareTo(b.dx);
      }
      return a.dy.compareTo(b.dy);
    });

  final List<Offset> lower = [];
  for (final p in sorted) {
    while (lower.length >= 2 && _crossProduct(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }

  final List<Offset> upper = [];
  for (final p in sorted.reversed) {
    while (upper.length >= 2 && _crossProduct(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }

  lower.removeLast();
  upper.removeLast();

  return [...lower, ...upper];
}

double _crossProduct(Offset o, Offset a, Offset b) {
  return (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
}

class TacticalOverlayPainter extends CustomPainter {
  final TraceFrame? currentFrame;
  final bool showVoronoi;
  final bool showConvexHull;
  final bool showOverlays;

  // Pre-allocated Paint objects to avoid allocations in paint()
  final Paint _teamAHullPaint = Paint()
    ..color = const Color(0x26FF1744) // 15% opacity neon red
    ..style = PaintingStyle.fill;

  final Paint _teamBHullPaint = Paint()
    ..color = const Color(0x2600B0FF) // 15% opacity tactical cyan
    ..style = PaintingStyle.fill;

  final Paint _teamAHullStroke = Paint()
    ..color = const Color(0xFFFF1744)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _teamBHullStroke = Paint()
    ..color = const Color(0x00B0FF).withOpacity(1.0)
    ..color = const Color(0xFF00B0FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _voronoiPaint = Paint()
    ..color = const Color(0x40F8FAFC) // 25% opacity subtle white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;

  final Paint _boxTeamAPaint = Paint()
    ..color = const Color(0xFFFF1744)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  final Paint _boxTeamBPaint = Paint()
    ..color = const Color(0xFF00B0FF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  final Paint _ballMarkerPaint = Paint()
    ..color = const Color(0xFFFFD700)
    ..style = PaintingStyle.fill;

  // Pre-allocated Path objects to avoid GC pressure
  final Path _hullPath = Path();
  final Path _voronoiPath = Path();

  TacticalOverlayPainter({
    required this.currentFrame,
    this.showVoronoi = true,
    this.showConvexHull = true,
    this.showOverlays = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!showOverlays || currentFrame == null) return;

    final originalSize = const Size(1920, 1080);
    final scaleX = size.width / originalSize.width;
    final scaleY = size.height / originalSize.height;

    // 1. Calculate and Draw Voronoi Cells (if enabled)
    if (showVoronoi) {
      final List<Offset> playerOffsets = [];
      final List<String> playerTeams = [];

      for (final p in currentFrame!.players) {
        playerOffsets.add(Offset(p.pixelCoords[0] * scaleX, p.pixelCoords[1] * scaleY));
        playerTeams.add(p.team);
      }

      for (int i = 0; i < playerOffsets.length; i++) {
        final pi = playerOffsets[i];
        List<Offset> cell = [
          const Offset(0, 0),
          Offset(size.width, 0),
          Offset(size.width, size.height),
          Offset(0, size.height),
        ];

        for (int j = 0; i < playerOffsets.length && j < playerOffsets.length; j++) {
          if (i == j) continue;
          final pj = playerOffsets[j];
          final midpoint = (pi + pj) / 2;
          final normal = pj - pi;
          cell = _clipPolygon(cell, midpoint, normal);
        }

        if (cell.isNotEmpty) {
          _voronoiPath.reset();
          _voronoiPath.moveTo(cell.first.dx, cell.first.dy);
          for (int k = 1; k < cell.length; k++) {
            _voronoiPath.lineTo(cell[k].dx, cell[k].dy);
          }
          _voronoiPath.close();
          canvas.drawPath(_voronoiPath, _voronoiPaint);
        }
      }
    }

    // 2. Draw Convex Hulls (if enabled)
    if (showConvexHull) {
      final List<Offset> teamAPoints = [];
      final List<Offset> teamBPoints = [];

      for (final p in currentFrame!.players) {
        final scaled = Offset(p.pixelCoords[0] * scaleX, p.pixelCoords[1] * scaleY);
        if (p.team == 'team_a') {
          teamAPoints.add(scaled);
        } else {
          teamBPoints.add(scaled);
        }
      }

      // Draw Team A Convex Hull
      final hullA = _computeConvexHull(teamAPoints);
      if (hullA.isNotEmpty) {
        _hullPath.reset();
        _hullPath.moveTo(hullA.first.dx, hullA.first.dy);
        for (int i = 1; i < hullA.length; i++) {
          _hullPath.lineTo(hullA[i].dx, hullA[i].dy);
        }
        _hullPath.close();
        canvas.drawPath(_hullPath, _teamAHullPaint);
        canvas.drawPath(_hullPath, _teamAHullStroke);
      }

      // Draw Team B Convex Hull
      final hullB = _computeConvexHull(teamBPoints);
      if (hullB.isNotEmpty) {
        _hullPath.reset();
        _hullPath.moveTo(hullB.first.dx, hullB.first.dy);
        for (int i = 1; i < hullB.length; i++) {
          _hullPath.lineTo(hullB[i].dx, hullB[i].dy);
        }
        _hullPath.close();
        canvas.drawPath(_hullPath, _teamBHullPaint);
        canvas.drawPath(_hullPath, _teamBHullStroke);
      }
    }

    // 3. Draw Player Bounding Boxes and Labels
    final boxWidth = 36.0;
    final boxHeight = 64.0;

    for (final player in currentFrame!.players) {
      final cx = player.pixelCoords[0] * scaleX;
      final cy = player.pixelCoords[1] * scaleY;

      final isTeamA = player.team == 'team_a';
      final paint = isTeamA ? _boxTeamAPaint : _boxTeamBPaint;

      // Draw sleek corner bounding box centered around (cx, cy)
      final left = cx - boxWidth / 2;
      final top = cy - boxHeight / 2;
      final right = cx + boxWidth / 2;
      final bottom = cy + boxHeight / 2;

      // Draw standard bounding box outline
      canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), paint);

      // Draw Jersey Number / Speed Label
      final labelSpan = TextSpan(
        style: TextStyle(
          color: const Color(0xFFF8FAFC),
          fontSize: 10.0,
          fontWeight: FontWeight.bold,
          backgroundColor: const Color(0xFF0F172A).withOpacity(0.8),
          fontFamily: 'Outfit',
        ),
        text: ' ${isTeamA ? "A" : "B"}${player.jerseyNumber} (${player.speedKmh.toStringAsFixed(1)} km/h) ',
      );
      final labelPainter = TextPainter(
        text: labelSpan,
        textDirection: TextDirection.ltr,
      );
      labelPainter.layout();
      labelPainter.paint(
        canvas,
        Offset(cx - labelPainter.width / 2, top - labelPainter.height - 4),
      );
    }

    // 4. Draw Ball Indicator
    final ballState = currentFrame!.ball;
    final bx = ballState.pixelCoords[0] * scaleX;
    final by = ballState.pixelCoords[1] * scaleY;
    canvas.drawCircle(Offset(bx, by), 6.0, _ballMarkerPaint);
  }

  @override
  bool shouldRepaint(covariant TacticalOverlayPainter oldDelegate) {
    return oldDelegate.currentFrame?.frameIndex != currentFrame?.frameIndex ||
        oldDelegate.showVoronoi != showVoronoi ||
        oldDelegate.showConvexHull != showConvexHull ||
        oldDelegate.showOverlays != showOverlays;
  }
}
