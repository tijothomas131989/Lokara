# Phase 0.1 — Product Definition & Scope Specification

**Stage:** Phase 0 (`0.1 Product and scope`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Goal:** Freeze product boundaries, supported Android & cross-platform device targets, RAM classes, export limits, offline/online boundaries, feature priorities, and risk register before deeper runtime integration.

---

## 0.1.1 Frozen Initial Product Statement

> **LOKARA** makes sophisticated deterministic 3D world creation and cinematic production accessible on ordinary mobile devices, including devices with limited memory (`4 GB` RAM and up), without requiring a permanent internet connection, a desktop workstation, or a large preinstalled asset library.

Core engineering invariant: **Build the deterministic world engine first, then connect specialist local AI models to it.** Every core creation, world-editing, rule-validation, camera, and export feature must work **100% offline with zero LLM models installed**.

---

## 0.1.2 First Target User Workflow (Vertical Slice)

The first end-to-end target workflow corresponds to the Mountain Valley Waterfall vertical slice:

1. **Create Project:** User creates or reopens a persistent versioned project (`project.json`) with a title, creative brief, quality tier, and deterministic `seed`.
2. **Enter Story / Brief:** User enters a story prompt (e.g., *"A traveller crossing a mountain forest, reaching a waterfall and seeing a deer near the river."*).
3. **Structured Production Plan (Offline Template or Optional Local Specialist LLM):** System produces and validates a `ProductionPlan` JSON containing semantic anchors (`forest_path_start`, `waterfall_viewpoint`), generator capabilities, rules references, and shot list.
4. **Deterministic World Generation:** Rust procedural engine generates mountain/valley terrain, slope-aware pine forest, boulders, downhill river, waterfall mesh, and places rigged Traveller & Deer entities.
5. **Inspect & Edit World:** User orbits, pans, and free-flies in the 3D viewport, inspects hierarchy objects, adjusts transforms/properties, and saves changes atomically without losing unrelated edits.
6. **Rule Authoring & Conflict Validation:** User inspects or adds rules in `WORLD_LOGIC_MASTER.md`; structural conflict detection catches contradictions (e.g., gravity overrides) before activation.
7. **Three-Shot Camera Timeline:** User previews and adjusts 3 shots (Establishing Orbit, Traveller Tracking, Waterfall & Deer Reveal) on the timeline.
8. **Validated Export:** User exports a short `720p`/`1080p` `.mp4` video, still image, `glTF 2.0` scene, or watertight/manifold `.stl`/`.3mf` print model.

---

## 0.1.3 First-Release Non-Goals

Explicitly excluded from v1 public release to prevent scope creep and memory bloat:

1. **No Mandatory Cloud Account, Login, or Server Rendering:** Zero user sign-up or cloud subscription required.
2. **No Photorealistic Digital Humans or Hair/Cloth Simulation:** Rigged stylized/parametric Traveller & Deer placeholders come first.
3. **No Navier-Stokes Volumetric Fluid/Smoke Sim:** Rivers and waterfalls use deterministic height/slope geometry and directional flow shaders/approximations.
4. **No Simultaneous Multi-LLM Residency:** Only one specialist GGUF model may remain resident in memory at a time.
5. **No Arbitrary Native/Script Plugins or `eval()`:** User rules and downloaded model cards are strictly declarative/data-only.
6. **No Real-Time Multiplayer / Live Cloud Collaboration:** Collaboration happens via versioned portable project folders and sanitized exports.

---

## 0.1.4 Supported Android Device & Cross-Platform Classes

| Class | Screen / Form Factor | Primary Interaction | Native ABI / Runtime Target |
| :--- | :--- | :--- | :--- |
| **Android Phone (Compact)** | `< 600dp` width | Touch + Bottom Nav (`<= 5` items) + Overflow Drawer | `arm64-v8a` (primary), Vulkan / GLES 3.x |
| **Android Foldable / Large Phone** | `600dp–839dp`, hinge `DisplayFeature` | Navigation Rail + Dual-Pane hinge-safe split | `arm64-v8a` |
| **Android Tablet & ChromeOS** | `>= 840dp` | Persistent Rail / Expanded Drawer + Multi-Pane Viewport/Inspector | `arm64-v8a`, `x86_64` |
| **Android TV / Google TV** | `10-foot UI` + `LEANBACK_LAUNCHER` | D-pad `FocusTraversalGroup` + 48dp+ focus targets | `arm64-v8a`, `x86_64` |
| **Desktop & Web Targets** | Windows, macOS, Linux, Web PWA | Pointer + Keyboard + Adaptive Multi-Pane | Rust C-ABI (`dll`/`dylib`/`so`) + Web fallback |

GPU target coverage includes **Qualcomm Adreno**, **ARM Mali / Immortalis**, **Samsung Xclipse**, and **Imagination PowerVR** via Google Filament's backend abstraction.

---

## 0.1.5 Minimum & Recommended RAM Classes

| RAM Tier | System RAM | Default Quality Tier | Model Hub / LLM Guidance | World & Texture Budget |
| :--- | :--- | :--- | :--- | :--- |
| **Minimum (Entry)** | `4 GB` | `Simplified` | Deterministic templates by default; tiny `<= 1B–1.5B Q4` only with explicit memory guard & unload before world gen | Reduced chunk radius, capped draw calls, `720p @ 30fps` export |
| **Recommended (Mainstream)** | `6 GB – 8 GB` | `Balanced` | Sequential specialist models (`1.5B–3B Q4_K_M`) loaded one at a time, unloaded before rendering/export | Standard valley chunks, instanced forest LOD, `720p`/`1080p @ 30fps` |
| **High-Memory (Pro)** | `12 GB+` | `Advanced` | Larger context (`4k–8k` tokens) & higher-tier `Q4_K_M` specialist planners | Extended chunk LRU cache, higher shadow resolution, `1080p` export |

---

## 0.1.6 Minimum Android OS / API & Google Play Support Policy

- **`compileSdk`:** `35` (Android 15)
- **`targetSdk`:** `35` (verified current Google Play target API requirement for 2025/2026 submissions; must be re-checked against Play Console at release time)
- **`minSdk`:** `26` (Android 8.0 Oreo — required baseline for reliable Vulkan/GLES 3.x surface textures, `MediaCodec` surface input, hardware buffers, and scoped storage migrations)
- **App Distribution:** Signed Android App Bundle (`.aab`) with Play App Signing for Play Store; ABI-split release APKs (`app-arm64-v8a-release.apk`, `app-x86_64-release.apk`) and combined `.apk` for device verification.
- **Play Data Safety & Privacy:** Zero ad SDKs, zero cross-app tracking, zero background location/contacts collection, explicit user-controlled folder export & Model Hub network disclosure.

---

## 0.1.7 Initial Export Formats & Hard Limits

| Format | Purpose | v1 Mobile Limits & Validation Gates |
| :--- | :--- | :--- |
| **MP4 Video (`H.264 / AVC` + `AAC`)** | Cinematic sequence export via `MediaCodec` | `1280x720` default (up to `1920x1080` on `>= 6 GB`), `24/30/60 fps`, `<= 120s` per render job, atomic temp output + checkpoint recovery |
| **Still Image (`PNG` / `PPM` + `.json` sidecar)** | Single-frame high-res render + seed/camera reproducibility sidecar | Up to `3840x2160` (`4K` max), deterministic camera & seed metadata sidecar |
| **glTF 2.0 (`.gltf` / `.glb`)** | 3D scene interchange | Standard meters, Right-Handed `+Y Up / -Z Forward`, validated buffer bounds |
| **Binary STL & 3MF (`.stl`, `.3mf`)** | 3D printing export | Strict `EXPT-001` gate: **must** be watertight (`0` open boundary edges), manifold (`<= 2` faces per welded edge), non-zero volume, minimum wall thickness `>= 1.2 mm` |

---

## 0.1.8 Offline & Optional-Online Boundaries

| Capability | Offline Behavior (0 Internet, 0 LLMs) | Optional Online Behavior (Explicit User Action Only) |
| :--- | :--- | :--- |
| Project create/open/save/recover | **100% Supported** | Never uploads project data |
| Procedural world, water, forest, physics, animation, camera | **100% Supported** | Never requires cloud |
| `WORLD_LOGIC_MASTER.md` edit, conflict check, AST evaluation | **100% Supported** | Never downloads remote scripts |
| Story-to-Scene Director planning | **100% Supported** (deterministic rule/template planner) | Optional local LLM after manual download |
| Specialist Model Hub | Lists local installed/verified GGUF models | **Only online capability:** HTTPS download of user-selected open-weight GGUF + mandatory **SHA-256 checksum** verification |
| Video / Still / glTF / STL / 3MF Export | **100% Supported** | Never calls cloud render farms |
| Diagnostics & Incident Export | **100% Supported** (local PII path sanitization) | User manually shares `.txt` report if desired |

---

## 0.1.9 Feature Priority Register (Summary)

Full table maintained in [feature_priority_register.md](feature_priority_register.md).
- **`P0` (Must Have for v1):** Project manifest + atomic snapshot recovery, Rust C-ABI FFI bridge, Google Filament Android 3D viewport, `WORLD_LOGIC_MASTER.md` parser + conflict detector + safe AST, deterministic Terrain/Water/Forest/Rock generators, 20-Theme Adaptive UI, 14-Subsystem Diagnostics, Play-compliant APK/AAB pipeline.
- **`P1` (Core Production Loop):** Model Hub HTTPS downloader + SHA-256 installer, sequential `llama.cpp` runtime adapter, AI Director plan approval -> world rebuild, Scene Graph editing & undo, 3-Shot Timeline + live playback, real `MediaCodec` frame-by-frame MP4 export.
- **`P2` (Post-Baseline Creative Expansion):** Reference image consent & environment cues, STL/3MF voxel repair, offline Audio/SFX track muxing, multi-territory streaming.
- **`P3` (Long-Term Research):** Multi-view photogrammetry reconstruction, advanced IK/flocking, optional local neural voice adapters.

---

## 0.1.10 Verification Checklist for Phase 0.1

- [x] `0.1.1` Freeze the initial product statement.
- [x] `0.1.2` Define the first target user workflow.
- [x] `0.1.3` Define first-release non-goals.
- [x] `0.1.4` Define supported Android device classes.
- [x] `0.1.5` Define minimum and recommended RAM classes.
- [x] `0.1.6` Define minimum Android OS/API support (`minSdk 26`, `targetSdk 35`).
- [x] `0.1.7` Define initial export formats and limits.
- [x] `0.1.8` Define offline and optional-online boundaries.
- [x] `0.1.9` Create feature priority register ([feature_priority_register.md](feature_priority_register.md)).
- [x] `0.1.10` Create risk register and decision log ([../risk_register.md](../risk_register.md)).
- [x] Codified in Rust domain (`lokara_domain::product_spec`) and connected to Flutter UI via `lokara_get_product_spec` FFI.
