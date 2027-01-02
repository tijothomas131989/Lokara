//! Device quality (the live view) and render quality (the film) are two
//! separate settings: see C2 in the master plan.

pub const MAX_SAMPLES: u32 = 256;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum DeviceQuality {
    Low,
    Medium,
    High,
}

/// What a level switches on. Lower levels reduce resolution and effect cost;
/// none of them ever falls back to flat colours.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct ViewSettings {
    /// Share of the view's width and height that is really drawn.
    pub resolution_scale: f32,
    pub shadow_map_size: u32,
    pub shadow_cascades: u8,
    pub soft_shadows: bool,
    pub ambient_occlusion: bool,
    pub temporal_antialiasing: bool,
    pub bloom: bool,
    /// Stretches the distances at which things become simpler; 1 is normal.
    pub detail: f32,
}

/// The same for final pictures. They have time, so detail ends only where a
/// picture of this height could no longer show it.
pub fn film_detail(height: u32) -> f32 {
    (height as f32 * 2.5 / 1080.0).clamp(0.4, 5.0)
}

impl DeviceQuality {
    pub fn view_settings(self) -> ViewSettings {
        match self {
            Self::Low => ViewSettings {
                resolution_scale: 0.5,
                shadow_map_size: 1024,
                shadow_cascades: 2,
                soft_shadows: false,
                ambient_occlusion: false,
                temporal_antialiasing: false,
                bloom: true,
                detail: 0.6,
            },
            Self::Medium => ViewSettings {
                resolution_scale: 0.7,
                shadow_map_size: 2048,
                shadow_cascades: 3,
                soft_shadows: false,
                ambient_occlusion: true,
                temporal_antialiasing: false,
                bloom: true,
                detail: 1.0,
            },
            Self::High => ViewSettings {
                resolution_scale: 1.0,
                shadow_map_size: 2048,
                shadow_cascades: 4,
                soft_shadows: true,
                ambient_occlusion: true,
                temporal_antialiasing: true,
                bloom: true,
                detail: 1.6,
            },
        }
    }
}
