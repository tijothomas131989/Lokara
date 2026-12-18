//! Phase 1.1.8 Unified Versioning & Licence Identity Specification.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct BuildVersioningSpec {
    pub app_version: String,
    pub android_version_code: u32,
    pub core_crate_version: String,
    pub versioning_scheme: String,
    pub licence_spdx: String,
    pub project_schema_version: u32,
    pub logic_schema_version: u32,
    pub director_schema_version: u32,
    pub target_arch: String,
    pub target_os: String,
    pub build_profile: String,
}

impl BuildVersioningSpec {
    /// Constructs the current build and schema versioning contract.
    pub fn current() -> Self {
        let profile = if cfg!(debug_assertions) {
            "debug"
        } else {
            "release"
        };
        Self {
            app_version: env!("CARGO_PKG_VERSION").to_string(),
            android_version_code: 1,
            core_crate_version: env!("CARGO_PKG_VERSION").to_string(),
            versioning_scheme: "SemVer MAJOR.MINOR.PATCH+BUILD_NUMBER".into(),
            licence_spdx: "Apache-2.0".into(),
            project_schema_version: crate::project::CURRENT_PROJECT_SCHEMA_VERSION,
            logic_schema_version: 1,
            director_schema_version: crate::director_contract::CURRENT_DIRECTOR_SCHEMA_VERSION,
            target_arch: std::env::consts::ARCH.into(),
            target_os: std::env::consts::OS.into(),
            build_profile: profile.into(),
        }
    }

    pub fn validate(&self) -> Result<(), String> {
        if self.app_version.split('.').count() != 3 {
            return Err("app_version must follow SemVer MAJOR.MINOR.PATCH".into());
        }
        if self.licence_spdx != "Apache-2.0" {
            return Err("primary repository licence must stay Apache-2.0".into());
        }
        if self.project_schema_version == 0
            || self.logic_schema_version == 0
            || self.director_schema_version == 0
        {
            return Err("schema versions must be >= 1".into());
        }
        Ok(())
    }
}
