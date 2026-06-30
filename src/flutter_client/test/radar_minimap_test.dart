import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

import '../lib/models/match_trace.dart';
import '../lib/blocs/playback_bloc.dart';
import '../lib/widgets/radar_minimap.dart';
import '../lib/widgets/tactical_overlay_painter.dart';

class MockVideoPlayerController extends Mock implements VideoPlayerController {
  @override
  VideoPlayerValue get value => const VideoPlayerValue(
        duration: Duration(seconds: 10),
        position: Duration.zero,
      );

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

const String mockTraceJson = '''
{
  "metadata": {
    "fps": 30,
    "total_frames": 100,
    "pitch_dimensions": { "width_meters": 105, "length_meters": 68 },
    "sections": [
      {
        "section_index": 0,
        "name": "First Half",
        "start_time_ms": 0,
        "end_time_ms": 3000,
        "start_frame": 0,
        "end_frame": 90
      }
    ]
  },
  "teams": {
    "team_a": { "name": "Team A", "color": "#FF0000" },
    "team_b": { "name": "Team B", "color": "#0000FF" }
  },
  "frames": [
    {
      "frame_index": 0,
      "timestamp_ms": 0,
      "section_index": 0,
      "ball": {
        "pixel_coords": [960, 540],
        "pitch_coords": [52.5, 34.0],
        "possessed_by_track_id": 14
      },
      "players": [
        {
          "track_id": 14,
          "team": "team_a",
          "pixel_coords": [955, 545],
          "pitch_coords": [52.1, 34.3],
          "speed_kmh": 18.4,
          "jersey_number": 10
        },
        {
          "track_id": 23,
          "team": "team_b",
          "pixel_coords": [1120, 600],
          "pitch_coords": [61.2, 41.5],
          "speed_kmh": 12.1,
          "jersey_number": 4
        }
      ],
      "tactical_metrics": {
        "team_a_centroid": [45.2, 32.1],
        "team_b_centroid": [58.4, 35.6],
        "possession_percentage": { "team_a": 55.0, "team_b": 45.0 }
      }
    }
  ]
}
''';

void main() {
  group('Coordinate Scaling Math Tests', () {
    test('Should map real-world field coordinates to canvas offsets correctly', () {
      const canvasSize = Size(400, 200);
      const pitchDim = Size(105, 68);

      final result = scalePitchToCanvas(
        pitchCoords: const Offset(52.5, 34.0),
        canvasSize: canvasSize,
        pitchDimensions: pitchDim,
      );

      expect(result.dx, closeTo(200.0, 0.01));
      expect(result.dy, closeTo(100.0, 0.01));
    });

    test('Should scale corner coordinates correctly', () {
      const canvasSize = Size(300, 150);
      const pitchDim = Size(100, 50);

      final topLeft = scalePitchToCanvas(
        pitchCoords: const Offset(0, 0),
        canvasSize: canvasSize,
        pitchDimensions: pitchDim,
      );
      final botRight = scalePitchToCanvas(
        pitchCoords: const Offset(100, 50),
        canvasSize: canvasSize,
        pitchDimensions: pitchDim,
      );

      expect(topLeft, Offset.zero);
      expect(botRight, const Offset(300, 150));
    });
  });

  group('MatchPlaybackBloc Tests', () {
    late MockVideoPlayerController mockVideoController;

    setUp(() {
      mockVideoController = MockVideoPlayerController();
    });

    blocTest<MatchPlaybackBloc, PlaybackState>(
      'Emits [PlaybackLoading, PlaybackReady] when Trace JSON downloads successfully',
      build: () => MatchPlaybackBloc(videoController: mockVideoController),
      act: (bloc) => bloc.add(LoadMatchTraceEvent(traceUrl: mockTraceJson)),
      expect: () => [
        isA<PlaybackLoading>(),
        isA<PlaybackReady>(),
      ],
    );

    blocTest<MatchPlaybackBloc, PlaybackState>(
      'Toggles overlay options correctly',
      build: () => MatchPlaybackBloc(videoController: mockVideoController),
      seed: () {
        final decoded = json.decode(mockTraceJson) as Map<String, dynamic>;
        final trace = MatchTrace.fromJson(decoded);
        return PlaybackReady(matchTrace: trace);
      },
      act: (bloc) {
        bloc.add(ToggleVoronoiEvent());
        bloc.add(ToggleConvexHullEvent());
        bloc.add(ToggleOverlayEvent());
      },
      expect: () => [
        isA<PlaybackReady>().having((s) => s.showVoronoi, 'showVoronoi', false),
        isA<PlaybackReady>()
            .having((s) => s.showVoronoi, 'showVoronoi', false)
            .having((s) => s.showConvexHull, 'showConvexHull', false),
        isA<PlaybackReady>()
            .having((s) => s.showVoronoi, 'showVoronoi', false)
            .having((s) => s.showConvexHull, 'showConvexHull', false)
            .having((s) => s.showOverlays, 'showOverlays', false),
      ],
    );
  });

  group('RadarMinimap Widget Tests', () {
    testWidgets('RadarMinimap widget renders and repaints correctly', (WidgetTester tester) async {
      final decoded = json.decode(mockTraceJson) as Map<String, dynamic>;
      final trace = MatchTrace.fromJson(decoded);
      final frame = trace.frames.first;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 420,
              height: 272,
              child: RadarMinimap(
                matchTrace: trace,
                currentFrame: frame,
              ),
            ),
          ),
        ),
      );

      // Verify RadarMinimap widget is rendered
      expect(find.byType(RadarMinimap), findsOneWidget);
      expect(find.byType(CustomPaint), findsOneWidget);

      // Verify custom painter is present
      final customPaint = tester.widget<CustomPaint>(find.byType(CustomPaint));
      expect(customPaint.painter, isA<RadarMinimapPainter>());

      // Test shouldRepaint logic
      final painter = customPaint.painter as RadarMinimapPainter;
      final mockOldPainter = RadarMinimapPainter(matchTrace: trace, currentFrame: null);
      expect(painter.shouldRepaint(mockOldPainter), isTrue);
    });
  });

  group('TacticalOverlayPainter Tests', () {
    test('TacticalOverlayPainter shouldRepaint test cases', () {
      final decoded = json.decode(mockTraceJson) as Map<String, dynamic>;
      final trace = MatchTrace.fromJson(decoded);
      final frame = trace.frames.first;

      final painter1 = TacticalOverlayPainter(
        currentFrame: frame,
        showVoronoi: true,
        showConvexHull: true,
        showOverlays: true,
      );

      final painter2 = TacticalOverlayPainter(
        currentFrame: null,
        showVoronoi: true,
        showConvexHull: true,
        showOverlays: true,
      );

      expect(painter1.shouldRepaint(painter2), isTrue);

      final painter3 = TacticalOverlayPainter(
        currentFrame: frame,
        showVoronoi: false,
        showConvexHull: true,
        showOverlays: true,
      );

      expect(painter1.shouldRepaint(painter3), isTrue);
    });
  });
}
