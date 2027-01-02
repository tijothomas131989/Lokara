# Decisions

Newest last. One decision, one reason. Conflicts between the three rule documents are settled in `MASTER-PLAN.md`, section 3.

| # | Date | Decision | Why |
|---|---|---|---|
| L1 | 2 Jan 2027 | The repository is public. | The owner's choice. So: no secrets, story texts or personal data in it. |
| L2 | 2 Jan 2027 | Application id `app.lokara.studio`. | Cannot change after the first Play release; can change until then. |
| L3 | 2 Jan 2027 | Android 10 (API 29) and 64-bit only. | Heat readings and safe shared storage start at 29; Filament and large scenes need 64 bits. |
| L4 | 2 Jan 2027 | Filament behind the Rust trait `Renderer`, reached through a small C++ shim. | It can be replaced without touching the rest. No decisions are made in C++. |
| L5 | 2 Jan 2027 | One thread owns the 3D engine; everyone else sends it messages. | Graphics belong to one thread, and no screen can block another. |
| L6 | 2 Jan 2027 | OpenGL ES on Android at first. | Filament's own default there. Vulkan is built in and will be measured. |
| L7 | 2 Jan 2027 | A final picture is the average of many passes, each with its own point on the pixel, lens and sun. | Smooth edges, depth blur and soft shadows from one method. Passes are separate steps, so the phone stays answerable. |
| L8 | 2 Jan 2027 | Equal input gives an equal picture. Random film grain is replaced by grain that depends only on the place in the picture. | The shot cache depends on it: a redrawn piece must match its neighbours. |
| L9 | 2 Jan 2027 | We compile Filament's materials with our own small tool. | Filament's ready-made compiler does not run on GitHub's machines. The library underneath is the same. |
| L10 | 2 Jan 2027 | Test builds are signed with a key kept in GitHub's cache. | New builds install over old ones. If the cache is lost, the app must be removed once. A real key comes with Play. |
| L11 | 2 Jan 2027 | No permissions in the release app, not even internet. | Stage 0 needs none. The build fails if one appears. |
| L12 | 2 Jan 2027 | The Android toolkit (NDK) is exactly the one Filament was built with, written in `scripts/ndk_version.txt`, and the linker rejects missing symbols. | With an older one everything built and passed, yet the engine could not load on Android. The emulator test found it. |
| L13 | 2 Jan 2027 | Film pieces are stored in our own small file: encoded frames plus a checksum. MP4 is written once, when joining. | Joining needs no re-encoding and no second reader, damage is always found, and storage can be tested without a phone. |
| L14 | 2 Jan 2027 | A piece is recognised by the cameras of its own frames, the visible scene, the format and the encoder. | A new ending redraws only the ending. A piece made by another encoder is never mixed in. |
| L15 | 2 Jan 2027 | Films are H.264 first. | Every phone and player has it. HEVC can join behind the same port when Stage 0 has numbers. |
| L16 | 2 Jan 2027 | While a film is made, the scene cannot change and the live view stands still. | A film must come from one scene. Making both smooth at once is work for later. |
| L17 | 2 Jan 2027 | Scanned surfaces are 2K KTX2 files (UASTC with Zstandard) inside the app. | One file fits every phone's graphics chip and keeps fine detail. Nothing is downloaded, so the app stays offline. |
| L18 | 2 Jan 2027 | Things have several levels of detail, chosen by distance in Rust, for the live view and films alike. Films choose by the height of the picture. | The Medium view may use one million triangles around the camera; a test holds that line. A small draft does not draw blades nobody can see. |
| L19 | 2 Jan 2027 | Firs are grown by our own code and carry photographed bark and twigs. Grass blades are cut from a scan; flat pictures of whole tufts looked like moss up close and were dropped. | Scanned whole trees have millions of triangles. Grown ones are light, every one can differ, and nothing else is needed for a new forest. |
| L20 | 2 Jan 2027 | The camera orbits within 19 m of the middle, where no tree stands. | A camera inside a tree shows nothing. Free movement needs real collision, which is later work. |
| L21 | 2 Jan 2027 | Clouds are calculated in Rust as volumes of fog lit by the sun, once per scene, and kept as a picture that drifts with the wind. | Photographed skies are fixed to one hour and one sun. Stories need any. Once per scene, because a phone cannot do it in every frame. |
| L22 | 2 Jan 2027 | Everything that moves by itself depends only on the world's time, which starts with the shot. The renderer gets moments (camera and time), never a clock. | A piece drawn again must match its neighbours to the pixel. Gust positions are reduced to angles with 64 bits, so an hour later motion is still smooth. |
| L23 | 2 Jan 2027 | The wind bends plants in the graphics chip by one shared piece of code. How stiff a plant is belongs to its material. | Trunk and twigs must move as one. Thousands of plants cost nothing on the processor. |
| L24 | 2 Jan 2027 | In a live view that stays open, clouds come to rest after some minutes. | They are a picture seen from one place and would look stretched when moved far. Shots are seconds long and not affected. |
| L25 | 2 Jan 2027 | Worlds are made from place recipes and kits (plan, 11.4). The AI model fills in recipes; it never creates shapes or pictures. | The only way a small model on a phone can give every story its own world, and every mistake can be corrected by changing one word. |
