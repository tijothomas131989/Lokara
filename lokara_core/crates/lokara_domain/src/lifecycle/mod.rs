//! Phase 1.4 App Lifecycle & Safe UI Session State Contract.

use serde::{Deserialize, Serialize};

pub const CURRENT_UI_SESSION_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct UiSessionState {
    pub schema_version: u32,
    pub active_project_id: String,
    pub selected_tab_index: u8,
    pub theme_family: String,
    pub theme_dark_mode: bool,
    pub locale_code: String,
    pub updated_utc: String,
    pub clean_shutdown: bool,
}

impl Default for UiSessionState {
    fn default() -> Self {
        Self {
            schema_version: CURRENT_UI_SESSION_SCHEMA_VERSION,
            active_project_id: "mountain_valley_01".into(),
            selected_tab_index: 0,
            theme_family: "royalSapphire".into(),
            theme_dark_mode: true,
            locale_code: "en".into(),
            updated_utc: "2026-12-18T00:00:00Z".into(),
            clean_shutdown: true,
        }
    }
}

impl UiSessionState {
    pub fn validate(&self) -> Result<(), String> {
        if self.schema_version == 0 || self.schema_version > CURRENT_UI_SESSION_SCHEMA_VERSION {
            return Err(format!(
                "unsupported ui session schema {}",
                self.schema_version
            ));
        }
        if self.active_project_id.trim().is_empty()
            || self.active_project_id.contains("..")
            || self.active_project_id.contains('/')
            || self.active_project_id.contains('\\')
        {
            return Err("invalid active_project_id in ui session state".into());
        }
        if self.selected_tab_index > 5 {
            return Err("selected_tab_index out of valid studio bounds (0..=5)".into());
        }
        Ok(())
    }
}
