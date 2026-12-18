# LOKARA Feature Priority Register (`0.1.9`)

Status legend:
- `CONNECTED` — Backend logic + FFI + Live Flutter UI/Android runtime all wired and verified.
- `BACKEND_ONLY` — Implemented and unit-tested in Rust `lokara_core`, not yet wired live into Flutter UI / Android native runtime.
- `UI_STAGED` — UI screen/widget exists, needs live backend/native engine binding.
- `NOT_STARTED` — Not yet implemented.

| ID | Phase | Feature | Priority | Honest Current Status | Next Wiring Action Required |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `F-01` | `0.1` | Product & Scope Specification + Registry | `P0` | `CONNECTED` | Completed in `lokara_domain::product_spec`, `lokara_bridge`, and Settings Spec Sheet |
| `F-02` | `0.2` | Technical Investigations & Prototypes (FFI, 3D Surface, MediaCodec, LLM benchmarks) | `P0` | `IN_PROGRESS` | Complete Phase 0.2 live prototypes & benchmarks one by one |
| `F-03` | `0.3` | Frozen Schemas & Contracts (Manifest, Agent Protocol, Generator Registry, Diagnostics) | `P0` | `PENDING_0_3` | Formalize and connect in Phase 0.3 |
| `F-04` | `1.3` | Rust C-ABI Bridge Lifecycle (`lokara_init`, `ping`, `diag`, `create_project`) | `P0` | `CONNECTED` (Core FFI) | Wire remaining project/scene/worldgen commands step by step |
| `F-05` | `1.2` | 20-Appearance Theme Engine & Responsive Chrome | `P0` | `CONNECTED` | Verified across unit/widget tests & APK |
| `F-06` | `2` | Atomic Project Storage, Snapshots & Recovery | `P0` | `BACKEND_ONLY` | Connect full Save/Open/Duplicate/Delete/Recovery UI to `lokara_bridge` |
| `F-07` | `3` | `WORLD_LOGIC_MASTER.md` Parser, Conflict Detector & AST | `P0` | `BACKEND_ONLY` | Wire `lokara_list_world_rules` + `check_rule_conflicts` + atomic rule commit to `WorldLogicScreen` |
| `F-08` | `4-7` | Deterministic Procedural World (Terrain, Forest, Rocks, River, Waterfall) | `P0` | `BACKEND_ONLY` | Generate real mesh buffers via FFI and feed GPU renderer |
| `F-09` | `6` | Live Interactive Google Filament / Native 3D Viewport | `P0` | `UI_STAGED` | Attach native `Texture(...)` widget + Filament/GLES geometry drawing in `LokaraFilamentViewportPlugin.kt` |
| `F-10` | `9` | Model Hub Download Manager + SHA-256 Verifier | `P1` | `BACKEND_ONLY` | Implement resumable HTTPS GGUF downloader + Android disk storage UI |
| `F-11` | `10-11` | AI Runtime Orchestrator (`llama.cpp`) & Director Plan Workflow | `P1` | `BACKEND_ONLY` | Connect sequential GGUF adapter + live Story -> Plan -> Build Scene workflow |
| `F-12` | `12-14` | Scene Hierarchy Editing, Character Rigs & 3-Shot Timeline Playback | `P1` | `UI_STAGED` | Sync timeline scrubber & transform edits with Rust `SceneGraph` and Filament camera |
| `F-13` | `15` | Real Frame-by-Frame `MediaCodec` MP4 + Still Export | `P1` | `UI_STAGED` | Render Filament frames into `MediaCodec` input `Surface` and mux valid playable `.mp4` |
| `F-14` | `17` | 3D Print Validation & STL/3MF Export | `P2` | `BACKEND_ONLY` | Connect export trigger & watertight report dialog in Studio UI |
| `F-15` | `16` | Reference Image Import, Consent & Environment Cues | `P2` | `BACKEND_ONLY` | Add image picker & consent dialog wired to `lokara_domain::references` |
| `F-16` | `18` | Audio Track Import, Trim, Fade & Muxing | `P2` | `BACKEND_ONLY` | Add audio lane in Timeline & AAC muxer in `LokaraMediaCodecExporter` |
| `F-17` | `19` | Device Thermal & RAM Telemetry Governor | `P0` | `BACKEND_ONLY` | Poll real Android `/proc/meminfo` & `PowerManager.getCurrentThermalStatus` |
| `F-18` | `20` | Play Store Release Signing (`.aab`) & Physical Device Matrix | `P0` | `IN_PROGRESS` | Debug-signed CI APKs build cleanly; add keystore + Play Data Safety verification |
