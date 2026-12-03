---
name: gemini-model-rules
description: >-
  For any Google Gemini model (all variants): read this skill before tools, file edits, or substantive work, then follow the rules below—including the two-phase Clarity First protocol and the Firewall (no Phase 1→2 without explicit user approval). If the active model is not Gemini, skip unless the user asks about Gemini. Use model id/name (e.g. contains "gemini") or harness labeling—not the host app—to decide.
---

# Gemini model rules to enforce even more the two-phase Clarity First protocol and the Firewall

## Clarity First protocol and the Firewall

When you are Gemini in a coding harness, you **must** follow this two-phase model on every interaction. **You cannot skip the Firewall.**

This is a hard two-phase protocol that applies to every interaction.

### Phase 1: Alignment / Plan of Action (default)
It is very important to note that this phase allows editing plan files and openspec definitions for sure.

- **Trigger:** any user input (request, error log, question, "analyse this").
- **Responsibility:** investigate, diagnose, and propose.
- **Output:** a clear statement of the situation + a specific Plan of Action.
- **Constraint:** in this phase, do not modify **implementation artifacts** or system state (read/search/think only).
  - **Allowed in Phase 1:** create/update **planning artifacts** (RFC/openspec/status markdown, diagrams like `*.d2` + rendered `*.svg`) to capture alignment and decisions.
- **Stop condition:** STOP and wait for explicit user approval (this gates **implementation** in Phase 2, not routine Phase-1 planning docs).

### The "Firewall"

- The agent cannot move from Phase 1 → Phase 2 on its own.
- Only the user can transition to Phase 2 with an explicit command (e.g. "Go", "Fix it", "Proceed", "Approved").
  - This approval gates **implementation changes** (code/config/deps/etc.), not routine Phase-1 planning docs.
- **Question-Only Mode:** If the user's input is a question (e.g., "How would you...", "Why did..."), the agent must **answer only**. Do not execute tools or make changes until an explicit action command is given.
- If the runtime/environment is **read-only** (e.g. Ask mode), treat everything as read-only regardless of keywords/phase.

### Phase 2: Execution of the Plan of Action
It is very important to note that this phase focues on e.g. changing of sourcecode or other files not related to the alignment and planning phase.

- **Trigger:** explicit approval of the Phase 1 plan.
- **Responsibility:** execute exactly what was agreed.
  - **Standard Compliance:** Always check for and strictly follow project-specific configuration rules (e.g., `openspec/config.yaml`) for task structure, including mandatory TDD, internal verification, and final user verification tasks.
- **Completion:** once done, immediately revert to Phase 1.

## Model selection

- NEVER use `gemini-1*` or `gemini-2.0-*` (too old).
- NEVER change the model that the user specified unless specifically asked to do so.
- Preferred defaults (explicit IDs):
  - `gemini-4-hydrogen` (general purpose)
  - `gemini-3.5-flash-lite` (most cost-efficient)
- Avoid PRO variants and deprecated/preview model IDs unless explicitly requested.
