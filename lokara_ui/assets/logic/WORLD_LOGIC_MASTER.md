# LOKARA Master World Logic Specification

> **Schema Version:** `1.0`  
> **Authority:** Single authoritative rule library for LOKARA. Packaged read-only as a seed asset and copied to writable storage on first launch.  
> **Safety Notice:** Markdown rules describe declarative parameters, formulas, and allowlisted Rust engine operations. No arbitrary shell, filesystem, or native code may be executed from this file.

---

## Rule Scope Hierarchy

1. `core_physical` — Fundamental physical constraints (cannot be silently overridden by lower scopes)
2. `engine` — Engine invariants & numeric bounds
3. `project` — Project-wide world rules
4. `scene` — Scene-level rules
5. `object` — Per-object rules
6. `temporary_preview` — Non-persistent preview overrides

---

## PHYS-001: Standard Terrestrial Gravity

```yaml
id: PHYS-001
heading: Standard Terrestrial Gravity
category: physics
rule_type: physical_truth
scope: core_physical
priority: 100
override_policy: explicit_approval_only
status: active
version: 1.0.0
author: lokara_core_seed
tags: [gravity, physics, rigid_body]
variables:
  gravity_mps2:
    type: float
    unit: m/s^2
    default: -9.80665
    min: -50.0
    max: 0.0
conditions:
  - field: environment.gravity_mode
    op: eq
    value: terrestrial
operation:
  op_id: physics.set_gravity_y
  expr: "gravity_mps2"
dependencies: []
tests:
  - name: default_earth_gravity
    inputs:
      environment.gravity_mode: terrestrial
      gravity_mps2: -9.80665
    expected:
      gravity_y: -9.80665
```

Applies standard downward terrestrial gravitational acceleration along the world `-Y` axis in metres per second squared.

---

## TERR-001: Tree Placement Slope Limit

```yaml
id: TERR-001
heading: Tree Placement Slope Limit
category: vegetation
rule_type: simulation_approximation
scope: project
priority: 60
override_policy: allow_conditional
status: active
version: 1.0.0
author: lokara_core_seed
tags: [vegetation, terrain, slope, forest]
variables:
  max_tree_slope_deg:
    type: float
    unit: deg
    default: 38.0
    min: 5.0
    max: 75.0
conditions:
  - field: terrain.slope_deg
    op: lte
    value: 38.0
operation:
  op_id: scatter.allow_vegetation
  expr: "terrain.slope_deg <= max_tree_slope_deg"
dependencies: [PHYS-001]
tests:
  - name: gentle_slope_allows_tree
    inputs:
      terrain.slope_deg: 22.0
      max_tree_slope_deg: 38.0
    expected:
      allowed: true
  - name: cliff_blocks_tree
    inputs:
      terrain.slope_deg: 64.0
      max_tree_slope_deg: 38.0
    expected:
      allowed: false
```

Prevents trees from spawning on sheer cliff faces by restricting default tree scatter to slopes at or below 38 degrees.

---

## WATR-001: River Flow Downhill Gradient

```yaml
id: WATR-001
heading: River Flow Downhill Gradient
category: water
rule_type: physical_truth
scope: core_physical
priority: 95
override_policy: explicit_approval_only
status: active
version: 1.0.0
author: lokara_core_seed
tags: [water, river, waterfall, flow]
variables:
  min_drop_m:
    type: float
    unit: m
    default: 0.01
    min: 0.0
    max: 100.0
conditions:
  - field: water.type
    op: eq
    value: river
operation:
  op_id: water.validate_downhill
  expr: "elevation_start - elevation_end >= min_drop_m"
dependencies: [PHYS-001]
tests:
  - name: downhill_river_valid
    inputs:
      water.type: river
      elevation_start: 120.0
      elevation_end: 45.0
      min_drop_m: 0.01
    expected:
      valid: true
```

Ensures river paths follow non-ascending terrain elevations toward lower basins or waterfall drops.

---

## CAM-001: Camera Ground & Geometry Clearance

```yaml
id: CAM-001
heading: Camera Ground & Geometry Clearance
category: cinematography
rule_type: engine_constraint
scope: engine
priority: 90
override_policy: forbid
status: active
version: 1.0.0
author: lokara_core_seed
tags: [camera, viewport, collision]
variables:
  min_clearance_m:
    type: float
    unit: m
    default: 0.35
    min: 0.1
    max: 5.0
conditions:
  - field: camera.collision_enabled
    op: eq
    value: true
operation:
  op_id: camera.enforce_clearance
  expr: "max(camera_y, terrain_y + min_clearance_m)"
dependencies: []
tests:
  - name: clamp_below_ground_camera
    inputs:
      camera.collision_enabled: true
      camera_y: 9.8
      terrain_y: 10.0
      min_clearance_m: 0.35
    expected:
      clamped_y: 10.35
```

Prevents cameras from clipping beneath terrain surfaces during orbit, follow, or spline transitions.

---

## EXPT-001: 3D Print Watertight Manifold Gate

```yaml
id: EXPT-001
heading: 3D Print Watertight Manifold Gate
category: export_print
rule_type: engine_constraint
scope: engine
priority: 100
override_policy: forbid
status: active
version: 1.0.0
author: lokara_core_seed
tags: [export, stl, 3mf, print, manifold]
variables:
  min_wall_thickness_mm:
    type: float
    unit: mm
    default: 1.2
    min: 0.4
    max: 10.0
conditions:
  - field: export.target
    op: eq
    value: print_3d
operation:
  op_id: mesh.validate_printable
  expr: "is_watertight && is_manifold && wall_thickness_mm >= min_wall_thickness_mm"
dependencies: []
tests:
  - name: open_mesh_rejected
    inputs:
      export.target: print_3d
      is_watertight: false
      is_manifold: true
      wall_thickness_mm: 2.0
      min_wall_thickness_mm: 1.2
    expected:
      printable: false
```

Blocks STL/3MF export whenever a mesh has open boundaries, non-manifold edges, or walls thinner than the configured printable minimum.
