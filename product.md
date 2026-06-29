# Product Requirements Document (PRD): Soccer Tactical Analytics

This document defines the high-level product specifications, vision, target audience, and core features of the Soccer CV Tactical Analytics Platform.

---

## 1. Product Vision & Goals

Professional tactical analytics has historically been reserved for elite clubs with massive budgets, multi-camera stadium setups, and wearable GPS tracking sensors. The goal of this platform is to **democratize professional soccer analytics** by transforming standard, single-camera broadcast video into precise, actionable tactical data.

By combining advanced computer vision with responsive cross-platform rendering, the platform allows coaches, analysts, and players to upload any match recording and receive elite-tier tactical insights instantly.

---

## 2. Target Audience & Personas

* **Football Coaches & Tactical Analysts**: Need to identify structural positioning errors, analyze team compactness, monitor defensive lines, and observe space ownership (Voronoi partitions).
* **Players**: Want to review their individual match speed, distance run, positioning heatmaps, and spatial contributions.
* **Content Creators & Journalists**: Require high-quality, professional tactical animations and 2D radar overlays to explain key plays in video packages or articles.

---

## 3. Core Functional Requirements (Features)

### A. Match Ingest & Video Management
* **Upload Harness**: Seamless, direct-to-cloud upload of `.mp4` video files up to 2GB.
* **Match Sections JSON Specification**: Each video upload MUST be accompanied by a companion JSON metadata specification. This file defines the active start and end timestamps (in milliseconds) for discrete match sections (e.g., Section 0: First Half, Section 1: Second Half, Section 2: Penalties or Extra Time). This excludes non-game footage (intermissions, pre-game, post-game) from processing.
* **Chunk-Based Parallel Processing**: To optimize GPU utilisation and prevent container execution timeouts on large files, the processing system must programmatically chop the video into smaller temporal chunks (e.g., 5-minute clips) based on the active match sections, distribute them to parallel CV workers, and then concatenate (stitch) the frame coordinates back into a single continuous trace while reconciling player identity tracks across chunk boundaries.
* **Processing Queue**: High-level visual indication of processing status (`PENDING`, `PROCESSING`, `FAILED`, `COMPLETED`).
* **Match Library**: A browsable history of processed matches with custom titles, opponent names, dates, and team configurations, integrated with the Match Sections selector.

### B. Interactive Playback Dashboard (The Tactical Viewer)
* **Responsive Video Stream**: High-definition video player supporting playback controls (play, pause, seek, playback speed controls).
* **Interactive Overlays**: Dynamic, togglable canvas drawings overlaid directly on the video viewport:
  * **Bounding Boxes & Track IDs**: Color-coded rectangles indicating player identities and trajectories.
  * **Jersey Number Badges**: Small circle tags over players displaying their detected/assigned jersey numbers.
  * **Team Convex Hulls**: Translucent colored polygons enclosing each team to visualize team compactness.
  * **Voronoi Diagram**: Dual-colored partitions segmenting the pitch to show player space control in real-time.
* **Real-time Tactical Minimap (2D Radar)**:
  * A beautifully rendered top-down green pitch canvas.
  * Moving circular dots indicating real-time coordinates of players, referees, and the ball, synced millisecond-by-millisecond to the video timeline.

### C. Statistics & Performance Analytics
* **Physical Metrics**: Displays player-by-player metrics:
  * Top Speed (km/h) and Average Speed.
  * Total distance run (meters) projected from coordinate tracking.
  * Sprint count (number of times player exceeded 20 km/h).
* **Tactical Metrics**: Interactive line charts plotting frame-by-frame team centroid coordinates, team-to-team separation distances, and team width/length ratios.

### D. Interactive Pitch Calibration fallback
* **Manual Calibration Panel**: If automated camera-line homography fails, the user can pause the video and manually click 4 known coordinate landmarks on the screen (e.g. corner flags, penalty box vertices) to map the perspective to the standard 2D pitch view immediately.

---

## 4. Non-Functional Requirements (NFRs)

* **Performance & Smoothness**: Interactive overlays and radar minimaps must render locally at 60 FPS on modern mobile, tablet, and desktop devices to match native video frame rates.
* **Scalability**: The backend must process videos in parallel using Google Cloud serverless workers, scaling down to zero when no uploads are active to maintain extreme cost-efficiency.
* **Reliability & Soundness**: The system must adhere to the **Unified Coordinate Data Schema** so that the client client-side painting never fails, even with incomplete tracking frames (e.g. ball out-of-bounds).
