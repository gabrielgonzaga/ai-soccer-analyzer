---
name: Soccer CV Tactical Analytics Design System
version: 1.0.0
tokens:
  colors:
    primary:
      main: "#00E676" # Vibrant pitch green (used for pitch outlines and primary highlights)
      accent: "#00B0FF" # Sleek tactical cyan (used for Team B / highlights)
      contrast: "#FF1744" # Neon red (used for Team A / warnings)
    background:
      dark: "#0F172A" # Premium deep slate (main application background)
      surface: "#1E293B" # Dark card background (control panels, stat tables)
      canvas: "#0B0F19" # Pitch visualization backdrop
    text:
      primary: "#F8FAFC" # Bright slate white (readable text)
      secondary: "#94A3B8" # Slate grey (muted text, subtitles)
      accent: "#38BDF8" # Highlights
    overlays:
      team_a_hull: "rgba(255, 23, 68, 0.15)" # Semi-transparent team A region
      team_b_hull: "rgba(0, 176, 255, 0.15)" # Semi-transparent team B region
      voronoi_border: "rgba(255, 255, 255, 0.25)" # Subtle Voronoi cell divisions
  typography:
    font_family: "'Outfit', 'Inter', -apple-system, sans-serif"
    sizes:
      display: "32px"
      title: "20px"
      body: "14px"
      caption: "11px"
  spacing:
    xs: "4px"
    sm: "8px"
    md: "16px"
    lg: "24px"
    xl: "32px"
  shapes:
    border_radius_sm: "4px"
    border_radius_md: "8px"
    border_radius_lg: "16px"
---

# Soccer CV Tactical Analytics Design System

This file serves as the single source of truth for the project's visual system, layout standards, and UI elements.

---

## 1. Visual Rationale & Branding

The platform operates primarily in **Sleek Dark Mode**. This choice is deliberate: dark backgrounds enhance visual readability for moving video components, coordinates, and lines, significantly reducing cognitive load during intensive match analysis.

### Color Principles:
* **The Pitch Canvas (`#0B0F19`)**: A highly optimized dark background that ensures neon tracking lines (convex hulls, Voronoi partitions) and coordinates appear extremely vibrant.
* **Team A (`#FF1744`) vs. Team B (`#00B0FF`)**: High-contrast neon red and tactical cyan provide instantaneous player classification on both the video canvas and the 2D minimap.
* **Compactness Overlays**: Translucent fills (e.g., `rgba(x, y, z, 0.15)`) ensure that tactical boundaries are clear without obscuring player feet, jersey numbers, or the ball.

---

## 2. UI Component & Layout Rules

### Interactive Overlays:
* **Responsive Scaling**: Overlays must map real-world pitch dimensions ($105\text{m} \times 68\text{m}$) onto active client screen bounds responsively while preserving aspect ratios.
* **Zero-Allocation Paints**: Under Flutter, all overlay custom painting loops (`CustomPainter`) must avoid any ad-hoc object allocations (`Paint`, `Path`, `Rect`) within the `paint()` method to guarantee stable 60 FPS performance. Use pre-allocated paint variables.

### Performance Indicators:
* Loading indices, queue statuses (`PENDING`, `PROCESSING`), and speed curves must utilize smooth, responsive transitions and micro-animations to feel elite and fluid.
