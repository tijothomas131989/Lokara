# LOKARA

## Product Vision, Mission, Objectives, User Workflow and Technical Specification

**Document type:** Product vision and technical foundation\
**Product name:** LOKARA\
**Product category:** Offline-first AI-directed procedural 3D world and
cinematic creation studio\
**Primary platform:** Android\
**Future platforms:** iOS, Windows, macOS and Linux\
**Core technology direction:** Flutter UI + Rust core + native 3D
rendering integration\
**Status:** Foundational product specification\
**Version:** 1.0

------------------------------------------------------------------------

# 1. Executive Summary

LOKARA is an offline-first creative application that turns a user's
story, idea or visual reference into a persistent, explorable and
editable 3D world. The user describes what they want to create. An AI
Director interprets the request, plans the environment, characters,
objects, actions and camera shots, and produces structured instructions.
LOKARA's deterministic procedural engine then constructs the world using
code, geometry, materials, simulation and rendering.

The result is not merely a sequence of AI-generated pictures. It is a
coherent 3D scene that can be explored, inspected, edited, animated and
reused. The same project can support cinematic video production,
still-image rendering and, where the geometry is suitable, 3D-printable
model export.

LOKARA is designed around a clear division of responsibility:

-   **AI decides what should be created and how it should be directed.**
-   **The engine calculates, constructs, validates and renders it.**
-   **The user remains the creative authority and approves important
    changes.**

The application must remain useful when no language model is installed.
AI models enhance planning; they are not the foundation of the renderer,
physics engine or project format.

# 2. Product Vision

Make sophisticated 3D world creation and cinematic production accessible
on ordinary mobile devices, including devices with limited memory,
without requiring a permanent internet connection, a desktop workstation
or a large preinstalled asset library.

A user should be able to begin with a simple sentence such as:

> Create a traveller crossing a mountain forest, reaching a waterfall
> and seeing a deer near the river.

LOKARA should turn that idea into a structured production plan, generate
the terrain and environment procedurally, place and animate the required
characters and objects, create camera shots, and allow the user to
inspect and refine the result.

The long-term vision is a mobile creative studio in which a story can
become a world, a world can become a film, and selected geometry can
become a physical object.

# 3. Mission

1.  Make 3D creation approachable without hiding the underlying creative
    controls.
2.  Generate coherent, persistent worlds rather than disconnected image
    frames.
3.  Make offline operation a core capability, not a limited fallback.
4.  Use small specialist AI models efficiently on mobile hardware.
5.  Keep the world editable after generation.
6.  Separate creative direction from deterministic engineering.
7.  Support both cinematic output and technically valid 3D geometry.
8.  Make physical, environmental and spatial rules transparent and
    extensible.
9.  Protect user projects, downloaded models and custom logic from
    corruption or unsafe execution.
10. Build a platform that can grow from Android to other operating
    systems without rewriting the whole product.

# 4. Product Principles

## 4.1 Offline-first

Core project creation, procedural generation, editing, preview and
supported exports must work offline. Internet access may be used to
discover, download and update models or optional content, but must not
be required for the core engine.

## 4.2 Lightweight installation

The install package contains the application, core engine, essential
algorithms, default logic rules, UI and required runtime components. It
must not bundle large language models, complete worlds, large asset
collections or finished media libraries.

Optional models and user-created assets are stored separately in
application-managed storage or a user-selected location.

## 4.3 Persistent 3D, not frame-by-frame diffusion

LOKARA creates a persistent scene graph and 3D world. It renders frames
from that world. Changing a camera path should not require regenerating
the entire environment. Changing a tree should not require rebuilding
unrelated terrain.

AI image generation may be used as an optional reference or texture
workflow in the future, but it is not the primary world-generation
architecture.

## 4.4 AI as planner, engine as executor

AI produces validated, versioned, structured plans. Rust modules perform
geometry generation, spatial calculations, physics, animation
evaluation, resource management and other deterministic work.

Never rely on a small language model to calculate precise world
coordinates, enforce collision constraints or guarantee a watertight
mesh.

## 4.5 User control and reversibility

Important changes must be previewable, undoable and recoverable. AI
suggestions do not silently overwrite project data or master logic
rules.

## 4.6 Honest simulation fidelity

The product must distinguish physical truth, simulation approximations
and artistic overrides. It must never label a simplified simulation as
scientifically exact.

# 5. Target Users and Main Use Cases

-   Beginners who want to turn a story into an explorable 3D scene.
-   Independent filmmakers and animators planning environments and
    shots.
-   3D artists who want procedural starting points and editable worlds.
-   Educators creating visual explanations and historical or scientific
    scenes.
-   Hobbyists who want to explore environments and export selected
    models.
-   Makers who need suitable geometry for 3D printing.

Initial release should prioritise a narrow, reliable workflow: create a
small procedural environment, inspect it, place a few objects or
characters, direct a camera and export a short video. Advanced
reconstruction, complex fluids and production-grade 3D printing should
follow after the core pipeline is proven.

# 6. Main Product Objectives

## 6.1 User objectives

-   Enter a story or creative brief.
-   Choose a world scale, visual style and quality target.
-   Add optional reference images.
-   Generate a world plan and preview it before full generation.
-   Inspect the world using orbit, free-fly and focused camera controls.
-   Edit terrain, objects, lighting, weather, characters and camera
    paths.
-   Save versions and return to projects later.
-   Export video, still images and supported 3D-printable geometry.
-   Download and manage specialist models independently.
-   Read, edit, test and manage world logic rules.

## 6.2 Engineering objectives

-   Keep the base installation small.
-   Keep memory usage adaptive and measured.
-   Support sequential specialist-model loading and unloading.
-   Make project files deterministic and versioned.
-   Stream large worlds in chunks.
-   Use level of detail, instancing and bounded caches.
-   Avoid unnecessary CPU-to-GPU frame copying.
-   Support interrupted task recovery.
-   Validate generated data before it reaches the renderer or exporter.
-   Keep the core engine independent of any particular LLM provider.

## 6.3 Non-goals for the first release

-   Replacing professional desktop DCC software in every workflow.
-   Photorealistic reconstruction of any person from one photograph.
-   Fully accurate global fluid, weather, structural or biological
    simulation.
-   Arbitrary execution of user-supplied code or downloaded native
    plugins.
-   Generating an unlimited world on a fixed mobile memory budget.
-   Guaranteeing that every generated mesh is immediately printable
    without inspection.

# 7. Main Application Areas

1.  **Home / Projects:** create, open, duplicate, archive and recover
    projects.
2.  **Create:** story input, references, style, scale and quality
    settings.
3.  **AI Director:** story interpretation, planning, shot design and
    revision.
4.  **World Editor:** interactive 3D viewport and scene hierarchy.
5.  **World Logic Manager:** searchable master rules, editor, conflict
    review and tests.
6.  **Model Hub:** specialist model catalogue, downloads, compatibility
    and testing.
7.  **Timeline:** shots, camera paths, animation, audio and export
    range.
8.  **Export Studio:** video, still image and 3D-print pipelines.
9.  **Project Settings:** quality, storage, model selection, backups and
    performance.
10. **Diagnostics:** memory, GPU, CPU, thermal, generation and export
    information.

# 8. End-to-End User Workflow

## Step 1: Start a project

The user creates a project and enters a title, description and optional
project settings. LOKARA creates a versioned project folder and records
the engine, generator and schema versions.

## Step 2: Describe the idea

The user writes a story or describes a scene. Optional reference images
may be attached. For a person-specific reconstruction workflow, the user
can provide multiple suitable views, subject to consent and applicable
rights.

## Step 3: Choose production preferences

The user chooses or accepts recommendations for: - Visual direction. -
World scale. - Target device quality. - Desired output: exploration,
still image, video or 3D model. - Simulation fidelity: Simplified,
Balanced or Advanced, where supported.

## Step 4: AI Director plans the project

The Director decomposes the request into story beats, locations,
environment requirements, characters, props, actions, camera shots and
output requirements. It consults only the relevant world-logic rules.

The Director produces versioned JSON documents rather than free-form
executable instructions.

## Step 5: Review the plan

The user can review the proposed locations, objects, characters, actions
and shots. The application identifies unsupported features, missing
dependencies and estimated resource costs before generation.

## Step 6: Generate the world

The Rust engine validates the plan and calls registered procedural
generators. It creates terrain, vegetation, water geometry, buildings,
props, materials and other supported elements. Generation uses
deterministic seeds so the same project configuration can be reproduced.

## Step 7: Inspect and edit

The user explores the world with orbit, free-fly or drone-like controls.
The user can inspect seams, terrain transitions, object placement,
lighting, collisions and camera framing. Changes are localised where
possible.

## Step 8: Direct the scene

The user edits camera positions, targets, focal length, movement paths,
shot duration, transitions and character actions. The timeline links
shots to the persistent world.

## Step 9: Preview

LOKARA renders a lower-cost preview and identifies any performance or
visual issues. The user can adjust quality before final export.

## Step 10: Export

-   **Video:** schedule frames from the scene and timeline, render and
    encode using platform hardware encoders where available.
-   **Still image:** render a selected camera and frame at the chosen
    resolution.
-   **3D printing:** process selected geometry through a separate
    mesh-validation pipeline and export STL or 3MF where valid.

## Step 11: Save and continue

The project stores scene data, seeds, parameters, camera paths,
timeline, assets, references and export metadata. The user can reopen
and continue editing without regenerating everything.

# 9. AI Specialist Model Strategy

LOKARA must not assume one model can do every job. The Model Hub should
catalogue specialist models by task, device compatibility and measured
performance.

Potential model purposes: - Story and narrative planning. - World and
environment planning. - Character and animation planning. - Camera and
cinematic direction. - Image understanding and reference analysis. -
Depth estimation or reconstruction. - Optional speech, dialogue or sound
tasks in later releases.

For each purpose, the application should present up to three suitable
model choices when reliable options exist. Recommendations must
consider: - Model file size and format. - Licence and permitted use. -
Supported runtime and device architecture. - Measured peak memory, not
just quantized file size. - Context length and KV-cache cost. - Loading
time and tokens per second. - Output quality for the specific task. -
Thermal and battery impact. - Required runtime libraries and
compatibility.

The application should never imply that a model will run merely because
its file is smaller than a stated RAM amount.

## Sequential loading policy

1.  Queue a task and check available memory.
2.  Load the required specialist model.
3.  Supply only the task-relevant context and rules.
4.  Generate a structured result.
5.  Validate and persist the result.
6.  Release model, KV cache and native runtime resources.
7.  Load the next specialist only when required.

The renderer and deterministic engine must remain usable without any
LLM.

# 10. Master World Logic System

## 10.1 Purpose

The World Logic System is the authoritative library of readable,
editable rules that describe how LOKARA should interpret and apply
spatial, physical, environmental, biological, architectural, cinematic
and export constraints.

The initial rule library is packaged in the application as
`WORLD_LOGIC_MASTER.md`. Because packaged APK assets are read-only,
first launch copies this seed file into writable application storage.
The active editable copy is the single authoritative Markdown source.

## 10.2 Rule file design

Each rule should have: - Unique rule ID. - Heading and category. - Rule
type. - Scope. - Plain-language explanation. - Conditions and
applicability. - Typed variables and units. - Formula or declarative
operation, where applicable. - Dependencies. - Priority and override
policy. - Engine operation binding, if any. - Validation cases and
expected results. - Status, author/source and version metadata.

Use structured YAML or JSON metadata blocks inside Markdown so both
people and parsers can read the same rule.

## 10.3 Rule classifications

-   **Physical truth:** a statement about the intended real-world
    relationship.
-   **Simulation approximation:** a deliberate simplification used by
    the engine.
-   **Creative override:** an artistic choice that changes the visual
    result without pretending to be physical truth.

## 10.4 Rule scopes

A proposed hierarchy is: 1. Core physical constraints. 2. Engine
constraints. 3. Project rules. 4. Scene rules. 5. Object rules. 6.
Temporary preview overrides.

A lower-level rule must not silently invalidate a higher-level physical
or engine constraint.

## 10.5 Rule conflict management

When a user adds a rule, the Rule Manager: 1. Checks syntax and schema.
2. Checks duplicate IDs and exact duplicates. 3. Searches for
semantically similar rules. 4. Checks structured conditions, scopes and
outcomes for contradictions. 5. Checks dependencies and available engine
operations. 6. Runs declared test cases. 7. Presents conflicts for user
decision.

The conflict interface may offer: - Keep existing rule. - Replace
existing rule. - Keep both with distinct conditions. - Merge rules. -
Cancel the addition.

AI can explain a possible conflict but must not silently decide it.

## 10.6 Important technical limitation

Markdown is a rule specification, not an executable physics engine. It
can describe formulas and select safe, registered operations. Rust must
implement the actual calculations.

User-authored rules must use a restricted declarative schema or safe
expression tree. Never execute arbitrary shell commands, native
libraries or unrestricted user code from the rule file.

A new rule can configure an existing operation. A genuinely new
algorithm, such as a new fluid solver, requires a reviewed engine
implementation.

## 10.7 Rule management permissions

-   AI agents may read rules.
-   AI agents may suggest rule changes.
-   AI agents may request approval to apply a change.
-   Only the Rule Manager commits changes to the active master file.
-   Every edit is validated, tested and recoverable.

# 11. Technical Architecture

## 11.1 High-level layers

**Presentation layer** - Flutter application. - Project navigation and
editors. - World Logic Manager. - Model Hub. - Timeline and export UI. -
Diagnostics and settings.

**Application orchestration layer** - Project lifecycle. - Task queue. -
AI runtime orchestration. - Agent coordination. - Undo/redo and command
history. - Export job management.

**Rust domain and engine layer** - Mathematics and spatial systems. -
Rule parser, registry and validation. - Procedural generators. - Scene
graph and world management. - Physics and animation evaluation. - Camera
and timeline evaluation. - Mesh validation and export preparation. -
Resource budgets and deterministic project state.

**Native platform layer** - Android rendering surface and GPU
integration. - Android MediaCodec for video encoding. - Platform storage
and file access. - Future iOS equivalents, including AVFoundation. -
Platform lifecycle, permissions and background task integration.

**Optional model runtime layer** - Model adapters. - Local inference
runtimes. - Model download and verification. - Memory monitoring and
unload operations.

## 11.2 Technology direction

  -----------------------------------------------------------------------
  Area                    Recommended direction   Notes
  ----------------------- ----------------------- -----------------------
  UI                      Flutter / Dart          Shared cross-platform
                                                  interface

  Core engine             Rust                    Deterministic
                                                  generation and
                                                  simulation

  Flutter-Rust bridge     Flutter Rust Bridge or  Version and test
                          equivalent              carefully

  3D renderer             Prototype Google        Select after device
                          Filament and Rust       benchmarks
                          `wgpu`                  

  Physics                 Evaluate Rapier3D       Use for supported
                                                  rigid-body and
                                                  collision tasks

  Math                    `glam`                  Vectors, matrices and
                                                  quaternions

  Procedural noise        `noise-rs` or           Terrain and natural
                          equivalent              variation

  Project metadata        SQLite or structured    Keep project format
                          files                   versioned

  Mesh interchange        glTF for scene          Validate each format
                          interchange; STL/3MF    
                          for print export        

  Android video           MediaCodec              Hardware encoding where
                                                  available

  iOS video               AVFoundation            Future platform
                                                  implementation
  -----------------------------------------------------------------------

These are candidate technologies, not irreversible choices. A small
technical prototype must validate renderer integration, memory, GPU
compatibility and licensing before the engine is committed.

## 11.3 Logical Rust module boundaries

``` text
lokara_core/
  app/
  config/
  events/
  project/
  logic/
    markdown_parser/
    schema/
    registry/
    validator/
    conflict_detector/
    dependency_resolver/
    rule_executor/
    rule_tester/
    version_manager/
  ai/
    model_catalogue/
    model_manager/
    runtime_orchestrator/
    agent_protocol/
  director/
    story_planner/
    world_planner/
    character_planner/
    animation_planner/
    camera_planner/
  world/
    scene_graph/
    world_manager/
    territory/
    biome/
    terrain/
    chunk_streaming/
  generators/
    geometry/
    terrain/
    vegetation/
    water/
    architecture/
    human/
    animal/
    materials/
  physics/
    rigid_body/
    collision/
    movement/
    fluids/
    constraints/
  animation/
    skeleton/
    skinning/
    motion/
    timeline/
  camera/
    camera/
    spline/
    tracking/
    cinematography/
  rendering/
    renderer_bridge/
    materials/
    lighting/
    lod/
    visibility/
  export/
    image/
    video/
    mesh/
    stl/
    three_mf/
  storage/
    project_store/
    asset_store/
    recovery/
```

This is a logical architecture. Early prototypes should combine related
modules rather than creating dozens of empty packages.

# 12. AI Director Data Contract

AI agents communicate through versioned structured documents. The engine
must validate all fields, references and values.

A production plan should contain: - Schema version. - Project ID and
revision. - Generator and engine compatibility. - Deterministic seed. -
Story beats and scene list. - World regions and semantic anchors. -
Biome and environment parameters. - Character and prop definitions. -
Actions and animation intent. - Camera shots and timeline. - Logic-rule
references. - Resource estimates and quality targets. - Unsupported
features and warnings.

AI should prefer semantic anchors such as `waterfall_viewpoint` or
`forest_path_start` instead of inventing arbitrary precise coordinates.
Rust resolves anchors to world positions and validates terrain height,
collisions, clearances, visibility and path feasibility.

# 13. World and Procedural Generation

World generation should be modular and deterministic.

Potential systems: - Terrain heightfields and mesh terrain. - Mountains,
valleys, cliffs and riverbeds. - Connected biomes and territory
boundaries. - Water surfaces, waterfalls and flow approximations. -
Vegetation using rule-based growth, L-systems or space-colonisation
approaches. - Rocks, roads, buildings and props. - Parametric human and
animal starting models. - Materials, weather and lighting. - Chunk
streaming and level of detail.

Connected regions must share compatible boundary elevation, material
transitions and environmental settings. Objects should have stable
identities so regeneration does not arbitrarily replace unrelated
assets.

# 14. Simulation and Fidelity

Provide quality levels with explicit limits:

-   **Simplified:** fast preview and low resource use.
-   **Balanced:** default quality for supported mobile devices.
-   **Advanced:** higher cost, enabled only when benchmarks indicate
    sufficient capacity.

Simulation categories may include gravity, rigid-body collision,
friction, movement, wind, vegetation response, rain, snow, water flow
approximation, character grounding and structural stability
approximations.

Do not promise complete scientific accuracy. The UI should identify
approximations and show which rules and solvers are active.

# 15. Rendering and Performance Strategy

-   Use GPU instancing for repeated vegetation and props.
-   Use level of detail for distant geometry.
-   Stream world chunks according to camera position and memory budget.
-   Compress textures and use platform-supported GPU formats.
-   Bound geometry, texture, shader and model caches.
-   Avoid copying every frame through CPU memory if a native GPU surface
    path is available.
-   Use lower-cost preview settings and higher-cost final settings.
-   Track CPU time, GPU time, memory, frame time, loading time and
    thermal state.
-   Reduce quality or pause nonessential work when the device approaches
    resource limits.

An 8 GB device is a target class, not a guaranteed fixed memory
allowance. Android, GPU drivers and other applications consume variable
resources. Measure real devices and adapt dynamically.

# 16. Project Storage and Data Model

A project should contain: - Project manifest and schema version. - Story
and AI production plans. - World configuration and deterministic
seeds. - Scene graph and object identifiers. - Generator parameters. -
Materials and references. - Character rigs and animation data. - Camera
paths and timeline. - User edits and revision history. - Export settings
and output metadata. - Dependency and compatibility report.

Generated caches should be disposable and rebuildable. Project source
data must not depend on a cache surviving.

Use atomic writes, checksums where appropriate, schema migrations,
recovery snapshots and clear storage reporting.

# 17. Security, Privacy and Rights

-   Do not execute arbitrary code from downloaded models, rule files or
    project assets.
-   Verify model downloads using trusted metadata and checksums.
-   Track model licences and attribution requirements.
-   Keep private projects local by default.
-   Request file, camera, microphone and media permissions only when the
    feature requires them.
-   Explain how imported reference images are used and stored.
-   Provide deletion and export controls.
-   Respect consent and rights when reconstructing identifiable people
    or using copyrighted references.
-   Treat project files and model metadata as untrusted input and
    validate them.

# 18. Export Pipelines

## 18.1 Video

1.  Validate timeline and scene dependencies.
2.  Estimate output size and render time.
3.  Prepare render settings and frame schedule.
4.  Render frames from the persistent world.
5.  Encode with platform hardware encoder where available.
6.  Mix or attach supported audio.
7.  Save checkpoints and resume metadata.
8.  Verify the final file.

Do not assume unlimited background execution. Follow platform
foreground-service and background-task rules.

## 18.2 Still image

Render a selected scene, camera and time at the requested output
dimensions. Save render settings and camera metadata so the image can be
reproduced.

## 18.3 3D printing

This is a separate geometry pipeline. It must check: - Closed/watertight
surfaces. - Manifold topology. - Consistent normals. -
Self-intersections where detectable. - Minimum wall thickness. - Scale
and units. - Connected components. - Mesh orientation and export
validity.

Export STL or 3MF only after validation. A visually attractive rendered
object is not automatically printable.

# 19. Reliability and Recovery

The application must recover from: - App process termination. - Model
load failure. - Interrupted model download. - Renderer reset or GPU
loss. - Export interruption. - Low storage. - Invalid AI JSON. - Invalid
or conflicting rule edits. - Corrupted cache. - Unsupported project
schema.

Long operations should expose progress, cancellation, pause/resume where
technically possible and a clear recovery path. Never overwrite the last
valid project or rule file before a replacement has passed validation.

# 20. Product Success Measures

Measure real user outcomes: - Time from story input to first explorable
preview. - Percentage of generated plans that pass validation. -
Percentage of projects reopened successfully. - Export completion and
recovery rates. - Crash-free sessions. - Peak memory and thermal
behaviour by device. - Model load/unload reliability. - Rule conflict
detection precision. - User edits preserved after regeneration. - Number
of successful exports per supported device class.

# 21. Release Strategy

## First usable release

Prioritise: - Project creation and save/reopen. - One reliable
procedural terrain/environment workflow. - Basic object placement. -
Interactive viewport. - Camera path and short video export. - World
Logic Manager with a small tested rule library. - Optional one-model AI
planning workflow. - Device diagnostics and recovery.

## Later releases

Add more generators, specialist models, advanced character systems,
richer weather and water, reference reconstruction, complex animation,
audio workflows and 3D-print preparation.

# 22. Definition of Product Success

LOKARA succeeds when a user can describe a scene, receive a coherent
plan, generate a persistent world, inspect and edit it, direct a camera
and export a reliable result on a supported mobile device, without
depending on a cloud service or a large bundled asset library.

The central product promise is:

**A story becomes a world. A world becomes a production. The user
remains in control.**
