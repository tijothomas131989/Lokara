# Phase 0.3 — Architecture Decisions & Frozen Contracts

**Stage:** Phase 0 (`0.3 Architecture decisions`)  
**Priority:** `P0`  
**Status:** `DONE`  
**Exit Goal:** Freeze all coordinate/unit conventions, manifest schemas, AI agent protocol, world logic Markdown grammar, generator plugin registry, deterministic seed derivation, resource budgets, and error/diagnostic formats before moving to Phase 1 runtime expansion.

---

## 0.3.1 – 0.3.4 Coordinate & Unit Conventions
| Property | Frozen Value | Enforcement |
| :--- | :--- | :--- |
| **World Distance Unit (`0.3.2`)** | **Metres (`1.0` = `1 m`)** | `lokara_domain::math::METRES_PER_UNIT` (`mm` conversion `1000.0x` strictly at STL/3MF export boundary) |
| **Time Unit** | **Seconds (`s`)** | Timeline, shot duration, animation phase, and audio fade tracks |
| **Internal Angle Unit** | **Radians (`rad`)** | All math/physics/shader transforms use radians; degrees converted only at UI/shot DTO boundaries |
| **Handedness (`0.3.3`)** | **Right-Handed** | Matches `glam`, glTF 2.0, OpenGL ES / Filament, and `WebGL` |
| **Axes (`0.3.4`)** | **`+Y` Up, `-Z` Forward, `+X` Right** | Gravity vector `(0.0, -9.80665, 0.0)` |

---

## 0.3.5 Project Manifest Schema (`project.json`)
Defined in `lokara_domain::project::ProjectManifest`:
- `schema_version: u32` (`CURRENT_PROJECT_SCHEMA_VERSION = 1`)
- `project_id: String`, `title: String`, `description: String`
- `created_utc: String`, `updated_utc: String`, `last_opened_utc: String`
- `revision: u64` (monotonically incremented per committed save)
- `deterministic_seed: u64`, `generator_version: String`
- `quality_tier: QualityTier` (`Simplified` | `Balanced` | `Advanced`)
- Strict relative path guard (`validate_safe_relative_path` blocks `..`, leading `/`, Windows drive letters, `.`)

---

## 0.3.6 AI Agent Protocol
Defined in `lokara_domain::architecture_spec::AgentProtocolSpec` & `director_contract::ProductionPlan`:
- **Protocol Version:** `agent_protocol_v1`
- **Transport Envelope:** Bounded request (`project_id`, `story_brief`, `seed`, `max_context_tokens`, `relevant_rule_ids`) -> JSON-only `ProductionPlan` response validated before execution.
- **Safety Boundaries:** Zero shell/filesystem execution by agents, maximum 2 schema-repair retries, cancellable via `CancellationToken`, mandatory user review before committing destructive/world-wide edits.

---

## 0.3.7 World Logic Markdown Schema (`WORLD_LOGIC_MASTER.md`)
Defined in `lokara_domain::logic` & seeded from `lokara_core/assets/WORLD_LOGIC_MASTER.md`:
- Markdown headings + fenced `yaml` / `json` rule metadata (`id`, `heading`, `category`, `rule_type`, `scope`, `priority`, `override_policy`, `status`, `version`, `tags`, `conditions`, `operation`, `dependencies`, `explanation`).
- **Scope Hierarchy:** `core_physical` > `engine` > `project` > `scene` > `temporary_preview`.
- **Safe AST Execution:** `ExprNode` strictly bounded (`MAX_DEPTH = 32`), allowlisted operation IDs (`physics.set_gravity_y`, `scatter.allow_vegetation`, `water.validate_downhill`, `camera.enforce_clearance`, `mesh.validate_printable`), zero arbitrary scripting.

---

## 0.3.8 Generator Plugin / Registry Interface
Defined in `lokara_domain::architecture_spec::BuiltinGeneratorRegistry`:
- Every procedural asset placed by `ProductionPlan` must resolve to a registered descriptor:
  - `terrain.mountain_valley.v1`
  - `vegetation.pine_tree.v1`
  - `props.rock.v1`
  - `water.river.v1`
  - `water.waterfall.v1`
  - `character.placeholder.v1`
  - `character.traveller.v1`
  - `character.deer.v1`
  - `primitive.cube.v1` / `plane` / `cylinder` / `cone` / `sphere`
- Plans referencing unknown `generator_id`s are cleanly flagged instead of crashing.

---

## 0.3.9 Deterministic Seed Policy
- Core PRNG: `DeterministicRng` (`SplitMix64`) seeded from `ProjectManifest.deterministic_seed`.
- Child object/chunk seed derivation: `derive_child_seed(master_seed, object_id)` hashes `object_id` with FNV-1a and mixes via SplitMix64, guaranteeing localized edits (`regenerate_single_node`) never mutate unrelated objects.

---

## 0.3.10 Resource Budget Model
Defined in `lokara_domain::architecture_spec::ResourceBudgetPolicy`:
- **Simplified (`4 GB` floor):** 16 chunk cache max, 120k scene triangle cap, 1024 MB LLM ceiling, 720p export max.
- **Balanced (`6–8 GB` recommended):** 32 chunk cache max, 350k scene triangle cap, 2200 MB LLM ceiling, 1080p export max.
- **Advanced (`12 GB+` Pro):** 64 chunk cache max, 900k scene triangle cap, 4200 MB LLM ceiling, 1080p/4K still max.

---

## 0.3.11 Error & Diagnostic Format
- **Bridge Envelope:** `BridgeResponse<T> { ok: bool, data: Option<T>, error: Option<String> }` (zero panics across C-ABI via `catch_unwind`).
- **Diagnostics Ledger:** `DiagnosticsSnapshot` covering all 14 `SubsystemGroup`s, weighted `health_score (0..100)`, `RootCauseExplanation` (5 structured fields), and regex PII path scrubbing (`<REDACTED_PATH>`).

---

## Phase 0.3 Verification Checklist
- [x] `0.3.1` Freeze coordinate convention.
- [x] `0.3.2` Freeze world unit convention (metres).
- [x] `0.3.3` Define right/left-handed coordinate convention (`right_handed`).
- [x] `0.3.4` Define forward/up axes (`+Y` up, `-Z` forward, `+X` right).
- [x] `0.3.5` Define project manifest schema.
- [x] `0.3.6` Define AI agent protocol.
- [x] `0.3.7` Define world logic Markdown schema.
- [x] `0.3.8` Define generator plugin/registry interface.
- [x] `0.3.9` Define deterministic seed policy.
- [x] `0.3.10` Define resource budget model.
- [x] `0.3.11` Define error and diagnostic format.
