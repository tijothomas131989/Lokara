# LOKARA master plan

Version 1.0, 2 January 2027. Status: **proposal, waiting for the owner's approval.** No code exists yet.

Built from the four things the owner supplied: the Engineering Constitution, the Product Specification, the Photorealism Rules, and the 22-page UI concept with the logo. Where they disagree, section 3 picks one answer. Facts marked **[checked]** were verified on 2 January 2027; numbers marked **[to measure]** are estimates that Stage 0 must replace with real readings.

## Contents

1. The idea, and the one design choice that makes it work
2. What is realistic, and what is not
3. Conflicts in the source documents, and the answers
4. Technology choices
5. Architecture
6. Project files and data
7. World engine
8. Characters, animals and movement
9. Photorealism: every technique, and how
10. Shots, rendering and the one-hour film
11. AI Director and models
12. World logic rules
13. Sound
14. Screens
15. Theme engine
16. Diagnostics, security and privacy
17. Assets and licences
18. Building and testing from a phone
19. Stages and gates
20. Risks
21. Decisions for the owner
22. What happens first

---

## 1. The idea, and the one design choice that makes it work

You want photorealistic films from 1 minute to 1 hour. AI video models make a flat picture, so one mistake means generating everything again. LOKARA builds a real 3D world instead: fix the mistake in the world, and the film follows.

A 3D world alone does not solve this. A 1-hour film is 86,400 frames at 24 frames a second, and those still have to be drawn. If one edit redrew all of them, you would be back to waiting for hours.

**So the centre of this plan is the shot cache.** The film is stored as many small finished pieces, one or more per shot. Each piece remembers exactly what it was made from. When you change something, LOKARA works out which pieces that change can be seen in, redraws only those, and joins the film again without re-encoding the rest.

| Time to draw one frame **[to measure]** | 1-minute film | 10-minute film | 1-hour film | Fixing one 6-second shot |
|---|---|---|---|---|
| 0.1 s (fast) | 2.4 min | 24 min | 2.4 h | 14 s |
| 0.3 s (balanced) | 7 min | 1.2 h | 7.2 h | 43 s |
| 1.33 s (your concept's "Balanced": 540 frames in 12 min) | 32 min | 5.3 h | 32 h | 3.2 min |

The last column is the product. The first full render of a long film is still an overnight job; **a mistake never costs that again.**

Three habits keep even the first render from being wasted:

1. **Live preview.** You watch the whole film in the real-time viewport before rendering anything. Most mistakes are caught here, for free.
2. **Draft pass.** A low-resolution render of every shot, to check light and timing.
3. **Final pass, shot by shot.** You approve shots one at a time. Approved shots are finished and stay finished.

## 2. What is realistic, and what is not

Your photorealism rules say never to call something photorealistic when it is not. That starts here.

| Subject | Expected result on a good phone | What limits it |
|---|---|---|
| Rock, ground, cliffs, buildings, wood | Close to real, with scanned materials | Texture memory |
| Sky, sun, fog, sunset | Close to real | Little |
| Forest at middle and far distance | Convincing | Number of leaves drawn |
| Leaves and grass close up | Good, with scanned plants | Asset quality |
| Calm water, rivers, lagoon | Good | Reflections are approximated |
| Waterfall, flood, big waves | Believable, not exact | True fluid simulation is too heavy for a phone |
| Cars, metal, glass | Good | Reflections are approximated |
| People at a distance or in middle shots | Believable with good clothes and motion | Asset and animation quality |
| **Human faces in close-up** | **Will look like a good game, not like a real person** | Skin, eyes, hair and facial motion are the hardest problem in 3D |
| Animals with fur, close up | Game quality | Few free high-quality models exist |

**The concept pictures are not a preview of the output.** The castle, ark and hooded hero images are painted art, probably AI-generated. The engine will look different: more like a modern game, with real camera behaviour. Judge it against photographs, as your rules ask, not against those pictures.

**Consequence for storytelling:** the Director will prefer wide, middle, over-the-shoulder and silhouette shots for people until close-ups are good enough, and it will say so when a close-up is requested.

## 3. Conflicts in the source documents, and the answers

The four documents disagree in places. Each row needs one answer before code is written. The proposed answers are used in the rest of this plan.

| # | Conflict | Proposed answer |
|---|---|---|
| C1 | The constitution wants one AI model loaded at a time. The AI Runtime page shows two loaded and a 1–4 selector. | **One at a time.** Remove the selector. The Model Hub page already says this. |
| C2 | Three sets of quality names: Simplified/Balanced/Advanced, Draft/Balanced/Cinematic, and Low/Medium/High/Cinematic. | Two settings. **Device quality** (viewport): Low, Medium, High. **Render quality** (film): Draft, Balanced, Cinematic. The specification's simulation levels follow the device quality. |
| C3 | The specification says no large asset collection. The photorealism rules say to bundle scanned assets for offline use. | A **small starter pack** in the app (one landscape), and larger packs as optional downloads that then work offline. |
| C4 | The constitution wants page titles centred. The concept puts them at the left. | **Centred**, because the constitution is the stronger document. The gold style stays. |
| C5 | The concept has Sign Out, an email address, and Account and Sync. The product is offline and private. | **No accounts.** A local profile name only. "Backup" writes a `.lokara` file wherever you choose, including a cloud folder you already use. |
| C6 | The concept exports MOV and WebM. Android's built-in writer makes MP4, WebM and 3GP, not MOV **[checked]**. | **MP4 only** at first. It plays everywhere. WebM can come later; MOV is dropped. |
| C7 | The library shows an FBX character. FBX is a closed format. | Inside LOKARA everything is **glTF (GLB)**. FBX can be imported later through `ufbx` (MIT licence available **[checked]**). |
| C8 | The Model Hub says "Every pick fits an 8 GB phone". The specification forbids promising that. | Show "Estimated", then the **measured** figure after the first run on your phone. |
| C9 | The concept puts the 3D view at the top of a long scrolling page, so the brush controls are off-screen from the view they change. | The **3D view is pinned**. Tools open in a sheet below it. Same cards, same colours. |
| C10 | The constitution asks for TV, desktop, foldable and web from the start. The specification says Android first. | Layouts are adaptive from day one. **Phone and tablet are tested on real devices**; TV and desktop come after the first release. Web is dropped. |
| C11 | Car-crash physics is described as a default rule. The specification keeps the first release narrow. | The physics engine goes in early. **Vehicles, denting and shattering are their own stage** (Stage 9). |
| C12 | Reports must go to `Documents/LOKARA/Export/`. Modern Android restricts free file access. | Written through Android's MediaStore. The folder is the same; no "all files" permission is needed. |
| C13 | Every gate must pass on a physical device, for every build. | Automatic checks on every build; the **physical-device check at the end of each stage**. Otherwise you would be testing all day. |

## 4. Technology choices

| Area | Choice | Why |
|---|---|---|
| Screens | **Flutter** (Dart), Riverpod for state, go_router for navigation | You asked for it; one code base for later platforms |
| Engine | **Rust** | Fast, safe, and the same on every platform |
| Flutter to Rust | **flutter_rust_bridge** 2.13 **[checked: current]** | Generates the connecting code |
| 3D drawing | **Google Filament** 1.8x (Apache 2.0) **[checked]** | See below |
| Physics | **Rapier** 0.36 **[checked: current]** | Rust; rigid bodies, continuous collision, fixed time step |
| Maths, noise | `glam`, `noise` | Standard Rust libraries |
| Video | Android MediaCodec, called from Rust through the NDK | The phone's own video chip |
| AI runtime | **LiteRT-LM** (Apache 2.0) first, `llama.cpp` (MIT) as second choice **[licences checked]** | It can force the model's output to match a JSON schema |
| Project files | JSON documents plus binary files; SQLite only for the library index | A project can be read, repaired and compared |
| Android floor | Android 10 (API 29), 64-bit only | Flutter's Vulkan drawing needs API 29 **[checked]** |

### Why Filament and not wgpu

Filament already contains ambient occlusion, screen-space reflections, bloom, depth of field, fog, soft shadows, several filmic tone curves including ACES, GPU instancing, and skinned and morphing characters **[checked in its source]**. With `wgpu` we would write all of that ourselves before seeing one good picture.

Filament is C++, not Rust. It sits behind one small Rust interface called `Renderer`, so it can be replaced without touching the rest. **Stage 0 tests this choice on your phone before anything depends on it.**

Filament has **no** built-in motion blur, true global illumination or light shafts that are blocked by trees. Section 9 covers how each is handled.

## 5. Architecture

### 5.1 Layers

```
┌──────────────────────────────────────────────────────────────┐
│ FLUTTER   screens, theme, navigation, view state             │
│           knows nothing about geometry, files or AI          │
└───────────────┬──────────────────────────────────────────────┘
                │ commands down, events and snapshots up (bridge)
┌───────────────▼──────────────────────────────────────────────┐
│ APPLICATION (Rust)   use cases, undo/redo, job queue         │
│                      defines the ports it needs (traits)     │
├──────────────────────────────────────────────────────────────┤
│ DOMAIN (Rust)   project, scene, timeline, plan, rules        │
│                 pure: no files, no clock, no GPU, no AI      │
└───────────────▲──────────────────────────────────────────────┘
                │ implement the ports
┌───────────────┴──────────────────────────────────────────────┐
│ ADAPTERS   Filament │ Rapier │ file store │ MediaCodec │ AI   │
│ ANDROID (Kotlin, thin)   surface, render service, MediaStore,│
│                          thermal and memory signals          │
└──────────────────────────────────────────────────────────────┘
```

**The rule:** arrows point inwards only. The domain knows nobody. CI fails the build when a forbidden dependency appears, so the rule cannot rot.

### 5.2 Repository

```
lokara/
├── app/                          Flutter
│   ├── lib/
│   │   ├── core/
│   │   │   ├── design_system/    theme, tokens, typography, motion, widgets
│   │   │   ├── layout/           breakpoints, adaptive scaffold
│   │   │   ├── navigation/       one router
│   │   │   └── engine/           the only folder that imports the bridge
│   │   └── features/             home, projects, director, world, character,
│   │       └── <feature>/        camera, timeline, lighting, render, export,
│   │           ├── state/        library, models, logic, print, diagnostics,
│   │           └── view/         settings, storage, notifications
│   └── android/                  Kotlin: surface, service, MediaStore, thermal
├── engine/                       Rust workspace
│   ├── domain/                   types and pure rules
│   ├── application/              use cases, commands, jobs, ports
│   ├── world/                    terrain, scatter, water, generators
│   ├── motion/                   skeletons, animation, physics, paths
│   ├── logic/                    world rules: parse, check, run
│   ├── director/                 story to plan
│   ├── film/                     shot cache, scheduler, joining, mesh checks
│   ├── store/                    files, recovery, asset library
│   ├── render_filament/          Rust side plus a small C++ shim
│   ├── platform_android/         MediaCodec, sensors
│   └── bridge/                   what Flutter can call
├── assets_pipeline/              CI tools: clean, compress and license-tag assets
├── rules/WORLD_LOGIC_MASTER.md   starting rule library
├── test_scenes/                  fixed scenes with approved pictures
└── docs/
```

Dart has no second copy of the domain. It holds view state only; the truth lives in Rust. This satisfies "single source" from the constitution.

### 5.3 Commands, events, undo

Every change is a **command** (`MoveObject`, `RaiseTerrain`, `SetFocalLength`). The engine checks it, applies it, records how to reverse it, and sends an event. This gives undo, autosave, crash recovery and the AI Director the same single path: an AI edit is an ordinary command that you can undo.

### 5.4 Threads

| Thread | Work | Never does |
|---|---|---|
| Flutter UI | Screens | Files, geometry, AI |
| Engine | Commands, short queries | Anything over a few milliseconds |
| Render | The only thread that touches Filament | Files |
| Workers | Generation, baking, compression | Touch the live scene directly |
| AI | One model | Run while a final render is running |

### 5.5 The 3D view inside Flutter

The viewport is a texture given to Filament through Flutter's `SurfaceProducer`, the path Flutter now recommends **[checked]**. The engine draws into it; pictures never travel through Dart. Toolbars are ordinary Flutter widgets on top. If Stage 0 finds it slow, the fallback is an Android `SurfaceView`.

## 6. Project files and data

```
MyFilm.lokara/
├── project.json            name, versions, settings, seed
├── story/brief.md
├── plan/v0001.json …       every Director plan, never overwritten
├── world/regions/*.json    terrain settings and hand edits
├── scenes/scene_009.json   objects, characters, light, weather
├── timeline/film.json      shots, clips, sound
├── rules/project_rules.md
├── assets/                 project-only files, named by fingerprint
├── snapshots/              recovery points
└── cache/                  disposable: meshes, simulations, film pieces
```

- **Saving is atomic:** write a new file, check it, then swap it in. The last good file is never touched first.
- **Every object has a permanent ID.** Regenerating a forest does not rename or move the tree you placed by hand.
- **Hand edits are stored on top of generated results.** Changing the seed keeps your edits where they still make sense, and lists those that no longer fit.
- **Units:** 1 unit is 1 metre, Y up as in glTF, time in exact fractions so 24 fps never drifts over an hour.
- **Old projects open in newer versions** through step-by-step upgrades. A project from a newer version is refused with a clear message, not guessed at.

## 7. World engine

| System | First version | Later |
|---|---|---|
| Terrain | Height map in tiles, hydraulic erosion, separate rock meshes for cliffs and overhangs | Caves, more climates |
| Ground material | Up to 4 scanned materials blended by slope, height and wetness, with measures against visible tiling | Snow build-up, mud |
| Plants | Scanned or modelled plants, scattered by rules (slope, water, light, spacing), 4 levels of detail, drawn in groups | Growth by age, seasons |
| Water | Lakes, rivers with flow direction, foam, depth colour | Rising flood by a shallow-water simulation |
| Waterfall | Several moving sheets, particles, mist, foam at the foot | More variety |
| Buildings | Kit parts assembled by rules, with wear and dirt | Interiors |
| Weather | Sun by time of day, cloud cover, fog, rain with wet surfaces | Storm, snow |
| Small life | Birds, butterflies, drifting leaves and dust | Fish, herds |

**Streaming.** The world is divided into tiles of 64 m. Only tiles near the camera are in memory. This is what lets a long journey fit in a phone: memory depends on what the camera sees, not on how long the film is.

**Same input, same world.** The same seed and settings give the same world. CI checks it for every generator. Without this the shot cache could not be trusted.

**Semantic anchors** (`waterfall_viewpoint`, `ark_deck`): named places the Director refers to. Rust finds the exact spot and checks the ground, space and line of sight.

## 8. Characters, animals and movement

This is the riskiest part of the product, so it starts early (Stage 4) and has its own gates.

### 8.1 People

- **Body:** one shared base body with shape controls (height, build, age, face), exported from MakeHuman or its Blender add-on MPFB. Their code is AGPL and GPL, so **no code of theirs enters the app**; only the exported models. The project releases its bundled body, skin and clothing assets as CC0 **[checked]**; extra assets from its community pages have their own licences.
- **Skeleton:** one standard human skeleton, so every animation works on every person. The concept's "54 bones" is a good size.
- **Clothes:** ready-made garments fitted to the body, in cloth, leather, metal and fur materials. Loose cloth moves with simple spring bones first.
- **Hair:** hair strips (cards), the normal game technique.
- **Skin:** light-scattering approximation, pore detail, wet eyes.

### 8.2 Movement

| Layer | What it does |
|---|---|
| Clip library | Idle, walk, run, sit, carry, build, talk and so on, from motion capture |
| Blending | Smooth changes between clips, at any speed |
| Path walking | The person walks along a route; step length matches speed, so feet do not slide |
| Foot and hand placement | Feet sit on uneven ground; hands reach the real object |
| Look-at | Eyes, then head, then body turn to a target |
| Variation | Timing and posture differ per person, so a crowd never moves as one |
| Face | Blinking, small movements, basic emotions, lips that follow the voice |

**Actions, not keyframes.** You or the Director say "Noah walks to ark_deck, picks up the hammer, builds". The engine joins the clips, path and hand placement. Hand keyframing stays possible on the timeline.

### 8.3 Animals

Four-legged animals share one skeleton with changed proportions (deer, lion, horse, cow, dog). Birds have their own. Start with **one deer**, since the specification's example story needs it, and judge the quality before adding more.

### 8.4 Physics that can be replayed

Simulations (falling bricks, flood water, cloth) run **once**, at a fixed time step, and are saved as a recording. Any frame can then be drawn alone, in any order. Otherwise fixing one shot would mean simulating the scene again and getting a slightly different crash.

## 9. Photorealism: every technique, and how

| Technique | Viewport | Final render | Honest label |
|---|---|---|---|
| Procedural noise | Variation over scanned materials | Same | Full |
| Normal, roughness, occlusion maps | Yes, compressed | Higher resolution | Full |
| Ambient occlusion | Screen-space | Screen-space, more samples | Approximation |
| Soft sun shadows | Cascaded | Sun moved slightly across many samples | Full in final |
| Skin light scattering | Cheap approximation | Better approximation | Approximation |
| Reflections | Nearby probes and screen-space | Plus a mirrored view for one water surface | Approximation |
| Water caustics | Moving pattern shaped by the waves | Same, sharper | Approximation |
| Fresnel rim | Part of the material model | Same | Full |
| Fog and sun rays | Height fog; rays as cheap shapes | Fog sampled in depth with shadows, written by us | Approximation |
| Bloom | Yes | Yes | Full |
| ACES tone curve | Once, at the end | Once, at the end | Full |
| Bounced light (not in your list, but it matters) | Baked light probes | Denser probes | Approximation |
| Motion blur, depth of field, clean edges | Simple versions | Many samples per frame | Full in final |

**How the final render gets better than the viewport.** A game has 16 milliseconds a frame; a film does not. Final mode draws each frame 8 to 64 times with tiny changes in time, lens position and sun position, then averages them. One simple method gives real motion blur, depth of field, soft shadows and smooth edges together. It also makes each frame independent of the one before, which the shot cache needs.

**Lighting:** a calculated sky with calculated clouds, plus one sun. Photographed skies were the first idea; a calculated one can follow any hour and weather a story asks for (L21). Camera settings are real ones: focal length, aperture, shutter and exposure.

**Anti-cartoon checks.** A build fails when a visible surface has no texture, a placeholder model is in a shipped scene, or a colour is brighter or more saturated than real materials can be. Each stage ends with a side-by-side against a real photograph.

### Starting limits for an 8 GB phone **[to measure]**

| | Viewport, Medium | Final, Balanced |
|---|---|---|
| Resolution | 720p, scaled up | 1080p |
| Speed | 30 fps | 0.1 to 1.3 s a frame |
| Triangles on screen | 1 million | 3 million |
| Texture memory | 400 MB | 800 MB |
| Whole app memory | under 2 GB | under 3 GB |

When the phone gets hot, LOKARA lowers resolution and draw distance, then pauses. It never falls back to flat colours.

## 10. Shots, rendering and the one-hour film

### 10.1 Structure

A film has chapters, chapters have scenes, scenes have shots. At about 5 seconds a shot, a 1-hour film has roughly **720 shots**. No one edits that as a flat list, so the timeline opens one scene at a time, with a film overview above it.

### 10.2 The shot cache

Each shot is rendered as pieces of about 2 seconds. A piece's **fingerprint** is calculated from everything that shaped it:

- camera path, lens and timing
- light and weather during that time
- the revision of every object that was visible, cast a visible shadow or showed in a reflection
- the simulation recordings used
- render quality, resolution, and the engine version

| You change | What is redrawn |
|---|---|
| A tree seen in 2 shots | The pieces of those 2 shots where it is visible |
| Noah's cloak colour | Every piece where Noah appears |
| One camera path | That shot |
| Time of day in one scene | That scene |
| Music, sound effects, voice volume | **No pictures at all** |
| The order of shots | Nothing, except dissolves at the changed cuts |
| Title text | The pieces with the title |

Before rendering, the app shows the bill: *"This change redraws 3 shots, 14 seconds, about 2 minutes."*

When it is unsure, it redraws. A wrong old picture in the film is worse than some lost time. A test renders films both ways, from cache and from nothing, and the pictures must match.

### 10.3 Joining

Every piece is encoded with the same settings and starts with a complete picture, so finished pieces can be joined without re-encoding. Dissolves are separate small pieces. If a phone's encoder writes pieces that do not join cleanly, that phone falls back to one re-encode of finished pictures, which is still far cheaper than redrawing. Stage 0 tests this.

### 10.4 Long renders on a phone

- Android allows this kind of background work for **6 hours in 24**, then stops it; the allowance resets when you open the app **[checked]**. LOKARA saves after every piece, so a stop costs at most one piece.
- "Render overnight" mode asks for the charger and keeps the app open with a dark screen.
- Heat slows every phone. The time estimate uses your phone's own measured speed after it has warmed up.
- Pause, resume, app closed, battery empty: it continues at the next piece.

| Film at 1080p, about 12 Mbit/s | Size |
|---|---|
| 1 minute | 90 MB |
| 10 minutes | 0.9 GB |
| 1 hour | 5.4 GB, and about the same again while joining |

Free space is checked before the render starts.

**Resolution:** 1080p at 24 fps is the default. 4K has four times the pixels, so expect up to four times the wait; it is offered only when your phone's measurement supports it.

### 10.5 Later: your own computer helps

The engine is Rust and Filament, both of which run on a computer. A later desktop version can open the same `.lokara` file and render it faster. No cloud is needed.

## 11. AI Director and models

### 11.1 The Director fills in forms; the engine does the work

A small model cannot write a 1-hour plan in one go. It works from the top down, and each step is small, checked and saved:

```
Story ─► Chapters ─► Scenes ─► Cast and places ─► Shots per scene ─► Check ─► You approve
                                                      │
                                                      └─► Rust expands a short shot order
                                                          ("close, Noah, slow push-in, 4 s")
                                                          into camera path, lens and timing
```

- The output is **forced to match our JSON schema**, which removes most broken JSON. Cut-off or wrong content is still possible, so Rust checks the form, every name, place and number, and retries that one step.
- Shots are chosen from a library of about 40 real film moves. The model picks; Rust calculates. At the concept's 18 tokens (word pieces) a second, 720 short shot orders of about 25 tokens take roughly 17 minutes. Full details of about 150 tokens a shot would take about 100 minutes **[to measure]**.
- A continuity list (who wears what, time of day, who holds what) is kept by Rust, not by the model's memory.
- Every plan is a new version. Nothing is generated until you press Approve.
- **Without any AI model** you get templates and forms that produce the same plan format.

### 11.2 The Model Hub

All 21 models in your concept were looked at. Licences on the model pages **[checked for 20; MiDaS v2.1 Small was not]**:

| Finding | Action |
|---|---|
| 18 are Apache 2.0 or MIT | Fine to offer |
| Llama 3.2 3B has Meta's own licence and needs approval to download | Leave it out |
| Stable Audio Open Small has its own licence and needs approval | Leave it out |
| Most tasks list three chat models of similar size | Start with **one** good planner model, measured on your phone; add others only when they prove better |

First model to try: **Gemma 4 E2B** (Apache 2.0), because Google publishes a ready LiteRT-LM version, listed at 2.58 GB **[checked]**. A smaller Qwen model is the fallback for phones with less memory.

Rules: load one, use it, save the result, unload it. While the planner runs, the 3D view releases its memory. Every download is checked against a SHA-256 fingerprint stored in the app.

### 11.3 Six "agents"

The Agents page shows six. They are **six roles of the same pipeline**, not six programs: Story, World, Character, Camera, Logic and Validator. Logic and Validator are Rust code, not AI, because they must be right every time.

### 11.4 From any story to its own worlds

Nobody builds a world by hand for each story, and the AI model does not draw one either. **A world is a recipe. The model fills in the recipe; Rust grows the world from it.** The Stage 0 clearing already works this way: a seed, the height of the sun, wind, clouds and a kit of scans go in, a scene comes out.

```
"An old fisherman rows home through a storm to his village below the cliffs."
   │ model: which places does the story need?       (a short list, one line each)
   ▼
 open sea · harbour village · fisherman's hut
   │ model: one recipe per place, only words and ranges the engine knows
   ▼
 { "place": "harbour_village",  "kit": "coast",
   "land":    { "shape": "bay", "cliffs_m": 60 },
   "plants":  [ { "kind": "dune_grass", "cover": 0.3 } ],
   "build":   [ { "kind": "stone_cottage", "count": 14, "wear": 0.7 } ],
   "sky":     { "hour": 18.5, "clouds": 0.95, "wind_ms": 17, "rain": 0.8 },
   "spots":   [ "pier_end", "hut_door" ],
   "seed":    7731 }
   │ Rust: check every word and number, repair or ask again
   ▼
 Rust: land ─► water ─► ground ─► buildings ─► plants ─► sky ─► named spots
   ▼
 Preview pictures of every place ─► you change or approve ─► shots
```

**What makes every world different**

| Layer | Who decides | Example |
|---|---|---|
| Kit: the scanned things a kind of place is made of | Model picks from the installed kits | Mountain forest, coast, desert, village |
| Recipe: shape, amounts, sizes, age | Model, inside fixed ranges | Steep or gentle, 200 or 3,000 trees |
| Seed | Rust | The same recipe gives another valley |
| Time and weather | Model, **for each scene** | The same village at dawn, in a storm, in snow |
| Hand edits | You | This rock there, no tree here |

One story usually needs 3 to 8 places. Each is made once and used by many scenes, so a one-hour film does not need an hour of different land.

**When the story asks for something no kit has**, the plan says so before anything is drawn and offers three ways: the nearest thing that exists, a 3D model you import, or another wording of the scene. It never quietly shows something else.

**The limit, plainly:** the variety of worlds is the variety of kits. Code can arrange, vary, age and light things without end, but it cannot make a believable castle out of fir trees. Kits are therefore a steady part of the work, chosen by the stories people want to tell. A kit needs about 10 to 30 scanned or modelled things, each with its licence on record.

**Why a small model on a phone can do this.** It never writes a whole script at once. It answers many small questions, each with a fixed form and a short list of allowed words:

| Step | Model answers | Rust adds and checks |
|---|---|---|
| 1. Read | Title, people, places, time span | Every name gets a permanent ID |
| 2. Chapters, then scenes | One line each, with place, people, hour, mood | Lengths add up to the film you asked for |
| 3. Places | One recipe per place | Kit installed, numbers possible |
| 4. Shots per scene | Short shot orders | Camera path, lens, no tree before the lens |
| 5. Words | Dialogue and narration per scene | Spoken length fits the shots |
| 6. Continuity | Nothing | Who is where, wearing and holding what |

Everything is saved after each step, so a stopped plan continues. You can rewrite one scene with one sentence; only the steps below it are done again, and only the changed shots are drawn again.

**Without a model** the same forms are filled in by hand, from ready-made recipes.

## 12. World logic rules

- `WORLD_LOGIC_MASTER.md` is copied from the app to writable storage at first start.
- Each rule is readable text plus a small data block: ID, type (physical truth, approximation, creative), scope, conditions, formula, tests.
- Formulas are read into a safe calculation tree that can only use approved functions, with limits on size and time. No rule can run code, open files or loop forever.
- Conflicts are found by comparing conditions and results, and **you** choose: keep, replace, keep both, merge or cancel. The AI may only explain.
- **Start with about 20 rules that visibly do something** (objects sit on the ground, rivers flow down, trees avoid water, feet touch the floor, the camera stays above ground), not the concept's 96. A rule that changes nothing is decoration.

## 13. Sound

| Part | Plan |
|---|---|
| Music and effects | Import your own files; a small free starter set |
| Nature | Wind, water and rain placed in the world, louder when the camera is near |
| Voice | Kokoro 82M (Apache 2.0) reads dialogue and narration offline |
| Lips | Sounds from the voice drive the mouth shapes |
| Mixing | Separate step; changing sound never redraws pictures |

**Watch out:** many Kokoro setups use `espeak-ng` for pronunciation, which is GPL 3 **[checked]**, and that would affect the licence of the whole app. We use its Apache-licensed alternative for English and check each other language before offering it.

## 14. Screens

### 14.1 The 22 concept pages

All are kept. "Stage" is when each becomes real. A page is never shipped with made-up numbers: until its engine works, it is hidden or says "Not available yet".

| Page | Route | Stage | Change from the concept |
|---|---|---|---|
| Home | `/home` | 1 | System numbers only when measured |
| Projects | `/projects` | 1 | "Backup & Sync" becomes "Backup" |
| Create New | sheet | 1 | Only choices that work are shown |
| Project Detail | `/project/:id` | 1 | Shows shots still to redraw |
| Settings | `/settings` | 1 | No Sign Out, no Sync |
| Storage | `/storage` | 1 | None |
| Diagnostics | `/settings/diagnostics` | 1 | Current health and incident history split, as the constitution asks |
| Notification Center | `/notifications` | 3 | None |
| Studio | `/studio` | 2 | None |
| World Editor | `/project/:id/world` | 2 | Pinned 3D view |
| Lighting Studio | `/project/:id/light` | 2 | Pinned 3D view |
| Library | `/library` | 2 | GLB instead of FBX; licence shown for every item |
| Camera Studio | `/project/:id/camera` | 3 | Pinned 3D view |
| Timeline Editor | `/project/:id/timeline` | 3 | Film overview above the scene; landscape layout |
| Render Studio | `/project/:id/render` | 3 | Shot list: done, needs redraw, waiting; the "bill" before starting |
| Export Center | `/project/:id/export` | 3 | MP4 first |
| Character Studio | `/project/:id/cast` | 4 | Pinned 3D view |
| AI Director | `/project/:id/director` | 6 | Plan as readable cards; JSON moved behind "Advanced" |
| Model Hub | `/models` | 6 | Short list; measured memory |
| AI Runtime | `/models/runtime` | 6 | One model; no 1–4 selector |
| Agents and Logic | `/logic` | 7 | Six roles, real rule count |
| 3D Print Studio | `/project/:id/print` | 10 | None |

### 14.2 Pages the concept is missing

Story and script editor · scene list · full-screen film player · comparison of old and new version of a shot · sound mixer · rule editor with conflict view · plan review in detail · first-start introduction with device check · search results · empty, loading and error states · tablet and landscape layouts.

### 14.3 Layout by width

| Width | Navigation | Editor |
|---|---|---|
| Phone upright | Bottom bar with the gold Create button | 3D view on top, tools in a sheet |
| Phone sideways | Side rail | 3D view fills the screen, tools at the edges |
| Tablet, unfolded | Side rail | 3D view, scene list and inspector together |
| Desktop, TV (later) | Drawer | Several panes; remote and keyboard focus |

## 15. Theme engine

- 10 families × light and dark = 20 looks, one immutable token set each, reached through `LokaraColors.of(context)`.
- **Royal Sapphire Dark is the default**, taken from your concept: card gradient `#244BB8 → #163590 → #0A1E68`, gold action gradient `#FFE9A8 → #FFB63A → #B86E10`, text `#EAF2FF`, secondary `#B5C8F5`.
- **The gold.** The constitution forbids gold as a universal colour. So gold belongs to Sapphire and Imperial Gold; the other eight families use their own accent for buttons and the Create ring.
- Font: Inter, bundled in the app, with its licence recorded.
- Automatic checks for all 20: text contrast, difference between the three gradient stops, difference between families, and no dark theme near black. Then a contact sheet of all 20 for your own eyes.
- CI rejects colour codes outside the theme folder. The 3D axis colours are the one exception.
- Switching theme never restarts the 3D view.

**Logo:** the supplied picture becomes the app icon. Its detail disappears at small sizes, so a simplified version (the gold L, the ring and the planet edge) is needed for the launcher and notifications.

## 16. Diagnostics, security and privacy

- **Diagnostics** covers the constitution's 14 groups, added as each part comes to exist. A part that is not built yet is not listed as healthy.
- The health score is calculated from real checks. One failing check never breaks the page.
- Reports never contain story text, file paths with names, or reference pictures.
- **Permissions:** internet (model and asset packs only), notifications, background media work, and microphone only if you record a voice. Pictures come through Android's own picker, so no gallery permission is needed.
- No account, no advertising, no tracking.
- Imported files are treated as hostile: size limits, type checks, no paths outside the project. The importers are tested with deliberately broken files.
- **People from photos:** not in the first release. Making a real person's likeness needs clear consent rules first.
- **Google Play:** apps that generate content with AI must let users report offensive output inside the app **[checked]**. A "Report" option is planned for the Director.

## 17. Assets and licences

Good assets decide whether the result looks real. Code alone cannot do it.

| Need | Source | Licence position |
|---|---|---|
| Rock, ground, wood, skies, some plants | Poly Haven | CC0 **[checked]** |
| More materials | ambientCG | Understood to be CC0; confirm before use |
| People | MakeHuman/MPFB exports, bundled assets only | CC0, no claim on exports **[checked]** |
| Motion clips | Quaternius Universal Animation Library | CC0 **[checked]** |
| Captured human motion | CMU motion library | Reported as free for commercial use; confirm at the source |
| Mixamo | Not used | Terms not confirmed |
| Realistic animals, clothing, hair | **Gap** | May need buying, with a licence that allows use inside an app |

- Every asset has a record: source, author, licence, date, changes made. CI refuses assets without one.
- CI compresses textures and meshes and builds the detail levels. Your phone never does this work for shipped assets.
- **Sizes.** Google Play allows 200 MB for the base app and 1.5 GB for one asset pack **[checked]**. Target: app under 200 MB including one landscape, and each extra pack 300 to 800 MB.

## 18. Building and testing from a phone

You work from a phone, so GitHub does the building.

| Step | Where | On |
|---|---|---|
| Format, analysis, layer rules, colour rules | GitHub | every push |
| Rust and Flutter tests | GitHub | every push |
| Pictures of the 20 themes and main screens | GitHub | UI changes |
| **Test scenes drawn on a server without a graphics card, compared with approved pictures** | GitHub | engine changes |
| Installable APK | GitHub, downloaded to your phone | every push that passes |
| Speed, heat, memory and real look | **Your phone** | end of each stage |

- The app has a **Test bench** page: one button runs the scenes, and gives a report and screenshots to share back here. Your part of a test is: install, press, wait, share.
- Server pictures prove nothing broke. They do not prove speed or final quality; only the phone does.
- The server picture test is not proven yet. It is one of the first things Stage 0 tries.

Useful experience from Kite: building Rust for Android on GitHub, APKs as downloads, and decoding real-device reports. No Kite code is copied; the projects stay separate.

## 19. Stages and gates

Each stage ends with something you can use and a gate. **The next stage does not start until the gate passes.** Sizes are relative; no dates are given, since there is nothing yet to base them on.

### Stage 0 — Prove it (small)
One plain app, no design. One forest-and-rock scene with scanned materials, drawn by Filament inside Flutter, controlled from Rust.

| Gate | Pass mark |
|---|---|
| 3D view inside Flutter | Smooth with buttons on top, 30 fps or more at Medium |
| Final frame | Average of 16 or more samples; the real time per frame is known |
| Look | Side by side with a photo; **you** say whether it is worth continuing |
| Joining | 10 separately made pieces play as one film without a flicker |
| Long run | 30 minutes of rendering without a crash; slowdown from heat known |
| Lock and resume | Kill the app during a render; it continues |

**If the look or the speed fails, we stop and rethink before building 22 screens.** This is the cheapest moment to find out.

### Stage 1 — Foundation (medium)
The repository, layers and CI rules. Project files, commands, undo, autosave, recovery. Theme engine with 20 looks. Navigation, Home, Projects, Settings, Storage, Diagnostics.
**Gate:** create a project, kill the app while saving, reopen without loss. All 20 themes approved by you.

### Stage 2 — A world you can walk in (large)
Terrain, materials, plants, water, sky, light and weather, all grown from a **place recipe** (11.4). World Editor, Lighting Studio, Library, streaming, anchors.
**Gate:** a mountain forest with a river and waterfall, 1 km across, explored for 10 minutes without a stutter or memory growth. Same seed gives the same world. Photo comparison.

### Stage 3 — The first film (large) → **first useful version**
Camera Studio, Timeline, shot cache, render queue, sound import, MP4 export.
**Gate:** a **1-minute nature film, 1080p**. Then change one tree: only the affected shots are redrawn, and the result matches a full render.

### Stage 4 — People and animals (very large)
One man, one woman, one child, five outfits, one deer. Walking on paths, foot and hand placement, looking, Character Studio.
**Gate:** the specification's own story: *a traveller crosses a mountain forest, reaches a waterfall and sees a deer near the river.* Feet do not slide. You judge the middle shots believable.

### Stage 5 — Ten minutes (medium)
Chapters and scenes, film overview, overnight mode, storage handling, old-and-new shot comparison.
**Gate:** a 10-minute film finished in real use, with at least 10 corrections along the way.

### Stage 6 — AI Director (large)
Model Hub, runtime, planning pipeline, plan review, revisions by text.
**Gate:** 20 test stories; at least 18 give a valid plan without hand repair. The app works fully without a model.

### Stage 7 — World logic and voices (medium)
Rule manager, 20 starting rules, conflict handling, voices, lip movement, face.
**Gate:** unsafe and broken rules are refused; a 1-minute conversation scene is acceptable to you.

### Stage 8 — One hour (medium)
Long-film planning, continuity checks, endurance.
**Gate:** a 60-minute film of about 720 shots, rendered over several nights on your phone, in sync from start to end, and one shot corrected in minutes.

### Stage 9 — Action (large)
Vehicles with tyres and suspension, denting, shattering, rising flood.
**Gate:** the crash tests in your photorealism rules.

### Stage 10 — More outputs and platforms (large)
3D Print Studio, still pictures up to 4K and beyond, desktop version, then iOS.

**Google Play** is sensible after Stage 5 at the earliest. Until then, builds go to your phone directly.

### Why this order differs from the concept
The concept leads with the AI Director. Here it comes sixth. A Director can only plan what the engine can build; before that it would write plans nobody can carry out.

## 20. Risks

| Risk | How likely | Answer |
|---|---|---|
| People do not look real enough | **High** | Start early, prefer middle shots, be ready to buy a few good models |
| Final frames are too slow on your phone | Medium | Stage 0 measures it; Draft and Balanced; later the desktop version |
| The phone overheats in long renders | High | Save every piece, rest pauses, charger mode |
| The scope is that of a large studio team | **High** | Gates; each stage is useful alone; no page before its engine |
| Filament and Flutter work badly together on some phones | Medium | Stage 0 test, `SurfaceView` fallback |
| The cache shows an old picture | Medium | Redraw when unsure; cache-against-full-render test |
| Small AI models plan badly | Medium | Small steps, film-move library, editable plans, forms without AI |
| An asset turns out not to be free | Medium | Licence record required by CI |
| Memory runs out with long films | Medium | Streaming; one scene loaded at a time |

## 21. Decisions for the owner

| # | Question | Proposal |
|---|---|---|
| 1 | Is the repository meant to be public? It is now: anyone can read the plans, and later the code. | Your choice. Private protects the idea; public repositories get free GitHub build time without a monthly limit. |
| 2 | Are the answers in section 3 right? | Accept all 13; the biggest are no accounts (C5), one AI model (C1) and pinned 3D view (C9). |
| 3 | Is it acceptable that close-up faces look like a good game at first? | Yes, and improve after Stage 4. |
| 4 | May a few high-quality people and animal models be bought later? | Decide at Stage 4, after seeing the free ones. |

Your phone's model does not need answering: the Stage 0 app reads it itself.

## 22. What happens first

After approval, Stage 0 in this order, each step a build you can install:

1. Repository set up: the three rule documents, concept pages, logo, licence register, `CLAUDE.md` for LOKARA, and the GitHub build.
2. An empty Flutter app that talks to Rust, as an APK on your phone.
3. Filament drawing a lit, textured rock inside Flutter.
4. The forest-and-rock scene with scanned materials, sky light, shadows and fog.
5. Final-quality frames by averaging samples, and a 10-second MP4.
6. Pieces, joining, kill-and-resume, and the 30-minute heat test.
7. The Stage 0 report: measured numbers, photo comparison, and a clear continue or stop.

---

## Sources checked on 2 January 2027

- Filament: [source](https://github.com/google/filament), [release notes](https://github.com/google/filament/blob/main/RELEASE_NOTES.md)
- Flutter: [drawing to a Surface](https://docs.flutter.dev/release/breaking-changes/android-surface-plugins), [platform views](https://docs.flutter.dev/platform-integration/android/platform-views)
- Android: [background work limits](https://developer.android.com/develop/background-work/services/fgs/timeout), [MediaMuxer](https://developer.android.com/reference/android/media/MediaMuxer)
- Google Play: [size limits](https://support.google.com/googleplay/android-developer/answer/9859372), [AI content policy](https://support.google.com/googleplay/android-developer/answer/14094294)
- AI: [LiteRT-LM](https://ai.google.dev/edge/litert-lm/overview), [Gemma 4 E2B for LiteRT-LM](https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm)
- Assets: [Poly Haven licence](https://polyhaven.com/license), [Quaternius animation library](https://quaternius.com/packs/universalanimationlibrary.html), [MakeHuman licence](https://github.com/makehumancommunity/makehuman/blob/master/LICENSE.md)
