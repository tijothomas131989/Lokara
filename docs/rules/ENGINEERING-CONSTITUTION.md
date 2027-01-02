# LOKARA
## Permanent Engineering, Adaptive UI, 20-Theme Engine, Diagnostics & Strict Security Constitution

**Document Type:** Permanent Non-Negotiable Engineering Rulebook (Enforced on Every Build)  
**Product:** LOKARA (Offline-First AI-Directed Procedural 3D World & Cinematic Creation Studio)  
**Priority Platform:** Android (Designed for cross-platform expansion to iOS, Windows, macOS, and Linux)  
**Technology Stack:** Flutter / Dart (`lokara_ui`) + Rust (`lokara_core`) + Flutter Rust Bridge + Native 3D Renderer (Google Filament / `wgpu`) + Native Media Integrations (Android `MediaCodec` / future iOS `AVFoundation`)  
**Scope:** Applies permanently to every module, procedural generator, AI specialist adapter, world-logic rule, native library, UI screen, build, and release of **LOKARA**.  
**Version:** 1.0 (Permanent Baseline)  
**Date:** 17 December 2026  

---

## Table of Contents

1. [Supreme Law & Non-Negotiable Build Governance](#1-supreme-law--non-negotiable-build-governance)
2. [Rulebook Part I — Fully Responsive & Adaptive Multi-Form-Factor UI](#2-rulebook-part-i--fully-responsive--adaptive-multi-form-factor-ui)
3. [Rulebook Part II — Universal Center Alignment Architecture](#3-rulebook-part-ii--universal-center-alignment-architecture)
4. [Rulebook Part III — Authoritative 10-Family × 2-Mode (20 Distinct Appearances) Global Theme Engine](#4-rulebook-part-iii--authoritative-10-family--2-mode-20-distinct-appearances-global-theme-engine)
   - [4.1 Zero-Duplication Theme Architecture & Toggle Rule](#41-zero-duplication-theme-architecture--toggle-rule)
   - [4.2 The 10 Unmistakable Theme Families (20 Visually Distinct Appearances)](#42-the-10-unmistakable-theme-families-20-visually-distinct-appearances)
   - [4.3 Mandatory Three-Stop Gradient System & Human-Eye Visibility Rule](#43-mandatory-three-stop-gradient-system--human-eye-visibility-rule)
   - [4.4 Centralized Semantic Token Architecture (`LokaraColors.of(context)`)](#44-centralized-semantic-token-architecture-lokaracolorsofcontext)
   - [4.5 Theme-Aware Typography, Card Materials & Special Material Adaptation](#45-theme-aware-typography-card-materials--special-material-adaptation)
   - [4.6 Complete Component Coverage, Card Animations & Page Title Rule](#46-complete-component-coverage-card-animations--page-title-rule)
   - [4.7 Zero Legacy Hardcoded Colors & 20-Appearance Validation Matrix](#47-zero-legacy-hardcoded-colors--20-appearance-validation-matrix)
5. [Rulebook Part IV — Production-Grade Diagnostics & Health Control Center (Whole-App + Engine + AI)](#5-rulebook-part-iv--production-grade-diagnostics--health-control-center-whole-app--engine--ai)
   - [5.1 Core Truthfulness Rule & Live vs. Historical Separation](#51-core-truthfulness-rule--live-vs-historical-separation)
   - [5.2 Monitored LOKARA Subsystems (UI, Rust Core, 3D, Logic, AI & Export)](#52-monitored-lokara-subsystems-ui-rust-core-3d-logic-ai--export)
   - [5.3 Severity, Status, Calculated Health Score & Root-Cause View](#53-severity-status-calculated-health-score--root-cause-view)
   - [5.4 Human-Readable Copy & Export Reports (`Documents/LOKARA/Export/`)](#54-human-readable-copy--export-reports-documentslokaraexport)
   - [5.5 AI Ground-Truth Integration & Safe Non-Blocking Execution](#55-ai-ground-truth-integration--safe-non-blocking-execution)
6. [Rulebook Part V — Strict Security, Data Integrity, Privacy & Rights Enforcement](#6-rulebook-part-v--strict-security-data-integrity-privacy--rights-enforcement)
7. [Rulebook Part VI — Runtime Stability, Thread Safety & Regression Prevention](#7-rulebook-part-vi--runtime-stability-thread-safety--regression-prevention)
8. [Rulebook Part VII — Mandatory Every-Build & Pre-Release Verification Checklist](#8-rulebook-part-vii--mandatory-every-build--pre-release-verification-checklist)

---

## 1. Supreme Law & Non-Negotiable Build Governance

Every commit, development phase, Rust engine module, procedural generator, AI specialist adapter, world-logic update, and Flutter UI refinement in **LOKARA** is permanently bound by this constitution:

1. **Single-Source Architecture:** Never create duplicate theme repositories, duplicate diagnostic engines, duplicate navigation graphs, or parallel shadow project stores. Keep one authoritative editable `WORLD_LOGIC_MASTER.md` and inherit all centralized LOKARA platform foundations.
2. **Deterministic Engine First:** Keep all core project persistence, procedural generation, spatial math, physics, viewport rendering, and export functionality completely independent of AI. AI enhances planning; it never replaces deterministic engineering.
3. **Stop-the-Line Priority Rule:** If any build or diagnostic audit uncovers a real crash, freeze, ANR, GPU surface loss, touch lockup, project corruption, security vulnerability, privacy leak, unvalidated AI execution, theme collapse, or navigation regression—**STOP immediately**. Fix the root cause, verify the fix on a physical device, and re-run diagnostics before starting any new feature.
4. **Never Patch Around Foundation Bugs:** Visual defects must be fixed in the centralized Theme Engine; layout issues must be fixed in the Adaptive Layout Engine; reliability bugs must be fixed at their root Rust or Flutter subsystem—never hidden with screen-by-screen patchwork.
5. **Compilation Is Never Completion:** A build is valid only when compilation, static analysis, automated tests, security checks, 20-appearance human-eye theme validation, adaptive form-factor verification, and live physical-device runtime diagnostics all pass.

---

## 2. Rulebook Part I — Fully Responsive & Adaptive Multi-Form-Factor UI

LOKARA must deliver one unified, fluid, distortion-free Flutter UI that adapts seamlessly across every supported display environment without duplicating separate UI implementations per device type.

### 2.1 Supported Form Factors & Display Targets
* **Smartphones:** Compact portrait and landscape (including small screens and tall aspect ratios).
* **Tablets:** Medium and Expanded screens in portrait, landscape, and split-screen multi-window.
* **Foldable Devices:** Book posture, tabletop posture, unfolded displays, and dynamic fold/unfold configuration transitions with hinge/fold-aware pane splitting (`MediaQuery.displayFeatures`).
* **Desktop & ChromeOS Windows (Windows, macOS, Linux, ChromeOS):** Freeform resizable windows, keyboard shortcuts, pointer hover/scroll states, and extra-large screen widths.
* **Android TV & Google TV:** Leanback-safe overscan margins, clear D-pad directional focus traversal (`FocusTraversalGroup`), visible focus rings using theme tokens, and 10-foot readable typography.
* **Embedded & Web Environments:** Safe viewport scaling, touch/pointer parity, and fluid container constraints.

### 2.2 Mandatory Adaptive UI Engineering Rules
1. **Breakpoint-Driven Architecture:** Drive every layout breakpoint from Material 3 `WindowSizeClass` equivalents (`Compact`, `Medium`, `Expanded`, `Large`, `ExtraLarge`) via `LayoutBuilder` and `MediaQuery.sizeOf(context)`—never from device model checks or fixed screen assumptions.
2. **Zero Hard-Coded Screen Dimensions:** Avoid hard-coded fixed widths/heights (e.g., `width: 360`) that clip on small phones or leave empty oceans of dead space on tablets/desktops. Use `Expanded`, `Flexible`, `ConstrainedBox(maxWidth: ...)`, `SliverGridDelegateWithMaxCrossAxisExtent`, and responsive spacing/typography tokens scaled to the active breakpoint.
3. **Adaptive Navigation Chrome:** Automatically transform LOKARA's single navigation model by width class:
   * *Compact:* Fixed-slot `LokaraBottomNavigation` (with measured label widths and graceful icon-only fallback for long localized strings so labels never collide or disturb primary action geometry).
   * *Medium:* `LokaraNavigationRail`.
   * *Expanded / Large / Extra-Large / Desktop / TV:* Persistent or modal `LokaraNavigationDrawer` with multi-pane studio layouts (e.g., Interactive 3D Viewport + Scene Hierarchy/Inspector side-by-side, or Timeline + Camera Preview side-by-side, or `WORLD_LOGIC_MASTER.md` Editor + Rule Conflict Diff side-by-side).
4. **Fluid Orientation & Window Resizing:** Rotating a phone, unfolding a foldable, or resizing a desktop window must preserve navigation stack, scroll position, active 3D viewport camera state, timeline playhead, and form inputs without restarting the app or losing native renderer state.
5. **Accessible Scaling:** Enforce minimum $48\text{ dp}$ touch targets everywhere and support system text scaling (`MediaQuery.textScalerOf(context)`) up to $200\%$ without text clipping or layout overflow.

---

## 3. Rulebook Part II — Universal Center Alignment Architecture

LOKARA enforces a **Consistent Center Alignment Rule** across every screen and form factor to achieve calm visual equilibrium and an unmistakable, balanced studio identity.

### 3.1 Mandatory Center-Aligned Elements
The following elements **must** be centrally aligned within their containers across phones, tablets, foldables, desktop windows, Android TV, and Google TV:
* Top bar page titles (`LokaraTopBar`) and contextual studio headers.
* Screen headings, section titles, and subsection headers.
* Project summary cards, resource budgets, health scores, export estimates, and key KPI figures.
* Card icons, badges, thumbnails, titles, summary descriptions, and primary/secondary action buttons.
* Empty-state illustrations, messages, and call-to-action buttons.
* Loading indicators, generation/export progress labels, and status banners.
* Dialog headers, icons, conflict prompts, and modal summaries.

### 3.2 Anti-Clutter Consistency Rule
* **Never arbitrarily mix left, right, and center alignment within the same visual section or card.** Every sibling card in a grid or list must obey identical internal alignment geometry.

### 3.3 Documented, Intentional Accessibility & Usability Exceptions
Deviate from center alignment **only** when start/reading-direction alignment is explicitly required for comprehension, precision editing, accessibility, or established usability conventions:
1. **Long-Form Story Briefs, AI Plans & Markdown Rule Editing:** Multi-line story descriptions, `WORLD_LOGIC_MASTER.md` prose/YAML/JSON blocks, and AI Director narrative breakdowns use start-alignment (`TextAlign.start`) for legibility and editing accuracy.
2. **Multi-Line Text Inputs, Search Bars & Conflict Diffs:** User prompt inputs, rule search bars, and side-by-side rule conflict comparisons align to reading direction (`start`), while surrounding section headers and action strips remain centered.
3. **Scene Hierarchy Trees, Timeline Tracks & Numeric Inspectors:** Parent/child scene-graph trees, camera/animation timeline tracks, transform coordinates (X/Y/Z), and diagnostic key-value tables align cleanly to grid/tree axes for rapid scanning.
4. **RTL Locale Respect:** Wherever `start`/`end` exceptions apply, always use `TextAlign.start` and `AlignmentDirectional.centerStart` (never hard-coded `left`/`right`) so RTL languages mirror cleanly.

---

## 4. Rulebook Part III — Authoritative 10-Family × 2-Mode (20 Distinct Appearances) Global Theme Engine

This section defines the **permanent, centralized Global Theme Engine** inside `core/design_system/theme/`. Every screen, dialog, sheet, widget, 3D viewport HUD overlay, and future LOKARA module must consume this engine exclusively.

### 4.1 Zero-Duplication Theme Architecture & Toggle Rule

* **Exact Formula:** **10 Distinct Theme Families × 2 Visual Modes (Light / Dark Toggle) = 20 Unmistakable Appearances.**
* **Single Mode Toggle:** The application provides a single clean **Light / Dark mode toggle button** (`LokaraThemeMode.light` / `LokaraThemeMode.dark`).
* **Strictly Forbidden Concepts:**
  * NO separate "Deep Black" theme system.
  * NO separate "AMOLED" theme system or multiple AMOLED variants.
  * NO "Standard", "Black Mode", or "Special Black Mode" mode names—use **Light** and **Dark** exclusively.
  * NO duplicated theme repositories or screen-local color palettes.
* **Supreme Visual Law:**
  * **DARK DOES NOT MEAN BLACK.** Every dark appearance must unmistakably showcase the deep, rich hue of its own theme family. Never collapse multiple dark themes toward `#000000`, generic dark gray, or generic dark brown.
  * **LIGHT MUST BE GENUINELY LIGHT.** Every light appearance must immediately look unmistakably light—using theme-tinted luminous canvases, light surfaces, light cards, dark readable typography, and strong family accents (never plain sterile white everywhere, and never merely a slightly lightened dark theme).

### 4.2 The 10 Unmistakable Theme Families (20 Visually Distinct Appearances)

The 10 theme families are deliberately spaced across maximally separated perceptual sectors of the color wheel so **zero two families ever look similar to the human eye** in either Light or Dark mode:

| # | Theme Family | Light Mode Identity (Genuinely Light + Tinted) | Dark Mode Identity (Deep Family Hue — Never Generic Black) | Primary Accent Character |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **Pure Violet** *(Obsidian / Violet)* | Pale Lavender → Soft Lilac → Misty Violet | Deep Midnight Violet → Rich Plum → Royal Indigo | Vivid Amethyst Violet |
| **2** | **Ivory Indigo** *(Off White / Indigo)* | Warm Ivory → Soft Parchment → Cool Alabaster-Indigo | Deep Twilight Indigo → Slate-Indigo → Muted Periwinkle | Crisp Cobalt Indigo |
| **3** | **Emerald Forest** *(Emerald Green)* | Pale Mint → Soft Dew Green → Light Seafoam Emerald | Deep Pine Forest → Rich Emerald → Luminous Jade | Vibrant Emerald Green |
| **4** | **Royal Sapphire** *(Royal Blue)* | Pale Glacier Sky → Soft Powder Blue → Light Sapphire | Deep Abyssal Navy → Royal Blue → Rich Sapphire | Electric Royal Blue |
| **5** | **Imperial Gold** *(Golden Yellow)* | Warm Champagne → Pale Honey Ivory → Soft Golden Cream | Deep Burnished Amber → Warm Copper-Bronze → Rich Golden Ochre | Radiant Imperial Gold |
| **6** | **Crimson Ruby** *(Scarlet / Ruby)* | Pale Rosewater → Soft Blush Petal → Light Coral-Rose | Deep Wine Burgundy → Velvety Crimson → Glowing Ruby | Bold Ruby Crimson |
| **7** | **Arctic Cyan** *(Glacier Teal / Cyan)* | Pale Ice Mist → Cool Aqua → Light Turquoise-Cyan | Deep Ocean Trench → Rich Teal-Cyan → Luminous Cerulean | Electric Arctic Cyan |
| **8** | **Volcanic Sunset** *(Tangerine / Terracotta)* | Pale Apricot → Soft Peach Cream → Warm Cantaloupe | Deep Volcanic Rust → Rich Terracotta → Fiery Burnt Orange | Vibrant Tangerine Orange |
| **9** | **Orchid Magenta** *(Fuchsia / Berry)* | Pale Blossom Pink → Soft Orchid → Light Rose-Magenta | Deep Mulberry → Rich Berry Magenta → Luminous Fuchsia | Electric Orchid Magenta |
| **10** | **Botanical Citrus** *(Chartreuse / Olive Lime)* | Pale Pistachio → Soft Spring Mist → Light Lime-Sage | Deep Moss Olive → Rich Botanical Chartreuse → Vibrant Forest Lime | Crisp Botanical Lime |

> **Human-Eye Differentiation Mandate:** Viewing screenshots of all 10 Light appearances side-by-side—or all 10 Dark appearances side-by-side—must allow any human observer to identify all 10 families instantly without reading labels or inspecting tiny icons. Theme identity must permeate backgrounds, surfaces, cards, gradients, borders, typography accents, icons, navigation chrome, primary action/FAB surfaces, and decorative elements.

### 4.3 Mandatory Three-Stop Gradient System & Human-Eye Visibility Rule

Every major theme surface **must** use a genuine **three-stop gradient** (`COLOR 1 → COLOR 2 → COLOR 3`):
* **Applies To:** Root backgrounds, major containers, normal cards, special highlight cards, top app bar, navigation chrome (Bottom Bar / Rail / Drawer), primary action / FAB controls, and prominent banners.
* **Excluded Where Harmful:** Do not force multi-stop gradients onto tiny switches, small text inputs, dense timeline/keyframe cells, or micro-badges where gradients harm legibility.
* **Anti-Subtlety Rule (Human-Eye Visibility Test):**
  * **FORBIDDEN:** `Stop 1 ≈ Stop 2 ≈ Stop 3` (mathematically distinct hex codes that look flat to the human eye).
  * **REQUIRED:** Meaningful, harmonious progression across lightness, saturation, and/or adjacent hue so all three gradient zones are unmistakably visible on a normal phone, tablet, or desktop display **without zooming in**. If the three stops are too subtle to distinguish immediately, strengthen them inside the Theme Engine.
* **Consistent Global Direction:** Use **Top-Left → Bottom-Right** (`Alignment.topLeft` → `Alignment.bottomRight`) consistently as LOKARA's primary gradient vector across all reusable surfaces. Never randomly flip gradient directions between components.

### 4.4 Centralized Semantic Token Architecture (`LokaraColors.of(context)`)

All colors flow through one immutable `ThemeExtension<LokaraColorTokens>` registered on `ThemeData.extensions` and accessed via `LokaraColors.of(context)`:

* **Background (3-Stop):** `backgroundStart`, `backgroundMiddle`, `backgroundEnd`
* **Surface & Elevated Surface (3-Stop each):** `surfaceStart`, `surfaceMiddle`, `surfaceEnd`, `elevatedSurfaceStart`, `elevatedSurfaceMiddle`, `elevatedSurfaceEnd`
* **Card:** `cardStart`, `cardMiddle`, `cardEnd`, `cardBorder`, `cardSelectedBorder`, `cardShadow`, `cardGlow`
* **Typography:** `textPrimary`, `textSecondary`, `textMuted`, `textOnAccent`, `heading`, `sectionHeading`, `caption`
* **Accents:** `accent`, `accentLight`, `accentDark`, `accentContainer`, `accentOnContainer`
* **Icons:** `iconPrimary`, `iconSecondary`, `iconMuted`, `iconSelected`
* **Navigation:** `navigationStart`, `navigationMiddle`, `navigationEnd`, `navigationBorder`, `navigationSelected`, `navigationIcon`, `navigationText`
* **Primary Action / FAB:** `primaryActionStart`, `primaryActionMiddle`, `primaryActionEnd`, `primaryActionIcon`, `primaryActionBorder`, `primaryActionGlow`
* **Controls:** `switchTrack`, `switchThumb`, `sliderTrack`, `sliderActive`, `chipBackground`, `chipSelected`, `chipBorder`, `inputBackground`, `inputBorder`, `inputFocusedBorder`
* **Dividers & Accents:** `divider`, `decorativeLine`, `decorativeAccent`
* **Semantic Status (Readable on all 20 appearances):** `success`, `warning`, `error`, `info`
* **Theme-Adapted Special Materials:**
  * *Viewport HUD Optical Glass (for 3D overlay toolbars & camera controls):* `hudGlassSurface`, `hudGlassBorder`, `hudGlassHighlight`, `hudGlassText`
  * *Blueprint / Parchment (for Story Briefs & `WORLD_LOGIC_MASTER.md` specs):* `blueprintBase`, `blueprintGridTint`, `blueprintRuleLine`
  * *Studio Slate / Tactile Folio (for Project Covers & Export Studio headers):* `folioBase`, `folioHighlight`, `folioShadow`, `folioBorder`, `folioAccent`

### 4.5 Theme-Aware Typography, Card Materials & Special Material Adaptation

1. **Theme-Aware Typography (`LokaraTypography`):**
   * **Light Mode:** Primary text uses deep family-compatible dark slate/navy/charcoal; secondary uses medium slate; muted uses soft readable slate; headings use strong dark family-compatible ink; accent uses active theme accent. **Never use white text on pale light cards.**
   * **Dark Mode:** Primary text uses near-white or very light family-tinted neutral; secondary uses cool light neutral; muted uses readable mid-light tone; headings use bright near-white or family accent. **Never assume pure `#FFFFFF` everywhere, and never use dark text on dark cards.**
   * **No Universal Gold Text:** Gold is restricted to the Imperial Gold family and explicit decorative accents—never forced as universal text across other themes.
   * **Accessibility Harmony:** High-Contrast boost and system font scaling layer cleanly over `LokaraColors.of(context)` without breaking token authority.
2. **Three-Class Card Architecture:**
   * **Type A — Normal Theme Card:** Active theme 3-stop gradient + `cardBorder` + `cardShadow` + theme typography/icons. Never generic brown or flat black.
   * **Type B — Special Highlight Card:** Stronger theme 3-stop gradient + `cardGlow` + `cardSelectedBorder` + controlled decorative highlight (e.g., Active Project Header, Health Summary Header, Recommended Specialist Model, Approved Production Plan).
   * **Type C — Special Material Card:** Reserved exclusively for genuine tactile/studio surfaces (e.g., 3D Viewport HUD optical frosted glass, Story/Rule blueprint parchment, Studio folio covers). Must render authentic procedural depth/edge contrast and **adapt its tint to all 10 theme families**—never reverting to generic brown, flat gray, or a fake glossy rectangle.

### 4.6 Complete Component Coverage, Card Animations & Page Title Rule

* **100% Component Coverage:** App foundation & system bars, `LokaraTopBar`, `LokaraNavigation` (Bottom Bar / Rail / Drawer), Primary Action / FAB, Home / Projects, Create Studio, AI Director & Plan Review, World Editor (3D Viewport HUD overlays, Gizmo toolbars, Scene Hierarchy & Inspector), World Logic Manager (`WORLD_LOGIC_MASTER.md` editor & conflict dialogs), Model Hub, Timeline, Export Studio (Video, Still Image, 3D Print), Project Settings, Diagnostics & Health Control Center, Dialogs, Bottom Sheets, Menus, Empty/Loading/Error states—**zero screens may bypass the Theme Engine.**
* **Single Page Title Rule:** Every screen's page title lives exclusively inside `LokaraTopBar`. Never duplicate the screen title again directly beneath the top bar (genuine body subsection headers are permitted).
* **Centralized Restrained Card Animation System (`LokaraMotion`):**
  * *Enter:* Subtle fade + slight vertical rise and/or $0.97 \to 1.0$ scale.
  * *Press:* Crisp, subtle press scale feedback.
  * *Selection:* Smooth animated border, accent transition, and restrained glow.
  * *State & Theme Switch:* Smooth `ThemeExtension.lerp` / interpolated gradient transitions without flickering.
  * *List Entrance:* Short controlled stagger.
  * *Strict Prohibitions:* No excessive bouncing, no infinite shimmer loops on every card, no aggressive pulsing, no frame-dropping animations, and **automatic instant simplification when `MediaQuery.disableAnimationsOf(context)` (Reduced Motion) is active**.
* **Zero-Disruption Theme Switching:** Toggling Light/Dark or switching across any of the 10 families is strictly a **presentation concern**. It must animate immediately in-place while preserving navigation stack, scroll position, active 3D viewport surface, timeline playhead, form inputs, and Rust engine state—with **zero Activity/app recreation, zero project reloads, and zero business-logic side effects**.
* **Performance Rule:** Pre-compute immutable theme token objects and cache `LinearGradient` instances. Never allocate heavy bitmaps or run filesystem/Rust/network work inside Flutter `build()`.

### 4.7 Zero Legacy Hardcoded Colors & 20-Appearance Validation Matrix

* **Hardcoded Color Ban:** Enforce `dart analyze` / custom lint / CI checks flagging raw `Color(0x...)`, `Colors.white`, `Colors.black`, or fixed RGB/ARGB literals outside `core/design_system/theme/`. Only documented, intentional exceptions (e.g., 3D viewport X/Y/Z axis gizmos or scientific/debug collision overlays) are permitted.
* **Mandatory 20-Appearance Audit Matrix:** Before every major UI release, inspect all **20 appearances** (10 Families × Light & Dark) verifying:
  1. Unmistakable Lightness (all 10 Light themes) and rich non-black Family Darkness (all 10 Dark themes).
  2. Immediate human-eye distinction across all 10 families (zero collapsing into brown/black/gray/near-duplicate hues).
  3. Clearly visible 3-stop gradient progression and consistent Top-Left → Bottom-Right direction.
  4. WCAG AA/AAA text, icon, control, input, badge, and selected-state contrast (never relying on color alone—pair color with border, icon, shape, and typography).
  5. Theme-adapted special materials (HUD glass/blueprint/folio) and zero hardcoded legacy surfaces.

---

## 5. Rulebook Part IV — Production-Grade Diagnostics & Health Control Center (Whole-App + Engine + AI)

LOKARA includes a dedicated, full-screen **Diagnostics & Health Control Center** (`settings/diagnostics`, accessed via Settings and using `LokaraTopBar` with no duplicated page title) that serves both **human troubleshooting** and **live ground-truth telemetry for LOKARA's AI Director & Runtime Orchestrator**.

### 5.1 Core Truthfulness Rule & Live vs. Historical Separation

* **MOST IMPORTANT RULE — NEVER FABRICATE AN ISSUE:** Every issue shown under **CURRENT HEALTH** must originate from an actual, measurable runtime check on the current device. Never generate placeholder warnings or fake "100% healthy" values.
* **Strict Two-Section Separation:**
  1. **`CURRENT HEALTH`:** Displays only real, live measurements from the latest audit. If zero active issues exist, displays `✓ NO ACTIVE ISSUES — All monitored systems are currently healthy.`
  2. **`INCIDENT HISTORY`:** An expandable ledger showing *only* real, verified past LOKARA engineering/runtime incidents (each permanently marked `RESOLVED` with actual root cause, affected components, and resolution—never inventing dates or displaying historical items as active).

### 5.2 Monitored LOKARA Subsystems (UI, Rust Core, 3D, Logic, AI & Export)

The central `LokaraDiagnosticsAggregator` reuses existing subsystem monitors (never duplicating repositories, logs, or business logic) and audits **14 live health groups**:

| # | Subsystem Group | Live Measurable Checks |
| :--- | :--- | :--- |
| **1** | **Application & Startup** | Process state, cold-start duration, last successful startup, crash/uncaught exception count, ANR evidence, Flutter UI/raster frame pacing. |
| **2** | **UI, Adaptive Layout & Navigation** | Current route, active breakpoint/form-factor state, `LokaraNavigation` slot geometry, transient FAB/overlay state (verifying zero stuck popups), layout overflow warnings. |
| **3** | **Project Storage & Persistence** | `project.json` manifest validity, schema version, atomic write health, recovery snapshot status, checksum integrity, failed save/reopen count, storage exhaustion guard. |
| **4** | **Native Rust Core & 3D Renderer** | Flutter Rust Bridge ping, native 3D renderer backend (Filament / `wgpu`) status, active Quality Tier (`Simplified` / `Balanced` / `Advanced`), rolling $P_{95}$ frame time, thermal governor state, GPU memory & chunk streaming status. |
| **5** | **World Logic System** | Active writable `WORLD_LOGIC_MASTER.md` presence & checksum, Markdown/YAML/JSON parser status, rule registry index health, active conflict count, declarative AST evaluator status. |
| **6** | **Procedural Geometry & World Engine** | Registered generator availability, deterministic seed reproducibility check, terrain chunk seam validation, mesh/texture cache bounds, spatial index health. |
| **7** | **Physics & Environmental Simulation** | Rigid-body physics solver (e.g., Rapier3D) status, fixed timestep budget compliance, active approximation warnings, simulation stress/frame-drop status. |
| **8** | **Model Hub & Local Model Storage** | Installed specialist models, SHA-256 checksum validity, metadata & licence completeness, resumable download checkpoints, managed storage usage. |
| **9** | **AI Runtime Orchestrator & Director** | Sequential load/unload scheduler status, available RAM & KV-cache memory guard, active specialist model state, AI JSON schema validation failure rate, semantic anchor resolution health. |
| **10** | **Camera, Animation & Timeline** | Active camera bindings, shot continuity checks, timeline track sync, skeleton/rig evaluation status, selective rerender cache health. |
| **11** | **Video, Still-Image & 3D-Print Export** | Android `MediaCodec` (or platform encoder) availability, active/interrupted export checkpoints, audio muxing status, STL/3MF watertight & manifold mesh validator health. |
| **12** | **Storage, Caches & Filesystem** | `Documents/LOKARA/` accessibility, available device storage, LOKARA disk footprint, disposable cache limits, orphan files, broken reference-image paths. |
| **13** | **Security, Privacy & Rights** | Imported file/JSON/Markdown validator active status, path-traversal guard, model checksum enforcement, local-first storage verification, reference-image consent & licence tracking status. |
| **14** | **Localization, Accessibility & Theme** | Active locale, translation coverage & missing keys, text-scale/reduced-motion state, active theme family (1–10), Light/Dark mode, 3-stop gradient token completeness & contrast validation. |

### 5.3 Severity, Status, Calculated Health Score & Root-Cause View

* **Exact Severity Levels:**
  * `CRITICAL`: App may crash, freeze, corrupt project data, lose GPU surface, expose sensitive files, or become unusable.
  * `HIGH`: Major procedural, 3D rendering, world-logic, AI runtime, export, or persistence subsystem is malfunctioning.
  * `MEDIUM`: Feature degradation, thermal throttling, or configuration issue requiring attention.
  * `LOW`: Minor recoverable condition.
  * `INFO`: Informational check with no active problem.
* **Exact Status Levels:** `HEALTHY`, `WARNING`, `ACTION REQUIRED`, `CRITICAL`, `CHECKING`, `UNAVAILABLE`.
* **Calculated Health Score (`0–100`):** Displayed prominently in the centered `LOKARA Health` summary header alongside checks passed, warnings, active issues, resolved incidents, and last full audit timestamp. Computed deterministically from live weighted check results—never hardcoded.
* **Structured Root-Cause Deep Dive:** Tapping any subsystem or active/historical issue opens a clean, dismissible root-cause view displaying:
  1. **`WHAT HAPPENED`**
  2. **`WHY IT HAPPENED`**
  3. **`WHAT WAS AFFECTED`**
  4. **`WHAT WAS DONE`**
  5. **`CURRENT STATUS`**
  6. **`HOW TO VERIFY`**

### 5.4 Human-Readable Copy & Export Reports (`Documents/LOKARA/Export/`)

Provide four real, fully functional Quick Actions: **`RUN FULL DIAGNOSTIC`**, **`COPY DIAGNOSTIC REPORT`**, **`EXPORT DIAGNOSTIC REPORT`**, and **`REFRESH`**.

* **Clipboard Copy & File Export:**
  * Copies a clean, human-readable plain-text report (never raw JSON as the primary report) to the system clipboard.
  * Exports the exact same sanitized report into LOKARA's scoped storage at:
    `Documents/LOKARA/Export/Lokara_Diagnostics_YYYYMMDD_HHmmss.txt`
* **Mandatory Privacy Masking:** Diagnostic reports **must NEVER** contain API keys, secrets, authentication tokens, private story text, identifiable personal reference-image paths/metadata, or user personal identifiers. Sensitive paths and identifiers are masked automatically before formatting.

### 5.5 AI Ground-Truth Integration & Safe Non-Blocking Execution

* **Whole-App AI Diagnosis Bridge:** A read-only diagnostics summary interface exposes sanitized live hardware, memory, thermal, generator, and model telemetry to the AI Runtime Orchestrator and AI Director so planning adapts honestly to real device limits without guessing.
* **Fault Isolation:** If any single subsystem check throws an exception or times out, catch it safely, mark *only* that subsystem `UNAVAILABLE` with the exact reason, and continue auditing all remaining systems. The Diagnostics page itself must remain the safest, most crash-proof screen in LOKARA.
* **Main-Thread Safety & Zero Startup Regression:**
  * **NEVER** trigger a full diagnostic scan synchronously inside `main()` or Android `MainActivity.onCreate()`.
  * Execute all filesystem, checksum, Rust, and hardware probe checks strictly on background threads / Rust async workers / Flutter Isolates.
  * Use zero full-screen blocking `Popup` overlays on the Diagnostics dashboard.

---

## 6. Rulebook Part V — Strict Security, Data Integrity, Privacy & Rights Enforcement

Because LOKARA handles user creative projects, imported reference images, downloaded AI models, and editable world-logic rules, strict defense-in-depth security is mandatory on **every single build**:

### 6.1 Project Integrity, Storage & Input Validation
1. **Atomic Writes & Recovery Snapshots:** All project manifests (`project.json`), scene graphs, timelines, and `WORLD_LOGIC_MASTER.md` edits must use atomic file replacement with pre-commit validation and recovery snapshots. Never overwrite the last valid file before a replacement passes validation.
2. **Untrusted Input Boundary:** Treat all imported project archives, reference images, third-party model metadata, AI JSON plans, and user-edited Markdown rules as untrusted input. Validate schemas, field ranges, file sizes, and types before passing data to Rust generators or the 3D renderer.
3. **Path-Traversal Prevention:** Enforce strict canonicalized relative paths inside project and managed storage directories; reject any path traversal (`../`), symlink escape, or write outside LOKARA's scoped storage.
4. **Zero Secrets in Code or Exports:** Never commit API keys, signing keys, or credentials. Keep private projects local by default.

### 6.2 AI Director & World Logic Execution Guardrails
1. **Zero Arbitrary Code Execution:** Never execute arbitrary code, shell commands, native libraries, or unrestricted scripts from `WORLD_LOGIC_MASTER.md`, downloaded model packages, or imported project assets.
2. **Declarative Rule Sandbox:** User-authored world-logic rules must execute strictly through a restricted declarative expression AST bound to reviewed, allowlisted Rust operations with explicit evaluation and timeout limits.
3. **Validated AI Plans Only:** All AI Director outputs must be versioned, schema-validated JSON documents using semantic anchors (resolved and collision-checked by Rust)—never raw executable commands.
4. **Human Sovereignty Over Consequential Actions:** Plan commits, rule conflict resolutions, destructive project deletions, and external exports require explicit user review and confirmation. AI may explain conflicts or suggest plans, never silently overwrite user data or master rules.

### 6.3 Privacy, Consent, Licensing & Binary Hardening
1. **Local-First Privacy & Minimal Permissions:** Core creation, editing, preview, and export work completely offline. Request storage, camera, microphone, or media permissions only when the specific feature requires them, with clear permission rationales.
2. **Consent & Rights for Reference Workflows:** Clearly explain how imported reference images are stored and used, provide immediate deletion controls, and display explicit consent and rights notices for identifiable people or copyrighted references.
3. **Supply-Chain & Model Verification:** Every downloaded specialist model must pass streaming **SHA-256 checksum** verification, metadata validation, and third-party licence/attribution tracking before activation.
4. **Native Memory Safety & Build Hardening:** Keep parsing, rule validation, procedural generation, and export preparation in safe **Rust** (`#![forbid(unsafe_code)]` outside minimal audited FFI shims). Disable cleartext HTTP (`usesCleartextTraffic="false"`), restrict exported Android components, and enable release code shrinking/obfuscation.

---

## 7. Rulebook Part VI — Runtime Stability, Thread Safety & Regression Prevention

The following anti-patterns are **permanently banned** across the entire LOKARA codebase to guarantee zero startup freezes, zero ANRs, zero memory blowups, and zero touch-lockup bugs:

1. **Zero Main-Thread / UI-Isolate Blocking on Startup:** Never execute filesystem scans, project recovery checks, `WORLD_LOGIC_MASTER.md` indexing, model checksum verification, or heavy native initialization synchronously inside `main()` or `MainActivity.onCreate()`. Dispatch all startup background work asynchronously *after* the first Flutter frame renders.
2. **Sequential Specialist Model Discipline:** Load one specialist AI model at a time by default, check available memory (including KV-cache and GPU overhead) before loading, persist task output before unloading, and explicitly release native model resources before loading the next specialist.
3. **No Persistent Transient Overlay / Popup State:** Never persist transient UI overlays—such as expanded FAB menus, floating tooltips, or temporary bottom sheets—across Activity/app recreation. Transient overlays must always reset safely to collapsed on recreation to prevent silent touch-interception lockups.
4. **Fixed-Slot Localization-Safe Navigation Geometry:** Navigation bars and rails must use deterministic fixed slot widths with measured adaptive label sizing and graceful icon-only/ellipsis fallbacks so long translations never cause label collisions or primary action interference.
5. **Zero Blocking I/O in Flutter `build()` or Theme Layers:** Theme switching, gradient rendering, and card animations must never read disk, query storage, or perform synchronous decoding on the UI thread.
6. **Strict Lifecycle Cleanup for Native Resources:** Always pause/detach native 3D rendering surfaces, release GPU buffers, cancel Rust cancellation tokens, unload active AI runtimes on low-memory callbacks, and finalize/checkpoint `MediaCodec` encoders cleanly on app pause/dispose.

---

## 8. Rulebook Part VII — Mandatory Every-Build & Pre-Release Verification Checklist

No build or development phase of **LOKARA** may be marked complete until every applicable gate below passes on a physical target device:

### A. Build, Static Analysis & Native Safety
- [ ] Clean Flutter + Rust (`cargo-ndk` / Flutter Rust Bridge) + Native 3D Renderer build succeeds for both Debug and Release configurations.
- [ ] `dart analyze`, Flutter widget/unit tests, `cargo clippy --deny warnings`, and `cargo test` pass 100%.
- [ ] Zero hardcoded legacy theme colors detected by lint checks outside `core/design_system/theme/`.

### B. Responsive UI & Center Alignment
- [ ] Verified across Compact phone (portrait & landscape), Tablet/Foldable multi-pane, Desktop/ChromeOS resizable window, Android TV D-pad focus, and 200% text scale—zero clipping, distortion, or dead space.
- [ ] Universal center alignment verified across headings, titles, cards, dashboards, stats, empty/loading states, and dialogs; start-alignment restricted strictly to documented readability/editing exceptions.
- [ ] Page titles appear exclusively in `LokaraTopBar` (zero duplicated titles below the top bar).

### C. 20-Appearance Theme Engine Audit
- [ ] Confirmed zero Deep Black / AMOLED / duplicate theme architectures exist—only **10 Theme Families × 2 Modes (Light / Dark toggle) = 20 Appearances**.
- [ ] All 10 Light appearances look genuinely light and clearly distinct from one another.
- [ ] All 10 Dark appearances look genuinely dark, retain unmistakable family hue, and never collapse into black, gray, or generic brown.
- [ ] Visible three-stop gradients verified by human eye across backgrounds, surfaces, cards, navigation, and primary actions using consistent Top-Left → Bottom-Right direction.
- [ ] Theme switching updates immediately and smoothly without flickering, app recreation, navigation reset, 3D viewport reset, or state loss.
- [ ] Special materials (HUD glass/blueprint/folio) preserve authentic depth and adapt cleanly across all 10 families.

### D. Diagnostics, Stability & Runtime Verification
- [ ] Diagnostics & Health Control Center opens instantly off the UI thread, runs Full Diagnostic with zero freeze/ANR, reports only real live measurements, and separates `CURRENT HEALTH` from `INCIDENT HISTORY`.
- [ ] `Copy Diagnostic Report` populates clipboard with sanitized human-readable text; `Export Diagnostic Report` creates a real sanitized `.txt` report inside `Documents/LOKARA/Export/`.
- [ ] Verified across pause/resume, interrupted save recovery, Light/Dark toggle, long localized strings, and cold app restart—zero crashes, zero touch locks, zero uncontrolled memory growth.

### E. Strict Security, Privacy & Engine Trust Verification
- [ ] Atomic writes, recovery snapshots, path-traversal guards, and SHA-256 model checksum verification confirmed active.
- [ ] `WORLD_LOGIC_MASTER.md` declarative AST sandbox blocks arbitrary code execution; AI JSON validator rejects malformed or unapproved plans; STL/3MF validator blocks non-watertight/non-manifold exports.
- [ ] Zero plaintext secrets, private story text, or identifiable user/reference PII present in logs, clipboard copies, or exported diagnostic files.

---
*End of Document — LOKARA Permanent Engineering, Adaptive UI, 20-Theme Engine, Diagnostics & Security Constitution*