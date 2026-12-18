# Phase 3.5 — Conflict Detection

**Status:** `DONE`  
**Analyzer Entrypoints:** `RuleRegistry::analyze_conflicts` -> `ConflictAnalysisReport`, `lokara_analyze_rule_conflicts` FFI, `LokaraStudioController.analyzeRuleConflicts`

## Implemented Sub-Items (`3.5.1`–`3.5.11`)

| Sub-Item | Implementation |
| --- | --- |
| **3.5.1** Exact duplicate detection | Flags `ConflictKind::ExactDuplicate` when conditions and operations match identically (`similarity_score = 1.0`). |
| **3.5.2** Duplicate ID detection | Flags `ConflictKind::DuplicateId` cleanly when an incoming rule reuses an active ID. |
| **3.5.3** Semantic similarity candidate detection | Computes Jaccard keyword/tag similarity (`>= 0.35`) within the same category (`ConflictKind::SemanticSimilarityCandidate`). |
| **3.5.4** Structured condition comparison | Interval + equality solver (`FieldInterval`, `analyze_condition_overlap`) detects intersecting vs disjoint `Lt`/`Lte`/`Gt`/`Gte`/`Eq`/`Neq` conditions across fields. |
| **3.5.5** Structured outcome comparison | Compares operation IDs, literal strings, and normalized `ExprNode::parse` ASTs (`outcomes_structurally_equal`) with explicit outcome delta notes. |
| **3.5.6** Scope overlap analysis | Compares `RuleScope` authority (`scope_relation_label`), blocking silent lower-scope overrides on `CorePhysical`/`Engine` (`ConflictKind::ScopeOverrideBlocked`). |
| **3.5.7** Priority & override analysis | Enforces `override_policy == "forbid"` (`ConflictKind::OverridePolicyForbid`) and flags equal-scope priority ties (`ConflictKind::PriorityTieAmbiguity`). |
| **3.5.8** Dependency conflict detection | Flags `MissingDependency`, `DependencyCycle` (self or transitive DFS cycle), and `DependencyContradiction` (rule contradicting its own declared dependency). |
| **3.5.9** Distinguish true contradiction from conditional exception | Disjoint numeric intervals or `Eq`/`Neq` guards on shared `op_id` are reported as `conditional_exceptions` rather than blocking contradictions (unless `CorePhysical` + `forbid`). |
| **3.5.10** Explain conflict in plain language | Every `RuleConflict` and `ConflictAnalysisReport.summary` delivers plain-language explanations, scope relations, and resolution choices. |
| **3.5.11** Never treat similarity score as proof of contradiction | `SemanticSimilarityCandidate` sets `is_blocking_contradiction: false` (`has_blocking_contradiction == false`) with an explicit non-blocking advisory explanation surfaced in `_AddWorldRuleDialog`. |
