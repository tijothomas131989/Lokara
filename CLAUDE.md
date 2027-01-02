# LOKARA: instructions for Claude Code

LOKARA is an offline 3D world and film studio for Android (Flutter + Rust). It films a real 3D world, so a mistake costs one shot and not a whole night of rendering. The owner works on a phone only: no laptop, no ADB. **GitHub Actions is the build machine.**

## Read first

1. `docs/MASTER-PLAN.md`: the plan. Section 3 settles conflicts between the rule documents.
2. `docs/STAGE-0.md`: where we are. **Only Stage 0 is open.** A stage starts when the gate before it has passed and the owner says so.
3. `docs/rules/`: the owner's three rule documents. `docs/concept/`: their 22 pages.
4. `docs/DECISIONS.md`: add a line for every decision a later reader would question.

## Layout

```
app/       Flutter. core/ (theme, routes, engine client) and features/<name>/{state,view}
engine/    Rust
  domain/           plain rules and data; depends on mathematics only
  application/      use cases and the ports they need (Renderer)
  world/            generators: land, rocks, sky
  render_filament/  the only crate that knows Filament (shim/ is C++)
  storage/          finished film pieces as crash-safe files
  video/            Android's own video encoder and MP4 writer
  bridge/           what Flutter and Android may call; translates only
scripts/   build, test and check; CI runs the same files
```

Dependencies point inwards only. `scripts/check_layers.sh` fails the build otherwise.

## Commands

```
scripts/fetch_filament.sh       once
scripts/test_engine.sh          all engine tests; pictures land in engine/target/pictures
scripts/generate_bridge.sh      after changing engine/bridge/src/api
cd app && flutter analyze && flutter test
cd app && flutter build apk --release --target-platform android-arm64
```

**Look at the pictures** after every change to light, materials or shapes. Passing tests do not mean it looks right.

## Rules

- No patchwork: fix causes, not symptoms. No dead buttons, no pages that only pretend.
- Colours live in `app/lib/core/design_system/theme/` only. A page's title stands in the top bar only.
- Touch targets 48 dp or more; pages must survive 200 % text.
- `unsafe` only in `render_filament`, `video` and `bridge`, each use with a SAFETY comment.
- No `unwrap`, `expect` or `panic` outside tests. Imported files are hostile until checked.
- Nothing slow in `main()` or `onCreate`. The release app asks for no permissions.
- Never call a picture photorealistic, or a stand-in finished, when it is not.
- Say what was not tried on a real phone.
- New library, font, model or picture: first a line in `docs/LICENCES.md`.
- Public repository: no secrets, keys, story texts or personal data.

## Messages to the owner

Short and plain, result first, one question at a time and only when blocked. Otherwise decide and record it.
