//! Phase 0.2 Technical Investigations & Dependency Licence Inventory in Pure Domain.
//!
//! Codifies architecture comparison tables (FFI vs FRB, Filament vs wgpu,
//! local LLM runtimes & GGUF quantizations, Rapier3D physics, storage migration,
//! STL/3MF libraries, and complete permissive SPDX licence inventory).

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TechComparisonEntry {
    pub area: String,
    pub selected_option: String,
    pub alternative_evaluated: String,
    pub decision_rationale: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct LlmQuantProfile {
    pub quant_id: String,
    pub bits_per_weight: String,
    pub ram_floor_mb: u64,
    pub target_ram_tier: String,
    pub trade_off: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DependencyLicenceEntry {
    pub name: String,
    pub version: String,
    pub spdx_licence: String,
    pub layer: String,
    pub copyleft_free: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TechInvestigationSpec {
    pub spec_version: String,
    pub comparisons: Vec<TechComparisonEntry>,
    pub llm_quant_profiles: Vec<LlmQuantProfile>,
    pub dependency_licences: Vec<DependencyLicenceEntry>,
    pub gpu_vendors_targeted: Vec<String>,
    pub hardware_video_codec: String,
}

impl TechInvestigationSpec {
    /// Returns the audited Phase 0.2 technical investigation summary and licence inventory.
    pub fn v1() -> Self {
        Self {
            spec_version: "0.2.0".into(),
            comparisons: vec![
                TechComparisonEntry {
                    area: "0.2.2 Flutter-Rust Bridge".into(),
                    selected_option: "Audited C-ABI dart:ffi + serde_json & binary buffers".into(),
                    alternative_evaluated: "flutter_rust_bridge v2.x codegen".into(),
                    decision_rationale: "Zero build-time codegen friction across Termux/CI Android ARM64; clean facade allows FRB adoption later if high-frequency streams expand.".into(),
                },
                TechComparisonEntry {
                    area: "0.2.3–0.2.4 Native 3D Surface & Renderer".into(),
                    selected_option: "SurfaceTexture + EGL14/GLES3 prototype -> Google Filament (ADR-0002)".into(),
                    alternative_evaluated: "Rust wgpu custom PBR stack".into(),
                    decision_rationale: "GLES3 SurfaceTexture proves zero-copy Flutter Texture rendering immediately on all API 26+ GPUs while Filament provides mature PBR shadows & tone mapping.".into(),
                },
                TechComparisonEntry {
                    area: "0.2.7 Local LLM Runtime".into(),
                    selected_option: "llama.cpp (MIT) sequential specialist GGUF".into(),
                    alternative_evaluated: "MLC-LLM / MediaPipe LLM / ONNX GenAI".into(),
                    decision_rationale: "Smallest ARM64 binary footprint, pure MIT licence, explicit mmap/unload memory release.".into(),
                },
                TechComparisonEntry {
                    area: "0.2.9 Physics & Grounding".into(),
                    selected_option: "Deterministic terrain/capsule solver -> modular rapier3d (Phase 8)".into(),
                    alternative_evaluated: "Immediate heavy C++ PhysX FFI".into(),
                    decision_rationale: "Zero C++ physics build overhead in core while rapier3d (Apache-2.0) drops cleanly into Rust when multi-body joints are added.".into(),
                },
                TechComparisonEntry {
                    area: "0.2.10 Project Storage & Migration".into(),
                    selected_option: "Versioned JSON directory + atomic snapshot recovery (.bak)".into(),
                    alternative_evaluated: "Opaque SQLite / Isar binary DB".into(),
                    decision_rationale: "Inspectable portable project folders, deterministic checksums, zero binary DB lockups on Android process kill.".into(),
                },
                TechComparisonEntry {
                    area: "0.2.11 3D Print Export (STL / 3MF)".into(),
                    selected_option: "Pure-Rust Binary STL + pure-Rust 3MF XML/ZIP".into(),
                    alternative_evaluated: "C++ lib3mf binding".into(),
                    decision_rationale: "Zero C++ cross-compile burden on Android/iOS/WASM and permissive MIT/Apache stack.".into(),
                },
            ],
            llm_quant_profiles: vec![
                LlmQuantProfile {
                    quant_id: "GGUF Q4_0".into(),
                    bits_per_weight: "~4.0 bpw".into(),
                    ram_floor_mb: 1100,
                    target_ram_tier: "4 GB Minimum Entry (<= 1.5B params)".into(),
                    trade_off: "Lowest RAM footprint; slightly noisier JSON without grammar constraints.".into(),
                },
                LlmQuantProfile {
                    quant_id: "GGUF Q4_K_M".into(),
                    bits_per_weight: "~4.8 bpw".into(),
                    ram_floor_mb: 1650,
                    target_ram_tier: "6-8 GB Recommended (1.5B-3B params)".into(),
                    trade_off: "Best balance of schema accuracy, speed, and mobile memory.".into(),
                },
                LlmQuantProfile {
                    quant_id: "GGUF Q5_K_M / Q8_0".into(),
                    bits_per_weight: "5.5-8.5 bpw".into(),
                    ram_floor_mb: 3400,
                    target_ram_tier: "12 GB+ High-Memory Pro".into(),
                    trade_off: "Near-FP16 structured planning quality for large context windows.".into(),
                },
            ],
            dependency_licences: vec![
                DependencyLicenceEntry {
                    name: "glam".into(),
                    version: "0.29.3".into(),
                    spdx_licence: "MIT OR Apache-2.0".into(),
                    layer: "lokara_domain / lokara_engine".into(),
                    copyleft_free: true,
                },
                DependencyLicenceEntry {
                    name: "serde / serde_json".into(),
                    version: "1.0.x".into(),
                    spdx_licence: "MIT OR Apache-2.0".into(),
                    layer: "lokara_core".into(),
                    copyleft_free: true,
                },
                DependencyLicenceEntry {
                    name: "thiserror".into(),
                    version: "2.0.21".into(),
                    spdx_licence: "MIT OR Apache-2.0".into(),
                    layer: "lokara_core".into(),
                    copyleft_free: true,
                },
                DependencyLicenceEntry {
                    name: "sha2".into(),
                    version: "0.10.9".into(),
                    spdx_licence: "MIT OR Apache-2.0".into(),
                    layer: "lokara_adapters".into(),
                    copyleft_free: true,
                },
                DependencyLicenceEntry {
                    name: "Flutter SDK & Material 3".into(),
                    version: "stable".into(),
                    spdx_licence: "BSD-3-Clause".into(),
                    layer: "lokara_ui".into(),
                    copyleft_free: true,
                },
                DependencyLicenceEntry {
                    name: "Android MediaCodec & EGL14/GLES30".into(),
                    version: "API 26+".into(),
                    spdx_licence: "Apache-2.0".into(),
                    layer: "Android native".into(),
                    copyleft_free: true,
                },
            ],
            gpu_vendors_targeted: vec![
                "Qualcomm Adreno (Vulkan 1.1+ / GLES 3.2)".into(),
                "ARM Mali / Immortalis (Vulkan 1.1+ / GLES 3.2)".into(),
                "Samsung Xclipse (RDNA mobile GPU)".into(),
                "Imagination PowerVR (GLES 3.x fallback)".into(),
            ],
            hardware_video_codec: "video/avc (H.264 Main/Baseline) + COLOR_FormatSurface -> MediaMuxer MPEG_4".into(),
        }
    }

    /// Validates all Phase 0.2 investigation records and ensures zero copyleft contamination.
    pub fn validate(&self) -> Result<(), String> {
        if self.comparisons.len() < 6 {
            return Err("all 6 core architecture investigation decisions must be recorded".into());
        }
        if self.llm_quant_profiles.is_empty() || self.gpu_vendors_targeted.is_empty() {
            return Err(
                "LLM quantization profiles and GPU target vendors must be non-empty".into(),
            );
        }
        if self.dependency_licences.iter().any(|d| !d.copyleft_free) {
            return Err("copyleft dependency detected in core inventory".into());
        }
        Ok(())
    }
}
