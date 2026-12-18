# Phase 3.4 — Registry & Retrieval

**Status:** `DONE`  
**Core Registry:** `lokara_domain::logic::RuleRegistry` + `lokara_app::LogicUseCases` disposable `CachedRuleIndex`

## Implemented Sub-Items (`3.4.1`–`3.4.9`)

| Sub-Item | Implementation |
| --- | --- |
| **3.4.1** Build in-memory rule registry | `RuleRegistry::from_rules` compiles validated `WORLD_LOGIC_ACTIVE.md` rules into a fast in-memory lookup container. |
| **3.4.2** Index rule IDs and categories | `rules: HashMap<String, WorldRule>` and deterministically sorted `by_category: HashMap<String, Vec<String>>`. |
| **3.4.3** Index tags and keywords | `by_tag` and `by_keyword` inverted indexes populated via `extract_keywords` across ID, heading, category, tags, operation ID, and explanation (`list_by_tag`, `list_by_keyword`). |
| **3.4.4** Support scope filtering | `by_scope` secondary index + `list_by_scope(RuleScope)` + Scope Filter dropdown in `WorldLogicScreen`. |
| **3.4.5** Support rule-type filtering | `by_rule_type` secondary index + `list_by_rule_type(RuleType)` + Rule-Type Filter dropdown in `WorldLogicScreen`. |
| **3.4.6** Support dependency lookup | Reverse `dependents_of` index + BFS `lookup_dependencies` returning `RuleDependencyLookup` (`direct_dependencies`, `transitive_dependencies`, `reverse_dependents`), exposed via `lokara_lookup_rule_dependencies` FFI and `Deps Graph` dialog. |
| **3.4.7** Retrieve only relevant rules for an agent task | `RuleRegistry::retrieve_for_task` scores keyword/tag/category matches, respects scope/type filters, auto-pulls transitive dependencies cleanly within `max_rules`, and populates `PlanRequest.relevant_rules_context` inside `LokaraRuntimeFacade::plan_story`. |
| **3.4.8** Rebuild index after file change | `LogicUseCases::ensure_registry_with_generation` detects active Markdown changes via snapshot comparison and triggers `rebuild_index` automatically on commit, seed restore, or `.bak` rollback. |
| **3.4.9** Keep index disposable and rebuildable | `LogicUseCases::dispose_index` / `rebuild_index` + `lokara_rebuild_world_logic_index` FFI + **Rebuild Index (gen N)** action in `WorldLogicScreen`. |
