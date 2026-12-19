# LOKARA — Concept UI Design System Specification

**Source Concept Archive:** `LOKARA_App_Pages_Concept-project.zip` (22 artboards, `390px` mobile baseline)  
**Rollout Strategy:** One page at a time, fully wired to `LokaraStudioController` + Rust FFI + navigation before moving to the next page.  
**Theme Coverage:** Mandatory compatibility with **all 20 appearances** (10 `LokaraThemeFamily` × 2 `LokaraThemeMode` Light/Dark). Zero hardcoded `Color(0x...)`, `Colors.white`, or `Colors.black` outside `lokara_ui/lib/core/design_system/theme/`.

---

## 1. Visual Grammar & Universal Rules (Applies to Every Page — Current & Future)

| Element | Concept Rule (`Main.dc.html` baseline) | Theme Token Mapping (`LokaraColors.of(context)`) |
| :--- | :--- | :--- |
| **Canvas Backdrop** | Diagonal 3-stop gradient + two subtle ambient radial glow orbs (accent left, warm gold/decorative right) | `backgroundStart` → `backgroundMiddle` → `backgroundEnd`; orbs: `accent` (0.30α) & `decorativeAccent` (0.16α) |
| **Hero Header** | Full-bleed fantasy artwork masked smoothly into canvas, left dark-to-transparent scrim, emblem + metallic wordmark + tagline, top-right floating circular Notifications (with badge) & Profile/Settings avatar (accent ring + gear badge) | Scrim blends into `backgroundStart`; glass icon ring uses `hudGlassSurface` / `hudGlassBorder`; badge uses `error`; avatar ring uses `decorativeAccent` / `primaryActionStart` |
| **Section Title Bar** | 3-column row: left gradient hairline fading into accent, centered bold title, right `See all ›` / `Details ›` link | Hairline: `transparent → decorativeAccent`; title: `heading`; link: `accentLight` |
| **Standard Card** | `18–20px` radius, diagonal 3-stop gradient, `1px` luminous border, inner top sheen, crisp bottom 3D lip shadow | `cardStart` → `cardMiddle` → `cardEnd`, border `cardBorder`, lip `cardShadow` |
| **Highlight Card** | `20–22px` radius, stronger diagonal gradient, `1.5px` accent/gold border, soft ambient glow + 3D lip | `cardMiddle` → `cardEnd` → `accentContainer`, border `cardSelectedBorder`, glow `cardGlow` |
| **Primary CTA Button** | Rounded-rect (`13–16px`), tactile gradient bevel, inner highlight, crisp bottom lip, `minHeight: 36–48dp` | `primaryActionStart` → `primaryActionMiddle` → `primaryActionEnd`, text/icon `primaryActionIcon`, border `primaryActionBorder`, glow `primaryActionGlow` |
| **Progress Bar** | Recessed dark track (`6–8px` height), rounded capsule fill with 3-stop smooth gradient | Track: `backgroundStart` (0.65α); fill: `info` → `success` → `decorativeAccent` |
| **Circular Ring Gauge** | Rotated `-90°` sweep arc (`width: 8–9`), rounded caps, recessed track, bold centered value | Track: `backgroundStart` (0.60α); gradient arc: `accentLight` → `accent` → `success` (or `warning` → `decorativeAccent`) |
| **Alert / Status Card** | Colored `1px` border + matching circular tinted icon badge (`Render done` / `Model paused` / `Backup saved`) | Border & icon: `success`, `warning`, `info`, or `error` |
| **Bottom Navigation (Compact)** | Floating 3D pill bar (`height: 76px`, `28px` radius), 5 slots: `Home`, `Projects`, elevated gold-ringed `+ Create` orb, `Studio`, `Library`, glowing active underline | Pill: `navigationStart/Middle/End`, border `navigationBorder`; active: `decorativeAccent`/`iconSelected`; orb ring: `decorativeAccent` → `primaryActionStart` |
| **Wide / Tablet / TV Navigation** | Preserves `LokaraAdaptiveScaffold` Rail (`medium`) and Drawer (`expanded`/TV) with `LOKARA STUDIO` branding and D-pad traversal | Uses identical `navigation*` tokens |
| **Spacing & Typography** | `14px` horizontal padding, `14px` vertical section gap, `8px` grid gap, `7px` tight 5-up grid gap; crisp bold headings + clean readable captions (`>=11px`) | Uses `Theme.of(context).textTheme` with `LokaraColorTokens` foregrounds for contrast across both Light & Dark modes |
| **Offline-First Honesty** | Home & Studio always visibly affirm deterministic engine independence from AI (`Director idle · Engine works without AI`) | Live values bound to `LokaraStudioController` |

---

## 2. Page-by-Page Rollout Plan (One Page at a Time)

1. **`Main.dc.html` — Home** *(CURRENT — implementing now with full wiring)*
2. `Projects.dc.html` — Projects Directory
3. `CreateNew.dc.html` — Create New Sheet / Studio
4. `Studio.dc.html` — Studio Hub
5. `Library.dc.html` — Asset & World Library
6. `Settings.dc.html` — Profile & Settings (includes 20-Theme selector)
7. `ProjectDetail.dc.html` — Project Detail
8. `WorldEditor.dc.html` — World Editor (preserving all Phase 6–7 & P0 persistence controls)
9. `AIDirector.dc.html` — AI Director
10. `CharacterStudio.dc.html`, `CameraStudio.dc.html`, `LightingStudio.dc.html`, `TimelineEditor.dc.html`
11. `RenderStudio.dc.html`, `ExportCenter.dc.html`, `PrintStudio.dc.html`
12. `ModelHub.dc.html`, `AIRuntime.dc.html`, `AgentsLogic.dc.html`
13. `NotificationCenter.dc.html`, `StorageDownloads.dc.html`, `DiagnosticsPage.dc.html`

Any future page not in the concept archive MUST compose itself from `lokara_concept_primitives.dart` and follow Section 1's rules verbatim.
