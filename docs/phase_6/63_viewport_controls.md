# Phase 6.3 — Viewport Controls, Gizmos & Debug Overlays

**Status:** `DONE`  
**Primary Sources:**
- [controls.rs](../../lokara_core/crates/lokara_renderer/src/controls.rs)
- [LokaraFilamentViewportPlugin.kt](../../lokara_ui/android/app/src/main/kotlin/com/lokara/studio/LokaraFilamentViewportPlugin.kt)
- [software_viewport_painter.dart](../../lokara_ui/lib/features/world_editor/software_viewport_painter.dart)
- [world_editor_screen.dart](../../lokara_ui/lib/features/world_editor/world_editor_screen.dart)

## Implemented Sub-Items (`6.3.1`–`6.3.12`)

- **Camera Modes (`6.3.1`–`6.3.6`):** `Orbit`, `Pan`, `Free-Fly`, `Zoom` (pinch & mouse wheel), `Focus` (flies to selected scene hierarchy node), and `Reset` (restores default view & target).
- **Object Selection & Transform Gizmo (`6.3.7`–`6.3.8`):** Selecting any node in the Scene Hierarchy repositions the projected 3D RGB XYZ gizmo (`Move` / `Rotate` / `Scale` modes on laptop/web, RGB axis gizmo on Android GLES3).
- **Grid, XYZ Axes & Debug Views (`6.3.9`–`6.3.10`):** Independent **Grid** and **Axes** toggles, plus **Shaded** / **Wireframe** / **Normals** debug views running live in GLSL on Android and in the software rasterizer on laptop/web.
- **Generation Progress & Developer Perf HUD (`6.3.11`–`6.3.12`):** Animated progress overlay during **Reseed**, and toggleable **Dev HUD** displaying FPS, frame ms, vertex/triangle counts, mesh KB, camera mode, debug view, target coordinates, selected node, and recreation count.
