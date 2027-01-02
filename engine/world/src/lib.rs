//! Procedural generation.
//!
//! Every generator is a pure function of its settings and seed. Trigonometry
//! comes from `libm`, not from the phone's own library, so two phones build
//! the same world to the last bit. The shot cache depends on this.

pub mod clearing;
pub mod clouds;
pub mod kit;
pub mod noise;
pub mod plants;
pub mod rock;
pub mod shape_file;
pub mod sky;
pub mod terrain;
pub mod test_pictures;
