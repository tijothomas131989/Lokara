//! Phase 0.1 Frozen Product & Scope Specification in Pure Domain.
//!
//! Codifies the initial product statement, vertical-slice user workflow,
//! explicit non-goals, Android & cross-platform device classes, RAM tiers,
//! Play Store API baselines, export format caps, offline/online boundaries,
//! feature priority register, and risk/decision logs.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct WorkflowStepSpec {
    pub step: u8,
    pub title: String,
    pub summary: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DeviceClassSpec {
    pub id: String,
    pub name: String,
    pub width_class: String,
    pub input_mode: String,
    pub abis: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct RamTierSpec {
    pub tier_id: String,
    pub label: String,
    pub min_ram_mb: u64,
    pub recommended_quality: String,
    pub ai_guidance: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AndroidApiPolicySpec {
    pub min_sdk: u32,
    pub target_sdk: u32,
    pub compile_sdk: u32,
    pub distribution_formats: Vec<String>,
    pub privacy_baseline: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ExportLimitSpec {
    pub format_id: String,
    pub extension: String,
    pub max_resolution: String,
    pub max_duration_seconds: Option<u32>,
    pub hard_gate_rule: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct NetworkBoundarySpec {
    pub offline_core_guaranteed: bool,
    pub required_llm_models_for_core: u8,
    pub max_concurrent_resident_llms: u8,
    pub allowlisted_online_features: Vec<String>,
    pub requires_sha256_for_downloads: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct FeatureRegisterItem {
    pub id: String,
    pub phase: String,
    pub priority: String,
    pub title: String,
    pub status: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct RiskDecisionSummary {
    pub risk_count: usize,
    pub decision_count: usize,
    pub top_critical_risks: Vec<String>,
    pub core_adrs: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ProductScopeSpec {
    pub spec_version: String,
    pub product_statement: String,
    pub engineering_rule: String,
    pub workflow_steps: Vec<WorkflowStepSpec>,
    pub non_goals: Vec<String>,
    pub device_classes: Vec<DeviceClassSpec>,
    pub ram_tiers: Vec<RamTierSpec>,
    pub android_api_policy: AndroidApiPolicySpec,
    pub export_limits: Vec<ExportLimitSpec>,
    pub network_boundary: NetworkBoundarySpec,
    pub feature_register: Vec<FeatureRegisterItem>,
    pub risk_and_decisions: RiskDecisionSummary,
}

impl ProductScopeSpec {
    /// Returns the frozen Phase 0.1 Product & Scope specification.
    pub fn v1() -> Self {
        Self {
            spec_version: "0.1.0".into(),
            product_statement: "Make sophisticated 3D world creation and cinematic production accessible on ordinary mobile devices, including devices with limited memory, without requiring a permanent internet connection, a desktop workstation, or a large preinstalled asset library.".into(),
            engineering_rule: "Build the deterministic world engine first, then connect specialist local AI models to it.".into(),
            workflow_steps: vec![
                WorkflowStepSpec {
                    step: 1,
                    title: "Create Project".into(),
                    summary: "Create a persistent versioned project with deterministic seed and quality budget.".into(),
                },
                WorkflowStepSpec {
                    step: 2,
                    title: "Enter Story Brief".into(),
                    summary: "Author a short scene story such as the mountain valley waterfall expedition.".into(),
                },
                WorkflowStepSpec {
                    step: 3,
                    title: "Plan Production".into(),
                    summary: "Build a validated ProductionPlan JSON via offline templates or optional local LLM.".into(),
                },
                WorkflowStepSpec {
                    step: 4,
                    title: "Generate 3D World".into(),
                    summary: "Synthesize terrain chunks, river, waterfall, pine forest, rocks, and characters.".into(),
                },
                WorkflowStepSpec {
                    step: 5,
                    title: "Inspect & Edit".into(),
                    summary: "Orbit/free-fly in Google Filament viewport and edit object transforms safely.".into(),
                },
                WorkflowStepSpec {
                    step: 6,
                    title: "Validate World Logic".into(),
                    summary: "Review or add declarative WORLD_LOGIC_MASTER.md rules with conflict checking.".into(),
                },
                WorkflowStepSpec {
                    step: 7,
                    title: "Direct 3-Shot Timeline".into(),
                    summary: "Preview establishing, tracking, and reveal shots along camera splines.".into(),
                },
                WorkflowStepSpec {
                    step: 8,
                    title: "Export Validated Media".into(),
                    summary: "Export MP4 video, still image with sidecar, glTF 2.0, or watertight STL/3MF.".into(),
                },
            ],
            non_goals: vec![
                "No mandatory cloud account, login, or server-side 3D rendering.".into(),
                "No photorealistic digital humans, cloth, or volumetric fluid sims in v1.".into(),
                "No simultaneous multi-LLM residency on mobile RAM.".into(),
                "No arbitrary script execution or eval() in user rules or model packages.".into(),
                "No real-time multiplayer cloud collaboration in v1.".into(),
            ],
            device_classes: vec![
                DeviceClassSpec {
                    id: "android_phone".into(),
                    name: "Android Phone (Compact)".into(),
                    width_class: "< 600dp".into(),
                    input_mode: "Touch + Bottom Nav (<= 5 destinations)".into(),
                    abis: vec!["arm64-v8a".into()],
                },
                DeviceClassSpec {
                    id: "android_foldable".into(),
                    name: "Android Foldable / Large Phone".into(),
                    width_class: "600dp - 839dp".into(),
                    input_mode: "Navigation Rail + Hinge-Aware Multi-Pane".into(),
                    abis: vec!["arm64-v8a".into()],
                },
                DeviceClassSpec {
                    id: "android_tablet".into(),
                    name: "Android Tablet & ChromeOS".into(),
                    width_class: ">= 840dp".into(),
                    input_mode: "Persistent Rail / Drawer + Dual-Pane Editor".into(),
                    abis: vec!["arm64-v8a".into(), "x86_64".into()],
                },
                DeviceClassSpec {
                    id: "android_tv".into(),
                    name: "Android TV / Google TV".into(),
                    width_class: "10-foot Leanback".into(),
                    input_mode: "D-pad FocusTraversalGroup (48dp+ targets)".into(),
                    abis: vec!["arm64-v8a".into(), "x86_64".into()],
                },
                DeviceClassSpec {
                    id: "desktop_web".into(),
                    name: "Windows / macOS / Linux / Web".into(),
                    width_class: "Responsive >= 1024dp".into(),
                    input_mode: "Pointer + Keyboard Shortcuts".into(),
                    abis: vec!["x86_64".into(), "arm64".into(), "wasm".into()],
                },
            ],
            ram_tiers: vec![
                RamTierSpec {
                    tier_id: "min_4gb".into(),
                    label: "Minimum Entry (4 GB)".into(),
                    min_ram_mb: 4096,
                    recommended_quality: "Simplified".into(),
                    ai_guidance: "Offline templates default; optional <=1.5B Q4 loaded sequentially with strict unload before world gen.".into(),
                },
                RamTierSpec {
                    tier_id: "rec_6_8gb".into(),
                    label: "Recommended Mainstream (6-8 GB)".into(),
                    min_ram_mb: 6144,
                    recommended_quality: "Balanced".into(),
                    ai_guidance: "Sequential 1.5B-3B Q4_K_M specialists with automatic KV-cache budget check.".into(),
                },
                RamTierSpec {
                    tier_id: "pro_12gb".into(),
                    label: "High-Memory Pro (12 GB+)".into(),
                    min_ram_mb: 12288,
                    recommended_quality: "Advanced".into(),
                    ai_guidance: "Higher context window (4k-8k) and extended terrain chunk cache.".into(),
                },
            ],
            android_api_policy: AndroidApiPolicySpec {
                min_sdk: 26,
                target_sdk: 35,
                compile_sdk: 35,
                distribution_formats: vec![
                    "Play Store Signed AAB".into(),
                    "arm64-v8a APK".into(),
                    "x86_64 APK".into(),
                ],
                privacy_baseline: "Offline-first; zero ads or hidden telemetry; optional HTTPS limited to SHA-256 verified GGUF downloads.".into(),
            },
            export_limits: vec![
                ExportLimitSpec {
                    format_id: "mp4_h264".into(),
                    extension: "mp4".into(),
                    max_resolution: "1920x1080 (720p default)".into(),
                    max_duration_seconds: Some(120),
                    hard_gate_rule: "MediaCodec surface encoding on background executor with checkpoint recovery".into(),
                },
                ExportLimitSpec {
                    format_id: "still_image".into(),
                    extension: "png / ppm + json".into(),
                    max_resolution: "3840x2160 (4K)".into(),
                    max_duration_seconds: None,
                    hard_gate_rule: "Deterministic seed & camera pose metadata sidecar required".into(),
                },
                ExportLimitSpec {
                    format_id: "gltf_scene".into(),
                    extension: "gltf / glb".into(),
                    max_resolution: "Metric Right-Handed +Y Up".into(),
                    max_duration_seconds: None,
                    hard_gate_rule: "ADR-0001 coordinate transform normalization & finite vertex check".into(),
                },
                ExportLimitSpec {
                    format_id: "print_solid".into(),
                    extension: "stl / 3mf".into(),
                    max_resolution: "0.05 mm tolerance / >= 1.2 mm wall".into(),
                    max_duration_seconds: None,
                    hard_gate_rule: "EXPT-001: 0 open edges, manifold edges only, non-zero positive volume".into(),
                },
            ],
            network_boundary: NetworkBoundarySpec {
                offline_core_guaranteed: true,
                required_llm_models_for_core: 0,
                max_concurrent_resident_llms: 1,
                allowlisted_online_features: vec![
                    "User-initiated open-weight GGUF model download in Model Hub (HTTPS + SHA-256 verification)".into(),
                ],
                requires_sha256_for_downloads: true,
            },
            feature_register: vec![
                FeatureRegisterItem {
                    id: "F-01".into(),
                    phase: "0.1".into(),
                    priority: "P0".into(),
                    title: "Product Statement, Scope Matrix & Spec FFI".into(),
                    status: "CONNECTED".into(),
                },
                FeatureRegisterItem {
                    id: "F-02".into(),
                    phase: "0.2".into(),
                    priority: "P0".into(),
                    title: "Technical Prototypes (FFI Bench, 3D Surface, MediaCodec, Licences)".into(),
                    status: "IN_PROGRESS".into(),
                },
                FeatureRegisterItem {
                    id: "F-03".into(),
                    phase: "0.3".into(),
                    priority: "P0".into(),
                    title: "Frozen Contracts (Manifest, Agent Protocol, Logic Schema)".into(),
                    status: "PENDING".into(),
                },
                FeatureRegisterItem {
                    id: "F-06".into(),
                    phase: "2".into(),
                    priority: "P0".into(),
                    title: "Atomic Project Persistence & Recovery UI Wiring".into(),
                    status: "BACKEND_ONLY".into(),
                },
                FeatureRegisterItem {
                    id: "F-07".into(),
                    phase: "3".into(),
                    priority: "P0".into(),
                    title: "WORLD_LOGIC_MASTER.md Rust Parser & UI Commit Wiring".into(),
                    status: "BACKEND_ONLY".into(),
                },
                FeatureRegisterItem {
                    id: "F-09".into(),
                    phase: "6".into(),
                    priority: "P0".into(),
                    title: "Live Google Filament Native 3D Surface Rendering".into(),
                    status: "UI_STAGED".into(),
                },
                FeatureRegisterItem {
                    id: "F-10".into(),
                    phase: "9-11".into(),
                    priority: "P1".into(),
                    title: "Model Hub Downloader + Sequential Local LLM Director".into(),
                    status: "BACKEND_ONLY".into(),
                },
                FeatureRegisterItem {
                    id: "F-13".into(),
                    phase: "15".into(),
                    priority: "P1".into(),
                    title: "Frame-by-Frame Hardware MediaCodec MP4 Rendering".into(),
                    status: "UI_STAGED".into(),
                },
            ],
            risk_and_decisions: RiskDecisionSummary {
                risk_count: 10,
                decision_count: 6,
                top_critical_risks: vec![
                    "R-01: Mobile RAM OOM with simultaneous LLM + 3D viewport".into(),
                    "R-03: Mid-save project corruption on mobile process kill".into(),
                    "R-04: Arbitrary code execution via rules or downloaded assets".into(),
                    "R-05: Main-thread ANR / blocking startup diagnostics".into(),
                    "R-06: UI screens disconnected from Rust backend workflows".into(),
                ],
                core_adrs: vec![
                    "ADR-0001: Right-Handed +Y Up -Z Forward metres".into(),
                    "ADR-0002: Google Filament behind RendererPort".into(),
                    "ADR-0003: Android minSdk 26 / targetSdk 35 + Cross-Platform".into(),
                    "ADR-0004: Sequential Local LLM Specialists + 0-Model Offline Baseline".into(),
                    "ADR-0005: Coarse C-ABI FFI + Android MediaCodec".into(),
                ],
            },
        }
    }

    /// Validates all non-negotiable Phase 0.1 product invariants.
    pub fn validate(&self) -> Result<(), String> {
        if self.product_statement.trim().is_empty() {
            return Err("product_statement must not be empty".into());
        }
        if self.workflow_steps.len() < 8 {
            return Err("workflow_steps must document the complete vertical slice loop".into());
        }
        if self.non_goals.is_empty() {
            return Err("non_goals must explicitly bound v1 release scope".into());
        }
        if self.ram_tiers.is_empty() || self.device_classes.is_empty() {
            return Err("device_classes and ram_tiers must be populated".into());
        }
        if self.android_api_policy.min_sdk < 26 {
            return Err("min_sdk cannot drop below Android 8.0 (API 26)".into());
        }
        if self.android_api_policy.target_sdk < 35 {
            return Err("target_sdk must satisfy current Play target API (>= 35)".into());
        }
        if !self.network_boundary.offline_core_guaranteed
            || self.network_boundary.required_llm_models_for_core != 0
        {
            return Err("core studio must work offline with 0 required LLMs".into());
        }
        if self.network_boundary.max_concurrent_resident_llms != 1 {
            return Err("mobile memory policy restricts concurrent resident LLMs to 1".into());
        }
        if !self.network_boundary.requires_sha256_for_downloads {
            return Err("optional model downloads must enforce SHA-256 verification".into());
        }
        Ok(())
    }
}
