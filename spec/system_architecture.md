# Soccer CV Analysis System: Architecture Blueprint

This document defines the production-grade, serverless architecture blueprint for our Soccer tactical analysis system. It leverages stable open-source components from recent research and integrates **Python** (for Computer Vision), **TypeScript** (for API Orchestration), and **Dart/Flutter** (for the Cross-Platform Client), fully deployed on **Google Cloud**.

---

## 1. System Architecture Diagram

```mermaid
graph TD
    subgraph Client [Flutter Cross-Platform App]
        FC[Flutter UI / BLoC State] <-->|1. Upload Video / Get Progress| TS
        FC <-->|4. Stream MP4 & Fetch JSON| GCS[Google Cloud Storage]
        FC -->|5. Render Dynamic overlays / Canvas| RC[Radar Minimap & Video Painter]
    end

    subgraph GCP [Google Cloud Platform]
        TS[TypeScript API: Cloud Run] <-->|2. Store Metadata| CSQL[(Cloud SQL: PostgreSQL)]
        TS -->|3. Dispatch Job| CT[Cloud Tasks / PubSub]
        CT --> PW[Python CV Worker: Cloud Run GPU / GKE]
        PW <-->|Read / Write Media & Traces| GCS
    end
```

---

## 2. Component Specifications

### A. Computer Vision Backend (Python 3.10+)
* **Framework**: FastAPI (exposing `/process` task endpoints triggered by Cloud Tasks / Pub/Sub).
* **Core Libraries**:
  * `ffmpeg-python` (with static FFmpeg binaries): Handles video transcoding, resizing, frame rate normalization, and segment-based chunking.
  * `ultralytics` (YOLOv11): Performs object detection of `player`, `referee`, and `ball`.
  * `supervision`: Provides coordinate handling, tracking connections, and visual utils.
  * `filterpy` (Kalman Filter): Smoothes ball and player trajectories to eliminate tracking noise and handle brief visual dropouts.
  * `scipy` & `scikit-learn`: Standard libraries for Voronoi partition mathematical computing, Convex Hulls, and HSL/CIELAB color space K-Means clustering for jersey classification.
* **Infrastructure**: Scaled on **Google Cloud Run (with GPU support)** or a **GKE (Google Kubernetes Engine) GPU pool**, processing raw uploaded match video (`.mp4`) from Cloud Storage and saving the coordinates JSON back to GCS, indexed by Match ID.

### B. API Gateway & Orchestrator (TypeScript Node.js)
* **Framework**: NestJS or Express.js.
* **Core Libraries**:
  * `Prisma`: Modern ORM to interact with **Cloud SQL (PostgreSQL)**.
  * `@google-cloud/storage` & `@google-cloud/tasks`: Client SDKs to generate GCS Signed URLs (for secure client video uploads) and queue processing jobs.
* **Roles**:
  * Handles user authentication, team rosters, match metadata, and job status records.
  * Exposes secure endpoints for video upload via GCS Signed URLs, eliminating proxy overhead.
  * Dispatches work to the Python CV workers using **Cloud Tasks** or **Pub/Sub** queues to handle multiple concurrent uploads.

### C. Cross-Platform Frontend Client (Dart & Flutter)
* **State Management**: **BLoC (Business Logic Component)** or **Provider** to cleanly isolate state (such as video buffering, trace file downloading, overlay toggle states, and match statistics).
* **Video Engine**: Standard Flutter `video_player` streaming from Cloud Storage.
* **Overlay Render Layer**:
  * **Video Overlay Painter**: A custom `CustomPainter` layered on top of the video viewport. It listens to the video controller’s playback timestamp, fetches the matching frame entry from the cached JSON trace file, and dynamically renders player bounding boxes, speed vectors, and jersey tags.
  * **2D Pitch Radar Widget**: A standalone, interactive widget using `CustomPainter` to draw a vector diagram of the soccer field. Player coordinates are painted as real-time moving circles colored by their team.
* **Charts**: `fl_chart` for plotting team line compactness, possession charts, and speed curves.

---

## 3. Data Flow & Execution Sequence

1. **Upload Phase**: 
   * Flutter requests a signed upload URL from the TypeScript API.
   * Flutter uploads the raw `.mp4` video directly to **Cloud Storage (GCS)**, along with a **Match Sections JSON configuration** defining the start/end timestamps of active game periods.
2. **Job Queue Phase**:
   * TypeScript records the match and its section timeline structures in **Cloud SQL (PostgreSQL)** with state `PENDING`.
   * TypeScript dispatches a video processing task to **Cloud Tasks** with the GCS video path and the sections specification metadata.
3. **Chunking & CV Processing Phase**:
   * Cloud Tasks triggers the **Python CV Worker** with a secure webhook payload containing the GCS file reference and the sections metadata.
   * **FFmpeg Slicing & Chunking**: The Python CV Worker parses the Match Sections JSON and runs parallelized `FFmpeg` commands to chop the active periods of the source `.mp4` into overlapping chunks of a configurable duration (e.g., 5-minute clips with a 2-second temporal overlap at each boundary). For instance, Section 0 from `00:00` to `45:00` is sliced into 9 sub-clips with boundary overlaps: Chunk 0 spans $0\text{--}302\text{s}$, Chunk 1 spans $300\text{--}602\text{s}$, etc. This overlap is crucial for track-ID smoothing and identity reconciliation.
   * **Parallel Inference Engine**: The worker queues these chunks to be processed concurrently using parallelized Docker containers running on GPU-backed Cloud Run or GKE nodes. Each worker performs the YOLOv11 + ByteTrack object detection and temporal tracking pipeline.
   * **Boundary Trace Concatenation & Identity Stitching**: A dedicated Python stitching algorithm merges the frame coordinates from all chunks into a single, unified master JSON coordinates file per section:
     - **Timeline Alignment**: Frame indices and timestamps are shifted using each chunk's absolute start offset relative to the section timeline.
     - **Track ID Reassociation**: Across boundaries, the same physical player will have different assigned track IDs in Chunk $k$ and Chunk $k+1$. To resolve this, in the overlapping 2-second window (e.g., 60 frames at 30 FPS), the stitching algorithm calculates similarity cost matrices using:
       - Real-world 2D pitch Euclidean distance.
       - Team jersey color histograms (using HSL/CIELAB color space distance).
       - Predicted/detected jersey numbers.
       - Moving velocity direction vectors.
     - **Hungarian Optimization Solver**: An optimization solver (`scipy.optimize.linear_sum_assignment`) evaluates the cost matrix to compute the global maximum-likelihood pairing of track IDs across the boundary. Tracks that match are stitched under a single consolidated track ID. Disconnected trajectories are closed cleanly.
   * **Result Persistence**: The worker exports the final stitched master Trace JSON and any preview files back to GCS, then calls the TypeScript API webhook to update the job status to `COMPLETED`.
4. **Interactive Playback Phase**:
   * The Flutter client queries the completed match status, fetches the GCS URLs, and downloads the lightweight JSON trace file.
   * Flutter reads the sections array from the trace metadata and partitions the standard playback bar to render a section-segmented playback timeline (e.g., First Half, Second Half, Penalties) for easier user navigation.
   * Flutter streams the `.mp4` video from GCS, using a CustomPainter aligned with the video timeline to draw tactical overlays at 60 FPS.


---

## 4. Unified Data Schema

This section defines the precise structure for the companion **Match Sections JSON** (input) and the final **Unified Trace JSON** (output).

### A. Match Sections JSON Schema (Input Specification)

This file is generated by the client or recorded during ingest and uploaded alongside the raw match video. It serves as the single source of truth for segmenting the raw video file.

```json
{
  "match_id": "9c5ea42b-ac3e-49e7-bed0-826fab072343",
  "total_duration_ms": 7500000,
  "sections": [
    {
      "section_index": 0,
      "name": "First Half",
      "start_time_ms": 0,
      "end_time_ms": 2700000,
      "is_optional": false
    },
    {
      "section_index": 1,
      "name": "Second Half",
      "start_time_ms": 3600000,
      "end_time_ms": 6300000,
      "is_optional": false
    },
    {
      "section_index": 2,
      "name": "Penalties",
      "start_time_ms": 6900000,
      "end_time_ms": 7500000,
      "is_optional": true
    }
  ]
}
```

### B. Unified Trace JSON Schema (Output Specification)

The final master JSON trace file generated by the CV worker and downloaded by the client contains frame-by-frame player positioning, metrics, and inherited section boundaries to align playback perfectly:

```json
{
  "metadata": {
    "fps": 30,
    "total_frames": 162000,
    "pitch_dimensions": { "width_meters": 105, "length_meters": 68 },
    "sections": [
      {
        "section_index": 0,
        "name": "First Half",
        "start_time_ms": 0,
        "end_time_ms": 2700000,
        "start_frame": 0,
        "end_frame": 81000
      },
      {
        "section_index": 1,
        "name": "Second Half",
        "start_time_ms": 3600000,
        "end_time_ms": 6300000,
        "start_frame": 81001,
        "end_frame": 162000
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
```

---

## 5. Implementation Sequence & Deliverables

```text
  Phase 1             Phase 2             Phase 3             Phase 4
  [GCP & API]  ───►  [Python CV]  ───►  [Data Sync]  ───►  [Flutter App]
  - Scaffolding       - YOLOv11/ByteTrack - API Integration    - BLoC & Video Player
  - Cloud SQL Schema - Homography/Trace  - GCS File Serving  - Custom Painters
  - Signed GCS URL    - Metrics Exporter  - Job Webhooks      - Radar Minimap
```

> [!NOTE]
> The verification and testing processes for these components under a Test-Driven Development (TDD) model are detailed in the [TDD Strategy Blueprint](tdd_strategy.md).

> [!TIP]
> This decoupled architecture maximizes the performance of both the cloud (serverless, parallel GPU scaling) and client (60 FPS local hardware rendering), resulting in an incredibly premium and responsive user experience.
