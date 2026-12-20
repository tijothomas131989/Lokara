#![forbid(unsafe_code)]

//! Pure deterministic domain layer for LOKARA.
//!
//! Contains zero I/O, zero platform/FFI dependencies, and zero AI runtime dependencies.

pub mod architecture_spec;
pub mod diagnostics_model;
pub mod director_contract;
pub mod geometry;
pub mod lifecycle;
pub mod logic;
pub mod math;
pub mod model_hub;
pub mod product_spec;
pub mod project;
pub mod references;
pub mod tech_investigations;
pub mod versioning;
