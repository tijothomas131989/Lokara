# Phase 11 — AI Director, Agent Protocol & Cinematic PBR Detail Specs

**Status:** `DONE_VERIFIED` (Rust Protocol, Auto Load/Unload Pipeline, C-ABI FFI & `AIDirectorScreen` UI) / `IMPLEMENTED_NOT_VERIFIED` (True Raytraced Path-Tracer / Deferred Filament PBR Rendering)

## Implemented Sub-Phases
### 11.1 Agent Protocol (`lokara_domain::director_contract::agent_protocol`)
- `AgentRequest`, `AgentResponse`, `AgentCapabilityDeclaration`, `ApprovalBoundary` (`AutoSafe`, `ReviewBeforeCommit`, `ExplicitConfirmRequired`), and immutable `AgentAuditEntry`.
- Context limits, rule references (`PHYS-001`, `WORLD-001`, `CAM-001`), retry bounds, and cancellation tokens wired through Phase 10's `MemoryAwareRuntimeScheduler`.

### 11.2–11.5 Specialist Planning Stages
- **Story (`StoryPlan`):** premise, scenes, beats, characters, locations, actions, outputs & ambiguity flags.
- **World (`WorldPlan`):** regions, biomes, terrain intent, landmarks, water/vegetation requirements, weather, time of day, logic rule refs & complexity tier.
- **Character & Assets (`CharacterAssetPlan`):** humans/animals, face/eye/hair & cloth appearance descriptors, props, animation cues, generator IDs & missing/deferred asset flags.
- **Cinematic (`CinematicPlan`):** focal length (`24mm → 35mm → 85mm`) converted to vertical `FOV°`, purpose, path intent, transitions, and continuity validation.

### Photorealistic Cinematic PBR Micro-Detail Directives (`CinematicDetailProfile`)
Covers all 8 core story surfaces with physically grounded PBR parameters (`albedo`, `metallic`, `roughness_min/max`, `normal_strength`, `sss_strength`, `sheen_strength`, `clearcoat`, `wetness_mask`):
`face_skin`, `cloth_fabric`, `mud_soil`, `grass_plants`, `wildflowers`, `house_details`, `water_surface`, and `mountain_rock`.

> **Honesty Note (`ADR-0002 Rev 2`):** These descriptors export cleanly to glTF 2.0 / offline Cycles path-tracers and the deferred Google Filament PBR backend. Active Android real-time preview renders with custom `EGL14`/`GLES30`.

### Automatic Load/Unload Multi-Agent Pipeline (`lokara_app::director_pipeline`)
Chains **Phase 9 (`resolve_agent_auto_plan`)** → **Phase 10 (`MemoryAwareRuntimeScheduler`)** → **Phase 11 (`FullDirectorBundle`)**. Every specialist agent (`StoryPlanner`, `WorldBuilder`, `CharacterBuilder`, `CameraDirector`, optional `VisionReader`/`DepthEstimator`, optional `VoiceTts`/`SoundFx`) automatically loads its RAM-tier model, writes its checkpoint, unloads, and verifies memory recovery before the next agent loads (`max_concurrent_resident_models = 1`).

### 11.6 Validation (`DirectorValidationReport`)
Validates JSON schema, anchor/shot references, generator registry availability (`ArchitectureSpec::v1`), logic rule dependencies, spatial anchors, shot continuity, peak RAM budget, and unsupported features.
