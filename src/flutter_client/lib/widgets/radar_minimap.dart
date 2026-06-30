import 'package:flutter/material.dart';
import '../models/match_trace.dart';

Offset scalePitchToCanvas({
  required Offset pitchCoords,
  required Size canvasSize,
  required Size pitchDimensions,
}) {
  final scaleX = canvasSize.width / pitchDimensions.width;
  final scaleY = canvasSize.height / pitchDimensions.height;
  return Offset(pitchCoords.dx * scaleX, pitchCoords.dy * scaleY);
}

class RadarMinimap extends StatelessWidget {
  final MatchTrace matchTrace;
  final TraceFrame? currentFrame;

  const RadarMinimap({
    super.key,
    required this.matchTrace,
    required this.currentFrame,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: matchTrace.metadata.pitchDimensions.widthMeters /
          matchTrace.metadata.pitchDimensions.lengthMeters,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0B0F19),
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(
            color: const Color(0xFF1E293B),
            width: 2.0,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14.0),
          child: CustomPaint(
            painter: RadarMinimapPainter(
              matchTrace: matchTrace,
              currentFrame: currentFrame,
            ),
          ),
        ),
      ),
    );
  }
}

class RadarMinimapPainter extends CustomPainter {
  final MatchTrace matchTrace;
  final TraceFrame? currentFrame;

  // Pre-allocated Paint objects to ensure zero allocations in paint loop
  final Paint _bgPaint = Paint()
    ..color = const Color(0xFF0F172A)
    ..style = PaintingStyle.fill;

  final Paint _linePaint = Paint()
    ..color = const Color(0xFF00E676).withOpacity(0.6)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _centerSpotPaint = Paint()
    ..color = const Color(0xFF00E676).withOpacity(0.6)
    ..style = PaintingStyle.fill;

  final Paint _teamAPaint = Paint()
    ..color = const Color(0xFFFF1744)
    ..style = PaintingStyle.fill;

  final Paint _teamBPaint = Paint()
    ..color = const Color(0xFF00B0FF)
    ..style = PaintingStyle.fill;

  final Paint _playerStrokePaint = Paint()
    ..color = const Color(0xFFF8FAFC)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  final Paint _ballPaint = Paint()
    ..color = const Color(0xFFFFD700) // Gold
    ..style = PaintingStyle.fill;

  final Paint _ballStrokePaint = Paint()
    ..color = const Color(0xFF0B0F19)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;

  // Pre-allocated Path object to reuse in paint loop
  final Path _path = Path();

  RadarMinimapPainter({
    required this.matchTrace,
    required this.currentFrame,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Draw Field Background
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), _bgPaint);

    final pitchWidth = matchTrace.metadata.pitchDimensions.widthMeters;
    final pitchLength = matchTrace.metadata.pitchDimensions.lengthMeters;
    final pitchDim = Size(pitchWidth, pitchLength);

    // 2. Draw Pitch Lines
    // Outer boundary
    _path.reset();
    _path.addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(_path, _linePaint);

    // Center Line
    final halfWidth = size.width / 2;
    canvas.drawLine(Offset(halfWidth, 0), Offset(halfWidth, size.height), _linePaint);

    // Center Circle
    final centerCircleRadiusMeters = 9.15;
    final centerCircleRadiusCanvas = centerCircleRadiusMeters * (size.width / pitchWidth);
    canvas.drawCircle(Offset(halfWidth, size.height / 2), centerCircleRadiusCanvas, _linePaint);
    canvas.drawCircle(Offset(halfWidth, size.height / 2), 2.0, _centerSpotPaint);

    // Penalty Areas
    final penaltyWidthMeters = 16.5;
    final penaltyLengthMeters = 40.32;
    final penaltyYOffsetMeters = (pitchLength - penaltyLengthMeters) / 2;

    // Left Penalty Area
    final leftPenAreaTopLeft = scalePitchToCanvas(
      pitchCoords: Offset(0, penaltyYOffsetMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    final leftPenAreaBotRight = scalePitchToCanvas(
      pitchCoords: Offset(penaltyWidthMeters, penaltyYOffsetMeters + penaltyLengthMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    _path.reset();
    _path.addRect(Rect.fromLTRB(
      leftPenAreaTopLeft.dx,
      leftPenAreaTopLeft.dy,
      leftPenAreaBotRight.dx,
      leftPenAreaBotRight.dy,
    ));
    canvas.drawPath(_path, _linePaint);

    // Right Penalty Area
    final rightPenAreaTopLeft = scalePitchToCanvas(
      pitchCoords: Offset(pitchWidth - penaltyWidthMeters, penaltyYOffsetMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    final rightPenAreaBotRight = scalePitchToCanvas(
      pitchCoords: Offset(pitchWidth, penaltyYOffsetMeters + penaltyLengthMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    _path.reset();
    _path.addRect(Rect.fromLTRB(
      rightPenAreaTopLeft.dx,
      rightPenAreaTopLeft.dy,
      rightPenAreaBotRight.dx,
      rightPenAreaBotRight.dy,
    ));
    canvas.drawPath(_path, _linePaint);

    // Goal Areas
    final goalWidthMeters = 5.5;
    final goalLengthMeters = 18.32;
    final goalYOffsetMeters = (pitchLength - goalLengthMeters) / 2;

    // Left Goal Area
    final leftGoalAreaTopLeft = scalePitchToCanvas(
      pitchCoords: Offset(0, goalYOffsetMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    final leftGoalAreaBotRight = scalePitchToCanvas(
      pitchCoords: Offset(goalWidthMeters, goalYOffsetMeters + goalLengthMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    _path.reset();
    _path.addRect(Rect.fromLTRB(
      leftGoalAreaTopLeft.dx,
      leftGoalAreaTopLeft.dy,
      leftGoalAreaBotRight.dx,
      leftGoalAreaBotRight.dy,
    ));
    canvas.drawPath(_path, _linePaint);

    // Right Goal Area
    final rightGoalAreaTopLeft = scalePitchToCanvas(
      pitchCoords: Offset(pitchWidth - goalWidthMeters, goalYOffsetMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    final rightGoalAreaBotRight = scalePitchToCanvas(
      pitchCoords: Offset(pitchWidth, goalYOffsetMeters + goalLengthMeters),
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    _path.reset();
    _path.addRect(Rect.fromLTRB(
      rightGoalAreaTopLeft.dx,
      rightGoalAreaTopLeft.dy,
      rightGoalAreaBotRight.dx,
      rightGoalAreaBotRight.dy,
    ));
    canvas.drawPath(_path, _linePaint);

    if (currentFrame == null) return;

    // 3. Draw Players
    final playerRadius = 7.0;
    for (final player in currentFrame!.players) {
      final pitchCoords = Offset(player.pitchCoords[0], player.pitchCoords[1]);
      final canvasCoords = scalePitchToCanvas(
        pitchCoords: pitchCoords,
        canvasSize: size,
        pitchDimensions: pitchDim,
      );

      final isTeamA = player.team == 'team_a';
      final paint = isTeamA ? _teamAPaint : _teamBPaint;

      // Draw player circle
      canvas.drawCircle(canvasCoords, playerRadius, paint);
      canvas.drawCircle(canvasCoords, playerRadius, _playerStrokePaint);

      // Draw jersey number
      final textSpan = TextSpan(
        style: TextStyle(
          color: const Color(0xFFF8FAFC),
          fontSize: 9.0,
          fontWeight: FontWeight.bold,
          fontFamily: 'Outfit',
        ),
        text: '${player.jerseyNumber}',
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        canvasCoords - Offset(textPainter.width / 2, textPainter.height / 2),
      );
    }

    // 4. Draw Ball
    final ballState = currentFrame!.ball;
    final ballPitchCoords = Offset(ballState.pitchCoords[0], ballState.pitchCoords[1]);
    final ballCanvasCoords = scalePitchToCanvas(
      pitchCoords: ballPitchCoords,
      canvasSize: size,
      pitchDimensions: pitchDim,
    );
    canvas.drawCircle(ballCanvasCoords, 4.5, _ballPaint);
    canvas.drawCircle(ballCanvasCoords, 4.5, _ballStrokePaint);
  }

  @override
  bool shouldRepaint(covariant RadarMinimapPainter oldDelegate) {
    return oldFrameIndex(oldDelegate) != currentFrame?.frameIndex;
  }

  int? oldFrameIndex(RadarMinimapPainter old) => old.currentFrame?.frameIndex;
}
