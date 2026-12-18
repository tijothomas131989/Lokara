# LOKARA Master World Logic Specification

> **Schema Version:** `1.0.0`  
> **Authority:** Single authoritative rule library for LOKARA. Packaged read-only as a seed asset and copied to writable storage on first launch.  
> **Safety Notice:** Markdown rules describe declarative parameters, formulas, and allowlisted Rust engine operations. No arbitrary shell, filesystem, or native code may be executed from this file.

---

## 1. Explanatory Introduction & Honest Limitations

### Introduction
`WORLD_LOGIC_MASTER.md` captures the physical laws, engine invariants, aesthetic defaults, and hardware safety limits that govern every world built inside LOKARA. Both local procedural generators and local specialist AI agents query relevant sections of this document rather than inventing conflicting magic constants.

### Honest Limitations
- Evaluates strictly pure declarative arithmetic & boolean comparisons (AST recursion depth <= 64); no loops, file I/O, network requests, or native code execution.
- Rules express bounded physical approximations and spatial invariants for real-time mobile generation rather than full CFD fluid dynamics or offline ray-traced path transport.
- Lower scopes (`project`, `scene`, `object`, `temporary_preview`) can never silently override `core_physical` or `engine` invariants; overriding requires explicit user approval and disjoint conditions.

---

## 2. Authoring Contract (Schema v1.0.0)

### Rule ID Convention
- Format: `UPPERCASE_PREFIX-NNN` (3–8 ASCII uppercase letters, hyphen, 3–4 digits), e.g., `PHYS-001`, `TERR-002`, `LIGHT-001`, `USER-001`.

### Category Taxonomy (`10` Valid Categories)
| Category | Domain Responsibility |
| :--- | :--- |
| `physics` | Gravity, rigid bodies, collision response & kinetic conservation |
| `terrain` | Heightfields, slope thresholds, valley drainage & rock strata |
| `vegetation` | Tree scatter density, slope caps & biome placement bounds |
| `water` | River downhill gradients, waterfalls, lakes & pool buoyancy |
| `cinematography` | Camera clearance, spline speed, focal lengths & framing |
| `character` | Locomotion speed bounds, foot-planting & joint angle caps |
| `lighting` | Sun elevation, golden hour color temperature & shadow contrast |
| `weather` | Valley mist opacity, waterfall spray height & wind sway |
| `export_print` | Manifold watertightness, wall thickness & video frame bounds |
| `performance` | RAM/thermal LOD scaling, draw-call & texture memory budgets |

### Rule Type Taxonomy
- `physical_truth`: Real-world physical laws (gravity, water downhill flow).
- `simulation_approximation`: Bounded heuristics keeping procedural worlds believable on mobile.
- `creative_override`: Artistic or story-specific adjustments within safe scope bounds.
- `engine_constraint`: Safety invariants protecting rendering, printing, and memory limits.

### 6-Tier Scope Hierarchy & Precedence
1. `core_physical` — Fundamental physical constraints (highest authority)
2. `engine` — Engine invariants & numeric bounds
3. `project` — Project-wide world rules
4. `scene` — Scene-level conditions & atmosphere
5. `object` — Per-object transforms or materials
6. `temporary_preview` — Non-persistent preview experiments (lowest authority)

### Priority, Override & Dependency Rules
- **Override Policies:** `forbid`, `explicit_approval_only`, `allow_conditional`, `allow_within_scope`.
- **Priority Resolution:** Higher scope tier always wins. Within equal scope, higher integer `priority` wins; identical priority requires explicit conflict resolution.
- **Dependencies:** `dependencies: [RULE-ID, ...]` must reference existing valid rules in the registry; missing dependencies fail validation.
- **Formulas, Units & Tests:** Allowed units: `m`, `m/s`, `m/s^2`, `deg`, `mm`, `s`, `ratio`, `bool`. Supported operators: `+`, `-`, `*`, `/`, `max()`, `<=`, `>=`, `&&`. Every curated rule declares deterministic `tests:` inputs & expected outcomes.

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

## TERR-002: Walkable Valley Path Grade Limit

```yaml
id: TERR-002
heading: Walkable Valley Path Grade Limit
category: terrain
rule_type: simulation_approximation
scope: project
priority: 65
override_policy: allow_conditional
status: active
version: 1.0.0
author: lokara_core_seed
tags: [terrain, trail, traveller, navigation]
variables:
  max_path_grade_deg:
    type: float
    unit: deg
    default: 26.0
    min: 2.0
    max: 45.0
conditions:
  - field: terrain.path_zone
    op: eq
    value: trail
operation:
  op_id: terrain.clamp_slope
  expr: "terrain.slope_deg <= max_path_grade_deg"
dependencies: [PHYS-001]
tests:
  - name: valley_trail_walkable
    inputs:
      terrain.slope_deg: 14.0
      max_path_grade_deg: 26.0
    expected:
      valid: true
```

Keeps generated woodland trails and foothills below navigable slope grades for bipedal travellers.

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

## CAM-002: Safe Comfort Field of View Range

```yaml
id: CAM-002
heading: Safe Comfort Field of View Range
category: cinematography
rule_type: engine_constraint
scope: project
priority: 70
override_policy: allow_within_scope
status: active
version: 1.0.0
author: lokara_core_seed
tags: [camera, fov, cinematography]
variables:
  min_fov_deg:
    type: float
    unit: deg
    default: 24.0
    min: 18.0
    max: 45.0
  max_fov_deg:
    type: float
    unit: deg
    default: 85.0
    min: 60.0
    max: 110.0
conditions:
  - field: camera.mode
    op: eq
    value: cinematic
operation:
  op_id: camera.fov_bounds
  expr: "camera_fov_deg >= min_fov_deg && camera_fov_deg <= max_fov_deg"
dependencies: [CAM-001]
tests:
  - name: standard_landscape_fov
    inputs:
      camera_fov_deg: 50.0
      min_fov_deg: 24.0
      max_fov_deg: 85.0
    expected:
      valid: true
```

Prevents extreme fisheye distortion or disorienting telephoto jitter on mobile screens.

---

## CHAR-001: Articulated Foot-Planting Ground Contact

```yaml
id: CHAR-001
heading: Articulated Foot-Planting Ground Contact
category: character
rule_type: physical_truth
scope: project
priority: 85
override_policy: explicit_approval_only
status: active
version: 1.0.0
author: lokara_core_seed
tags: [character, traveller, deer, locomotion]
variables:
  foot_sole_offset_m:
    type: float
    unit: m
    default: 0.02
    min: 0.0
    max: 0.25
conditions:
  - field: character.grounded
    op: eq
    value: true
operation:
  op_id: character.ground_snap
  expr: "max(character_y, terrain_y + foot_sole_offset_m)"
dependencies: [PHYS-001]
tests:
  - name: snap_traveller_feet
    inputs:
      character_y: 4.9
      terrain_y: 5.0
      foot_sole_offset_m: 0.02
    expected:
      snapped_y: 5.02
```

Keeps articulated characters (`traveller_01`, `deer_01`) planted cleanly atop sampled terrain heightfields without sinking below ground.

---

## LIGHT-001: Minimum Sun Elevation for Terrain Shadow Clarity

```yaml
id: LIGHT-001
heading: Minimum Sun Elevation for Terrain Shadow Clarity
category: lighting
rule_type: creative_override
scope: scene
priority: 55
override_policy: allow_within_scope
status: active
version: 1.0.0
author: lokara_core_seed
tags: [lighting, sun, golden_hour]
variables:
  min_sun_deg:
    type: float
    unit: deg
    default: 6.0
    min: 1.0
    max: 30.0
conditions:
  - field: lighting.time_of_day
    op: eq
    value: daylight
operation:
  op_id: lighting.sun_elevation
  expr: "max(sun_elevation_deg, min_sun_deg)"
dependencies: []
tests:
  - name: clamp_dawn_sun
    inputs:
      sun_elevation_deg: 2.0
      min_sun_deg: 6.0
    expected:
      effective_deg: 6.0
```

Maintains directional relief lighting and avoids flat silhouette degeneracy at grazing dawn or dusk angles.

---

## WEAT-001: Valley Mist & Waterfall Spray Opacity Ceiling

```yaml
id: WEAT-001
heading: Valley Mist & Waterfall Spray Opacity Ceiling
category: weather
rule_type: simulation_approximation
scope: scene
priority: 50
override_policy: allow_conditional
status: active
version: 1.0.0
author: lokara_core_seed
tags: [weather, mist, waterfall, atmosphere]
variables:
  max_mist_ratio:
    type: float
    unit: ratio
    default: 0.65
    min: 0.0
    max: 0.85
conditions:
  - field: weather.mist_enabled
    op: eq
    value: true
operation:
  op_id: weather.mist_density
  expr: "mist_density_ratio <= max_mist_ratio"
dependencies: [WATR-001]
tests:
  - name: mist_within_visibility_budget
    inputs:
      mist_density_ratio: 0.35
      max_mist_ratio: 0.65
    expected:
      valid: true
```

Preserves foreground waterfall and character readability by capping atmospheric valley mist opacity.

---

## PERF-001: Thermal & Memory Adaptive LOD Scale Cap

```yaml
id: PERF-001
heading: Thermal & Memory Adaptive LOD Scale Cap
category: performance
rule_type: engine_constraint
scope: engine
priority: 98
override_policy: forbid
status: active
version: 1.0.0
author: lokara_core_seed
tags: [performance, ram, thermal, lod]
variables:
  max_scene_tris:
    type: float
    unit: ratio
    default: 250000.0
    min: 25000.0
    max: 1200000.0
conditions:
  - field: device.mobile_target
    op: eq
    value: true
operation:
  op_id: perf.lod_budget
  expr: "scene_triangles <= max_scene_tris"
dependencies: []
tests:
  - name: balanced_mobile_triangle_budget
    inputs:
      scene_triangles: 145000.0
      max_scene_tris: 250000.0
    expected:
      within_budget: true
```

Protects frame pacing and prevents out-of-memory kills across 4 GB – 12 GB Android devices.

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
