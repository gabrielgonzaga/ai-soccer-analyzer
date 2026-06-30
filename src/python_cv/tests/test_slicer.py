"""
test_slicer.py - Unit tests for slicer.py partitioning and video slicing.
"""

import pytest
from unittest.mock import patch, MagicMock
from slicer import calculate_chunk_partitions, slice_video_chunk, slice_match_sections

def test_calculate_chunk_partitions():
    # Test case from spec:
    # First Half: 0 to 2,700,000 ms
    # Penalties: 6,900,000 to 7,500,000 ms
    # Target chunk: 300,000 ms
    # Overlap: 2,000 ms
    sections_data = {
        "sections": [
            {
                "section_index": 0,
                "name": "First Half",
                "start_time_ms": 0,
                "end_time_ms": 2700000
            },
            {
                "section_index": 2,
                "name": "Penalties",
                "start_time_ms": 6900000,
                "end_time_ms": 7500000
            }
        ]
    }
    
    chunks = calculate_chunk_partitions(sections_data, chunk_duration_ms=300000, overlap_ms=2000)
    
    # First Half (length 2,700,000 ms) should be divided into 9 chunks
    first_half_chunks = [c for c in chunks if c["section_index"] == 0]
    assert len(first_half_chunks) == 9
    
    # Verify Chunk 0 boundary
    assert first_half_chunks[0]["chunk_index"] == 0
    assert first_half_chunks[0]["start_time_ms"] == 0
    assert first_half_chunks[0]["end_time_ms"] == 302000
    assert first_half_chunks[0]["nominal_end_time_ms"] == 300000
    
    # Verify Chunk 1 boundary
    assert first_half_chunks[1]["chunk_index"] == 1
    assert first_half_chunks[1]["start_time_ms"] == 300000
    assert first_half_chunks[1]["end_time_ms"] == 602000
    assert first_half_chunks[1]["nominal_end_time_ms"] == 600000
    
    # Verify Chunk 8 (last chunk of section 0) boundary
    assert first_half_chunks[8]["chunk_index"] == 8
    assert first_half_chunks[8]["start_time_ms"] == 2400000
    assert first_half_chunks[8]["end_time_ms"] == 2700000
    assert first_half_chunks[8]["nominal_end_time_ms"] == 2700000

    # Penalties (length 600,000 ms) should be divided into 2 chunks
    penalties_chunks = [c for c in chunks if c["section_index"] == 2]
    assert len(penalties_chunks) == 2
    
    assert penalties_chunks[0]["chunk_index"] == 0
    assert penalties_chunks[0]["start_time_ms"] == 6900000
    assert penalties_chunks[0]["end_time_ms"] == 7202000
    
    assert penalties_chunks[1]["chunk_index"] == 1
    assert penalties_chunks[1]["start_time_ms"] == 7200000
    assert penalties_chunks[1]["end_time_ms"] == 7500000

def test_calculate_short_section_no_splitting():
    # Verify that when a section is shorter than the target chunk duration (e.g. Penalties),
    # it correctly generates a single slice without unnecessary chunk splitting.
    sections_data = {
        "sections": [
            {
                "section_index": 2,
                "name": "Short Penalties",
                "start_time_ms": 6900000,
                "end_time_ms": 7100000 # 200,000 ms duration
            }
        ]
    }
    
    chunks = calculate_chunk_partitions(sections_data, chunk_duration_ms=300000, overlap_ms=2000)
    assert len(chunks) == 1
    assert chunks[0]["section_index"] == 2
    assert chunks[0]["chunk_index"] == 0
    assert chunks[0]["start_time_ms"] == 6900000
    assert chunks[0]["end_time_ms"] == 7100000

@patch("subprocess.run")
def test_slice_video_chunk_ffmpeg_command(mock_run):
    mock_run.return_value = MagicMock(returncode=0)
    
    cmd = slice_video_chunk(
        input_path="input.mp4",
        output_path="output_chunk.mp4",
        start_ms=300000,
        end_ms=602000,
        reencode=True
    )
    
    # Check that ffmpeg was called
    mock_run.assert_called_once()
    
    # Check start and duration parameters
    assert "ffmpeg" in cmd
    assert "-ss" in cmd
    assert "300.000" in cmd
    assert "-t" in cmd
    assert "302.000" in cmd
    assert "input.mp4" in cmd
    assert "output_chunk.mp4" in cmd
    assert "-preset" in cmd
