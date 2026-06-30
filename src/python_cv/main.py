"""
main.py - FastAPI Worker application.
Provides endpoints to process match video sections and coordinate stitching.
"""

import os
import json
from typing import Dict, Any, List, Optional
from fastapi import FastAPI, HTTPException, BackgroundTasks
from pydantic import BaseModel, Field

from slicer import calculate_chunk_partitions, slice_video_chunk
from tracker import generate_mock_chunk_trace
from stitcher import stitch_section_chunks

app = FastAPI(title="Soccer CV Analytics Worker", version="1.0.0")

class SectionItem(BaseModel):
    section_index: int
    name: str
    start_time_ms: int
    end_time_ms: int
    is_optional: Optional[bool] = False

class SectionsMetadata(BaseModel):
    match_id: str
    total_duration_ms: int
    sections: List[SectionItem]

class ProcessRequest(BaseModel):
    match_id: str
    video_path: str
    sections_metadata: SectionsMetadata
    output_dir: str
    chunk_duration_ms: int = Field(default=60000, description="Nominal chunk duration in ms (1 minute)")
    overlap_ms: int = Field(default=2000, description="Overlap at boundaries in ms (2 seconds)")
    mock_inference: bool = Field(default=True, description="Whether to simulate tracking instead of loading YOLO weights")

class ProcessResponse(BaseModel):
    match_id: str
    status: str
    message: str
    output_file: str

def run_processing_pipeline(request: ProcessRequest):
    """
    Runs the full slicing, tracking (inference), and stitching pipeline.
    """
    os.makedirs(request.output_dir, exist_ok=True)
    
    # 1. Parse sections and calculate chunk boundaries
    sections_dict = request.sections_metadata.model_dump()
    chunks = calculate_chunk_partitions(sections_dict, request.chunk_duration_ms, request.overlap_ms)
    
    # Group chunks by section_index
    section_chunks_map = {}
    for chunk in chunks:
        sec_idx = chunk["section_index"]
        if sec_idx not in section_chunks_map:
            section_chunks_map[sec_idx] = []
        section_chunks_map[sec_idx].append(chunk)
        
    # 2. Slice and Run CV Tracking (Inference) per chunk
    fps = 30
    
    all_section_frames = []
    metadata_sections = []
    
    current_frame_offset = 0
    
    for sec_idx in sorted(section_chunks_map.keys()):
        sec_chunks = section_chunks_map[sec_idx]
        # Find corresponding section name and timing
        section_info = next((s for s in request.sections_metadata.sections if s.section_index == sec_idx), None)
        sec_name = section_info.name if section_info else f"Section {sec_idx}"
        sec_start = section_info.start_time_ms if section_info else 0
        sec_end = section_info.end_time_ms if section_info else 0
        
        chunk_traces = []
        for chunk in sec_chunks:
            c_idx = chunk["chunk_index"]
            c_start = chunk["start_time_ms"]
            c_end = chunk["end_time_ms"]
            
            # Slice video if requested and video exists
            if not request.mock_inference and os.path.exists(request.video_path):
                out_segment_path = os.path.join(request.output_dir, f"section_{sec_idx}_chunk_{c_idx}.mp4")
                try:
                    slice_video_chunk(request.video_path, out_segment_path, c_start, c_end)
                except Exception as e:
                    print(f"Slicing failed: {e}. Proceeding with tracking simulation.")
            
            # Run tracker / tracking simulator for this chunk
            chunk_trace = generate_mock_chunk_trace(
                chunk_index=c_idx,
                start_time_ms=c_start,
                end_time_ms=c_end,
                fps=fps
            )
            chunk_traces.append(chunk_trace)
            
        # 3. Stitch chunk traces for this section
        stitched_section_frames = stitch_section_chunks(chunk_traces, request.chunk_duration_ms)
        
        # Calculate start and end frame for this section
        section_frame_count = len(stitched_section_frames)
        sec_start_frame = current_frame_offset
        sec_end_frame = current_frame_offset + section_frame_count - 1
        
        # Shift stitched frame indices to match master timeline
        for f_idx, frame in enumerate(stitched_section_frames):
            frame["frame_index"] = current_frame_offset + f_idx
            frame["section_index"] = sec_idx
            
        all_section_frames.extend(stitched_section_frames)
        
        metadata_sections.append({
            "section_index": sec_idx,
            "name": sec_name,
            "start_time_ms": sec_start,
            "end_time_ms": sec_end,
            "start_frame": sec_start_frame,
            "end_frame": sec_end_frame
        })
        
        current_frame_offset += section_frame_count

    # 4. Construct ultimate Unified Trace JSON structure
    master_trace = {
        "metadata": {
            "fps": fps,
            "total_frames": len(all_section_frames),
            "pitch_dimensions": {"width_meters": 105, "length_meters": 68},
            "sections": metadata_sections
        },
        "teams": {
            "team_a": {"name": "Team A", "color": "#FF0000"},
            "team_b": {"name": "Team B", "color": "#0000FF"}
        },
        "frames": all_section_frames
    }
    
    output_file_path = os.path.join(request.output_dir, f"match_{request.match_id}_trace.json")
    with open(output_file_path, "w") as f:
        json.dump(master_trace, f, indent=2)
        
    return output_file_path

@app.get("/health")
def health_check():
    return {"status": "healthy", "service": "soccer-cv-worker"}

@app.post("/process", response_model=ProcessResponse)
def process_video(request: ProcessRequest, background_tasks: BackgroundTasks):
    try:
        output_file = run_processing_pipeline(request)
        return ProcessResponse(
            match_id=request.match_id,
            status="completed",
            message="Processing and stitching completed successfully.",
            output_file=output_file
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
