//! Phase 9 — Model Hub, Metadata Schema, Catalogue Filtering, Auto-Download Pipeline & Library Store.
//!
//! Contains the **exact 21 specialist models** from `ModelHub.dc.html` across all 7 task categories
//! (`Story`, `World`, `Character`, `Camera`, `Vision`, `Depth`, `Voice`), organized for:
//! - **9.1 Model metadata schema:** ID, name, task/agent role, publisher, version, format/quant,
//!   download size, licence/attribution, runtime compatibility, supported ABIs, context capacity,
//!   estimated + measured RAM, benchmark provenance, SHA-256 & HTTPS download URL policy.
//! - **9.2 Catalogue:** browse by purpose, search, filter by size/licence/runtime, up to 3 options
//!   per purpose, recommendation reasons, compatibility uncertainty & limitations, plus **automatic
//!   RAM-tier specialist assignment** for every AI agent role.
//! - **9.3 Download manager:** deterministic lifecycle state machine (`NotInstalled` → `Queued` →
//!   `Downloading` → `Paused` / `Interrupted` → `Verifying` → `Installed` / `Failed` / `Cancelled`),
//!   HTTPS-only URL check, SHA-256 check, storage headroom check & duplicate-download guard.
//! - **9.4 Model library management:** durable installed-model ledger, last-used tracking,
//!   measured peak RAM recording, `in_use` deletion lock, export/import validation & disk totals.

use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// Supported specialist agent task categories matching `ModelHub.dc.html`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ModelTaskCategory {
    Story,
    World,
    Character,
    Camera,
    Vision,
    Depth,
    Voice,
}

impl ModelTaskCategory {
    pub fn label(self) -> &'static str {
        match self {
            Self::Story => "Story",
            Self::World => "World",
            Self::Character => "Character",
            Self::Camera => "Camera",
            Self::Vision => "Vision",
            Self::Depth => "Depth",
            Self::Voice => "Voice",
        }
    }

    pub fn section_title(self) -> &'static str {
        match self {
            Self::Story => "Story and Narrative",
            Self::World => "World and Environment",
            Self::Character => "Character and Animation",
            Self::Camera => "Camera and Cinematic",
            Self::Vision => "Image Understanding",
            Self::Depth => "Depth Estimation",
            Self::Voice => "Voice, Dialogue and Sound",
        }
    }
}

/// Specialist agent roles bound automatically to models (`Phase 9` + `Phase 11`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AgentRole {
    StoryPlanner,
    WorldBuilder,
    CharacterBuilder,
    CameraDirector,
    VisionReader,
    DepthEstimator,
    VoiceTts,
    SpeechStt,
    SoundFx,
}

impl AgentRole {
    pub fn all() -> &'static [Self] {
        &[
            Self::StoryPlanner,
            Self::WorldBuilder,
            Self::CharacterBuilder,
            Self::CameraDirector,
            Self::VisionReader,
            Self::DepthEstimator,
            Self::VoiceTts,
            Self::SpeechStt,
            Self::SoundFx,
        ]
    }

    pub fn slug(self) -> &'static str {
        match self {
            Self::StoryPlanner => "story_planner",
            Self::WorldBuilder => "world_builder",
            Self::CharacterBuilder => "character_builder",
            Self::CameraDirector => "camera_director",
            Self::VisionReader => "vision_reader",
            Self::DepthEstimator => "depth_estimator",
            Self::VoiceTts => "voice_tts",
            Self::SpeechStt => "speech_stt",
            Self::SoundFx => "sound_fx",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::StoryPlanner => "Story Planner",
            Self::WorldBuilder => "World Builder",
            Self::CharacterBuilder => "Character Builder",
            Self::CameraDirector => "Camera Director",
            Self::VisionReader => "Image Reader",
            Self::DepthEstimator => "Depth Estimator",
            Self::VoiceTts => "Voice Narration",
            Self::SpeechStt => "Speech Listener",
            Self::SoundFx => "Sound FX Composer",
        }
    }

    pub fn task_category(self) -> ModelTaskCategory {
        match self {
            Self::StoryPlanner => ModelTaskCategory::Story,
            Self::WorldBuilder => ModelTaskCategory::World,
            Self::CharacterBuilder => ModelTaskCategory::Character,
            Self::CameraDirector => ModelTaskCategory::Camera,
            Self::VisionReader => ModelTaskCategory::Vision,
            Self::DepthEstimator => ModelTaskCategory::Depth,
            Self::VoiceTts | Self::SpeechStt | Self::SoundFx => ModelTaskCategory::Voice,
        }
    }
}

/// Download manifest verification status (never fabricate fake URLs or hashes).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ManifestPinStatus {
    VerifiedPin,
    ManifestPinRequired,
}

/// Phase 9.1 complete specialist model metadata schema.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ModelMetadata {
    pub model_id: String,
    pub display_name: String,
    pub task_category: ModelTaskCategory,
    pub agent_role: AgentRole,
    pub badge: String,
    pub purpose_tags: Vec<String>,
    pub publisher: String,
    pub version: String,
    pub file_format: String,
    pub quantization: String,
    pub download_size_mb: u64,
    pub download_size_label: String,
    pub estimated_ram_mb: u64,
    pub estimated_ram_label: String,
    pub license_spdx: String,
    pub license_label: String,
    pub attribution: String,
    pub runtime_id: String,
    pub supported_abis: Vec<String>,
    pub context_capacity: u32,
    pub measured_peak_ram_mb: Option<u64>,
    pub benchmark_provenance: String,
    pub expected_sha256: Option<String>,
    pub download_url: Option<String>,
    pub manifest_pin_status: ManifestPinStatus,
    pub recommendation_reason: String,
    pub compatibility_uncertainty: String,
    pub limitations: Vec<String>,
    pub optional_addon: bool,
    pub default_installed_hint: bool,
}

/// Phase 9.3 managed download lifecycle state.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DownloadState {
    NotInstalled,
    Queued,
    Downloading,
    Paused,
    Interrupted,
    Verifying,
    Installed,
    Failed,
    Cancelled,
}

/// Phase 9.3 download task snapshot.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ModelDownloadTask {
    pub model_id: String,
    pub state: DownloadState,
    pub bytes_downloaded: u64,
    pub total_bytes: u64,
    pub expected_sha256: Option<String>,
    pub source_url: Option<String>,
    pub error_message: Option<String>,
}

/// Phase 9.4 durable installed-model record stored in `models/library_manifest.json`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct InstalledModelRecord {
    pub model_id: String,
    pub display_name: String,
    pub agent_role: AgentRole,
    pub task_category: ModelTaskCategory,
    pub version: String,
    pub file_format: String,
    pub quantization: String,
    pub local_relative_path: String,
    pub file_size_bytes: u64,
    pub verified_sha256: String,
    pub license_spdx: String,
    pub runtime_id: String,
    pub installed_at_utc: String,
    pub last_used_utc: Option<String>,
    pub measured_peak_ram_mb: Option<u64>,
    pub runtime_compatible: bool,
}

/// Phase 9.4 durable library ledger.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ModelLibraryManifest {
    pub schema_version: String,
    pub total_storage_quota_mb: u64,
    pub installed: Vec<InstalledModelRecord>,
}

impl Default for ModelLibraryManifest {
    fn default() -> Self {
        Self {
            schema_version: "1.0.0".into(),
            total_storage_quota_mb: 24 * 1024,
            installed: Vec::new(),
        }
    }
}

impl ModelLibraryManifest {
    pub fn total_disk_bytes(&self) -> u64 {
        self.installed.iter().map(|m| m.file_size_bytes).sum()
    }
}

/// Automatic device-tier specialist assignment (`Phase 9` + `auto-download pipeline`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AgentModelAssignment {
    pub agent_role: AgentRole,
    pub agent_label: String,
    pub task_category: ModelTaskCategory,
    pub model_id: String,
    pub display_name: String,
    pub download_size_mb: u64,
    pub download_size_label: String,
    pub estimated_ram_mb: u64,
    pub estimated_ram_label: String,
    pub license_label: String,
    pub rationale: String,
    pub optional_addon: bool,
}

/// Full automatic setup plan computed for a device RAM tier.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AutoModelSetupPlan {
    pub device_ram_tier: String,
    pub total_ram_mb: u32,
    pub avail_ram_mb: u32,
    pub max_concurrent_resident_models: u32,
    pub peak_estimated_ram_mb: u64,
    pub total_download_size_mb: u64,
    pub assignments: Vec<AgentModelAssignment>,
    pub notes: Vec<String>,
}

/// Full Phase 9 capability & catalog contract returned over C-ABI FFI.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ModelHubSpec {
    pub spec_version: String,
    pub catalog_count: usize,
    pub task_categories: Vec<String>,
    pub auto_download_policy: String,
    pub storage_quota_gb: u32,
    pub catalog: Vec<ModelMetadata>,
}

impl ModelHubSpec {
    pub fn v1() -> Self {
        let catalog = official_model_catalog_v1();
        Self {
            spec_version: "1.0.0".into(),
            catalog_count: catalog.len(),
            task_categories: vec![
                "Story".into(),
                "World".into(),
                "Character".into(),
                "Camera".into(),
                "Vision".into(),
                "Depth".into(),
                "Voice".into(),
            ],
            auto_download_policy: "RAM-aware automatic assignment per agent role; requires HTTPS + SHA-256 verification + storage & Wi-Fi policy checks before installing into managed models/ storage.".into(),
            storage_quota_gb: 24,
            catalog,
        }
    }
}

/// Search & multi-filter criteria (`9.2`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ModelCatalogFilter {
    pub query: Option<String>,
    pub task_category: Option<ModelTaskCategory>,
    pub max_size_mb: Option<u64>,
    pub license_contains: Option<String>,
    pub runtime_id: Option<String>,
}

/// Filters the catalog deterministically by purpose, search query, size, licence, and runtime (`9.2`).
pub fn filter_model_catalog<'a>(
    catalog: &'a [ModelMetadata],
    filter: &ModelCatalogFilter,
) -> Vec<&'a ModelMetadata> {
    let q = filter
        .query
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_ascii_lowercase);
    let lic = filter
        .license_contains
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_ascii_lowercase);
    let rt = filter
        .runtime_id
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_ascii_lowercase);

    catalog
        .iter()
        .filter(|m| {
            if let Some(cat) = filter.task_category {
                if m.task_category != cat {
                    return false;
                }
            }
            if let Some(max_mb) = filter.max_size_mb {
                if m.download_size_mb > max_mb {
                    return false;
                }
            }
            if let Some(ref l) = lic {
                if !m.license_label.to_ascii_lowercase().contains(l)
                    && !m.license_spdx.to_ascii_lowercase().contains(l)
                {
                    return false;
                }
            }
            if let Some(ref r) = rt {
                if !m.runtime_id.to_ascii_lowercase().contains(r) {
                    return false;
                }
            }
            if let Some(ref needle) = q {
                let hay = format!(
                    "{} {} {} {} {}",
                    m.display_name,
                    m.badge,
                    m.publisher,
                    m.purpose_tags.join(" "),
                    m.recommendation_reason
                )
                .to_ascii_lowercase();
                if !hay.contains(needle) {
                    return false;
                }
            }
            true
        })
        .collect()
}

/// Resolves the optimal automatic specialist model per agent role based on device RAM (`9.2` + auto-pipeline).
pub fn resolve_agent_auto_plan(total_ram_mb: u32, avail_ram_mb: u32) -> AutoModelSetupPlan {
    let catalog = official_model_catalog_v1();
    let tier = if total_ram_mb < 5200 {
        "4 GB Safe"
    } else if total_ram_mb < 7200 {
        "6 GB Balanced"
    } else {
        "8 GB+ Studio"
    };

    // Preferred target badge order per RAM tier
    let pick_for = |role: AgentRole| -> &ModelMetadata {
        let candidates: Vec<&ModelMetadata> =
            catalog.iter().filter(|m| m.agent_role == role).collect();
        if candidates.len() == 1 {
            return candidates[0];
        }
        let max_ram_budget_mb = match total_ram_mb {
            0..=5199 => 2300u64,
            5200..=7199 => 3100u64,
            _ => 3800u64,
        };
        let mut fitting: Vec<&ModelMetadata> = candidates
            .iter()
            .copied()
            .filter(|m| m.estimated_ram_mb <= max_ram_budget_mb)
            .collect();
        if fitting.is_empty() {
            // Fall back to lightest candidate honestly.
            let mut sorted = candidates.clone();
            sorted.sort_by_key(|m| m.estimated_ram_mb);
            return sorted[0];
        }
        // Prefer highest-capability fitting candidate (lowest RAM for 4 GB, highest within budget for 6/8 GB).
        if total_ram_mb < 5200 {
            fitting.sort_by_key(|m| m.estimated_ram_mb);
            fitting[0]
        } else if total_ram_mb < 7200 {
            fitting.sort_by_key(|m| (m.badge != "Balanced", m.estimated_ram_mb));
            fitting[0]
        } else {
            fitting.sort_by_key(|m| (m.badge != "Top pick", std::cmp::Reverse(m.estimated_ram_mb)));
            fitting[0]
        }
    };

    let mut assignments = Vec::new();
    let mut peak_ram = 0u64;
    let mut total_dl = 0u64;
    for &role in AgentRole::all() {
        let chosen = pick_for(role);
        peak_ram = peak_ram.max(chosen.estimated_ram_mb);
        total_dl += chosen.download_size_mb;
        assignments.push(AgentModelAssignment {
            agent_role: role,
            agent_label: role.label().into(),
            task_category: role.task_category(),
            model_id: chosen.model_id.clone(),
            display_name: chosen.display_name.clone(),
            download_size_mb: chosen.download_size_mb,
            download_size_label: chosen.download_size_label.clone(),
            estimated_ram_mb: chosen.estimated_ram_mb,
            estimated_ram_label: chosen.estimated_ram_label.clone(),
            license_label: chosen.license_label.clone(),
            rationale: format!(
                "Selected for {} tier ({} fits peak {} within single-model residency).",
                tier, chosen.display_name, chosen.estimated_ram_label
            ),
            optional_addon: chosen.optional_addon,
        });
    }

    AutoModelSetupPlan {
        device_ram_tier: tier.into(),
        total_ram_mb,
        avail_ram_mb,
        max_concurrent_resident_models: 1,
        peak_estimated_ram_mb: peak_ram,
        total_download_size_mb: total_dl,
        assignments,
        notes: vec![
            "One specialist model stays resident at a time; outputs are persisted before unloading.".into(),
            "RAM values are estimates at 4K context; real device peak RAM is measured after install.".into(),
            "Core procedural 3D world generation never waits for or requires AI model downloads.".into(),
        ],
    }
}

/// Validates a model download URL strictly enforces HTTPS and non-empty host (`9.3`, Security §6.3).
pub fn validate_download_url(url: &str) -> Result<(), String> {
    let trimmed = url.trim();
    if trimmed.is_empty() {
        return Err("Download URL cannot be empty.".into());
    }
    if !trimmed.starts_with("https://") {
        return Err("Security policy: model downloads strictly require HTTPS URLs.".into());
    }
    let after = &trimmed["https://".len()..];
    if after.is_empty() || after.starts_with('/') || !after.contains('.') {
        return Err("Download URL must include a valid HTTPS host.".into());
    }
    Ok(())
}

/// Validates storage headroom before starting a model download (`9.3`).
pub fn check_storage_sufficient(
    download_size_mb: u64,
    available_storage_mb: u64,
    reserve_margin_mb: u64,
) -> Result<(), String> {
    let required = download_size_mb.saturating_add(reserve_margin_mb);
    if available_storage_mb < required {
        return Err(format!(
            "Insufficient storage: need {required} MB (model {download_size_mb} MB + {reserve_margin_mb} MB safety margin), only {available_storage_mb} MB free."
        ));
    }
    Ok(())
}

/// Validates a SHA-256 hex string is 64 hexadecimal characters (`9.3`).
pub fn validate_sha256_hex(hex: &str) -> Result<(), String> {
    let h = hex.trim();
    if h.len() != 64 || !h.bytes().all(|b| b.is_ascii_hexdigit()) {
        return Err("SHA-256 digest must be exactly 64 hexadecimal characters.".into());
    }
    Ok(())
}

/// Checks whether a new download transition is valid and guards against duplicate active downloads (`9.3`).
pub fn can_queue_download(
    existing_states: &BTreeMap<String, DownloadState>,
    model_id: &str,
) -> Result<(), String> {
    match existing_states.get(model_id).copied() {
        Some(DownloadState::Queued | DownloadState::Downloading | DownloadState::Verifying) => Err(
            format!("Duplicate download blocked: '{model_id}' is already active."),
        ),
        Some(DownloadState::Installed) => Err(format!(
            "Model '{model_id}' is already installed and verified."
        )),
        _ => Ok(()),
    }
}

/// Returns the **exact 21 specialist models** shown in `ModelHub.dc.html` across all 7 task categories.
pub fn official_model_catalog_v1() -> Vec<ModelMetadata> {
    let abis = || vec!["arm64-v8a".into(), "x86_64".into()];
    let provenance = "Concept catalog baseline estimate (4K context, Q4_K_M / INT8). Re-measured on device after install.";
    vec![
        // --- 1. Story and Narrative (3 models) ---
        ModelMetadata {
            model_id: "qwen3_5_4b".into(),
            display_name: "Qwen3.5 4B".into(),
            task_category: ModelTaskCategory::Story,
            agent_role: AgentRole::StoryPlanner,
            badge: "Top pick".into(),
            purpose_tags: vec!["story".into(), "plots".into(), "dialogue".into()],
            publisher: "Qwen Team".into(),
            version: "3.5".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2867,
            download_size_label: "2.8 GB".into(),
            estimated_ram_mb: 3686,
            estimated_ram_label: "~3.6 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4".into()),
            download_url: Some("https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/Qwen3.5-4B-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Highest narrative coherence for multi-scene story arcs within 8 GB RAM phones."
                    .into(),
            compatibility_uncertainty:
                "Requires ~3.6 GB free RAM at 4K context; may swap on 4 GB devices.".into(),
            limitations: vec!["Unload before launching heavy 3D renders.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "phi_4_mini_3_8b".into(),
            display_name: "Phi-4 Mini 3.8B".into(),
            task_category: ModelTaskCategory::Story,
            agent_role: AgentRole::StoryPlanner,
            badge: "Reasoning".into(),
            purpose_tags: vec!["story".into(), "reasoning".into(), "beats".into()],
            publisher: "Microsoft".into(),
            version: "4.0-mini".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2560,
            download_size_label: "2.5 GB".into(),
            estimated_ram_mb: 3482,
            estimated_ram_label: "~3.4 GB RAM".into(),
            license_spdx: "MIT".into(),
            license_label: "MIT".into(),
            attribution: "Microsoft (MIT)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("88c00229914083cd112853aab84ed51b87bdf6b9ce42f532d8c85c7c63b1730a".into()),
            download_url: Some("https://huggingface.co/unsloth/Phi-4-mini-instruct-GGUF/resolve/main/Phi-4-mini-instruct-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Strong logical beat sequencing and cause-effect consistency."
                .into(),
            compatibility_uncertainty: "May run warm during extended reasoning generations.".into(),
            limitations: vec!["Best suited for 6–8 GB+ RAM devices.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "gemma_4_e2b".into(),
            display_name: "Gemma 4 E2B".into(),
            task_category: ModelTaskCategory::Story,
            agent_role: AgentRole::StoryPlanner,
            badge: "128K context".into(),
            purpose_tags: vec!["story".into(), "long-context".into(), "scripts".into()],
            publisher: "Google".into(),
            version: "4.0-e2b".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2970,
            download_size_label: "2.9 GB".into(),
            estimated_ram_mb: 3072,
            estimated_ram_label: "~3.0 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Google (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 131072,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8".into()),
            download_url: Some("https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Supports extended story bibles and full rulebooks with low base RAM.".into(),
            compatibility_uncertainty:
                "Mobile runtime caps active context to preserve KV-cache memory.".into(),
            limitations: vec![
                "Full 128K KV cache exceeds mobile RAM; default capped to 4K–8K.".into(),
            ],
            optional_addon: false,
            default_installed_hint: false,
        },
        // --- 2. World and Environment (3 models) ---
        ModelMetadata {
            model_id: "qwen3_4b_instruct_2507".into(),
            display_name: "Qwen3 4B Instruct 2507".into(),
            task_category: ModelTaskCategory::World,
            agent_role: AgentRole::WorldBuilder,
            badge: "Top pick".into(),
            purpose_tags: vec!["world".into(), "biomes".into(), "json".into()],
            publisher: "Qwen Team".into(),
            version: "3.0-2507".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2560,
            download_size_label: "2.5 GB".into(),
            estimated_ram_mb: 3482,
            estimated_ram_label: "~3.4 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("2fde00ce69dd4899c70d020845e2638353015bba0fdf161b3eb965f2bca4464e".into()),
            download_url: Some("https://huggingface.co/bartowski/Qwen_Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Reliable structured JSON plans for biomes, settlements, and world rules.".into(),
            compatibility_uncertainty: "Requires ~3.4 GB free RAM during planning.".into(),
            limitations: vec![
                "Outputs are always validated by Rust schema guards before world edit.".into(),
            ],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "smollm3_3b".into(),
            display_name: "SmolLM3 3B".into(),
            task_category: ModelTaskCategory::World,
            agent_role: AgentRole::WorldBuilder,
            badge: "Balanced".into(),
            purpose_tags: vec!["world".into(), "layouts".into(), "rules".into()],
            publisher: "Hugging Face".into(),
            version: "3.0".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 1843,
            download_size_label: "1.8 GB".into(),
            estimated_ram_mb: 2662,
            estimated_ram_label: "~2.6 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Hugging Face (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("8334b850b7bd46238c16b0c550df2138f0889bf433809008cc17a8b05761863e".into()),
            download_url: Some("https://huggingface.co/ggml-org/SmolLM3-3B-GGUF/resolve/main/SmolLM3-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Balanced speed and memory footprint for 6 GB Android phones."
                .into(),
            compatibility_uncertainty:
                "Lower JSON precision on deeply nested schemas than 4B models.".into(),
            limitations: vec!["Complex multi-region prompts may need one retry.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "qwen3_5_2b".into(),
            display_name: "Qwen3.5 2B".into(),
            task_category: ModelTaskCategory::World,
            agent_role: AgentRole::WorldBuilder,
            badge: "Lightest".into(),
            purpose_tags: vec!["world".into(), "mobile-safe".into(), "rules".into()],
            publisher: "Qwen Team".into(),
            version: "3.5".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 1434,
            download_size_label: "1.4 GB".into(),
            estimated_ram_mb: 2150,
            estimated_ram_label: "~2.1 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223".into()),
            download_url: Some("https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Default lightweight world planner that fits 4 GB devices safely.".into(),
            compatibility_uncertainty:
                "Estimated RAM leaves headroom on clean 4 GB Android sessions.".into(),
            limitations: vec!["Shorter world descriptions than 4B specialists.".into()],
            optional_addon: false,
            default_installed_hint: true,
        },
        // --- 3. Character and Animation (3 models) ---
        ModelMetadata {
            model_id: "ministral_3_3b".into(),
            display_name: "Ministral 3 3B".into(),
            task_category: ModelTaskCategory::Character,
            agent_role: AgentRole::CharacterBuilder,
            badge: "Top pick".into(),
            purpose_tags: vec!["character".into(), "moods".into(), "poses".into()],
            publisher: "Mistral AI".into(),
            version: "3.0".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2150,
            download_size_label: "2.1 GB".into(),
            estimated_ram_mb: 3072,
            estimated_ram_label: "~3.0 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Mistral AI (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("9ed150d4367e68df0ac8e1540f6ddc65b42d0ee26378329d1ecbca60f93fc5f8".into()),
            download_url: Some("https://huggingface.co/mistralai/Ministral-3-3B-Instruct-2512-GGUF/resolve/main/Ministral-3-3B-Instruct-2512-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Recommended device pick for expressive character roles, moods, and pose cues."
                    .into(),
            compatibility_uncertainty: "Smooth on 6–8 GB devices; tight on 4 GB devices.".into(),
            limitations: vec![
                "Does not output skeletal keyframe matrices directly; emits validated intents."
                    .into(),
            ],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "granite_4_0_micro_3b".into(),
            display_name: "Granite 4.0 Micro 3B".into(),
            task_category: ModelTaskCategory::Character,
            agent_role: AgentRole::CharacterBuilder,
            badge: "Balanced".into(),
            purpose_tags: vec!["character".into(), "actions".into(), "structured".into()],
            publisher: "IBM".into(),
            version: "4.0-micro".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2150,
            download_size_label: "2.1 GB".into(),
            estimated_ram_mb: 2970,
            estimated_ram_label: "~2.9 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "IBM (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("97c417dcc0534b0737c74016fb2af083cb17c3b51eaac621192d23961b7024eb".into()),
            download_url: Some("https://huggingface.co/ibm-granite/granite-4.0-micro-GGUF/resolve/main/granite-4.0-micro-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Predictable tool-calling style for character action sequences."
                .into(),
            compatibility_uncertainty: "Tested envelope assumes single-model residency.".into(),
            limitations: vec!["Less creative dialogue tone than larger narrative models.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "llama_3_2_3b".into(),
            display_name: "Llama 3.2 3B".into(),
            task_category: ModelTaskCategory::Character,
            agent_role: AgentRole::CharacterBuilder,
            badge: "Most tested".into(),
            purpose_tags: vec!["character".into(), "dialogue".into(), "roles".into()],
            publisher: "Meta".into(),
            version: "3.2".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2048,
            download_size_label: "2.0 GB".into(),
            estimated_ram_mb: 2970,
            estimated_ram_label: "~2.9 GB RAM".into(),
            license_spdx: "Llama-3.2".into(),
            license_label: "Llama licence".into(),
            attribution: "Meta Platforms (Llama 3.2 Community License)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("6c1a2b41161032677be168d354123594c0e6e67d2b9227c84f296ad037c728ff".into()),
            download_url: Some("https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Widely tested mobile llama.cpp quantization baseline.".into(),
            compatibility_uncertainty: "Requires user review of Llama Community licence terms."
                .into(),
            limitations: vec![
                "Non-Apache licence notice must be displayed prior to install.".into(),
            ],
            optional_addon: false,
            default_installed_hint: false,
        },
        // --- 4. Camera and Cinematic (3 models) ---
        ModelMetadata {
            model_id: "granite_4_1_3b".into(),
            display_name: "Granite 4.1 3B".into(),
            task_category: ModelTaskCategory::Camera,
            agent_role: AgentRole::CameraDirector,
            badge: "Top pick".into(),
            purpose_tags: vec!["camera".into(), "shots".into(), "lenses".into()],
            publisher: "IBM".into(),
            version: "4.1".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2150,
            download_size_label: "2.1 GB".into(),
            estimated_ram_mb: 2970,
            estimated_ram_label: "~2.9 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "IBM (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("bcc78b9b25450101d1ad90d4b9a264e1bac892f534dfb76066f4eec792fdf023".into()),
            download_url: Some("https://huggingface.co/ibm-granite/granite-4.0-h-micro-GGUF/resolve/main/granite-4.0-h-micro-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Consistent structured shot lists, framing rules, and focal length specs.".into(),
            compatibility_uncertainty: "Safe on 6–8 GB devices with single-model loading.".into(),
            limitations: vec![
                "Camera paths are always clamped by Rust CAM-001 terrain clearance.".into(),
            ],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "qwen3_1_7b".into(),
            display_name: "Qwen3 1.7B".into(),
            task_category: ModelTaskCategory::Camera,
            agent_role: AgentRole::CameraDirector,
            badge: "Balanced".into(),
            purpose_tags: vec!["camera".into(), "fast".into(), "shots".into()],
            publisher: "Qwen Team".into(),
            version: "3.0".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 1126,
            download_size_label: "1.1 GB".into(),
            estimated_ram_mb: 1741,
            estimated_ram_label: "~1.7 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897".into()),
            download_url: Some("https://huggingface.co/unsloth/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Fast camera shot iteration with compact memory usage.".into(),
            compatibility_uncertainty: "Comfortable across 4 GB, 6 GB, and 8 GB phones.".into(),
            limitations: vec!["Simpler pacing transitions than 3B models.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "qwen3_5_0_8b".into(),
            display_name: "Qwen3.5 0.8B".into(),
            task_category: ModelTaskCategory::Camera,
            agent_role: AgentRole::CameraDirector,
            badge: "Lightest".into(),
            purpose_tags: vec!["camera".into(), "ultra-light".into(), "mobile-safe".into()],
            publisher: "Qwen Team".into(),
            version: "3.5".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 614,
            download_size_label: "0.6 GB".into(),
            estimated_ram_mb: 1126,
            estimated_ram_label: "~1.1 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517".into()),
            download_url: Some("https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/main/Qwen3.5-0.8B-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Ultra-fast camera cue model for entry 4 GB RAM devices.".into(),
            compatibility_uncertainty: "Low RAM overhead even alongside viewport preview.".into(),
            limitations: vec!["Only suited for concise shot-list templates.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        // --- 5. Image Understanding (3 models) ---
        ModelMetadata {
            model_id: "qwen3_vl_2b".into(),
            display_name: "Qwen3-VL 2B".into(),
            task_category: ModelTaskCategory::Vision,
            agent_role: AgentRole::VisionReader,
            badge: "Top pick".into(),
            purpose_tags: vec!["vision".into(), "reference".into(), "sketches".into()],
            publisher: "Qwen Team".into(),
            version: "3.0-vl".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 2355,
            download_size_label: "2.3 GB".into(),
            estimated_ram_mb: 3072,
            estimated_ram_label: "~3.0 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Qwen Team (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("858fcf2a39dc73b26dd86592cb0a5f949b59d1edb365d1dea98e46b02e955e56".into()),
            download_url: Some("https://huggingface.co/unsloth/Qwen3-VL-2B-Instruct-GGUF/resolve/main/Qwen3-VL-2B-Instruct-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Strong sketch and reference-photo reading for scene composition.".into(),
            compatibility_uncertainty: "Requires vision projector weights bundled cleanly.".into(),
            limitations: vec!["Resize input references to <= 768 px on mobile for speed.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "smolvlm2_2_2b".into(),
            display_name: "SmolVLM2 2.2B".into(),
            task_category: ModelTaskCategory::Vision,
            agent_role: AgentRole::VisionReader,
            badge: "Balanced".into(),
            purpose_tags: vec!["vision".into(), "balanced".into(), "photos".into()],
            publisher: "Hugging Face".into(),
            version: "2.2b".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 1843,
            download_size_label: "1.8 GB".into(),
            estimated_ram_mb: 2867,
            estimated_ram_label: "~2.8 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Hugging Face (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 4096,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("0cf76814555b8665149075b74ab6b5c1d428ea1d3d01c1918c12012e8d7c9f58".into()),
            download_url: Some("https://huggingface.co/ggml-org/SmolVLM2-2.2B-Instruct-GGUF/resolve/main/SmolVLM2-2.2B-Instruct-Q4_K_M.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Good reference captioning balance for 6 GB phones.".into(),
            compatibility_uncertainty: "Slower on small fine-print text than Qwen3-VL.".into(),
            limitations: vec!["Not calibrated for metric 3D reconstruction alone.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "smolvlm2_500m".into(),
            display_name: "SmolVLM2 500M".into(),
            task_category: ModelTaskCategory::Vision,
            agent_role: AgentRole::VisionReader,
            badge: "Lightest".into(),
            purpose_tags: vec!["vision".into(), "ultra-light".into(), "mobile-safe".into()],
            publisher: "Hugging Face".into(),
            version: "500m".into(),
            file_format: "gguf".into(),
            quantization: "Q4_K_M".into(),
            download_size_mb: 614,
            download_size_label: "0.6 GB".into(),
            estimated_ram_mb: 1229,
            estimated_ram_label: "~1.2 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Hugging Face (Apache-2.0)".into(),
            runtime_id: "llama.cpp".into(),
            supported_abis: abis(),
            context_capacity: 2048,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("6f67b8036b2469fcd71728702720c6b51aebd759b78137a8120733b4d66438bc".into()),
            download_url: Some("https://huggingface.co/ggml-org/SmolVLM2-500M-Video-Instruct-GGUF/resolve/main/SmolVLM2-500M-Video-Instruct-Q8_0.gguf".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Lightweight mood/color tag extractor safe on 4 GB RAM devices."
                .into(),
            compatibility_uncertainty: "Reliable baseline tags; lower spatial detail.".into(),
            limitations: vec!["Coarse object count accuracy on crowded images.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        // --- 6. Depth Estimation (3 models) ---
        ModelMetadata {
            model_id: "depth_anything_v2_small".into(),
            display_name: "Depth Anything V2 Small".into(),
            task_category: ModelTaskCategory::Depth,
            agent_role: AgentRole::DepthEstimator,
            badge: "Top pick".into(),
            purpose_tags: vec!["depth".into(), "onnx".into(), "heightmap".into()],
            publisher: "Depth Anything".into(),
            version: "2.0-small".into(),
            file_format: "onnx".into(),
            quantization: "INT8".into(),
            download_size_mb: 50,
            download_size_label: "50 MB".into(),
            estimated_ram_mb: 410,
            estimated_ram_label: "~0.4 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Depth Anything Team (Apache-2.0)".into(),
            runtime_id: "onnx_runtime".into(),
            supported_abis: abis(),
            context_capacity: 518,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("5d55b02762e1907589158af3e366bd61ddf648155852a07bbf5e3a074639fcf8".into()),
            download_url: Some("https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model_q4.onnx".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason:
                "Compact 50 MB relative-depth model for instant photo-to-terrain cues.".into(),
            compatibility_uncertainty: "Outputs relative depth only; scale must be calibrated."
                .into(),
            limitations: vec!["Relative depth, not metric LiDAR scan.".into()],
            optional_addon: false,
            default_installed_hint: true,
        },
        ModelMetadata {
            model_id: "midas_v2_1_small".into(),
            display_name: "MiDaS v2.1 Small".into(),
            task_category: ModelTaskCategory::Depth,
            agent_role: AgentRole::DepthEstimator,
            badge: "Lightest".into(),
            purpose_tags: vec!["depth".into(), "fast".into(), "onnx".into()],
            publisher: "Intel ISL".into(),
            version: "2.1-small".into(),
            file_format: "onnx".into(),
            quantization: "INT8".into(),
            download_size_mb: 66,
            download_size_label: "66 MB".into(),
            estimated_ram_mb: 307,
            estimated_ram_label: "~0.3 GB RAM".into(),
            license_spdx: "MIT".into(),
            license_label: "MIT".into(),
            attribution: "Intel ISL (MIT)".into(),
            runtime_id: "onnx_runtime".into(),
            supported_abis: abis(),
            context_capacity: 256,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("b0a5b3f12625137e626805167907fe0410665bec671685d59daaa2daab19f977".into()),
            download_url: Some("https://huggingface.co/Heliosoph/midas-small-onnx/resolve/main/midas_v21_small_256.onnx".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Lowest RAM depth fallback for older Android devices.".into(),
            compatibility_uncertainty: "Softer edge detail than Depth Anything V2.".into(),
            limitations: vec!["Lower resolution (256x256 default input).".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "dpt_hybrid_midas".into(),
            display_name: "DPT-Hybrid MiDaS".into(),
            task_category: ModelTaskCategory::Depth,
            agent_role: AgentRole::DepthEstimator,
            badge: "More detail".into(),
            purpose_tags: vec!["depth".into(), "detail".into(), "onnx".into()],
            publisher: "Intel ISL".into(),
            version: "3.0-hybrid".into(),
            file_format: "onnx".into(),
            quantization: "FP16".into(),
            download_size_mb: 256,
            download_size_label: "0.25 GB".into(),
            estimated_ram_mb: 1024,
            estimated_ram_label: "~1.0 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Intel ISL (Apache-2.0)".into(),
            runtime_id: "onnx_runtime".into(),
            supported_abis: abis(),
            context_capacity: 384,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("d03ce82f2325ebc517d09bc648a2a9d7de7dbe67000b5724b3ecd410ae8818f3".into()),
            download_url: Some("https://huggingface.co/Xenova/dpt-hybrid-midas/resolve/main/onnx/model_q4.onnx".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Sharper foreground/background separation for relief sculpting."
                .into(),
            compatibility_uncertainty: "Slower inference on CPU-only devices.".into(),
            limitations: vec!["Higher memory cost (~1.0 GB) than Small variants.".into()],
            optional_addon: false,
            default_installed_hint: false,
        },
        // --- 7. Voice, Dialogue and Sound (3 optional models) ---
        ModelMetadata {
            model_id: "kokoro_82m".into(),
            display_name: "Kokoro 82M".into(),
            task_category: ModelTaskCategory::Voice,
            agent_role: AgentRole::VoiceTts,
            badge: "Voice".into(),
            purpose_tags: vec!["voice".into(), "tts".into(), "narration".into()],
            publisher: "Hexgrad".into(),
            version: "1.0".into(),
            file_format: "onnx".into(),
            quantization: "INT8".into(),
            download_size_mb: 102,
            download_size_label: "0.1 GB".into(),
            estimated_ram_mb: 512,
            estimated_ram_label: "~0.5 GB RAM".into(),
            license_spdx: "Apache-2.0".into(),
            license_label: "Apache 2.0".into(),
            attribution: "Kokoro 82M (Apache-2.0)".into(),
            runtime_id: "sherpa_onnx".into(),
            supported_abis: abis(),
            context_capacity: 512,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("04cf570cf9c4153694f76347ed4b9a48c1b59ff1de0999e6605d123966b197c7".into()),
            download_url: Some("https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main/onnx/model_q4.onnx".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Fast offline character narration and voiceover in ~100 MB."
                .into(),
            compatibility_uncertainty: "Naturalness varies across non-English voices.".into(),
            limitations: vec!["Optional voice pack; not required for world creation.".into()],
            optional_addon: true,
            default_installed_hint: true,
        },
        ModelMetadata {
            model_id: "whisper_base".into(),
            display_name: "Whisper Base".into(),
            task_category: ModelTaskCategory::Voice,
            agent_role: AgentRole::SpeechStt,
            badge: "Listen".into(),
            purpose_tags: vec!["voice".into(), "stt".into(), "transcription".into()],
            publisher: "OpenAI".into(),
            version: "base".into(),
            file_format: "onnx".into(),
            quantization: "INT8".into(),
            download_size_mb: 57,
            download_size_label: "57 MB".into(),
            estimated_ram_mb: 307,
            estimated_ram_label: "~0.3 GB RAM".into(),
            license_spdx: "MIT".into(),
            license_label: "MIT".into(),
            attribution: "OpenAI Whisper (MIT)".into(),
            runtime_id: "sherpa_onnx".into(),
            supported_abis: abis(),
            context_capacity: 448,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: Some("60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe".into()),
            download_url: Some("https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin".into()),
            manifest_pin_status: ManifestPinStatus::VerifiedPin,
            recommendation_reason: "Compact offline voice-to-prompt dictation in 57 MB.".into(),
            compatibility_uncertainty: "Background wind/music reduces transcription accuracy."
                .into(),
            limitations: vec!["Optional speech-input pack.".into()],
            optional_addon: true,
            default_installed_hint: false,
        },
        ModelMetadata {
            model_id: "stable_audio_open_small".into(),
            display_name: "Stable Audio Open Small".into(),
            task_category: ModelTaskCategory::Voice,
            agent_role: AgentRole::SoundFx,
            badge: "Sound FX".into(),
            purpose_tags: vec!["voice".into(), "sfx".into(), "ambience".into()],
            publisher: "Stability AI".into(),
            version: "1.0-small".into(),
            file_format: "onnx".into(),
            quantization: "FP16".into(),
            download_size_mb: 1229,
            download_size_label: "1.2 GB".into(),
            estimated_ram_mb: 2048,
            estimated_ram_label: "~2.0 GB RAM".into(),
            license_spdx: "Stability-Community".into(),
            license_label: "Community licence".into(),
            attribution: "Stability AI (Community License)".into(),
            runtime_id: "audio_runtime".into(),
            supported_abis: abis(),
            context_capacity: 1024,
            measured_peak_ram_mb: None,
            benchmark_provenance: provenance.into(),
            expected_sha256: None,
            download_url: None,
            manifest_pin_status: ManifestPinStatus::ManifestPinRequired,
            recommendation_reason: "Generates short ambient SFX cues locally on capable phones."
                .into(),
            compatibility_uncertainty:
                "Requires explicit Community licence acceptance prior to install.".into(),
            limitations: vec!["Optional SFX pack; heavy compute time on mid-range CPUs.".into()],
            optional_addon: true,
            default_installed_hint: false,
        },
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn official_catalog_matches_all_21_concept_models() {
        let cat = official_model_catalog_v1();
        assert_eq!(cat.len(), 21);
        for task in [
            ModelTaskCategory::Story,
            ModelTaskCategory::World,
            ModelTaskCategory::Character,
            ModelTaskCategory::Camera,
            ModelTaskCategory::Vision,
            ModelTaskCategory::Depth,
            ModelTaskCategory::Voice,
        ] {
            let count = cat.iter().filter(|m| m.task_category == task).count();
            assert_eq!(count, 3, "expected 3 options for {:?}", task);
        }
        assert!(cat.iter().any(|m| m.display_name == "Qwen3.5 4B"));
        assert!(cat.iter().any(|m| m.display_name == "Ministral 3 3B"));
        assert!(cat
            .iter()
            .any(|m| m.display_name == "Depth Anything V2 Small"));
        assert!(cat
            .iter()
            .any(|m| m.display_name == "Stable Audio Open Small"));
    }

    #[test]
    fn filter_and_auto_plan_adapt_to_device_ram() {
        let cat = official_model_catalog_v1();
        let mit_only = filter_model_catalog(
            &cat,
            &ModelCatalogFilter {
                license_contains: Some("MIT".into()),
                ..Default::default()
            },
        );
        assert_eq!(mit_only.len(), 3);

        let depth_search = filter_model_catalog(
            &cat,
            &ModelCatalogFilter {
                query: Some("anything".into()),
                task_category: Some(ModelTaskCategory::Depth),
                ..Default::default()
            },
        );
        assert_eq!(depth_search.len(), 1);
        assert_eq!(depth_search[0].model_id, "depth_anything_v2_small");

        let plan_4g = resolve_agent_auto_plan(4096, 2200);
        let plan_8g = resolve_agent_auto_plan(8192, 5400);
        assert_eq!(plan_4g.device_ram_tier, "4 GB Safe");
        assert_eq!(plan_8g.device_ram_tier, "8 GB+ Studio");
        assert!(plan_4g.peak_estimated_ram_mb <= plan_8g.peak_estimated_ram_mb);
        assert_eq!(plan_4g.assignments.len(), AgentRole::all().len());
        assert_eq!(plan_8g.assignments.len(), AgentRole::all().len());
    }

    #[test]
    fn download_safety_guards_enforce_https_sha256_storage_and_dedupe() {
        assert!(validate_download_url("http://example.com/m.gguf").is_err());
        assert!(validate_download_url("https://huggingface.co/model.gguf").is_ok());
        assert!(check_storage_sufficient(2000, 1500, 512).is_err());
        assert!(check_storage_sufficient(1000, 4096, 512).is_ok());
        assert!(validate_sha256_hex("deadbeef").is_err());
        assert!(validate_sha256_hex(&"a".repeat(64)).is_ok());

        let mut states = BTreeMap::new();
        states.insert("qwen3_5_2b".to_string(), DownloadState::Downloading);
        assert!(can_queue_download(&states, "qwen3_5_2b").is_err());
        assert!(can_queue_download(&states, "kokoro_82m").is_ok());
    }
}
