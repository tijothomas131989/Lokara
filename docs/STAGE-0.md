# Stage 0 progress

A box is ticked only when it was **seen to work**, and the text says where.

## Steps

- [x] 1. Repository: rules, concept, logo, licences, `CLAUDE.md`, GitHub build written
- [ ] 2. Flutter app that talks to Rust, on the owner's phone
- [ ] 3. Lit, textured rocks drawn by Filament inside Flutter, on the owner's phone
- [ ] 4. Forest and rock with scanned materials, sky light, shadows, haze
- [ ] 5. Final frames, and a 10-second MP4, on the owner's phone
- [ ] 6. Pieces, joining, kill and resume, 30-minute heat test, on the owner's phone
- [ ] 7. Report: numbers, photo comparison, continue or stop

Steps 2 to 6 are built. Where they were seen to work so far:

| What | Seen on |
|---|---|
| Pictures, sun, clouds, wind, motion blur, in Vulkan and OpenGL | Build machine, software graphics |
| The app opens the 3D view three times, draws a final picture, makes a short film of two pieces, reads the MP4 back and makes it again without drawing | Android 15 emulator |
| A changed ending redraws only the ending; stop and continue; damage is found | Build machine, made-up encoder |
| A real phone | **Nothing yet** |

An emulator draws with the processor: it shows that things work, never how fast.

## Gates

| Gate | Pass mark | Measured |
|---|---|---|
| 3D view inside Flutter | 30 or more per second at Medium, buttons on top | Not measured |
| Final frame | 16 or more passes, time known | Works on the build machine; not timed on a phone |
| Look | The owner compares it with a photo | Not started |
| Joining | 10 pieces, no flicker | Not started |
| Long run | 30 minutes, no crash | Not started |
| Lock and resume | Continues after being killed | Not started |

## What the photorealism rules ask, honestly

| Technique | State |
|---|---|
| Physically based materials and camera exposure | Done |
| Sun and sky from one atmosphere model | Approximated |
| Sun disc, soft shadows, depth blur in final frames | Done by averaging passes |
| Haze | Approximated |
| Motion blur | Done for the camera and for plants in the wind |
| Scanned materials | Ground, stone, bark, twigs, grass and fern (Poly Haven, CC0) |
| Plants | Meadow, ferns and fir forest, moving in gusts of wind |
| Clouds | Calculated volumes lit by the sun, drifting; their shape does not change, and they throw no shadows on the mountains |
| Water | **Missing** |
| Light bounced between objects | **Missing** (only sky light and darkened corners) |

Nothing here may be called photorealistic yet.
