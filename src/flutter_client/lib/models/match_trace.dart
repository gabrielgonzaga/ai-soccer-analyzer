import 'dart:convert';

class PitchDimensions {
  final double widthMeters;
  final double lengthMeters;

  const PitchDimensions({required this.widthMeters, required this.lengthMeters});

  factory PitchDimensions.fromJson(Map<String, dynamic> json) {
    return PitchDimensions(
      widthMeters: (json['width_meters'] as num).toDouble(),
      lengthMeters: (json['length_meters'] as num).toDouble(),
    );
  }
}

class Section {
  final int sectionIndex;
  final String name;
  final int startTimeMs;
  final int endTimeMs;
  final int startFrame;
  final int endFrame;

  const Section({
    required this.sectionIndex,
    required this.name,
    required this.startTimeMs,
    required this.endTimeMs,
    required this.startFrame,
    required this.endFrame,
  });

  factory Section.fromJson(Map<String, dynamic> json) {
    return Section(
      sectionIndex: json['section_index'] as int,
      name: json['name'] as String,
      startTimeMs: json['start_time_ms'] as int,
      endTimeMs: json['end_time_ms'] as int,
      startFrame: json['start_frame'] as int,
      endFrame: json['end_frame'] as int,
    );
  }
}

class TraceMetadata {
  final int fps;
  final int totalFrames;
  final PitchDimensions pitchDimensions;
  final List<Section> sections;

  const TraceMetadata({
    required this.fps,
    required this.totalFrames,
    required this.pitchDimensions,
    required this.sections,
  });

  factory TraceMetadata.fromJson(Map<String, dynamic> json) {
    final sectionsList = (json['sections'] as List?)
            ?.map((e) => Section.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return TraceMetadata(
      fps: json['fps'] as int,
      totalFrames: json['total_frames'] as int,
      pitchDimensions: PitchDimensions.fromJson(json['pitch_dimensions'] as Map<String, dynamic>),
      sections: sectionsList,
    );
  }
}

class TeamInfo {
  final String name;
  final String color;

  const TeamInfo({required this.name, required this.color});

  factory TeamInfo.fromJson(Map<String, dynamic> json) {
    return TeamInfo(
      name: json['name'] as String,
      color: json['color'] as String,
    );
  }
}

class BallState {
  final List<double> pixelCoords; // [x, y]
  final List<double> pitchCoords; // [x, y]
  final int? possessedByTrackId;

  const BallState({
    required this.pixelCoords,
    required this.pitchCoords,
    this.possessedByTrackId,
  });

  factory BallState.fromJson(Map<String, dynamic> json) {
    return BallState(
      pixelCoords: (json['pixel_coords'] as List).map((e) => (e as num).toDouble()).toList(),
      pitchCoords: (json['pitch_coords'] as List).map((e) => (e as num).toDouble()).toList(),
      possessedByTrackId: json['possessed_by_track_id'] as int?,
    );
  }
}

class PlayerState {
  final int trackId;
  final String team; // "team_a" or "team_b"
  final List<double> pixelCoords; // [x, y]
  final List<double> pitchCoords; // [X, Y]
  final double speedKmh;
  final int jerseyNumber;

  const PlayerState({
    required this.trackId,
    required this.team,
    required this.pixelCoords,
    required this.pitchCoords,
    required this.speedKmh,
    required this.jerseyNumber,
  });

  factory PlayerState.fromJson(Map<String, dynamic> json) {
    return PlayerState(
      trackId: json['track_id'] as int,
      team: json['team'] as String,
      pixelCoords: (json['pixel_coords'] as List).map((e) => (e as num).toDouble()).toList(),
      pitchCoords: (json['pitch_coords'] as List).map((e) => (e as num).toDouble()).toList(),
      speedKmh: (json['speed_kmh'] as num).toDouble(),
      jerseyNumber: json['jersey_number'] as int,
    );
  }
}

class TacticalMetrics {
  final List<double> teamACentroid; // [x, y]
  final List<double> teamBCentroid; // [x, y]
  final Map<String, double> possessionPercentage;

  const TacticalMetrics({
    required this.teamACentroid,
    required this.teamBCentroid,
    required this.possessionPercentage,
  });

  factory TacticalMetrics.fromJson(Map<String, dynamic> json) {
    return TacticalMetrics(
      teamACentroid: (json['team_a_centroid'] as List).map((e) => (e as num).toDouble()).toList(),
      teamBCentroid: (json['team_b_centroid'] as List).map((e) => (e as num).toDouble()).toList(),
      possessionPercentage: (json['possession_percentage'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      ),
    );
  }
}

class TraceFrame {
  final int frameIndex;
  final int timestampMs;
  final int sectionIndex;
  final BallState ball;
  final List<PlayerState> players;
  final TacticalMetrics tacticalMetrics;

  const TraceFrame({
    required this.frameIndex,
    required this.timestampMs,
    required this.sectionIndex,
    required this.ball,
    required this.players,
    required this.tacticalMetrics,
  });

  factory TraceFrame.fromJson(Map<String, dynamic> json) {
    final playersList = (json['players'] as List)
        .map((e) => PlayerState.fromJson(e as Map<String, dynamic>))
        .toList();
    return TraceFrame(
      frameIndex: json['frame_index'] as int,
      timestampMs: json['timestamp_ms'] as int,
      sectionIndex: json['section_index'] as int,
      ball: BallState.fromJson(json['ball'] as Map<String, dynamic>),
      players: playersList,
      tacticalMetrics: TacticalMetrics.fromJson(json['tactical_metrics'] as Map<String, dynamic>),
    );
  }
}

class MatchTrace {
  final TraceMetadata metadata;
  final Map<String, TeamInfo> teams;
  final List<TraceFrame> frames;

  const MatchTrace({
    required this.metadata,
    required this.teams,
    required this.frames,
  });

  factory MatchTrace.fromJson(Map<String, dynamic> json) {
    final teamsMap = (json['teams'] as Map<String, dynamic>).map(
      (key, value) => MapEntry(key, TeamInfo.fromJson(value as Map<String, dynamic>)),
    );
    final framesList = (json['frames'] as List)
        .map((e) => TraceFrame.fromJson(e as Map<String, dynamic>))
        .toList();
    return MatchTrace(
      metadata: TraceMetadata.fromJson(json['metadata'] as Map<String, dynamic>),
      teams: teamsMap,
      frames: framesList,
    );
  }
}
