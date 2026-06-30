"""
tracker.py - Simulated Computer Vision Tracker.
Simulates YOLOv11 + ByteTrack and homography calculations to generate mock coordinates
for players, referee, and the ball for complete offline execution.
"""

import math
import random
from typing import Dict, Any, List, Optional
import numpy as np

# Simple linear mapping to act as "homography" mapping
# Pitch size: 105 x 68 meters. Image size: 1920 x 1080 pixels.
def pitch_to_pixel(pitch_coords: List[float]) -> List[int]:
    x, y = pitch_coords
    px = int(x / 105.0 * 1920)
    py = int(y / 68.0 * 1080)
    return [px, py]

class SoccerSimulator:
    def __init__(self, fps: int = 30):
        self.fps = fps
        self.dt = 1.0 / fps
        self.num_players_team = 11
        
        # Initialize players
        self.players = []
        
        # Team A players (IDs 1-11, starting on left half)
        for i in range(1, 12):
            x = 5.0 + random.random() * 40.0
            y = 5.0 + random.random() * 58.0
            self.players.append({
                "track_id": i,
                "team": "team_a",
                "jersey_number": i,
                "pitch_coords": np.array([x, y]),
                "color_hist": [0.85, 0.05, 0.10], # Red-dominant
                "velocity": np.zeros(2)
            })
            
        # Team B players (IDs 12-22, starting on right half)
        for i in range(12, 23):
            x = 60.0 + random.random() * 40.0
            y = 5.0 + random.random() * 58.0
            self.players.append({
                "track_id": i,
                "team": "team_b",
                "jersey_number": i - 11,
                "pitch_coords": np.array([x, y]),
                "color_hist": [0.05, 0.10, 0.85], # Blue-dominant
                "velocity": np.zeros(2)
            })
            
        # Referee (ID 23, middle)
        self.players.append({
            "track_id": 23,
            "team": "referee",
            "jersey_number": None,
            "pitch_coords": np.array([52.5, 34.0]),
            "color_hist": [0.80, 0.80, 0.05], # Yellow-dominant
            "velocity": np.zeros(2)
        })
        
        # Ball
        self.ball_coords = np.array([52.5, 34.0])
        self.ball_velocity = np.zeros(2)
        self.possessed_by = 23 # Referee starts with ball

    def update(self) -> None:
        # Move players randomly but keeping within boundaries
        for p in self.players:
            ax = (random.random() - 0.5) * 5.0
            ay = (random.random() - 0.5) * 5.0
            
            p["velocity"] += np.array([ax, ay]) * self.dt
            speed = np.linalg.norm(p["velocity"])
            if speed > 8.3:
                p["velocity"] = (p["velocity"] / speed) * 8.3
                
            p["pitch_coords"] += p["velocity"] * self.dt
            
            x, y = p["pitch_coords"]
            if x < 0 or x > 105:
                p["velocity"][0] *= -1
                p["pitch_coords"][0] = max(0.0, min(105.0, x))
            if y < 0 or y > 68:
                p["velocity"][1] *= -1
                p["pitch_coords"][1] = max(0.0, min(68.0, y))
                
        # Ball logic
        if self.possessed_by is not None:
            possessor = next((p for p in self.players if p["track_id"] == self.possessed_by), None)
            if possessor is not None:
                self.ball_coords = possessor["pitch_coords"].copy() + np.array([0.2, 0.2])
                
                if random.random() < 0.05:
                    target = random.choice(self.players)
                    if target["track_id"] != self.possessed_by:
                        direction = target["pitch_coords"] - self.ball_coords
                        dist = np.linalg.norm(direction)
                        if dist > 0:
                            self.ball_velocity = (direction / dist) * 15.0
                            self.possessed_by = None
            else:
                self.possessed_by = None
        else:
            self.ball_coords += self.ball_velocity * self.dt
            self.ball_velocity *= 0.95
            
            bx, by = self.ball_coords
            if bx < 0 or bx > 105:
                self.ball_velocity[0] *= -1
                self.ball_coords[0] = max(0.0, min(105.0, bx))
            if by < 0 or by > 68:
                self.ball_velocity[1] *= -1
                self.ball_coords[1] = max(0.0, min(68.0, by))
                
            for p in self.players:
                dist = np.linalg.norm(p["pitch_coords"] - self.ball_coords)
                if dist < 1.0:
                    self.possessed_by = p["track_id"]
                    self.ball_velocity = np.zeros(2)
                    break

    def get_frame_data(self) -> Dict[str, Any]:
        frame_players = []
        for p in self.players:
            speed_kmh = np.linalg.norm(p["velocity"]) * 3.6
            frame_players.append({
                "track_id": p["track_id"],
                "team": p["team"],
                "jersey_number": p["jersey_number"],
                "pitch_coords": list(p["pitch_coords"]),
                "pixel_coords": pitch_to_pixel(list(p["pitch_coords"])),
                "speed_kmh": round(speed_kmh, 1),
                "color_hist": p["color_hist"]
            })
            
        return {
            "ball": {
                "pitch_coords": list(self.ball_coords),
                "pixel_coords": pitch_to_pixel(list(self.ball_coords)),
                "possessed_by_track_id": self.possessed_by
            },
            "players": frame_players
        }

def generate_mock_chunk_trace(chunk_index: int, start_time_ms: int, end_time_ms: int, fps: int = 30) -> Dict[str, Any]:
    """
    Generates mock coordinate data for a single chunk.
    """
    sim = SoccerSimulator(fps=fps)
    duration_ms = end_time_ms - start_time_ms
    total_frames = int(duration_ms / 1000.0 * fps)
    
    frames = []
    for f_idx in range(total_frames):
        timestamp_ms = int(f_idx * (1000.0 / fps))
        sim.update()
        frame_data = sim.get_frame_data()
        
        team_a_coords = [p["pitch_coords"] for p in frame_data["players"] if p["team"] == "team_a"]
        team_b_coords = [p["pitch_coords"] for p in frame_data["players"] if p["team"] == "team_b"]
        
        team_a_centroid = list(np.mean(team_a_coords, axis=0)) if team_a_coords else [25.0, 34.0]
        team_b_centroid = list(np.mean(team_b_coords, axis=0)) if team_b_coords else [75.0, 34.0]
        
        frame_entry = {
            "frame_index": f_idx,
            "timestamp_ms": timestamp_ms,
            "ball": frame_data["ball"],
            "players": frame_data["players"],
            "tactical_metrics": {
                "team_a_centroid": team_a_centroid,
                "team_b_centroid": team_b_centroid,
                "possession_percentage": {"team_a": 52.0, "team_b": 48.0}
            }
        }
        frames.append(frame_entry)
        
    return {
        "chunk_index": chunk_index,
        "start_time_ms": start_time_ms,
        "end_time_ms": end_time_ms,
        "fps": fps,
        "frames": frames
    }
