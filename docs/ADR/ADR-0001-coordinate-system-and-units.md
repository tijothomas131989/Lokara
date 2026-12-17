# ADR-0001: Coordinate System, Units, and Precision Policy

- **Status:** Accepted (Phase 0)
- **Date:** 2026-12-17

## Decision

LOKARA standardizes all internal domain, math, physics, procedural generation, scene graph, camera, and renderer calculations on:

- **Distance unit:** Metres (`1.0` = `1 m`)
- **Time unit:** Seconds (`s`)
- **Internal angles:** Radians (`rad`) — converted to degrees only at UI display/input boundaries
- **Coordinate handedness & axes:** **Right-Handed, `+Y` Up, `-Z` Forward, `+X` Right**
- **Floating-point precision:** `f32` for GPU buffers and local mesh vertices; `f64` for world-space territory/chunk origins and time accumulators (camera-relative rendering to avoid jitter at large world scales).

## Rationale

Right-Handed `+Y` Up / `-Z` Forward matches **Google Filament**, **glTF 2.0**, **`glam`**, and **`rapier3d`** defaults, eliminating per-frame axis-swizzling bugs between procedural generation, physics, and rendering.

## Boundary Conversions

- **3D Printing Export (STL / 3MF):** Many desktop slicers expect `+Z` Up and millimetres (`mm`). The `lokara_adapters::export::print` pipeline applies an explicit, deterministic scale (`* 1000.0` for m→mm or configured print scale) and optional `+Y`→`+Z` rotation solely at export time, preserving internal scene coordinates untouched.
