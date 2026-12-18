# Phase 3.3 — Parser & Schema Validation

**Status:** `DONE`  
**Parser Entrypoints:** `validate_world_logic_markdown` (non-destructive diagnostics), `parse_world_logic_markdown` (strict fail-fast gate), `ExprNode::parse` (allowlisted math AST)

## Implemented Sub-Items (`3.3.1`–`3.3.11`)

| Sub-Item | Implementation |
| --- | --- |
| **3.3.1** Parse Markdown headings | `parse_h2_heading` extracts `## RULE-ID: Title`, inherits omitted headings, and flags mismatches between heading ID and metadata `id:` (`LogicParseIssue`). |
| **3.3.2** Parse fenced YAML/JSON metadata | Supports both ` ```yaml ` and ` ```json ` fenced blocks with line-tracked offset parsing and unterminated-block line reporting. |
| **3.3.3** Validate required fields | Enforces non-empty `id`, `heading`, `category`, `version`, `operation.op_id`, `operation.expr`, and `explanation`. |
| **3.3.4** Validate IDs and references | Enforces `UPPERCASE_PREFIX-NNN` IDs (`validate_rule_id`), rejects duplicates with exact line + rule ID, and verifies dependency ID syntax. |
| **3.3.5** Validate category & scope enums | Validates `category` (`RULE_CATEGORY_TAXONOMY`), `rule_type`, `scope` (`core_physical`, `engine`, `project`, `scene`, `object`, `temporary_preview`), and `override_policy`. |
| **3.3.6** Validate typed variables | `check_typed_variable` verifies `type` in `{float, int, bool, string}`, numeric/boolean/string `default` type matching, `min <= max`, and default range containment. |
| **3.3.7** Validate units | Enforces `ALLOWED_FORMULA_UNITS` (`m`, `m/s`, `m/s^2`, `deg`, `mm`, `s`, `ratio`, `bool`) and requires `bool` variables to declare unit `bool`. |
| **3.3.8** Validate formula/operation syntax | Validates `is_allowlisted_op` AND compiles `operation.expr` using the recursive-descent `ExprNode::parse` AST parser (rejecting `;`, `$`, unknown functions, or malformed syntax). |
| **3.3.9** Validate dependency declarations | Detects missing dependency targets, self-dependencies, and circular dependency chains (`detect_dependency_cycles` DFS cycle detector). |
| **3.3.10** Report line & rule ID for errors | Every `LogicParseIssue` and `LogicDomainError::ParseError` attaches both `line` and `rule_id` (`[rule ID] field: message`). |
| **3.3.11** Reject malformed rules without losing valid active file | Exposed via `lokara_validate_world_logic_markdown` FFI + `_MarkdownValidatorDialog` in `WorldLogicScreen`; invalid commits return structured diagnostics while leaving `WORLD_LOGIC_ACTIVE.md` and `.bak` untouched. |
