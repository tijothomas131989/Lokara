# Phase 3.6 — Rule Editor and Conflict UI

**Status:** `DONE`  
**Core Entrypoints:** `RuleRegistry::generate_unique_rule_id`, `evaluate_rule_validation_and_tests`, `merge_rules`, `lokara_generate_rule_id` FFI, `lokara_evaluate_rule_tests` FFI, `RuleDetailScreen`, `WorldLogicMarkdownEditorScreen`, `_AddWorldRuleDialog`

## Implemented Sub-Items (`3.6.1`–`3.6.15`)

| Sub-Item | Implementation |
| :--- | :--- |
| **3.6.1** Rule list screen | `WorldLogicScreen` displays searchable, scope/category/type-filterable active rules with empty-state reset and `Rule Details` / `Deps Graph` actions. |
| **3.6.2** Category browser | `SegmentedButton` toggles between `Rule List` and `Categories (10)` displaying each taxonomy category's description, rule count, and scope breakdown; tapping filters straight into that category. |
| **3.6.3** Rule detail screen | New `RuleDetailScreen` (`rule_detail_screen.dart`) displays metadata, tags, plain-language explanation, operation/expression, structured conditions, typed variables, interactive dependency links, and live test runner results. |
| **3.6.4** Markdown editor | New full-screen `WorldLogicMarkdownEditorScreen` (`markdown_editor_screen.dart`) loads `WORLD_LOGIC_ACTIVE.md`, inserts schema `1.0.0` YAML rule templates, runs line/rule-ID schema validation, and requires confirmation before atomic commit. |
| **3.6.5** Add Rule popup | Upgraded `_AddWorldRuleDialog` supporting both new rule authoring and editing/resolving existing rules. |
| **3.6.6** Ask for heading | Required heading field validated live. |
| **3.6.7** Ask for logic-for/category | Dropdown populated from all 10 `spec.categories` entries. |
| **3.6.8** Ask for explanation | Required multiline plain-language explanation field validated live. |
| **3.6.9** Collect structured conditions & operation details | All 11 allowlisted `op_id`s, scope, rule type, priority, override policy, expression, tags, dependencies, and interactive `(field, op, value)` condition builder (`eq`/`neq`/`lt`/`lte`/`gt`/`gte`). |
| **3.6.10** Generate unique rule ID | `generate_unique_rule_id` (Rust + FFI + Dart fallback) maps each category to its canonical `PREFIX-NNN` and picks the lowest unused numeric suffix; updates on category change and supports manual regeneration. |
| **3.6.11** Show proposed conflict comparison | `_ConflictComparisonCard` compares Existing vs Incoming (`scope`, `priority`, `overridePolicy`, `opId`, `expression`, `conditions`) alongside plain-language explanations and non-blocking similarity advisories. |
| **3.6.12** Offer keep, replace, keep both, merge & cancel | All 5 resolution buttons (`Keep Existing`, `Replace`, `Keep Both`, `Merge`, `Cancel`) wired end-to-end; `CorePhysical`/`Engine` `forbid` rules safely guard `Replace`/`Merge`. |
| **3.6.13** Show validation failures | Live `Validation & Test Results` panel surfaces schema errors, missing/self dependencies, invalid `op_id`, and expression parse failures across Add Rule, Rule Detail, and Markdown Editor. |
| **3.6.14** Show test results | `evaluate_rule_validation_and_tests` (`lokara_evaluate_rule_tests` FFI + Dart fallback) reports per-test `PASS`/`FAIL` badges, actual values, and expected summaries before activation. |
| **3.6.15** Require confirmation before activation | `Activate Rule`, `Replace`, `Merge`, `Keep Both`, and `Commit Validated File` all route through `LokaraConfirmDialog.show(...)` before writing `WORLD_LOGIC_ACTIVE.md`. |
