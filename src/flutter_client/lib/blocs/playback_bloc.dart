import 'dart:convert';
import 'dart:io';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';
import '../models/match_trace.dart';

// EVENTS
abstract class PlaybackEvent {}

class LoadMatchTraceEvent extends PlaybackEvent {
  final String traceUrl;
  LoadMatchTraceEvent({required this.traceUrl});
}

class UpdatePositionEvent extends PlaybackEvent {
  final Duration position;
  UpdatePositionEvent({required this.position});
}

class ToggleVoronoiEvent extends PlaybackEvent {}
class ToggleConvexHullEvent extends PlaybackEvent {}
class ToggleOverlayEvent extends PlaybackEvent {}

// STATES
abstract class PlaybackState {}

class PlaybackInitial extends PlaybackState {}

class PlaybackLoading extends PlaybackState {}

class PlaybackReady extends PlaybackState {
  final MatchTrace matchTrace;
  final TraceFrame? currentFrame;
  final bool showVoronoi;
  final bool showConvexHull;
  final bool showOverlays;

  PlaybackReady({
    required this.matchTrace,
    this.currentFrame,
    this.showVoronoi = true,
    this.showConvexHull = true,
    this.showOverlays = true,
  });

  PlaybackReady copyWith({
    MatchTrace? matchTrace,
    TraceFrame? currentFrame,
    bool? showVoronoi,
    bool? showConvexHull,
    bool? showOverlays,
  }) {
    return PlaybackReady(
      matchTrace: matchTrace ?? this.matchTrace,
      currentFrame: currentFrame ?? this.currentFrame,
      showVoronoi: showVoronoi ?? this.showVoronoi,
      showConvexHull: showConvexHull ?? this.showConvexHull,
      showOverlays: showOverlays ?? this.showOverlays,
    );
  }
}

class PlaybackError extends PlaybackState {
  final String message;
  PlaybackError({required this.message});
}

// BLOC
class MatchPlaybackBloc extends Bloc<PlaybackEvent, PlaybackState> {
  final VideoPlayerController videoController;
  Duration _lastPosition = Duration.zero;

  MatchPlaybackBloc({required this.videoController}) : super(PlaybackInitial()) {
    on<LoadMatchTraceEvent>(_onLoadMatchTrace);
    on<UpdatePositionEvent>(_onUpdatePosition);
    on<ToggleVoronoiEvent>(_onToggleVoronoi);
    on<ToggleConvexHullEvent>(_onToggleConvexHull);
    on<ToggleOverlayEvent>(_onToggleOverlay);

    videoController.addListener(_onVideoPositionChanged);
  }

  void _onVideoPositionChanged() {
    final position = videoController.value.position;
    if (position != _lastPosition) {
      _lastPosition = position;
      add(UpdatePositionEvent(position: position));
    }
  }

  Future<void> _onLoadMatchTrace(LoadMatchTraceEvent event, Emitter<PlaybackState> emit) async {
    emit(PlaybackLoading());
    try {
      String jsonContent;
      if (event.traceUrl.startsWith('http://') || event.traceUrl.startsWith('https://')) {
        final client = HttpClient();
        final request = await client.getUrl(Uri.parse(event.traceUrl));
        final response = await request.close();
        jsonContent = await response.transform(utf8.decoder).join();
        client.close();
      } else {
        if (event.traceUrl.trim().startsWith('{')) {
          jsonContent = event.traceUrl;
        } else {
          final file = File(event.traceUrl);
          if (await file.exists()) {
            jsonContent = await file.readAsString();
          } else {
            throw Exception('File not found or invalid URL: ${event.traceUrl}');
          }
        }
      }

      final decoded = json.decode(jsonContent) as Map<String, dynamic>;
      final matchTrace = MatchTrace.fromJson(decoded);
      final initialFrame = _findFrameForPosition(matchTrace, Duration.zero);

      emit(PlaybackReady(
        matchTrace: matchTrace,
        currentFrame: initialFrame,
      ));
    } catch (e) {
      emit(PlaybackError(message: e.toString()));
    }
  }

  void _onUpdatePosition(UpdatePositionEvent event, Emitter<PlaybackState> emit) {
    if (state is PlaybackReady) {
      final currentState = state as PlaybackReady;
      final frame = _findFrameForPosition(currentState.matchTrace, event.position);
      if (frame != currentState.currentFrame) {
        emit(currentState.copyWith(currentFrame: frame));
      }
    }
  }

  void _onToggleVoronoi(ToggleVoronoiEvent event, Emitter<PlaybackState> emit) {
    if (state is PlaybackReady) {
      final currentState = state as PlaybackReady;
      emit(currentState.copyWith(showVoronoi: !currentState.showVoronoi));
    }
  }

  void _onToggleConvexHull(ToggleConvexHullEvent event, Emitter<PlaybackState> emit) {
    if (state is PlaybackReady) {
      final currentState = state as PlaybackReady;
      emit(currentState.copyWith(showConvexHull: !currentState.showConvexHull));
    }
  }

  void _onToggleOverlay(ToggleOverlayEvent event, Emitter<PlaybackState> emit) {
    if (state is PlaybackReady) {
      final currentState = state as PlaybackReady;
      emit(currentState.copyWith(showOverlays: !currentState.showOverlays));
    }
  }

  TraceFrame? _findFrameForPosition(MatchTrace trace, Duration position) {
    if (trace.frames.isEmpty) return null;
    final ms = position.inMilliseconds;

    int low = 0;
    int high = trace.frames.length - 1;

    while (low < high) {
      int mid = (low + high) ~/ 2;
      if (trace.frames[mid].timestampMs < ms) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }

    TraceFrame candidate = trace.frames[low];
    if (low > 0) {
      final prevCandidate = trace.frames[low - 1];
      if ((ms - prevCandidate.timestampMs).abs() < (candidate.timestampMs - ms).abs()) {
        candidate = prevCandidate;
      }
    }

    return candidate;
  }

  @override
  Future<void> close() {
    videoController.removeListener(_onVideoPositionChanged);
    return super.close();
  }
}
