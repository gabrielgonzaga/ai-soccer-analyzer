"""
slicer.py - Handles slicing of raw match video into overlapping temporal chunks based on Match Sections metadata.
"""

import json
import os
import subprocess
from typing import Dict, Any, List

def format_ms(ms: int) -> float:
    """Convert milliseconds to seconds as a float."""
    return ms / 1000.0

def calculate_chunk_partitions(sections_data: Dict[str, Any], chunk_duration_ms: int = 60000, overlap_ms: int = 2000) -> List[Dict[str, Any]]:
    """
    Calculate the chunk partitions for each section based on chunk duration and overlap.
    Returns a list of chunk dictionaries with start and end times in ms.
    """
    chunks = []
    sections = sections_data.get("sections", [])
    for section in sections:
        sec_idx = section.get("section_index")
        sec_name = section.get("name", f"Section {sec_idx}")
        start = section.get("start_time_ms", 0)
        end = section.get("end_time_ms", 0)
        
        if start >= end:
            continue
            
        current = start
        chunk_idx = 0
        while current < end:
            chunk_start = current
            chunk_end = current + chunk_duration_ms
            
            if chunk_end < end:
                slice_end = chunk_end + overlap_ms
                if slice_end > end:
                    slice_end = end
            else:
                slice_end = end
                
            chunks.append({
                "section_index": sec_idx,
                "section_name": sec_name,
                "chunk_index": chunk_idx,
                "start_time_ms": chunk_start,
                "end_time_ms": slice_end,
                "nominal_end_time_ms": min(chunk_end, end)
            })
            current += chunk_duration_ms
            chunk_idx += 1
            
    return chunks

def slice_video_chunk(input_path: str, output_path: str, start_ms: int, end_ms: int, reencode: bool = True) -> List[str]:
    """
    Formulates and runs the FFmpeg command to extract a sub-segment from the input video.
    Returns the FFmpeg command list.
    """
    start_sec = format_ms(start_ms)
    end_sec = format_ms(end_ms)
    duration_sec = end_sec - start_sec
    
    # Formulate FFmpeg command
    cmd = [
        "ffmpeg",
        "-y",
        "-ss", f"{start_sec:.3f}",
        "-i", input_path,
        "-t", f"{duration_sec:.3f}",
    ]
    if reencode:
        cmd.extend([
            "-c:v", "libx264",
            "-preset", "veryfast",
            "-crf", "23",
            "-c:a", "aac",
            "-b:a", "128k"
        ])
    else:
        cmd.extend([
            "-c", "copy"
        ])
    cmd.append(output_path)
    
    # Run command
    subprocess.run(cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return cmd

def slice_match_sections(video_path: str, sections_json_path: str, output_dir: str, chunk_duration_ms: int = 60000, overlap_ms: int = 2000) -> List[Dict[str, Any]]:
    """
    Parses the sections JSON and slices the input video into chunk segments stored in the output directory.
    """
    with open(sections_json_path, "r") as f:
        sections_data = json.load(f)
        
    os.makedirs(output_dir, exist_ok=True)
    chunks = calculate_chunk_partitions(sections_data, chunk_duration_ms, overlap_ms)
    
    sliced_chunks = []
    for chunk in chunks:
        sec_idx = chunk["section_index"]
        chunk_idx = chunk["chunk_index"]
        out_filename = f"section_{sec_idx}_chunk_{chunk_idx}.mp4"
        out_path = os.path.join(output_dir, out_filename)
        
        slice_video_chunk(
            input_path=video_path,
            output_path=out_path,
            start_ms=chunk["start_time_ms"],
            end_ms=chunk["end_time_ms"]
        )
        
        chunk_entry = chunk.copy()
        chunk_entry["video_path"] = out_path
        sliced_chunks.append(chunk_entry)
        
    return sliced_chunks
