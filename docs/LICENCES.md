# Licence register

Everything inside the app or used to build it. Add a line **before** adding a library, font, model or picture.

Allowed: Apache-2.0, MIT, BSD, ISC, Zlib, CC0; OFL for fonts. Ask the owner first: LGPL, MPL. Never: GPL or AGPL code linked into the app, or anything "non-commercial".

## In the app

| What | Version | Licence | Used for |
|---|---|---|---|
| Flutter, Dart, `material_ui` | 3.50.4 | BSD-3-Clause | Screens |
| `flutter_riverpod` | 3.5 | MIT | State |
| `go_router` | 18.2 | BSD-3-Clause | Routes |
| `flutter_rust_bridge` | 2.13.0 | MIT | Flutter ↔ Rust |
| Google Filament | 1.82.0 | Apache-2.0 | 3D drawing |
| `blake3` | 1 | CC0-1.0 or Apache-2.0 | Recognises unchanged film pieces |
| `glam` | 0.34 | MIT or Apache-2.0 | Mathematics |
| `libm` | 0.2 | MIT | Mathematics, same result on every device |
| Inter | 2020 | OFL-1.1 | Text |
| Sora | 2019 | OFL-1.1 | Headings |
| Logo | – | The owner's | Icon, start page |

Filament and the Rust libraries bring further parts. `scripts/collect_licences.py` gathers all their texts for the Licences page in the app; CI fails when its list is out of date.

## For building and testing only

| What | Licence |
|---|---|
| `cc`, `png` (Rust) | MIT or Apache-2.0 |
| `cargo-ndk`, `cargo-expand` | MIT or Apache-2.0 |
| Mesa lavapipe (software Vulkan) | MIT |
| `flutter_lints`, `flutter_test`, `integration_test` | BSD-3-Clause |

`docs/concept` holds React (MIT) as part of the owner's exported concept pages. It is not in the app.

## Pictures and models

| Files | What | Made by | Licence |
|---|---|---|---|
| `app/assets/world/meadow_*` | [forrest_ground_01](https://polyhaven.com/a/forrest_ground_01) | Poly Haven | CC0-1.0 |
| `app/assets/world/stone_*` | [rock_boulder_dry](https://polyhaven.com/a/rock_boulder_dry) | Poly Haven | CC0-1.0 |
| `app/assets/world/bark_*`, `twig_*` | [fir_tree_01](https://polyhaven.com/a/fir_tree_01), pictures only | Poly Haven | CC0-1.0 |
| `app/assets/world/grass_*` | [grass_medium_01](https://polyhaven.com/a/grass_medium_01), pictures only | Poly Haven | CC0-1.0 |
| `app/assets/world/fern_*`, `fern.shapes` | [fern_02](https://polyhaven.com/a/fern_02) | Poly Haven | CC0-1.0 |

`scripts/make_materials.py` holds the exact sources and checksums. It uses Basis Universal 1.50 (Apache-2.0) as a build tool only. Tests also use pictures made by our own code (`engine/world/src/test_pictures.rs`).
