"""
test_stitcher.py - Unit tests for stitcher.py (Hungarian algorithm identity reconciliation).
"""

import json
import os
import pytest
import numpy as np
from stitcher import compute_velocity, compute_matching_cost, stitch_section_chunks

def test_compute_velocity():
    # Track with 3 frames moving at 1.0 m/s in X and 0.5 m/s in Y
    # dt = 1.0 s between frames
    track_frames = [
        {"timestamp_ms": 0, "pitch_coords": [10.0, 20.0]},
        {"timestamp_ms": 1000, "pitch_coords": [11.0, 20.5]},
        {"timestamp_ms": 2000, "pitch_coords": [12.0, 21.0]}
    ]
    vel = compute_velocity(track_frames)
    assert np.allclose(vel, [1.0, 0.5])

def test_stitcher_identity_reconciliation():
    # Test case from spec:
    # Chunk 0 covers 0 to 62,000 ms. Nominal end is 60,000 ms. Overlap is 60,000 - 62,000 ms.
    # Track 5 in Chunk 0 is at [12.0, 15.0] moving with velocity [1.0, 0.5] in overlap.
    # In Chunk 1 (starts at 60,000 ms), a new Track 99 starts at [12.2, 15.1] (close proximity, same velocity).
    # There is also Track 20 in Chunk 0 located far away at [80.0, 40.0], which should NOT match.
    
    chunk_0 = {
        "chunk_index": 0,
        "start_time_ms": 0,
        "end_time_ms": 62000,
        "frames": [
            # Frame at 60,000 ms (overlap start)
            {
                "frame_index": 0,
                "timestamp_ms": 60000,
                "ball": {"pixel_coords": [0, 0], "pitch_coords": [0.0, 0.0]},
                "players": [
                    {
                        "track_id": 5,
                        "team": "team_a",
                        "pitch_coords": [11.0, 14.5],
                        "color_hist": [0.8, 0.1, 0.1],
                        "jersey_number": 10
                    },
                    {
                        "track_id": 20,
                        "team": "team_b",
                        "pitch_coords": [80.0, 40.0],
                        "color_hist": [0.1, 0.1, 0.8],
                        "jersey_number": 7
                    }
                ]
            },
            # Frame at 61,000 ms (overlap frame 2)
            {
                "frame_index": 1,
                "timestamp_ms": 61000,
                "ball": {"pixel_coords": [0, 0], "pitch_coords": [0.0, 0.0]},
                "players": [
                    {
                        "track_id": 5,
                        "team": "team_a",
                        "pitch_coords": [12.0, 15.0],
                        "color_hist": [0.8, 0.1, 0.1],
                        "jersey_number": 10
                    },
                    {
                        "track_id": 20,
                        "team": "team_b",
                        "pitch_coords": [81.0, 40.5],
                        "color_hist": [0.1, 0.1, 0.8],
                        "jersey_number": 7
                    }
                ]
            }
        ]
    }
    
    chunk_1 = {
        "chunk_index": 1,
        "start_time_ms": 60000,
        "end_time_ms": 122000,
        "frames": [
            # Frame at 0 ms relative (60,000 ms absolute)
            {
                "frame_index": 0,
                "timestamp_ms": 0,
                "ball": {"pixel_coords": [0, 0], "pitch_coords": [0.0, 0.0]},
                "players": [
                    {
                        "track_id": 99,
                        "team": "team_a",
                        "pitch_coords": [11.2, 14.6],
                        "color_hist": [0.8, 0.1, 0.1],
                        "jersey_number": 10
                    }
                ]
            },
            # Frame at 1000 ms relative (61,000 ms absolute)
            {
                "frame_index": 1,
                "timestamp_ms": 1000,
                "ball": {"pixel_coords": [0, 0], "pitch_coords": [0.0, 0.0]},
                "players": [
                    {
                        "track_id": 99,
                        "team": "team_a",
                        "pitch_coords": [12.2, 15.1],
                        "color_hist": [0.8, 0.1, 0.1],
                        "jersey_number": 10
                    }
                ]
            },
            # Frame at 2000 ms relative (62,000 ms absolute)
            {
                "frame_index": 2,
                "timestamp_ms": 2000,
                "ball": {"pixel_coords": [0, 0], "pitch_coords": [0.0, 0.0]},
                "players": [
                    {
                        "track_id": 99,
                        "team": "team_a",
                        "pitch_coords": [13.2, 15.6],
                        "color_hist": [0.8, 0.1, 0.1],
                        "jersey_number": 10
                    }
                ]
            }
        ]
    }
    
    stitched_frames = stitch_section_chunks([chunk_0, chunk_1], nominal_chunk_duration_ms=60000)
    
    assert len(stitched_frames) == 3
    for frame in stitched_frames:
        players = frame["players"]
        assert len(players) == 1
        player = players[0]
        # Track 99 in chunk 1 must be renamed to Track 5
        assert player["track_id"] == 5

def test_json_schema_conformity():
    from main import SectionsMetadata, ProcessRequest, run_processing_pipeline
    import tempfile
    
    sections_payload = {
        "match_id": "9c5ea42b-ac3e-49e7-bed0-826fab072343",
        "total_duration_ms": 120000,
        "sections": [
            {
                "section_index": 0,
                "name": "First Half",
                "start_time_ms": 0,
                "end_time_ms": 120000,
                "is_optional": False
            }
        ]
    }
    
    with tempfile.TemporaryDirectory() as tmpdir:
        req = ProcessRequest(
            match_id="9c5ea42b-ac3e-49e7-bed0-826fab072343",
            video_path="dummy.mp4",
            sections_metadata=sections_payload,
            output_dir=tmpdir,
            chunk_duration_ms=60000,
            overlap_ms=2000,
            mock_inference=True
        )
        
        output_file = run_processing_pipeline(req)
        assert os.path.exists(output_file)
        
        with open(output_file, "r") as f:
            data = json.load(f)
            
        assert "metadata" in data
        assert "fps" in data["metadata"]
        assert "total_frames" in data["metadata"]
        assert "pitch_dimensions" in data["metadata"]
        assert len(data["metadata"]["sections"]) == 1
        
        assert "teams" in data
        assert "team_a" in data["teams"]
        assert "team_b" in data["teams"]
        
        assert "frames" in data
        assert len(data["frames"]) > 0
        
        frame = data["frames"][0]
        assert "frame_index" in frame
        assert "timestamp_ms" in frame
        assert "section_index" in frame
        assert "ball" in frame
        assert "players" in frame
        assert "tactical_metrics" in frame
