"""
stitcher.py - Coordinates trace concatenation and identity stitching.
Uses Hungarian optimization solver to match player track IDs across chunk boundaries.
"""

import json
import os
import numpy as np
from typing import Dict, Any, List
from scipy.optimize import linear_sum_assignment

def compute_velocity(track_frames: List[Dict[str, Any]]) -> np.ndarray:
    """
    Computes average velocity vector (meters per second) for a player track over available frames.
    """
    if len(track_frames) < 2:
        return np.zeros(2)
    vels = []
    for i in range(1, len(track_frames)):
        p1 = np.array(track_frames[i-1]["pitch_coords"])
        p2 = np.array(track_frames[i]["pitch_coords"])
        dt = (track_frames[i]["timestamp_ms"] - track_frames[i-1]["timestamp_ms"]) / 1000.0
        if dt > 0:
            vels.append((p2 - p1) / dt)
    if vels:
        return np.mean(vels, axis=0)
    return np.zeros(2)

def compute_matching_cost(track_A_frames: List[Dict[str, Any]], track_B_frames: List[Dict[str, Any]]) -> float:
    """
    Calculates similarity cost between track A (Chunk k) and track B (Chunk k+1).
    Evaluates:
    - 2D pitch distance
    - Velocity vector similarity
    - Jersey color histograms
    - Jersey numbers
    """
    map_A = {f["timestamp_ms"]: f for f in track_A_frames}
    map_B = {f["timestamp_ms"]: f for f in track_B_frames}
    
    common_timestamps = set(map_A.keys()).intersection(set(map_B.keys()))
    if not common_timestamps:
        return 1e6 # No overlap in time
        
    distances = []
    color_distances = []
    jersey_matches = []
    
    for t in common_timestamps:
        f_A = map_A[t]
        f_B = map_B[t]
        
        # 1. Pitch distance
        p_A = np.array(f_A["pitch_coords"])
        p_B = np.array(f_B["pitch_coords"])
        dist = np.linalg.norm(p_A - p_B)
        distances.append(dist)
        
        # 2. Jersey color histogram distance
        hist_A = np.array(f_A.get("color_hist", []))
        hist_B = np.array(f_B.get("color_hist", []))
        if len(hist_A) > 0 and len(hist_B) > 0:
            color_dist = np.linalg.norm(hist_A - hist_B)
            color_distances.append(color_dist)
            
        # 3. Jersey number matching
        num_A = f_A.get("jersey_number")
        num_B = f_B.get("jersey_number")
        if num_A is not None and num_B is not None and num_A > 0 and num_B > 0:
            jersey_matches.append(0.0 if num_A == num_B else 1.0)
            
    avg_dist = np.mean(distances) if distances else 1e6
    avg_color_dist = np.mean(color_distances) if color_distances else 0.5
    avg_jersey_match = np.mean(jersey_matches) if jersey_matches else 0.5
    
    # Absolute spatial limit to prevent false merging
    if avg_dist > 5.0:
        return 1e6
        
    # Velocity similarity
    v_A = compute_velocity(track_A_frames)
    v_B = compute_velocity(track_B_frames)
    vel_dist = np.linalg.norm(v_A - v_B)
    
    # Weighted Cost formulation
    cost = (
        150.0 * avg_dist +
        30.0 * vel_dist +
        200.0 * avg_color_dist +
        400.0 * avg_jersey_match
    )
    return cost

def stitch_section_chunks(chunk_traces: List[Dict[str, Any]], nominal_chunk_duration_ms: int = 60000) -> List[Dict[str, Any]]:
    """
    Stitches coordinate data across sequential temporal chunks in a single section.
    Applies Hungarian algorithm inside overlap windows to reconcile identity.
    """
    if not chunk_traces:
        return []
        
    chunk_traces = sorted(chunk_traces, key=lambda x: x["chunk_index"])
    
    # 1. Apply chunk-based offsets to prevent ID collisions
    for chunk in chunk_traces:
        k = chunk["chunk_index"]
        offset = k * 10000
        for frame in chunk["frames"]:
            for player in frame.get("players", []):
                player["track_id"] = player["track_id"] + offset
            ball = frame.get("ball")
            if ball and ball.get("possessed_by_track_id") is not None:
                ball["possessed_by_track_id"] = ball["possessed_by_track_id"] + offset

    id_mapping = {}
    
    def resolve_id(tid: int) -> int:
        while tid in id_mapping:
            tid = id_mapping[tid]
        return tid

    # 2. Sequential pairing over boundaries
    for i in range(len(chunk_traces) - 1):
        chunk_k = chunk_traces[i]
        chunk_kp1 = chunk_traces[i+1]
        
        overlap_start = chunk_kp1["start_time_ms"]
        overlap_end = chunk_k["end_time_ms"]
        
        frames_k_overlap = [
            f for f in chunk_k["frames"]
            if overlap_start <= (chunk_k["start_time_ms"] + f["timestamp_ms"]) <= overlap_end
        ]
        frames_kp1_overlap = [
            f for f in chunk_kp1["frames"]
            if overlap_start <= (chunk_kp1["start_time_ms"] + f["timestamp_ms"]) <= overlap_end
        ]
        
        abs_frames_k = {chunk_k["start_time_ms"] + f["timestamp_ms"]: f for f in frames_k_overlap}
        abs_frames_kp1 = {chunk_kp1["start_time_ms"] + f["timestamp_ms"]: f for f in frames_kp1_overlap}
        
        tracks_k = set()
        for f in frames_k_overlap:
            for p in f.get("players", []):
                tracks_k.add(resolve_id(p["track_id"]))
                
        tracks_kp1 = set()
        for f in frames_kp1_overlap:
            for p in f.get("players", []):
                tracks_kp1.add(p["track_id"])
                
        list_tracks_k = list(tracks_k)
        list_tracks_kp1 = list(tracks_kp1)
        
        if list_tracks_k and list_tracks_kp1:
            cost_matrix = np.zeros((len(list_tracks_k), len(list_tracks_kp1)))
            
            track_A_data = {tid: [] for tid in list_tracks_k}
            for abs_t, f in abs_frames_k.items():
                for p in f.get("players", []):
                    resolved = resolve_id(p["track_id"])
                    if resolved in track_A_data:
                        p_copy = p.copy()
                        p_copy["timestamp_ms"] = abs_t
                        track_A_data[resolved].append(p_copy)
                        
            track_B_data = {tid: [] for tid in list_tracks_kp1}
            for abs_t, f in abs_frames_kp1.items():
                for p in f.get("players", []):
                    tid = p["track_id"]
                    if tid in track_B_data:
                        p_copy = p.copy()
                        p_copy["timestamp_ms"] = abs_t
                        track_B_data[tid].append(p_copy)
            
            for r, tid_A in enumerate(list_tracks_k):
                for c, tid_B in enumerate(list_tracks_kp1):
                    cost_matrix[r, c] = compute_matching_cost(track_A_data[tid_A], track_B_data[tid_B])
                    
            row_ind, col_ind = linear_sum_assignment(cost_matrix)
            for r, c in zip(row_ind, col_ind):
                if cost_matrix[r, c] < 1e5:
                    id_mapping[list_tracks_kp1[c]] = list_tracks_k[r]

    # 3. Concatenate and project to single timeline (removing overlapping duplicates)
    unified_frames = []
    
    for i, chunk in enumerate(chunk_traces):
        start_t = chunk["start_time_ms"]
        end_t = chunk["end_time_ms"]
        
        if i < len(chunk_traces) - 1:
            nominal_end = start_t + nominal_chunk_duration_ms
        else:
            nominal_end = end_t
            
        for frame in chunk["frames"]:
            abs_t = start_t + frame["timestamp_ms"]
            if start_t <= abs_t < nominal_end or (i == len(chunk_traces) - 1 and abs_t <= end_t):
                frame_copy = json.loads(json.dumps(frame))
                frame_copy["timestamp_ms"] = abs_t
                
                for p in frame_copy.get("players", []):
                    p["track_id"] = resolve_id(p["track_id"])
                    
                ball = frame_copy.get("ball")
                if ball and ball.get("possessed_by_track_id") is not None:
                    ball["possessed_by_track_id"] = resolve_id(ball["possessed_by_track_id"])
                    
                unified_frames.append(frame_copy)
                
    unified_frames = sorted(unified_frames, key=lambda x: x["timestamp_ms"])
    return unified_frames
