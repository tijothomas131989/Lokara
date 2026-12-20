# Phase 9 — Model Hub, Storage & Auto-Download Pipeline

**Status:** `DONE_VERIFIED` (Rust Schema, Library Store, C-ABI FFI, Dart Manager & 20-Theme UI) / `IMPLEMENTED_NOT_VERIFIED` (Live HTTPS Download on Physical Device with Signed Manifest Mirror)

## Exact `ModelHub.dc.html` Catalog (21 Specialist Models)
Every category provides **3 purpose-built options** synchronized 1:1 between Rust (`lokara_domain::model_hub::official_model_catalog_v1`) and Dart (`LokaraModelManager.exactConceptCatalog21`):
- **Story (`story_planner`):** `Qwen3.5 4B`, `Phi-4 Mini 3.8B`, `Gemma 4 E2B`
- **World (`world_builder`):** `Qwen3 4B Instruct 2507`, `SmolLM3 3B`, `Qwen3.5 2B`
- **Character (`character_builder`):** `Ministral 3 3B`, `Granite 4.0 Micro 3B`, `Llama 3.2 3B`
- **Camera (`camera_director`):** `Granite 4.1 3B`, `Qwen3 1.7B`, `Qwen3.5 0.8B`
- **Vision (`vision_reader`):** `Qwen3-VL 2B`, `SmolVLM2 2.2B`, `SmolVLM2 500M`
- **Depth (`depth_estimator`):** `Depth Anything V2 Small`, `MiDaS v2.1 Small`, `DPT-Hybrid MiDaS`
- **Voice (`voice_tts` / `speech_stt` / `sound_fx`, optional):** `Kokoro 82M`, `Whisper Base`, `Stable Audio Open Small`

## Implemented Sub-Phases
### 9.1 Model Metadata Schema (`lokara_domain::model_hub::ModelMetadata`)
ID, display name, task category, agent role, publisher, version, format (`gguf`/`onnx`), quantization, download size, estimated RAM (4K context), licence SPDX & attribution, runtime compatibility, supported ABIs (`arm64-v8a`, `x86_64`), context capacity, optional measured RAM, benchmark provenance, HTTPS download URL, expected SHA-256, manifest pin status, recommendation reason, compatibility uncertainty & limitations.

### 9.2 Catalogue & RAM-Tier Automatic Agent Pipeline
- Search + task category + licence + runtime filters (`filter_model_catalog`).
- `resolve_agent_auto_plan(total_ram_mb, avail_ram_mb)` selects the best fitting model for all 9 agent roles across `4 GB Safe`, `6 GB Balanced`, and `8 GB+ Studio` tiers while enforcing single-resident LLM safety.

### 9.3 Resumable HTTPS Download Manager (`LokaraModelManager`)
- Real `dart:io` `HttpClient` streaming downloads with HTTP `Range: bytes=<offset>-` resume, live byte progress, Pause / Cancel / Retry, Wi-Fi-only guard, storage headroom check (`size + 512 MB`), duplicate-download guard, HTTPS-only URL enforcement, and Rust streaming **SHA-256 verification** (`lokara_verify_model_sha256`) prior to atomic rename into managed `models/` storage.
- **Zero fabricated URLs or fake checksums:** unpinned models carry `manifest_pin_status = manifest_pin_required` until a verified signed manifest URL + 64-hex SHA-256 digest is attached via the detail sheet or manifest importer.

### 9.4 Managed Library Store (`FileModelLibraryStore`)
- Durable atomic JSON ledger (`models/library_manifest.json`) with `.bak` recovery, `last_used_utc` tracking, SHA-256 validation on install, and `ERR_MODEL_IN_USE` deletion lock.

## UI Audit & Settings Cleanup
- Upgraded shared `LokaraCard`, `LokaraPrimaryButton`, and `LokaraSectionHeader` (`lokara_cards.dart`, `center_aligned_sections.dart`) to the 3D beveled concept design pattern across all 22+ pages and modal sheets.
- Converted `Phase8PhysicsPanel` outer card to `LokaraBevelCard`.
- Cleaned `SettingsScreen`: removed `About LOKARA`, `Sign Out`, redundant `Permissions` / `Export or Delete My Data`, and fake `Edit Profile` / `Account and Sync` buttons; renamed `Support and About` → `System and Health`; wired live installed model count & Wi-Fi-only switch directly to `LokaraModelManager`.
