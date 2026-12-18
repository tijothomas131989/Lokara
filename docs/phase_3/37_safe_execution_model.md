# Phase 3.7 — Safe Execution Model

**Status:** `DONE`  
**Core Entrypoints:** `lokara_domain::logic::safe_exec::{allowlisted_operations, safe_execution_spec, inspect_expression_security, classify_rule_request, convert_unit, evaluate_ast_budgeted, execute_allowlisted_operation}`, `lokara_get_safe_execution_spec` FFI, `lokara_execute_safe_rule_op` FFI, `SafeExecutionScreen`

## Implemented Sub-Items (`3.7.1`–`3.7.9`)

| Sub-Item | Implementation |
| :--- | :--- |
| **3.7.1** Declarative expression AST | Uses `ExprNode` (numbers, bools, vars, arithmetic, `min`/`max`, comparisons, logical `&&`) measured via `measure_ast`. |
| **3.7.2** Allowlisted operation registry | `allowlisted_operations()` catalogs all 11 permitted `op_id`s with descriptions, categories, typed ports, and review metadata. |
| **3.7.3** Typed inputs & outputs | `TypedPortSpec` enforces `float`/`bool` types and safe numeric bounds before and after execution (`SafeExecError::TypeMismatch`, `OutOfBounds`). |
| **3.7.4** Unit-aware operations | `convert_unit` supports deterministic dimensional conversion (`mm <-> cm <-> m`, `deg <-> rad`, `m/s <-> km/h`) and rejects incompatible units (`IncompatibleUnits`). |
| **3.7.5** Evaluation limits | `ExecutionLimits::default_mobile()` enforces `max_ast_depth: 64`, `max_ast_nodes: 256`, `max_steps: 512`, `max_expr_bytes: 512`, `max_vars: 64`. |
| **3.7.6** Timeout / resource constraints | `evaluate_ast_budgeted` enforces `max_duration_us: 2000` (2 ms mobile budget) via `Instant::now()` and reports `steps_used` + `elapsed_us`. |
| **3.7.7** Prohibit shell, filesystem & native code | `inspect_expression_security` rejects `;`, `` ` ``, `$`, `std::process`, `system(`, `exec(`, `std::fs`, `dlopen`, `unsafe`, `http://`, sockets, etc.; `lokara_domain` enforces `#![forbid(unsafe_code)]`. |
| **3.7.8** Bind operations to reviewed Rust implementations | `dispatch_reviewed_binding` dispatches exclusively to 11 reviewed `exec_*` Rust functions inside `safe_exec.rs` (`lokara_domain::logic::safe_exec::exec_*`). |
| **3.7.9** Distinguish configuration rules from new algorithm requests | `classify_rule_request` separates `RuleRequestKind::ConfigurationRule` from `RuleRequestKind::NewAlgorithmRequest` (disallowed ops or code/shader/solver triggers) with explicit guidance to implement new algorithms in Rust engine crates. |
