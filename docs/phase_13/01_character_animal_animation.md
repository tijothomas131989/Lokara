# Phase 13 — Character, Animal and Animation Systems

**Status:** `DONE_VERIFIED` (Rust Engine, C-ABI FFI, Dart Bridge & Acceptance Tests) / `PARTIALLY_IMPLEMENTED` (Skinned GPU vertex shading in live GLES3 viewport) / `IMPLEMENTED_NOT_VERIFIED` (physical Android device)

## Implemented Sub-Phases

### 13.1 Character Base (`lokara_engine::animation`)
- Parametric humanoid proportions (`CharacterBodyParams`), skeleton hierarchy (`JointPose`), default per-joint angular constraints (`JointConstraint`), normalized up-to-4-bone skinning (`SkinWeight::normalized`), clothing/material slots (`ClothingSlot` referencing Phase 11 PBR IDs `face_skin`, `cloth_fabric`, `mud_soil`), stable `entity_id`, and mobile LOD tiers (`RigLodTier::{Lod0Near, Lod1Mid, Lod2Far}`).

### 13.2 Animation
- Supported deterministic actions: `Idle`, `Walk`, `Run`, `HeadLook`, `Turn`, `StopStart`, `Jump`, `HandWave`, `Fly`.
- Normalized linear pose blending (`blend_poses`).
- Analytical 2-bone law-of-cosines IK prototype (`solve_two_bone_ik_2d`).
- Terrain-grounded multi-shot path stepping reusing `sample_terrain_height` with consistent `entity_id` across shots.

### 13.3 Animals
- Quadruped `Deer` rig (`walk`/`run`/`gaze`), `Bird` wing-flap flight rig (`Fly`), and deterministic boids-style herd separation (`step_herd_separation`).

### 13.4 Face & Rights-Safe Reference Metadata
- `FacialExpressionPreset` (`Neutral`, `Happy`, `Focused`, `Surprised`, `Concerned`, `Speaking`) and clamped `FacialRigControls`.
- `ReferenceReconstructionMetadata` enforces `consent_confirmed`, displays a clear rights notice, and keeps `exact_identity_claimed: false` honestly.

## FFI & Dart Bridge
- `lokara_get_character_system_spec` → `LokaraNativeBridge.tryGetCharacterSystemSpec()`
- `lokara_run_character_path_demo` → `LokaraNativeBridge.tryRunCharacterPathDemo(seed)`
