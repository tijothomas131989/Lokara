# LOKARA: Default Photorealism and Physics Rules

## 0. Standing rule (applies by default)

These rules apply to every scene, object, vehicle, environment, preview, export and code change in LOKARA, without being asked again. "[app/game]" and "[game/simulator]" below mean LOKARA.

This applies at two levels:
- **Build level:** how you write LOKARA's renderer, assets and physics.
- **In-app level:** the AI director's default visual style is Photorealistic. Every user prompt is interpreted as photorealistic unless the user explicitly asks for cartoon, anime, low-poly or another stylised look.

"Realistic" means it should look like footage from a real camera. It does not mean a polished cartoon.

## 1. Visual rendering techniques

realistic, I mean my [app/game] should incorporate the following visual rendering techniques wherever applicable:

1. Procedural Noise — Natural, detailed surface textures.
2. Normal Mapping — Realistic surface details and depth.
3. Roughness Map — Realistic shiny, matte and metallic materials.
4. Ambient Occlusion — Natural shading around corners and objects.
5. Soft Directional Shadows — Realistic lighting and soft shadows.
6. Subsurface Scattering — Natural light penetration through materials.
7. Planar Reflection — Realistic environmental reflections.
8. Water Caustics — Realistic underwater light patterns.
9. Fresnel Rim Light — Natural edge highlights.
10. Volumetric Fog — Atmospheric depth, dust and haze.
11. Emissive Bloom — Realistic glowing objects and light sources.
12. ACES Filmic Tone Mapping — Cinematic colors, balanced brightness and contrast.

Do not simply create basic geometry with flat colors and generic lighting. Implement the relevant rendering techniques to achieve a polished, professional, visually realistic experience while maintaining smooth performance on the target device.

Apply these techniques wherever appropriate rather than forcing every effect into every scene.

## 2. Environmental design techniques

should incorporate the following environmental design techniques wherever applicable: Terrain — Shape natural cliffs and rocks with realistic geometry, irregular surfaces and detailed textures. Rainforest — Create dense, layered vegetation with diverse trees, plants, vines and natural greenery. Leaves — Add detailed leaf veins, dew droplets, natural color variations and subtle wind movement. Wooden Bridge — Use weathered wooden planks, realistic rope textures, imperfections and natural material details. Waterfall — Split flowing water into multiple streams with realistic motion, splashes, foam and mist. Lagoon — Add natural water ripples, reflections, transparency and realistic water movement. Sunlight — Create natural sunlight rays breaking through vegetation and atmospheric mist, with realistic shadows. Butterflies — Bring the environment to life with animated butterflies, insects and subtle natural movements. Do not simply create basic geometry with flat colors, static objects and generic lighting. Build a visually rich, immersive and believable environment with realistic materials, natural imperfections, atmospheric depth and dynamic environmental animations. Maintain smooth performance on the target device without unnecessarily sacrificing visual quality. Apply these techniques wherever appropriate rather than forcing every element into every scene.

## 3. Realistic crash physics

Realistic crash physics,

I mean my [game/simulator] should implement the following physics systems with actual functional mechanics, not just visual effects or pre-scripted crash animations.

1. Collision Mesh — Create accurate collision shapes for vehicles, roads, walls and environmental objects. Enable continuous collision detection for high-speed vehicles to prevent objects from passing through each other.

2. Gravity — Apply realistic gravitational acceleration (9.81 m/s2 at real-world scale). Vehicles and debris should fall naturally, with believable weight, momentum and airborne movement.

3. Rigid Bodies — Implement physics-driven objects with appropriate mass, inertia, friction and collision responses. Destructible brick walls should break into individual physical bricks that react naturally to impact forces.

4. Tire Friction — Implement longitudinal and lateral tire grip, traction loss, wheel slip, braking and drifting. Tire behavior should respond dynamically to vehicle speed, steering, weight transfer and road surface conditions.

5. Spring Suspension — Implement independent spring-damper suspension for each wheel, including compression, rebound, damping and weight transfer. Vehicles should react naturally to bumps, uneven roads, braking and collisions.

6. Restitution — Configure material-specific coefficients of restitution to control how objects bounce after impact. Rubber tires, metal, concrete and debris should react differently without exaggerated or unrealistic bouncing.

7. Soft Body Deformation — Implement localized, permanent vehicle mesh deformation based on collision location, direction and impact severity. Hoods, bumpers and body panels should bend, dent and crumple dynamically. Where full soft-body simulation is unavailable, use impact-driven mesh deformation as an approximation.

8. Voronoi Fracture — Implement destructible materials using irregular fractured geometry. Glass, concrete and other breakable objects should shatter when impact forces exceed their material-specific breaking thresholds. Fragments should inherit appropriate velocity, rotation and physical properties.

Implementation requirements:

- Use a real physics engine compatible with the project's existing framework.
- Calculate collision responses dynamically based on mass, velocity, impact direction and material properties.
- Synchronize visual meshes with physical collision bodies.
- Make damage persistent and proportional to collision severity.
- Use fixed-timestep physics simulation and appropriate solver settings.
- Optimize performance using object pooling, sleeping rigid bodies, simplified collision meshes and debris limits.
- Do not substitute actual physics with canned animations or decorative particle effects.
- Test head-on collisions, side impacts, high-speed crashes, vehicle rollovers, suspension movement and destructible objects before considering the implementation complete.

The final result should deliver believable, interactive vehicle physics comparable to realistic driving simulators, while maintaining smooth performance on the target device.

Apply these techniques wherever appropriate rather than forcing every effect into every scene.

## 4. Anti-cartoon rules

### Never ship these in photorealistic mode
- Single flat colors on any visible surface
- Cel shading, outlines or toon ramps
- Oversaturated, candy-like colors
- Cones, spheres or cylinders standing in for trees, rocks, people or vehicles
- Perfectly smooth, sharp-edged, clean or identical repeated objects
- Ambient light alone, or hard black shadows
- A plain single-color or two-color sky
- Visibly tiled textures
- Placeholder assets presented as finished work

### Assets
- Code and noise alone are not enough. Use scanned or photo-based PBR materials (base color, normal, roughness, metallic, ambient occlusion).
- Use properly modelled glTF assets for trees, plants, vehicles, people and props.
- Light outdoor scenes with HDRI image-based lighting plus one sun light.
- Bundle assets for offline use. Prefer CC0 libraries such as Poly Haven and ambientCG, and record each asset's source and license.
- Procedural generation controls placement and variation (scale, rotation, tint, wear, dirt, moss). It does not replace good assets.

### Rendering and camera
- Physically based rendering in linear color space, with correct sRGB handling and ACES applied once, at the end.
- Real-world scale: 1 unit = 1 metre.
- Believable camera: natural field of view, exposure control, subtle depth of field and motion blur where appropriate.
- Add imperfections: scratches, dust, stains, edge wear, uneven ground, scattered debris.
- Animate with weight and irregularity. Wind and water must not move in obvious identical loops.

## 5. Performance

- Provide Low, Medium, High and Cinematic (offline export) quality tiers.
- Use LOD, instancing, culling, texture compression and baked lighting where suitable.
- Lower resolution, draw distance and effect quality first. Never fall back to flat colors or toon shading.
- Where a technique is too costly on the device (true subsurface scattering, volumetric fog, planar reflection), use an approximation and say so.

## 6. Definition of done

A visual or physics task is complete only when:
1. It has run on the target device, or you state clearly that it has not.
2. Screenshots or a short recording are provided and compared with a real reference photo of the same kind of scene.
3. Frame rate and memory use are reported.
4. Applicable crash tests from Section 3 have passed.
5. Every technique is listed as Done, Approximated, Not applicable or Missing.

Never describe a result as photorealistic if it looks stylised. Say what still looks artificial and what asset or technique would fix it.

## 7. Before you start

Check the existing renderer and physics setup. Report whether it can meet these rules on Android with the current Flutter + Rust stack. If it cannot, explain the gap and propose options before changing the architecture.
