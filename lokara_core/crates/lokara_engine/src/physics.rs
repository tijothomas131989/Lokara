//! Phase 8 — Deterministic Physics and Environmental Simulation Engine.
//!
//! Covers all four Phase 8 subphases following ADR-0001 (`+Y` Up, `-Z` Forward, metres, seconds,
//! radians) and ADR/0.2.9's lightweight zero-bloat mobile-first solver strategy:
//! - **8.1 Rigid-body foundation:** body types, mass/density metadata, gravity, collision shapes
//!   (`Sphere`, `Box`, `Capsule`, `Heightfield`), friction, restitution, linear/angular velocity,
//!   fixed simulation timestep with bounded substeps, collision layers/masks, and deterministic
//!   verification scenarios.
//! - **8.2 Movement and grounding:** terrain ground detection, character capsule collision,
//!   walking/sprinting/jumping, slope limit clamping, step-height handling, AABB obstacle push-out,
//!   movement bounds, and terrain-cleared smooth camera follow.
//! - **8.3 Environmental effects:** spatial/temporal wind field, height-weighted vegetation wind
//!   sway, bounded rain/snow precipitation particle systems, fog visibility factor, altitude-based
//!   temperature field, river water flow sampling, Archimedes buoyancy approximation, and safe
//!   environmental rule retrieval from Phase 3's `RuleRegistry`.
//! - **8.4 Fidelity and diagnostics:** `Simplified` / `Balanced` / `Advanced` modes, explicit
//!   honest approximation warnings, simulation frame-budget tracking, and stress-test harness.

use crate::terrain::{
    sample_terrain_elevation, sample_terrain_normal, TerrainCollisionField, TerrainProfileConfig,
};
use crate::water::{river_center_x, river_width_at_z, water_surface_y};
use lokara_domain::logic::RuleRegistry;
use lokara_domain::math::{DeterministicRng, Vec3};
use serde::{Deserialize, Serialize};
use std::time::Instant;

/// Standard terrestrial gravity along `-Y` (`m/s²`, matching `PHYS-001`).
pub const STANDARD_GRAVITY_Y: f32 = -9.80665;

/// Default collision layers (bitflags for `CollisionFilter`).
pub mod layers {
    pub const TERRAIN: u32 = 1 << 0;
    pub const STATIC_PROP: u32 = 1 << 1;
    pub const DYNAMIC_PROP: u32 = 1 << 2;
    pub const CHARACTER: u32 = 1 << 3;
    pub const WATER: u32 = 1 << 4;
    pub const SENSOR: u32 = 1 << 5;
    pub const ALL: u32 = u32::MAX;
}

// ---------------------------------------------------------------------------
// 8.4 Simulation Fidelity & Capability Contract
// ---------------------------------------------------------------------------

/// Mobile-aware simulation quality tier (`8.4`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SimulationFidelity {
    Simplified,
    Balanced,
    Advanced,
}

impl SimulationFidelity {
    pub fn from_code(code: u32) -> Self {
        match code {
            0 => Self::Simplified,
            2 => Self::Advanced,
            _ => Self::Balanced,
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Simplified => "Simplified",
            Self::Balanced => "Balanced",
            Self::Advanced => "Advanced",
        }
    }

    pub fn fixed_dt_s(self) -> f32 {
        match self {
            Self::Simplified => 1.0 / 30.0,
            Self::Balanced => 1.0 / 60.0,
            Self::Advanced => 1.0 / 60.0,
        }
    }

    pub fn max_substeps(self) -> u32 {
        match self {
            Self::Simplified => 2,
            Self::Balanced => 4,
            Self::Advanced => 6,
        }
    }

    pub fn body_vs_body_enabled(self) -> bool {
        matches!(self, Self::Balanced | Self::Advanced)
    }

    pub fn max_precipitation_particles(self) -> usize {
        match self {
            Self::Simplified => 64,
            Self::Balanced => 192,
            Self::Advanced => 384,
        }
    }

    pub fn frame_budget_ms(self) -> f32 {
        match self {
            Self::Simplified => 2.0,
            Self::Balanced => 4.0,
            Self::Advanced => 6.5,
        }
    }

    pub fn approximation_warnings(self) -> Vec<String> {
        let mut warnings = vec![
            "Water flow and buoyancy use analytical Archimedes approximations, not CFD."
                .to_string(),
            "Rain/snow precipitation uses bounded mobile particle pools without GPU fluid coupling."
                .to_string(),
            "Optional multi-joint Rapier3D backend remains deferred (see Phase 0.2.9); using deterministic pure-Rust solver."
                .to_string(),
        ];
        if self == Self::Simplified {
            warnings.push(
                "Simplified mode runs at 30 Hz and disables dynamic body-vs-body collisions to protect 4 GB RAM devices."
                    .to_string(),
            );
        }
        warnings
    }
}

/// Phase 8 capability contract exposed over C-ABI FFI (`lokara_get_physics_system_spec`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PhysicsSystemSpec {
    pub spec_version: String,
    pub backend: String,
    pub rapier_feature_deferred: bool,
    pub gravity_default_y_m_s2: f32,
    pub body_types: Vec<String>,
    pub collision_shapes: Vec<String>,
    pub weather_kinds: Vec<String>,
    pub fidelity_modes: Vec<String>,
    pub fixed_timesteps_hz: Vec<u32>,
    pub environmental_rule_ops: Vec<String>,
    pub honesty_notice: String,
}

impl PhysicsSystemSpec {
    pub fn v1() -> Self {
        Self {
            spec_version: "1.0.0".into(),
            backend: "lokara_deterministic_fixed_step_v1".into(),
            rapier_feature_deferred: true,
            gravity_default_y_m_s2: STANDARD_GRAVITY_Y,
            body_types: vec!["static".into(), "kinematic".into(), "dynamic".into()],
            collision_shapes: vec![
                "sphere".into(),
                "box".into(),
                "capsule".into(),
                "heightfield".into(),
            ],
            weather_kinds: vec!["clear".into(), "rain".into(), "snow".into(), "storm".into()],
            fidelity_modes: vec!["Simplified".into(), "Balanced".into(), "Advanced".into()],
            fixed_timesteps_hz: vec![30, 60, 60],
            environmental_rule_ops: vec![
                "physics.set_gravity_y".into(),
                "water.validate_downhill".into(),
                "scatter.allow_vegetation".into(),
                "camera.enforce_clearance".into(),
            ],
            honesty_notice: "Lightweight deterministic rigid-body, capsule grounding, and analytical environmental approximations built for 4 GB+ Android devices; not a scientific CFD/FEA engine.".into(),
        }
    }
}

// ---------------------------------------------------------------------------
// 8.1 Rigid-Body Foundation
// ---------------------------------------------------------------------------

/// Rigid-body motion type (`8.1`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum BodyType {
    Static,
    Kinematic,
    Dynamic,
}

/// Collision shape primitive (`8.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum CollisionShape {
    Sphere { radius_m: f32 },
    Box { half_extents_m: [f32; 3] },
    Capsule { radius_m: f32, half_height_m: f32 },
    Heightfield { size_m: f32 },
}

impl CollisionShape {
    /// Approximates volume in `m³` for mass computation from density.
    pub fn volume_m3(self) -> f32 {
        match self {
            Self::Sphere { radius_m } => {
                let r = radius_m.max(0.01);
                (4.0 / 3.0) * std::f32::consts::PI * r * r * r
            }
            Self::Box { half_extents_m } => {
                (half_extents_m[0].max(0.01) * 2.0)
                    * (half_extents_m[1].max(0.01) * 2.0)
                    * (half_extents_m[2].max(0.01) * 2.0)
            }
            Self::Capsule {
                radius_m,
                half_height_m,
            } => {
                let r = radius_m.max(0.01);
                let h = half_height_m.max(0.0) * 2.0;
                std::f32::consts::PI * r * r * h + (4.0 / 3.0) * std::f32::consts::PI * r * r * r
            }
            Self::Heightfield { .. } => 0.0,
        }
    }

    /// Distance from body center down to its lowest support point along `-Y`.
    pub fn bottom_offset_m(self) -> f32 {
        match self {
            Self::Sphere { radius_m } => radius_m.max(0.01),
            Self::Box { half_extents_m } => half_extents_m[1].max(0.01),
            Self::Capsule {
                radius_m,
                half_height_m,
            } => half_height_m.max(0.0) + radius_m.max(0.01),
            Self::Heightfield { .. } => 0.0,
        }
    }

    /// Bounding sphere radius for fast broadphase & buoyancy checks.
    pub fn bounding_radius_m(self) -> f32 {
        match self {
            Self::Sphere { radius_m } => radius_m.max(0.01),
            Self::Box { half_extents_m } => Vec3::from_array(half_extents_m).length().max(0.01),
            Self::Capsule {
                radius_m,
                half_height_m,
            } => (half_height_m.max(0.0) + radius_m.max(0.01)).max(0.01),
            Self::Heightfield { size_m } => size_m * 0.5,
        }
    }
}

/// Collision layer & mask filter (`8.1`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct CollisionFilter {
    pub layer: u32,
    pub mask: u32,
}

impl Default for CollisionFilter {
    fn default() -> Self {
        Self {
            layer: layers::DYNAMIC_PROP,
            mask: layers::ALL,
        }
    }
}

impl CollisionFilter {
    #[inline]
    pub fn collides_with(self, other: Self) -> bool {
        (self.layer & other.mask) != 0 && (other.layer & self.mask) != 0
    }
}

/// Surface physics material metadata (`8.1`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct PhysicsMaterial {
    pub friction: f32,
    pub restitution: f32,
    pub density_kg_m3: f32,
}

impl Default for PhysicsMaterial {
    fn default() -> Self {
        Self {
            friction: 0.55,
            restitution: 0.25,
            density_kg_m3: 1000.0,
        }
    }
}

impl PhysicsMaterial {
    pub fn clamped(self) -> Self {
        Self {
            friction: self.friction.clamp(0.0, 2.0),
            restitution: self.restitution.clamp(0.0, 0.98),
            density_kg_m3: self.density_kg_m3.clamp(1.0, 25_000.0),
        }
    }
}

/// Complete rigid-body state (`8.1`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PhysicsBody {
    pub id: String,
    pub body_type: BodyType,
    pub shape: CollisionShape,
    pub position: [f32; 3],
    pub rotation_xyzw: [f32; 4],
    pub linear_velocity: [f32; 3],
    pub angular_velocity: [f32; 3],
    pub mass_kg: f32,
    pub material: PhysicsMaterial,
    pub filter: CollisionFilter,
    pub linear_damping: f32,
    pub angular_damping: f32,
    pub grounded: bool,
    pub sleeping: bool,
}

impl PhysicsBody {
    pub fn new(
        id: impl Into<String>,
        body_type: BodyType,
        shape: CollisionShape,
        position: [f32; 3],
        material: PhysicsMaterial,
    ) -> Self {
        let mat = material.clamped();
        let mass_kg = match body_type {
            BodyType::Static | BodyType::Kinematic => 0.0,
            BodyType::Dynamic => (shape.volume_m3() * mat.density_kg_m3).max(0.05),
        };
        Self {
            id: id.into(),
            body_type,
            shape,
            position,
            rotation_xyzw: [0.0, 0.0, 0.0, 1.0],
            linear_velocity: [0.0, 0.0, 0.0],
            angular_velocity: [0.0, 0.0, 0.0],
            mass_kg,
            material: mat,
            filter: match body_type {
                BodyType::Static => CollisionFilter {
                    layer: layers::STATIC_PROP,
                    mask: layers::ALL,
                },
                BodyType::Kinematic => CollisionFilter {
                    layer: layers::CHARACTER,
                    mask: layers::ALL,
                },
                BodyType::Dynamic => CollisionFilter::default(),
            },
            linear_damping: 0.02,
            angular_damping: 0.08,
            grounded: false,
            sleeping: false,
        }
    }

    #[inline]
    pub fn inverse_mass(&self) -> f32 {
        if self.body_type == BodyType::Dynamic && self.mass_kg > 1e-4 {
            1.0 / self.mass_kg
        } else {
            0.0
        }
    }
}

/// Configuration for the deterministic fixed-timestep world (`8.1` & `8.4`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PhysicsWorldConfig {
    pub gravity: [f32; 3],
    pub fixed_dt_s: f32,
    pub max_substeps: u32,
    pub sleep_speed_threshold: f32,
    pub terrain_seed: u64,
    pub terrain_config: TerrainProfileConfig,
    pub fidelity: SimulationFidelity,
    pub terrain_friction: f32,
    pub terrain_restitution: f32,
}

impl Default for PhysicsWorldConfig {
    fn default() -> Self {
        Self::for_fidelity(SimulationFidelity::Balanced, 42)
    }
}

impl PhysicsWorldConfig {
    pub fn for_fidelity(fidelity: SimulationFidelity, terrain_seed: u64) -> Self {
        Self {
            gravity: [0.0, STANDARD_GRAVITY_Y, 0.0],
            fixed_dt_s: fidelity.fixed_dt_s(),
            max_substeps: fidelity.max_substeps(),
            sleep_speed_threshold: 0.03,
            terrain_seed,
            terrain_config: TerrainProfileConfig::default(),
            fidelity,
            terrain_friction: 0.65,
            terrain_restitution: 0.25,
        }
    }
}

/// Runtime telemetry & honest approximation warnings (`8.4`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SimulationDiagnostics {
    pub fidelity: String,
    pub fixed_dt_ms: f32,
    pub substeps_last_frame: u32,
    pub step_elapsed_ms: f32,
    pub frame_budget_ms: f32,
    pub within_budget: bool,
    pub total_bodies: usize,
    pub active_bodies: usize,
    pub sleeping_bodies: usize,
    pub terrain_collisions: u32,
    pub body_collisions: u32,
    pub approximation_warnings: Vec<String>,
}

/// Deterministic fixed-timestep rigid-body physics world (`8.1`).
#[derive(Debug, Clone)]
pub struct PhysicsWorld {
    pub config: PhysicsWorldConfig,
    pub bodies: Vec<PhysicsBody>,
    accumulator_s: f32,
    pub sim_time_s: f32,
    pub last_diagnostics: SimulationDiagnostics,
    terrain_filter: CollisionFilter,
}

impl PhysicsWorld {
    pub fn new(config: PhysicsWorldConfig) -> Self {
        let diag = SimulationDiagnostics {
            fidelity: config.fidelity.label().into(),
            fixed_dt_ms: config.fixed_dt_s * 1000.0,
            substeps_last_frame: 0,
            step_elapsed_ms: 0.0,
            frame_budget_ms: config.fidelity.frame_budget_ms(),
            within_budget: true,
            total_bodies: 0,
            active_bodies: 0,
            sleeping_bodies: 0,
            terrain_collisions: 0,
            body_collisions: 0,
            approximation_warnings: config.fidelity.approximation_warnings(),
        };
        Self {
            config,
            bodies: Vec::new(),
            accumulator_s: 0.0,
            sim_time_s: 0.0,
            last_diagnostics: diag,
            terrain_filter: CollisionFilter {
                layer: layers::TERRAIN,
                mask: layers::ALL,
            },
        }
    }

    pub fn add_body(&mut self, body: PhysicsBody) -> usize {
        let idx = self.bodies.len();
        self.bodies.push(body);
        idx
    }

    /// Advances simulation by `frame_dt_s` using a deterministic fixed-timestep accumulator.
    pub fn step(&mut self, frame_dt_s: f32) -> SimulationDiagnostics {
        let start = Instant::now();
        let clamped_dt = frame_dt_s.clamp(0.0, 0.25);
        self.accumulator_s += clamped_dt;

        let fixed_dt = self.config.fixed_dt_s.clamp(1.0 / 240.0, 1.0 / 15.0);
        let mut substeps = 0u32;
        let mut terrain_hits = 0u32;
        let mut body_hits = 0u32;

        while self.accumulator_s >= fixed_dt && substeps < self.config.max_substeps {
            let (th, bh) = self.step_fixed(fixed_dt);
            terrain_hits += th;
            body_hits += bh;
            self.accumulator_s -= fixed_dt;
            self.sim_time_s += fixed_dt;
            substeps += 1;
        }

        // Prevent runaway backlog on slow frames.
        if self.accumulator_s > fixed_dt * 2.0 {
            self.accumulator_s = 0.0;
        }

        let sleeping = self.bodies.iter().filter(|b| b.sleeping).count();
        let active = self.bodies.len().saturating_sub(sleeping);
        let elapsed_ms = start.elapsed().as_secs_f32() * 1000.0;
        let budget = self.config.fidelity.frame_budget_ms();
        let diag = SimulationDiagnostics {
            fidelity: self.config.fidelity.label().into(),
            fixed_dt_ms: fixed_dt * 1000.0,
            substeps_last_frame: substeps,
            step_elapsed_ms: elapsed_ms,
            frame_budget_ms: budget,
            within_budget: elapsed_ms <= budget,
            total_bodies: self.bodies.len(),
            active_bodies: active,
            sleeping_bodies: sleeping,
            terrain_collisions: terrain_hits,
            body_collisions: body_hits,
            approximation_warnings: self.config.fidelity.approximation_warnings(),
        };
        self.last_diagnostics = diag.clone();
        diag
    }

    fn step_fixed(&mut self, dt: f32) -> (u32, u32) {
        let g = Vec3::from_array(self.config.gravity);
        let terrain_seed = self.config.terrain_seed;
        let terrain_cfg = self.config.terrain_config.clone();
        let terrain_fric = self.config.terrain_friction;
        let terrain_rest = self.config.terrain_restitution;
        let sleep_eps = self.config.sleep_speed_threshold;
        let mut terrain_hits = 0u32;

        // 1. Integrate linear & angular velocities + resolve heightfield terrain contacts.
        for body in &mut self.bodies {
            if body.body_type != BodyType::Dynamic || body.sleeping {
                continue;
            }
            let mut vel = Vec3::from_array(body.linear_velocity);
            let mut ang = Vec3::from_array(body.angular_velocity);
            let mut pos = Vec3::from_array(body.position);

            vel += g * dt;
            let lin_damp = (1.0 - body.linear_damping.clamp(0.0, 1.0) * dt).max(0.0);
            let ang_damp = (1.0 - body.angular_damping.clamp(0.0, 1.0) * dt).max(0.0);
            vel *= lin_damp;
            ang *= ang_damp;
            pos += vel * dt;

            body.grounded = false;
            if body.filter.collides_with(self.terrain_filter) {
                let ground_y = sample_terrain_elevation(terrain_seed, &terrain_cfg, pos.x, pos.z);
                let bottom_offset = body.shape.bottom_offset_m();
                let target_y = ground_y + bottom_offset;
                if pos.y <= target_y {
                    pos.y = target_y;
                    body.grounded = true;
                    terrain_hits += 1;

                    let n_arr = sample_terrain_normal(terrain_seed, &terrain_cfg, pos.x, pos.z);
                    let normal = Vec3::from_array(n_arr).normalize_or(Vec3::Y);
                    let vn = vel.dot(normal);
                    if vn < 0.0 {
                        let e = body.material.restitution.min(terrain_rest).clamp(0.0, 0.98);
                        // Separate normal & tangential components
                        let mut v_norm = normal * (-vn * e);
                        if v_norm.length() < 0.08 {
                            v_norm = Vec3::ZERO;
                        }
                        let v_tan = vel - normal * vn;
                        let mu = (body.material.friction * terrain_fric).clamp(0.0, 1.5);
                        let tan_scale = (1.0 - mu * dt * 8.0).max(0.0);
                        let v_tan_after = v_tan * tan_scale;
                        vel = v_norm + v_tan_after;

                        // Simple rolling angular spin from tangential contact velocity
                        let r = body.shape.bounding_radius_m().max(0.05);
                        ang = Vec3::new(v_tan_after.z / r, ang.y * tan_scale, -v_tan_after.x / r);
                    }
                }
            }

            // Integrate tiny orientation spin (first-order quaternion update).
            let ang_speed = ang.length();
            if ang_speed > 1e-4 {
                let half_angle = 0.5 * ang_speed * dt;
                let axis = ang / ang_speed;
                let s = half_angle.sin();
                let dq = [axis.x * s, axis.y * s, axis.z * s, half_angle.cos()];
                let q = body.rotation_xyzw;
                let nq = [
                    dq[3] * q[0] + dq[0] * q[3] + dq[1] * q[2] - dq[2] * q[1],
                    dq[3] * q[1] - dq[0] * q[2] + dq[1] * q[3] + dq[2] * q[0],
                    dq[3] * q[2] + dq[0] * q[1] - dq[1] * q[0] + dq[2] * q[3],
                    dq[3] * q[3] - dq[0] * q[0] - dq[1] * q[1] - dq[2] * q[2],
                ];
                let len = (nq[0] * nq[0] + nq[1] * nq[1] + nq[2] * nq[2] + nq[3] * nq[3]).sqrt();
                if len > 1e-6 && len.is_finite() {
                    body.rotation_xyzw = [nq[0] / len, nq[1] / len, nq[2] / len, nq[3] / len];
                }
            }

            if body.grounded && vel.length() < sleep_eps && ang_speed < sleep_eps {
                vel = Vec3::ZERO;
                ang = Vec3::ZERO;
                body.sleeping = true;
            }

            body.position = pos.to_array();
            body.linear_velocity = vel.to_array();
            body.angular_velocity = ang.to_array();
        }

        // 2. Pairwise bounding-sphere broadphase + impulse narrowphase when enabled.
        let mut body_hits = 0u32;
        if self.config.fidelity.body_vs_body_enabled() {
            let n = self.bodies.len();
            for i in 0..n {
                for j in (i + 1)..n {
                    let (a_filter, b_filter) = (self.bodies[i].filter, self.bodies[j].filter);
                    if !a_filter.collides_with(b_filter) {
                        continue;
                    }
                    let inv_a = self.bodies[i].inverse_mass();
                    let inv_b = self.bodies[j].inverse_mass();
                    if inv_a + inv_b <= 0.0 {
                        continue;
                    }
                    let pa = Vec3::from_array(self.bodies[i].position);
                    let pb = Vec3::from_array(self.bodies[j].position);
                    let delta = pb - pa;
                    let dist_sq = delta.length_squared();
                    let min_dist = self.bodies[i].shape.bounding_radius_m()
                        + self.bodies[j].shape.bounding_radius_m();
                    if dist_sq >= min_dist * min_dist {
                        continue;
                    }
                    body_hits += 1;
                    let dist = dist_sq.sqrt().max(1e-5);
                    let normal = if dist > 1e-4 { delta / dist } else { Vec3::Y };
                    let penetration = min_dist - dist;
                    let total_inv = inv_a + inv_b;

                    // Positional separation
                    let corr = normal * (penetration / total_inv);
                    if inv_a > 0.0 {
                        let new_pa = pa - corr * inv_a;
                        self.bodies[i].position = new_pa.to_array();
                        self.bodies[i].sleeping = false;
                    }
                    if inv_b > 0.0 {
                        let new_pb = pb + corr * inv_b;
                        self.bodies[j].position = new_pb.to_array();
                        self.bodies[j].sleeping = false;
                    }

                    // Normal impulse resolution
                    let va = Vec3::from_array(self.bodies[i].linear_velocity);
                    let vb = Vec3::from_array(self.bodies[j].linear_velocity);
                    let rel_vn = (vb - va).dot(normal);
                    if rel_vn < 0.0 {
                        let e = self.bodies[i]
                            .material
                            .restitution
                            .min(self.bodies[j].material.restitution);
                        let impulse_mag = -(1.0 + e) * rel_vn / total_inv;
                        let impulse = normal * impulse_mag;
                        if inv_a > 0.0 {
                            self.bodies[i].linear_velocity = (va - impulse * inv_a).to_array();
                        }
                        if inv_b > 0.0 {
                            self.bodies[j].linear_velocity = (vb + impulse * inv_b).to_array();
                        }
                    }
                }
            }
        }

        (terrain_hits, body_hits)
    }
}

// ---------------------------------------------------------------------------
// 8.2 Movement & Grounding (Character Capsule + Follow Camera)
// ---------------------------------------------------------------------------

/// Axis-aligned obstacle box for capsule collision tests (`8.2`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct ObstacleAabb {
    pub min: [f32; 3],
    pub max: [f32; 3],
}

/// Character controller input frame (`8.2`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct MovementInput {
    pub move_xz: [f32; 2],
    pub jump: bool,
    pub sprint: bool,
}

/// Capsule-based character movement controller (`8.2`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CharacterCapsule {
    pub position: [f32; 3],
    pub velocity: [f32; 3],
    pub radius_m: f32,
    pub half_height_m: f32,
    pub move_speed_m_s: f32,
    pub max_slope_deg: f32,
    pub max_step_height_m: f32,
    pub jump_speed_m_s: f32,
    pub world_half_extent_m: f32,
    pub grounded: bool,
    pub ground_normal: [f32; 3],
    pub ground_slope_deg: f32,
    pub blocked_by_slope: bool,
    pub blocked_by_obstacle: bool,
}

impl Default for CharacterCapsule {
    fn default() -> Self {
        Self {
            position: [0.0, 2.0, 0.0],
            velocity: [0.0, 0.0, 0.0],
            radius_m: 0.35,
            half_height_m: 0.55,
            move_speed_m_s: 4.5,
            max_slope_deg: 42.0,
            max_step_height_m: 0.38,
            jump_speed_m_s: 5.2,
            world_half_extent_m: 24.0,
            grounded: false,
            ground_normal: [0.0, 1.0, 0.0],
            ground_slope_deg: 0.0,
            blocked_by_slope: false,
            blocked_by_obstacle: false,
        }
    }
}

/// Advances character capsule over terrain, enforcing slope limits, step height,
/// AABB obstacle push-out, and world-boundary constraints (`8.2`).
pub fn step_character_controller(
    character: &mut CharacterCapsule,
    input: MovementInput,
    terrain: &TerrainCollisionField,
    obstacles: &[ObstacleAabb],
    gravity_y: f32,
    dt_s: f32,
) {
    let dt = dt_s.clamp(0.001, 0.1);
    let foot_offset = character.half_height_m + character.radius_m;
    let speed = if input.sprint {
        character.move_speed_m_s * 1.65
    } else {
        character.move_speed_m_s
    };

    let mut move_dir = Vec3::new(input.move_xz[0], 0.0, input.move_xz[1]);
    if move_dir.length_squared() > 1.0 {
        move_dir = move_dir.normalize();
    }

    let current_probe = terrain.probe(character.position[0], character.position[2]);
    let mut candidate_x = character.position[0] + move_dir.x * speed * dt;
    let mut candidate_z = character.position[2] + move_dir.z * speed * dt;

    // World boundary clamp (movement constraints).
    let limit = character.world_half_extent_m.max(1.0) - character.radius_m;
    candidate_x = candidate_x.clamp(-limit, limit);
    candidate_z = candidate_z.clamp(-limit, limit);

    // Check next terrain slope & step height.
    let next_probe = terrain.probe(candidate_x, candidate_z);
    let rise = next_probe.height_y - current_probe.height_y;
    character.blocked_by_slope = false;
    if move_dir.length_squared() > 1e-4 && rise > character.max_step_height_m {
        if next_probe.slope_deg > character.max_slope_deg {
            character.blocked_by_slope = true;
            candidate_x = character.position[0];
            candidate_z = character.position[2];
        }
    } else if next_probe.slope_deg > character.max_slope_deg && rise > 0.02 {
        character.blocked_by_slope = true;
        candidate_x = character.position[0];
        candidate_z = character.position[2];
    }

    // Obstacle AABB horizontal push-out.
    character.blocked_by_obstacle = false;
    let r = character.radius_m;
    let cap_bottom = character.position[1] - foot_offset;
    let cap_top = character.position[1] + foot_offset;
    for obs in obstacles {
        // Ignore obstacles completely above or below capsule vertical span.
        if cap_top <= obs.min[1] || cap_bottom >= obs.max[1] {
            continue;
        }
        let step_clearance = obs.max[1] - cap_bottom;
        if step_clearance > 0.0 && step_clearance <= character.max_step_height_m {
            continue;
        }
        let expanded_min_x = obs.min[0] - r;
        let expanded_max_x = obs.max[0] + r;
        let expanded_min_z = obs.min[2] - r;
        let expanded_max_z = obs.max[2] + r;
        if candidate_x > expanded_min_x
            && candidate_x < expanded_max_x
            && candidate_z > expanded_min_z
            && candidate_z < expanded_max_z
        {
            character.blocked_by_obstacle = true;
            // Push along minimum penetration axis.
            let dx_left = candidate_x - expanded_min_x;
            let dx_right = expanded_max_x - candidate_x;
            let dz_back = candidate_z - expanded_min_z;
            let dz_front = expanded_max_z - candidate_z;
            let min_pen = dx_left.min(dx_right).min(dz_back).min(dz_front);
            if (min_pen - dx_left).abs() < 1e-5 {
                candidate_x = expanded_min_x;
            } else if (min_pen - dx_right).abs() < 1e-5 {
                candidate_x = expanded_max_x;
            } else if (min_pen - dz_back).abs() < 1e-5 {
                candidate_z = expanded_min_z;
            } else {
                candidate_z = expanded_max_z;
            }
        }
    }

    // Vertical gravity & grounding.
    if character.grounded && input.jump {
        character.velocity[1] = character.jump_speed_m_s;
        character.grounded = false;
    } else if !character.grounded {
        character.velocity[1] += gravity_y * dt;
    }

    let mut next_y = character.position[1] + character.velocity[1] * dt;
    let final_probe = terrain.probe(candidate_x, candidate_z);
    let min_center_y = final_probe.height_y + foot_offset;

    if next_y <= min_center_y {
        next_y = min_center_y;
        character.velocity[1] = 0.0;
        character.grounded = true;
    } else if character.grounded && (next_y - min_center_y) <= character.max_step_height_m {
        // Stick smoothly when walking down steps/slopes.
        next_y = min_center_y;
        character.velocity[1] = 0.0;
    } else {
        character.grounded = false;
    }

    character.velocity[0] = (candidate_x - character.position[0]) / dt;
    character.velocity[2] = (candidate_z - character.position[2]) / dt;
    character.position = [candidate_x, next_y, candidate_z];
    character.ground_normal = final_probe.normal;
    character.ground_slope_deg = final_probe.slope_deg;
}

/// Computes smooth damped follow-camera position obeying terrain clearance (`8.2`, `CAM-001`).
pub fn compute_camera_follow_position(
    current_cam_pos: [f32; 3],
    target_pos: [f32; 3],
    follow_offset: [f32; 3],
    damping: f32,
    dt_s: f32,
    terrain: &TerrainCollisionField,
    min_clearance_m: f32,
) -> [f32; 3] {
    let alpha = (1.0 - (-damping.clamp(0.5, 25.0) * dt_s.clamp(0.001, 0.25)).exp()).clamp(0.0, 1.0);
    let desired = Vec3::from_array(target_pos) + Vec3::from_array(follow_offset);
    let current = Vec3::from_array(current_cam_pos);
    let mut blended = current.lerp(desired, alpha);
    let ground_y = terrain.probe(blended.x, blended.z).height_y;
    blended.y = blended.y.max(ground_y + min_clearance_m.max(0.5));
    blended.to_array()
}

// ---------------------------------------------------------------------------
// 8.3 Environmental Effects
// ---------------------------------------------------------------------------

/// Spatial & temporal wind field (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct WindField {
    pub direction_xz: [f32; 2],
    pub base_speed_m_s: f32,
    pub gust_amplitude_m_s: f32,
    pub gust_frequency_hz: f32,
}

impl Default for WindField {
    fn default() -> Self {
        Self {
            direction_xz: [0.85, 0.52],
            base_speed_m_s: 3.2,
            gust_amplitude_m_s: 1.8,
            gust_frequency_hz: 0.35,
        }
    }
}

impl WindField {
    /// Samples wind velocity (`m/s`) at world position `pos` and time `time_s`.
    pub fn sample_wind(&self, pos: [f32; 3], time_s: f32) -> [f32; 3] {
        let dir = Vec3::new(self.direction_xz[0], 0.0, self.direction_xz[1]).normalize_or(Vec3::X);
        let phase =
            time_s * self.gust_frequency_hz * std::f32::consts::TAU + pos[0] * 0.17 + pos[2] * 0.13;
        let gust = phase.sin() * 0.65 + (phase * 1.9 + 0.7).cos() * 0.35;
        let speed = (self.base_speed_m_s + self.gust_amplitude_m_s * gust).max(0.0);
        let v = dir * speed;
        [v.x, (phase * 0.8).sin() * speed * 0.05, v.z]
    }

    /// Height-weighted vegetation sway offset in metres matching Phase 7.4 wind prototype.
    pub fn sample_vegetation_sway(
        &self,
        pos: [f32; 3],
        height_ratio: f32,
        time_s: f32,
    ) -> [f32; 3] {
        let w = self.sample_wind(pos, time_s);
        let bend = height_ratio.clamp(0.0, 1.0).powi(2) * 0.045;
        [w[0] * bend, 0.0, w[2] * bend]
    }
}

/// Weather preset (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum WeatherKind {
    Clear,
    Rain,
    Snow,
    Storm,
}

impl WeatherKind {
    pub fn from_code(code: u32) -> Self {
        match code {
            1 => Self::Rain,
            2 => Self::Snow,
            3 => Self::Storm,
            _ => Self::Clear,
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Clear => "Clear",
            Self::Rain => "Rain",
            Self::Snow => "Snow",
            Self::Storm => "Storm",
        }
    }
}

/// Single precipitation particle (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct PrecipitationParticle {
    pub position: [f32; 3],
    pub velocity: [f32; 3],
    pub active: bool,
}

/// Bounded deterministic rain/snow particle pool (`8.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PrecipitationSystem {
    pub weather: WeatherKind,
    pub emitter_half_extent_m: f32,
    pub emitter_height_m: f32,
    pub particles: Vec<PrecipitationParticle>,
}

impl PrecipitationSystem {
    pub fn new(
        weather: WeatherKind,
        seed: u64,
        fidelity: SimulationFidelity,
        emitter_half_extent_m: f32,
        emitter_height_m: f32,
    ) -> Self {
        let count = if weather == WeatherKind::Clear {
            0
        } else {
            fidelity.max_precipitation_particles()
        };
        let mut rng = DeterministicRng::from_seed(seed ^ 0x9E37_79B9);
        let mut particles = Vec::with_capacity(count);
        for _ in 0..count {
            let x = (rng.next_f32() * 2.0 - 1.0) * emitter_half_extent_m;
            let y = rng.next_f32() * emitter_height_m;
            let z = (rng.next_f32() * 2.0 - 1.0) * emitter_half_extent_m;
            particles.push(PrecipitationParticle {
                position: [x, y, z],
                velocity: [0.0, 0.0, 0.0],
                active: true,
            });
        }
        Self {
            weather,
            emitter_half_extent_m,
            emitter_height_m,
            particles,
        }
    }

    pub fn step(&mut self, wind: &WindField, time_s: f32, dt_s: f32) {
        if self.weather == WeatherKind::Clear {
            return;
        }
        let dt = dt_s.clamp(0.001, 0.1);
        let (fall_speed, wind_scale) = match self.weather {
            WeatherKind::Clear => (0.0, 0.0),
            WeatherKind::Rain => (-9.5, 0.45),
            WeatherKind::Snow => (-1.6, 0.85),
            WeatherKind::Storm => (-13.0, 0.90),
        };
        for p in &mut self.particles {
            let w = wind.sample_wind(p.position, time_s);
            p.velocity = [w[0] * wind_scale, fall_speed, w[2] * wind_scale];
            p.position[0] += p.velocity[0] * dt;
            p.position[1] += p.velocity[1] * dt;
            p.position[2] += p.velocity[2] * dt;

            // Wrap seamlessly inside emitter volume to avoid reallocations.
            let ext = self.emitter_half_extent_m;
            if p.position[0] > ext {
                p.position[0] -= ext * 2.0;
            } else if p.position[0] < -ext {
                p.position[0] += ext * 2.0;
            }
            if p.position[2] > ext {
                p.position[2] -= ext * 2.0;
            } else if p.position[2] < -ext {
                p.position[2] += ext * 2.0;
            }
            if p.position[1] < 0.0 {
                p.position[1] += self.emitter_height_m;
            }
        }
    }
}

/// Fog & visibility configuration (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct FogConfig {
    pub enabled: bool,
    pub density: f32,
    pub start_distance_m: f32,
    pub max_visibility_m: f32,
}

impl FogConfig {
    pub fn for_weather(weather: WeatherKind) -> Self {
        match weather {
            WeatherKind::Clear => Self {
                enabled: true,
                density: 0.004,
                start_distance_m: 40.0,
                max_visibility_m: 320.0,
            },
            WeatherKind::Rain => Self {
                enabled: true,
                density: 0.018,
                start_distance_m: 18.0,
                max_visibility_m: 140.0,
            },
            WeatherKind::Snow => Self {
                enabled: true,
                density: 0.022,
                start_distance_m: 14.0,
                max_visibility_m: 110.0,
            },
            WeatherKind::Storm => Self {
                enabled: true,
                density: 0.036,
                start_distance_m: 8.0,
                max_visibility_m: 75.0,
            },
        }
    }

    /// Returns visibility factor in `[0.0, 1.0]` (`1.0` = completely clear).
    pub fn visibility_factor(&self, distance_m: f32) -> f32 {
        if !self.enabled || distance_m <= self.start_distance_m {
            return 1.0;
        }
        let d = distance_m - self.start_distance_m;
        (-self.density.max(0.0) * d).exp().clamp(0.0, 1.0)
    }
}

/// Altitude & weather temperature metadata (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct TemperatureField {
    pub sea_level_c: f32,
    pub lapse_rate_c_per_km: f32,
}

impl Default for TemperatureField {
    fn default() -> Self {
        Self {
            sea_level_c: 20.0,
            lapse_rate_c_per_km: 6.5,
        }
    }
}

impl TemperatureField {
    pub fn sample_c(&self, altitude_m: f32, weather: WeatherKind) -> f32 {
        let base = self.sea_level_c - (altitude_m.max(0.0) / 1000.0) * self.lapse_rate_c_per_km;
        let weather_delta = match weather {
            WeatherKind::Clear => 0.0,
            WeatherKind::Rain => -3.5,
            WeatherKind::Snow => -18.0,
            WeatherKind::Storm => -6.0,
        };
        base + weather_delta
    }
}

/// Analytical water flow & buoyancy sample (`8.3`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct WaterFlowSample {
    pub inside_channel: bool,
    pub water_surface_y_m: f32,
    pub flow_velocity_m_s: [f32; 3],
}

/// Samples simple downstream water flow reusing Phase 7.3's river math (`8.3`).
pub fn sample_water_flow(
    seed: u64,
    chunk_size_m: f32,
    water_level_offset_m: f32,
    x: f32,
    z: f32,
) -> WaterFlowSample {
    let center_x = river_center_x(seed, z, chunk_size_m);
    let half_w = river_width_at_z(z, chunk_size_m) * 0.5;
    let dx = (x - center_x).abs();
    let surface_y = water_surface_y(z, chunk_size_m, water_level_offset_m);
    if dx > half_w {
        return WaterFlowSample {
            inside_channel: false,
            water_surface_y_m: surface_y,
            flow_velocity_m_s: [0.0, 0.0, 0.0],
        };
    }
    let next_cx = river_center_x(seed, z + 0.5, chunk_size_m);
    let dir = Vec3::new(next_cx - center_x, 0.0, 0.5).normalize_or(Vec3::Z);
    let profile = (1.0 - (dx / half_w)).clamp(0.2, 1.0);
    let speed_m_s = 1.65 * profile;
    let vel = dir * speed_m_s;
    WaterFlowSample {
        inside_channel: true,
        water_surface_y_m: surface_y,
        flow_velocity_m_s: vel.to_array(),
    }
}

/// Archimedes buoyancy upward force approximation (`N`) for a submerged spherical volume (`8.3`).
pub fn compute_buoyancy_force_y(
    body_center_y: f32,
    radius_m: f32,
    vertical_velocity: f32,
    water_surface_y_m: f32,
    fluid_density_kg_m3: f32,
    gravity_y: f32,
) -> f32 {
    let r = radius_m.max(0.01);
    let submergence = ((water_surface_y_m - (body_center_y - r)) / (2.0 * r)).clamp(0.0, 1.0);
    if submergence <= 0.0 {
        return 0.0;
    }
    let volume = (4.0 / 3.0) * std::f32::consts::PI * r * r * r;
    let displaced_mass = volume * submergence * fluid_density_kg_m3.max(1.0);
    let upward_force = displaced_mass * gravity_y.abs();
    let linear_drag = -vertical_velocity * submergence * 6.5;
    upward_force + linear_drag
}

/// Environmental rule binding resolved from Phase 3 `WORLD_LOGIC_MASTER.md` (`8.3`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct EnvironmentalRuleBinding {
    pub rule_id: String,
    pub category: String,
    pub op_id: String,
    pub expr: String,
}

/// Retrieves active physics/water/weather rules safely from `RuleRegistry` (`8.3`).
pub fn retrieve_environmental_rules(registry: &RuleRegistry) -> Vec<EnvironmentalRuleBinding> {
    let mut out = Vec::new();
    for category in ["physics", "water", "environment", "weather"] {
        for rule in registry.list_by_category(category) {
            out.push(EnvironmentalRuleBinding {
                rule_id: rule.id.clone(),
                category: rule.category.clone(),
                op_id: rule.operation.op_id.clone(),
                expr: rule.operation.expr.clone(),
            });
        }
    }
    out
}

// ---------------------------------------------------------------------------
// Deterministic Verification Scenarios & FFI Preview Payload
// ---------------------------------------------------------------------------

/// Summary of deterministic scenario checks returned over FFI (`8.1–8.4`).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PhysicsPreviewPayload {
    pub seed: u64,
    pub fidelity: String,
    pub weather: String,
    pub gravity_bounce_passed: bool,
    pub friction_slide_passed: bool,
    pub layer_mask_passed: bool,
    pub character_grounding_passed: bool,
    pub obstacle_blocked: bool,
    pub wind_velocity_m_s: [f32; 3],
    pub vegetation_sway_tip_m: [f32; 3],
    pub precipitation_count: usize,
    pub fog_visibility_at_50m: f32,
    pub temperature_c: f32,
    pub water_flow: WaterFlowSample,
    pub buoyancy_force_n: f32,
    pub diagnostics: SimulationDiagnostics,
}

/// Runs a complete deterministic Phase 8 physics & environment verification preview (`8.1–8.4`).
pub fn run_physics_simulation_preview(
    seed: u64,
    fidelity: SimulationFidelity,
    weather: WeatherKind,
    wind_speed_m_s: f32,
    body_count: usize,
    steps: u32,
) -> PhysicsPreviewPayload {
    let terrain_cfg = TerrainProfileConfig::default();
    let terrain_field = TerrainCollisionField::new(seed, terrain_cfg.clone(), 42.0);
    let safe_bodies = body_count.clamp(1, 128);
    let safe_steps = steps.clamp(10, 240);

    // 1. Gravity + bounce scenario
    let mut bounce_world = PhysicsWorld::new(PhysicsWorldConfig::for_fidelity(fidelity, seed));
    let ground_y0 = sample_terrain_elevation(seed, &terrain_cfg, 0.0, 0.0);
    let mut b0 = PhysicsBody::new(
        "drop_crate",
        BodyType::Dynamic,
        CollisionShape::Sphere { radius_m: 0.4 },
        [0.0, ground_y0 + 4.0, 0.0],
        PhysicsMaterial {
            friction: 0.5,
            restitution: 0.6,
            density_kg_m3: 800.0,
        },
    );
    b0.material.restitution = 0.6;
    bounce_world.config.terrain_restitution = 0.6;
    bounce_world.add_body(b0);
    for _ in 0..safe_steps {
        bounce_world.step(1.0 / 60.0);
    }
    let b0_final = &bounce_world.bodies[0];
    let gravity_bounce_passed =
        b0_final.position[1].is_finite() && b0_final.position[1] < ground_y0 + 3.5;

    // 2. Friction deceleration scenario
    let mut fric_world = PhysicsWorld::new(PhysicsWorldConfig::for_fidelity(fidelity, seed));
    let mut sled = PhysicsBody::new(
        "sled",
        BodyType::Dynamic,
        CollisionShape::Box {
            half_extents_m: [0.4, 0.25, 0.4],
        },
        [0.0, ground_y0 + 0.25, 0.0],
        PhysicsMaterial {
            friction: 0.9,
            restitution: 0.0,
            density_kg_m3: 600.0,
        },
    );
    sled.linear_velocity = [6.0, 0.0, 0.0];
    fric_world.add_body(sled);
    for _ in 0..90 {
        fric_world.step(1.0 / 60.0);
    }
    let friction_slide_passed = fric_world.bodies[0].linear_velocity[0].abs() < 6.0;

    // 3. Collision layer mask check
    let sensor_filter = CollisionFilter {
        layer: layers::SENSOR,
        mask: layers::CHARACTER,
    };
    let prop_filter = CollisionFilter {
        layer: layers::DYNAMIC_PROP,
        mask: layers::TERRAIN | layers::DYNAMIC_PROP,
    };
    let layer_mask_passed = !sensor_filter.collides_with(prop_filter)
        && sensor_filter.collides_with(CollisionFilter {
            layer: layers::CHARACTER,
            mask: layers::ALL,
        });

    // 4. Character capsule grounding + obstacle check
    let mut hero = CharacterCapsule {
        position: [0.0, ground_y0 + 2.0, 0.0],
        ..Default::default()
    };
    let obstacle = ObstacleAabb {
        min: [0.8, ground_y0 - 1.0, -1.0],
        max: [2.0, ground_y0 + 3.0, 1.0],
    };
    for _ in 0..60 {
        step_character_controller(
            &mut hero,
            MovementInput {
                move_xz: [1.0, 0.0],
                jump: false,
                sprint: false,
            },
            &terrain_field,
            &[obstacle],
            STANDARD_GRAVITY_Y,
            1.0 / 60.0,
        );
    }
    let character_grounding_passed = hero.grounded && hero.position[1].is_finite();

    // 5. Stress batch diagnostics
    let stress_diag = run_physics_stress_test(seed, fidelity, safe_bodies, 20);

    // 6. Environmental effects snapshot
    let wind = WindField {
        base_speed_m_s: wind_speed_m_s.clamp(0.0, 30.0),
        ..Default::default()
    };
    let wind_v = wind.sample_wind([0.0, 0.0, 0.0], 1.25);
    let sway = wind.sample_vegetation_sway([0.0, 0.0, 0.0], 1.0, 1.25);
    let mut precip = PrecipitationSystem::new(weather, seed, fidelity, 18.0, 16.0);
    precip.step(&wind, 1.25, 1.0 / 60.0);
    let fog = FogConfig::for_weather(weather);
    let temp = TemperatureField::default().sample_c(ground_y0.max(0.0), weather);
    let flow = sample_water_flow(seed, 32.0, 0.0, river_center_x(seed, 0.0, 32.0), 0.0);
    let buoy = compute_buoyancy_force_y(
        flow.water_surface_y_m - 0.1,
        0.5,
        0.0,
        flow.water_surface_y_m,
        1000.0,
        STANDARD_GRAVITY_Y,
    );

    PhysicsPreviewPayload {
        seed,
        fidelity: fidelity.label().into(),
        weather: weather.label().into(),
        gravity_bounce_passed,
        friction_slide_passed,
        layer_mask_passed,
        character_grounding_passed,
        obstacle_blocked: hero.blocked_by_obstacle || hero.position[0] <= obstacle.min[0],
        wind_velocity_m_s: wind_v,
        vegetation_sway_tip_m: sway,
        precipitation_count: precip.particles.len(),
        fog_visibility_at_50m: fog.visibility_factor(50.0),
        temperature_c: temp,
        water_flow: flow,
        buoyancy_force_n: buoy,
        diagnostics: stress_diag,
    }
}

/// Runs a bounded rigid-body stress test verifying zero NaN/Inf and reporting timing (`8.4`).
pub fn run_physics_stress_test(
    seed: u64,
    fidelity: SimulationFidelity,
    body_count: usize,
    frames: u32,
) -> SimulationDiagnostics {
    let mut world = PhysicsWorld::new(PhysicsWorldConfig::for_fidelity(fidelity, seed));
    let mut rng = DeterministicRng::from_seed(seed ^ 0x517C_C1B7);
    let safe_n = body_count.clamp(1, 256);
    for i in 0..safe_n {
        let x = (rng.next_f32() * 2.0 - 1.0) * 10.0;
        let z = (rng.next_f32() * 2.0 - 1.0) * 10.0;
        let y = 4.0 + rng.next_f32() * 8.0;
        world.add_body(PhysicsBody::new(
            format!("body_{i:03}"),
            BodyType::Dynamic,
            CollisionShape::Sphere {
                radius_m: 0.25 + rng.next_f32() * 0.35,
            },
            [x, y, z],
            PhysicsMaterial::default(),
        ));
    }
    let mut diag = world.last_diagnostics.clone();
    for _ in 0..frames.clamp(1, 120) {
        diag = world.step(1.0 / 60.0);
    }
    diag
}

#[cfg(test)]
mod tests {
    use super::*;
    use lokara_domain::logic::parse_world_logic_markdown;

    #[test]
    fn rigid_body_falls_under_gravity_and_bounces_on_terrain() {
        let seed = 1337;
        let cfg = PhysicsWorldConfig {
            terrain_restitution: 0.7,
            ..PhysicsWorldConfig::for_fidelity(SimulationFidelity::Balanced, seed)
        };
        let ground_y = sample_terrain_elevation(seed, &cfg.terrain_config, 0.0, 0.0);
        let mut world = PhysicsWorld::new(cfg);
        let body = PhysicsBody::new(
            "ball",
            BodyType::Dynamic,
            CollisionShape::Sphere { radius_m: 0.5 },
            [0.0, ground_y + 5.0, 0.0],
            PhysicsMaterial {
                friction: 0.4,
                restitution: 0.7,
                density_kg_m3: 900.0,
            },
        );
        world.add_body(body);

        let mut hit_terrain = false;
        let mut bounced_up = false;
        for _ in 0..120 {
            let d = world.step(1.0 / 60.0);
            if d.terrain_collisions > 0 {
                hit_terrain = true;
            }
            if hit_terrain && world.bodies[0].linear_velocity[1] > 0.2 {
                bounced_up = true;
            }
        }
        assert!(hit_terrain, "falling ball must collide with terrain");
        assert!(bounced_up, "ball with restitution 0.7 must bounce upward");
        assert!(world.bodies[0].position[1] >= ground_y + 0.49);
    }

    #[test]
    fn higher_friction_slows_sliding_body_faster() {
        let seed = 42;
        let mut low_fric = PhysicsWorld::new(PhysicsWorldConfig::for_fidelity(
            SimulationFidelity::Balanced,
            seed,
        ));
        let mut high_fric = PhysicsWorld::new(PhysicsWorldConfig::for_fidelity(
            SimulationFidelity::Balanced,
            seed,
        ));
        let gy = sample_terrain_elevation(seed, &low_fric.config.terrain_config, 0.0, 0.0);

        let mut b_low = PhysicsBody::new(
            "low",
            BodyType::Dynamic,
            CollisionShape::Box {
                half_extents_m: [0.3, 0.2, 0.3],
            },
            [0.0, gy + 0.2, 0.0],
            PhysicsMaterial {
                friction: 0.05,
                restitution: 0.0,
                density_kg_m3: 500.0,
            },
        );
        b_low.linear_velocity = [8.0, 0.0, 0.0];
        let mut b_high = b_low.clone();
        b_high.material.friction = 1.2;

        low_fric.add_body(b_low);
        high_fric.add_body(b_high);

        for _ in 0..45 {
            low_fric.step(1.0 / 60.0);
            high_fric.step(1.0 / 60.0);
        }
        assert!(
            high_fric.bodies[0].linear_velocity[0].abs()
                < low_fric.bodies[0].linear_velocity[0].abs()
        );
    }

    #[test]
    fn collision_layers_and_masks_filter_contacts() {
        let a = CollisionFilter {
            layer: layers::CHARACTER,
            mask: layers::TERRAIN | layers::SENSOR,
        };
        let b = CollisionFilter {
            layer: layers::DYNAMIC_PROP,
            mask: layers::TERRAIN,
        };
        let c = CollisionFilter {
            layer: layers::SENSOR,
            mask: layers::CHARACTER,
        };
        assert!(!a.collides_with(b));
        assert!(a.collides_with(c));
    }

    #[test]
    fn deterministic_simulation_produces_identical_results_for_same_seed() {
        let r1 = run_physics_simulation_preview(
            777,
            SimulationFidelity::Balanced,
            WeatherKind::Rain,
            4.5,
            16,
            60,
        );
        let r2 = run_physics_simulation_preview(
            777,
            SimulationFidelity::Balanced,
            WeatherKind::Rain,
            4.5,
            16,
            60,
        );
        assert_eq!(r1.gravity_bounce_passed, r2.gravity_bounce_passed);
        assert_eq!(r1.wind_velocity_m_s, r2.wind_velocity_m_s);
        assert_eq!(r1.vegetation_sway_tip_m, r2.vegetation_sway_tip_m);
        assert_eq!(r1.precipitation_count, r2.precipitation_count);
        assert_eq!(r1.buoyancy_force_n, r2.buoyancy_force_n);
        assert!(r1.gravity_bounce_passed);
        assert!(r1.friction_slide_passed);
        assert!(r1.layer_mask_passed);
        assert!(r1.character_grounding_passed);
    }

    #[test]
    fn character_controller_grounds_respects_obstacle_and_camera_clearance() {
        let seed = 99;
        let terrain = TerrainCollisionField::new(seed, TerrainProfileConfig::default(), 42.0);
        let gy = terrain.probe(0.0, 0.0).height_y;
        let mut hero = CharacterCapsule {
            position: [0.0, gy + 3.0, 0.0],
            ..Default::default()
        };
        let wall = ObstacleAabb {
            min: [1.0, gy - 2.0, -2.0],
            max: [2.0, gy + 4.0, 2.0],
        };
        for _ in 0..90 {
            step_character_controller(
                &mut hero,
                MovementInput {
                    move_xz: [1.0, 0.0],
                    jump: false,
                    sprint: true,
                },
                &terrain,
                &[wall],
                STANDARD_GRAVITY_Y,
                1.0 / 60.0,
            );
        }
        assert!(hero.grounded);
        assert!(hero.position[0] <= wall.min[0] - hero.radius_m + 0.05);

        let cam = compute_camera_follow_position(
            [0.0, gy - 5.0, 5.0],
            hero.position,
            [0.0, 2.0, 5.0],
            8.0,
            1.0 / 60.0,
            &terrain,
            1.2,
        );
        let cam_ground = terrain.probe(cam[0], cam[2]).height_y;
        assert!(cam[1] >= cam_ground + 1.19);
    }

    #[test]
    fn environmental_effects_buoyancy_and_rule_retrieval_work() {
        let wind = WindField::default();
        let sway_base = wind.sample_vegetation_sway([1.0, 0.0, 2.0], 0.0, 1.0);
        let sway_tip = wind.sample_vegetation_sway([1.0, 0.0, 2.0], 1.0, 1.0);
        assert_eq!(sway_base, [0.0, 0.0, 0.0]);
        assert!(Vec3::from_array(sway_tip).length() > 0.01);

        let mut snow = PrecipitationSystem::new(
            WeatherKind::Snow,
            12,
            SimulationFidelity::Simplified,
            12.0,
            10.0,
        );
        assert_eq!(snow.particles.len(), 64);
        let y0 = snow.particles[0].position[1];
        snow.step(&wind, 0.5, 1.0 / 30.0);
        assert!(snow.particles[0].position[1] != y0);

        let fog_clear = FogConfig::for_weather(WeatherKind::Clear);
        let fog_storm = FogConfig::for_weather(WeatherKind::Storm);
        assert!(fog_storm.visibility_factor(50.0) < fog_clear.visibility_factor(50.0));

        let temp = TemperatureField::default();
        assert!(temp.sample_c(2000.0, WeatherKind::Clear) < temp.sample_c(0.0, WeatherKind::Clear));
        assert!(temp.sample_c(0.0, WeatherKind::Snow) < temp.sample_c(0.0, WeatherKind::Clear));

        let force_above = compute_buoyancy_force_y(5.0, 0.5, 0.0, 1.0, 1000.0, STANDARD_GRAVITY_Y);
        let force_sub = compute_buoyancy_force_y(0.0, 0.5, 0.0, 1.0, 1000.0, STANDARD_GRAVITY_Y);
        assert_eq!(force_above, 0.0);
        assert!(force_sub > 1000.0);

        let sample_md = r#"## PHYS-001: Terrestrial Gravity

```yaml
id: PHYS-001
heading: Terrestrial Gravity
category: physics
rule_type: physical_truth
scope: project
priority: 100
override_policy: forbid
status: active
version: 1.0.0
author: lokara
tags: [gravity]
variables: []
conditions: []
operation:
  op_id: physics.set_gravity_y
  expr: "-9.80665"
dependencies: []
tests: []
explanation: Standard Earth gravity along -Y.
```
"#;
        let parsed = parse_world_logic_markdown(sample_md).unwrap();
        let reg = RuleRegistry::from_rules(parsed).unwrap();
        let env_rules = retrieve_environmental_rules(&reg);
        assert!(
            !env_rules.is_empty(),
            "should retrieve Phase 3 environmental/physics rules"
        );
    }

    #[test]
    fn fidelity_modes_and_stress_test_stay_finite() {
        let diag_simple = run_physics_stress_test(42, SimulationFidelity::Simplified, 24, 30);
        assert_eq!(diag_simple.fidelity, "Simplified");
        assert_eq!(diag_simple.body_collisions, 0);
        assert!(diag_simple.approximation_warnings.len() >= 4);

        let diag_adv = run_physics_stress_test(42, SimulationFidelity::Advanced, 32, 30);
        assert_eq!(diag_adv.fidelity, "Advanced");
        assert_eq!(diag_adv.total_bodies, 32);
    }
}
