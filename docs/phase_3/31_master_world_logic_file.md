# Phase 3.1 — Master World Logic File (`WORLD_LOGIC_MASTER.md`)

**Status:** `DONE`  
**Schema Version:** `1.0.0` (`MASTER_LOGIC_SCHEMA_VERSION`)

## Implemented Sub-Items (`3.1.1`–`3.1.13`)

| Sub-Item | Implementation |
| --- | --- |
| **3.1.1** Master file created | [`lokara_core/assets/WORLD_LOGIC_MASTER.md`](../../lokara_core/assets/WORLD_LOGIC_MASTER.md) embedded at compile time (`include_str!`) as LOKARA's read-only constitutional seed. |
| **3.1.2** Schema version | `"1.0.0"` enforced by `MASTER_LOGIC_SCHEMA_VERSION` and returned via `LogicMasterSpec::v1()`. |
| **3.1.3** Rule ID convention | `UPPERCASE_PREFIX-NNN` (`3..8` ASCII uppercase prefix + `-` + `3..4` ASCII digits), validated strictly by `validate_rule_id`. |
| **3.1.4** Category taxonomy | 10 categories in `RULE_CATEGORY_TAXONOMY`: `physics`, `terrain`, `vegetation`, `water`, `cinematography`, `character`, `lighting`, `weather`, `export_print`, `performance`. |
| **3.1.5** Rule type taxonomy | `physical_truth`, `simulation_approximation`, `creative_override`, `engine_constraint`. |
| **3.1.6** Scope hierarchy | 6 ordered tiers: `core_physical` > `engine` > `project` > `territory` > `scene` > `sequence`. |
| **3.1.7** Priority & override rules | 4 override policies (`forbid`, `explicit_approval_only`, `allow_conditional`, `allow_within_scope`) plus scope protection for `core_physical`/`engine`. |
| **3.1.8** Metadata block syntax | Fenced `yaml` block parsed strictly by `parse_simple_yaml_rule` (`id`, `category`, `rule_type`, `scope`, `priority`, `override_policy`, `status`, `version`, `author`, `tags`, `conditions`, `operation`, `variables`, `tests`, `dependencies`, `explanation`). |
| **3.1.9** Formula & unit syntax | Allowlisted pure AST operators with explicit physical units (`m`, `m/s`, `m/s^2`, `deg`, `mm`, `s`, `ratio`, `bool`) and `RuleVariableSpec` bounds (`default_value`, `min_value`, `max_value`). |
| **3.1.10** Dependency declaration | Explicit `dependencies:` rule ID references per rule (e.g., `WATR-001 -> PHYS-001`, `WEAT-001 -> WATR-001, LIGHT-001`). |
| **3.1.11** Test-case declaration | Declarative `tests:` vector (`RuleTestCase` with `name`, `inputs`, `expected`) parsed and exposed over Rust FFI. |
| **3.1.12** Curated initial rule set | 11 validated seed rules across all 10 categories: `PHYS-001`, `TERR-001`, `TERR-002`, `WATR-001`, `CAM-001`, `CAM-002`, `CHAR-001`, `LIGHT-001`, `WEAT-001`, `PERF-001`, `EXPT-001`. |
| **3.1.13** Explanatory intro & limitations | Section 1 of `WORLD_LOGIC_MASTER.md` and `LogicMasterSpec::v1().limitations` surfaced directly in Flutter via the `Inspect 3.1 Spec & Taxonomies` sheet in `WorldLogicScreen`. |

## Bridge & UI Wiring

- **Rust FFI:** `LokaraRuntimeFacade::get_master_logic_spec` + `pub extern "C" fn lokara_get_master_logic_spec() -> *mut c_char`.
- **Flutter Bridge:** `LokaraNativeBridge.tryGetMasterLogicSpec`, `LokaraLogicMasterSpec`, enriched `LokaraWorldRuleItem` (`RuleVariableSpec`, `RuleTestCase`, `priority`, `overridePolicy`, `author`, `dependencies`), and `LokaraStudioController.masterLogicSpec`.
- **UI:** `WorldLogicScreen` adds horizontal category filter `ChoiceChip`s (`all` + 10 categories), rich variable/dependency/test badges on every rule card, and an interactive **Inspect 3.1 Spec & Taxonomies** bottom sheet.
