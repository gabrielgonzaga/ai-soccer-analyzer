# Soccer CV Analysis System: TDD Strategy Blueprint

This document defines our comprehensive, multi-language **Test-Driven Development (TDD)** strategy for the soccer CV analysis system. The core goal of this testing harness is to ensure sub-second local test iterations, robust mathematical verification, and complete isolation from external cloud services and heavy neural network weight loading during developer loops.

---

## 1. Testing Stack & Frameworks

| Layer | Language | Testing Framework | Mocking & Utilities |
| :--- | :--- | :--- | :--- |
| **CV Engine** | Python | `pytest` | `pytest-mock`, `unittest.mock` |
| **API Gateway** | TypeScript | `Jest`, `Supertest` | `Prisma Mock`, `testcontainers` (for SQL) |
| **Client App** | Dart (Flutter) | `flutter_test` | `bloc_test`, `mockito`, `mocktail` |

---

## 2. Python Computer Vision TDD (PyTest)

To prevent GPU dependencies and slow startup times (loading PyTorch/YOLO weights), we isolate our custom pipeline geometry, smoothing algorithms, and data structures from the pre-trained neural network.

```mermaid
graph LR
    A[Unit Test Frame] -->|Mock YOLO Bounding Boxes| B[ByteTrack Tracking Logic]
    B -->|Trajectory Coordinates| C[Savitzky-Golay Smoother]
    C -->|Project via H Matrix| D[Homography Projection Math]
    D -->|Assert Output Metrics| E[Pass/Fail]
```

### Key Python Test Specs:
1. **Homography Estimation & Projection Math**:
   - Write tests *before* writing the mathematical projection utility.
   - **Test Case**: Given a known $3\times3$ homography matrix $H$ and raw image coordinates (e.g., foot position $[x, y]$), verify that the projected coordinates correctly map to the real-world standard pitch coordinates $[X_{\text{meters}}, Y_{\text{meters}}]$ (e.g., center circle at $[52.5, 34.0]$).
2. **K-Means Jersey Clustering**:
   - Mock bounding box crops of players (synthetic color-filled pixel grids: Team A as Red, Team B as Blue, Grass as Green).
   - Verify that the clustering algorithm ignores the grass pixels and correctly groups crops into the two dominant jersey clusters.
3. **Trajectory Smoothing (Kalman / Savitzky-Golay)**:
   - Provide a synthetic player trajectory containing artificially injected high-frequency noise/jitter.
   - Assert that the smoother outputs a smoothed curve within specified variance tolerances.
4. **Video Chunk Slicing & Partitioning Logic**:
   - **Test Case**: Input a Match Sections configuration with First Half (`0` to `2700000` ms) and Penalties (`6900000` to `7500000` ms), and a chunk target of `300000` ms with a `2000` ms overlap.
   - **Assertions**: The partitioning module must output correct temporal boundaries for FFmpeg commands, e.g., Chunk 0: $0\text{--}302000$ ms, Chunk 1: $300000\text{--}602000$ ms. It must also verify that when a section is shorter than the target chunk duration (e.g., Penalties), it correctly generates a single slice from $6900000$ to $7500000$ ms without unnecessary chunk splitting.
5. **Boundary Track ID Stitcher (Hungarian Assignment)**:
   - **Test Case**: Generate mock tracking coordinates for overlapping temporal boundaries of Chunk $k$ and Chunk $k+1$. In Chunk $k$, Track 5 is at coordinates $[12.0, 15.0]$ moving with velocity vector $[1.0, 0.5]$ at the overlapping frames. In Chunk $k+1$, a new Track 99 starts in the overlap frames at coordinates $[12.2, 15.1]$ with identical velocity.
   - **Assertions**: The stitcher must solve the cost matrix assignment using `scipy.optimize.linear_sum_assignment` and map Track 99 in Chunk $k+1$ back to Track 5. Verify that the stitcher successfully outputs a continuous, single-track trajectory (Track 5) across the entire stitched timeline. Also assert that a completely different player track far away is not mistakenly stitched.
6. **JSON Schema Validator**:
   - Validate that the generated match tracker coordinates conform precisely to the Unified Data Schema defined in the [System Architecture Blueprint](system_architecture.md).

---

## 3. TypeScript API Gateway TDD (Jest & Supertest)

We mock all Google Cloud SDKs to keep the local test suite completely offline, using an in-memory SQL database (or local file database) to assert transactional mutations and constraints.

### Mocking GCP Storage & Cloud Tasks:
```typescript
// src/services/__mocks__/gcp.ts
export const mockStorage = {
  bucket: jest.fn().mockReturnValue({
    file: jest.fn().mockReturnValue({
      getSignedUrl: jest.fn().mockResolvedValue(['https://gcs-mock.google.com/upload-signed-url']),
    }),
  }),
};

export const mockCloudTasks = {
  createTask: jest.fn().mockResolvedValue([{ name: 'mock-task-id' }]),
};
```

### Key TypeScript Test Specs:
1. **Signed URL Endpoint**:
   - **Test Case**: `GET /matches/upload-url?filename=game.mp4`.
   - **Assertions**: HTTP `200 OK`, response contains the GCS signed upload URL, and a new match record is successfully written to PostgreSQL with a `PENDING_UPLOAD` state.
2. **Match Sections Payload Validation**:
   - **Test Case**: `POST /matches/:id/sections` with a request body containing the match sections JSON payload.
   - **Assertions**: HTTP `400 Bad Request` if sections are overlapping (e.g. Section 1 ends at $6000\text{s}$ but Section 2 starts at $5000\text{s}$), or if `start_time_ms` is greater than or equal to `end_time_ms`. Assert HTTP `201 Created` for sequential, non-overlapping sections, writing them to PostgreSQL and registering a Cloud Task for CV execution.
3. **Webhook Callback Handler**:
   - **Test Case**: `POST /webhooks/processing-complete` with a mock request payload from the CV worker.
   - **Assertions**: Verify that the database updates the match state to `COMPLETED`, saves the coordinates JSON storage path, and triggers a websocket notification to the client.
4. **Database Constraints & Relational Models**:
   - Use Prisma running against a local **SQLite** database or a fast Dockerized instance. Verify that creating a duplicate match ID or assigning an invalid team configuration triggers appropriate SQL and HTTP error codes.

---

## 4. Flutter Front-end TDD (Dart Unit & Widget Tests)

Our Flutter client isolates coordinate drawing math, BLoC state transition logic, and canvas painting from actual native video player rendering.

```text
  [Dart Unit Tests]    ──► Verifies coordinate-to-screen pixel scalers.
  [bloc_test]          ──► Verifies UI states (idle, uploading, downloading, rendering).
  [Widget Tests]       ──► Verifies CustomPainters with mocked video timestamps.
```

### A. Coordinate-to-Screen Scale Math (Unit Test)
Because screens have varying aspect ratios and pixel densities, player coordinates ($0\text{--}105\text{m}$, $0\text{--}68\text{m}$) must be dynamically mapped onto the available canvas size.

```dart
// test/coordinate_scale_test.dart
void main() {
  test('Should map real-world field coordinates to canvas offsets correctly', () {
    const canvasSize = Size(400, 200); // Responsive widget width/height
    const pitchDim = Size(105, 68);    // Pitch width/length in meters
    
    // Test center-circle coordinates mapping to canvas middle
    final result = scalePitchToCanvas(
      pitchCoords: const Offset(52.5, 34.0),
      canvasSize: canvasSize,
      pitchDimensions: pitchDim,
    );
    
    expect(result.dx, closeTo(200.0, 0.01));
    expect(result.dy, closeTo(100.0, 0.01));
  });
}
```

### B. State Management TDD (BLoC Test)
Using the `bloc_test` package, we assert that player actions trigger correct state progressions.

```dart
// test/blocs/match_playback_bloc_test.dart
void main() {
  group('MatchPlaybackBloc Tests', () {
    late MockVideoPlayerController mockVideoController;
    
    setUp(() {
      mockVideoController = MockVideoPlayerController();
    });

    blocTest<MatchPlaybackBloc, MatchPlaybackState>(
      'Emits [PlaybackLoading, PlaybackReady] when Trace JSON downloads successfully',
      build: () => MatchPlaybackBloc(videoController: mockVideoController),
      act: (bloc) => bloc.add(LoadMatchTraceEvent(traceUrl: 'mock-trace-url')),
      expect: () => [
        isA<PlaybackLoadingState>(),
        isA<PlaybackReadyState>(),
      ],
    );
  });
}
```

### C. Canvas Painting & Toggles (Widget Test)
Verify that the `CustomPainter` draws tactical objects correctly without throwing runtime layout exceptions.
* **Test Case**: Pump a `TacticalRadarWidget` passing mock player coordinates and the mock video timeline timestamp.
* **Assertions**: Verify that the radar paints circles matching the teams, and checking checkboxes (e.g. "Toggle Voronoi") updates the view state and forces a canvas repaint.

---

## 5. TDD Cycle Execution Blueprint (CI/CD Pipeline)

To maintain clean code quality, the local TDD test suites are executed automatically upon code submission or Pull Request creation:

```yaml
# Sample CI Trigger (Google Cloud Build: cloudbuild.yaml)
name: Soccer CV Analytics CI/CD

steps:
  - name: 'python:3.10-slim'
    id: 'python-tests'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        apt-get update && apt-get install -y curl
        curl -LsSf https://astral.sh/uv/install.sh | sh
        export PATH="/root/.local/bin:$PATH"
        cd src/python_cv
        uv pip install --system -r requirements.txt
        uv run pytest

  - name: 'node:20-slim'
    id: 'typescript-tests'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        cd src/api_gateway
        npm ci
        npx prisma validate
        npm test

  - name: 'ghcr.io/instrumentisto/flutter:stable'
    id: 'flutter-tests'
    entrypoint: 'bash'
    args:
      - '-c'
      - |
        cd src/flutter_client
        flutter pub get
        flutter analyze
        flutter test
```
