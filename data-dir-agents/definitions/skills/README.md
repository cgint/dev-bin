# Skills: taxonomy and naming

Skills are the modular building blocks used by agent tools. Each skill lives in its own directory under `definitions/skills/<name>/` and is copied wholesale into `generated/<target>/skills/<name>/` during propagation.

## How skills attach to agents

- **Global (unfiltered) profiles** — `default` (copilot) — pick up *every* skill directory in `definitions/skills/`.
- **Filtered profiles** — Copilot `minimal` and `partner` — declare an explicit `skills = [...]` list in their `[profile]` TOML. Only listed skills are deployed.
- Pi uses the explicit asset lists in `definitions/pi-agent.toml`.
- Some targets (Gemini, Codex, Copilot CLI base) receive *all* skills regardless of profile filtering; profile-level skill lists only affect the profile-specific output directories.

## Skill naming convention

| Pattern | Meaning | Example |
|---------|---------|---------|
| `<name>` | Stable, always-available skill | `web-search`, `diagrams` |
| `<name>-retro` | Post-hoc variant of a standing skill | `criticalthink` replaces `criticalthink` |
| `<name>-<mode>` | Variant tuned for a specific mode/context | — |

**Rule:** When a skill replaces another (rename, refactor, specialization), update the Pi manifest and the Copilot profiles that reference it. Generation fully recreates `generated/`. Normal rollout always synchronizes every active managed skill directory with `rsync --delete`, so stale files inside that active skill disappear automatically. `agents_files_cp.sh --delete` controls the separate outer cleanup: removal of an obsolete top-level directory only after its generated ownership marker proves it belongs to that deployment. Unmarked siblings with different names are skipped by that outer cleanup. An unmarked directory sharing an active generated skill name is not collision-guarded by the inner sync; do not share that name until the rollout script adds a guard.

## Skill categories

### Collaboration & discipline
Skills that shape how the agent behaves in partnership with the user.

| Skill | Purpose |
|-------|---------|
| `orwell-6-rule-prose` | Apply Orwell's six writing rules — maximize information density per word |
| `grounded-pairing-discipline` | Standing collaboration posture — critical, constructive, concise |
| `honest-confidence` | Structured confidence percentage metrics (problem-understanding / info-sufficiency / solution-confidence) for high-uncertainty decisions or explicit user request |
| `firstmate` | Strategic outcome stewardship and reorientation during sustained or delegated collaboration |
| `criticalthink` | Post-hoc self-audit: stress-test your own previous response |
| `iterate-until-happy` | Iterate on your own work until genuinely satisfied; no artificial cap, honest escalation when blocked |
| `bootstrap-pairing-memory` | Initialize the pairing memory system |
| `short-instruction-semantics` | Interpret short commands like `go`, `analyse`, and `do web research` consistently |
| `skill-architect` | Design and author new agent skills |

### Code exploration & analysis
Skills for understanding, searching, and navigating codebases.

| Skill | Purpose |
|-------|---------|
| `codebase-search` | Deep code search with semantic and structural awareness |
| `colgrep` | Column-aware grep patterns for code |
| `read-code-structure` | Symbol maps and structural extraction (ctags) |
| `general-explore` | Thinking partner for exploring ideas, investigating problems, and clarifying requirements without implementing |

### Documentation & modeling
Skills for diagrams, docs, and architectural artifacts.

| Skill | Purpose |
|-------|---------|
| `diagrams` | D2 and PlantUML rendering (D2→SVG, PlantUML→SVG/PNG) |
| `grill-with-docs` | Stress-test plans against the domain model and update docs inline |

### Workflow & process
Skills tied to specific development methodologies.

| Skill | Purpose |
|-------|---------|
| `openspec-apply-change` | Implement tasks from an OpenSpec change |
| `openspec-explore` | Explore and clarify an OpenSpec change |
| `openspec-propose` | Propose a new change with design artifacts |
| `openspec-archive-change` | Archive a completed OpenSpec change |
| `python-uv-discipline` | Preserve `uv` Python command discipline in uv-based projects |
| `github-agent-comments` | 🤖 marker convention + wait-for-reply watcher for agent↔user conversation on GitHub issues/PRs |

### Utility & tooling
General-purpose helper skills.

| Skill | Purpose |
|-------|---------|
| `my-tools-toolbox` | webs.sh, url2md.py, pi-session-to-md, and other utilities |
| `cmux-usage` | Drive the cmux terminal (workspaces/panes/tabs), translate terminology with the user, clarify ambiguous "tab" |

### Web & external services
Skills for browsing and searching the web.

| Skill | Purpose |
|-------|---------|
| `web-search` | Multi-engine web search (OpenAI, Brave, Perplexity, etc.) |
| `web-browser-use` | Automated browser tasks via agent-browser CLI |

### Model-specific rules
Skills that apply only under certain model conditions.

| Skill | Purpose |
|-------|---------|
| `gemini-model-rules` | Protocol for all Google Gemini model variants |

### Delegation
Skills for multi-agent coordination.

| Skill | Purpose |
|-------|---------|
| `sub-agent-handoff` | Delegate bounded work to sub-agents with explicit context |
| `sub-agent-cmux-supervisor` | Supervise bounded workers through CMUX |
| `sub-agent-herdr-supervisor` | Supervise state-aware bounded workers through Herdr |

## Adding a new skill

1. Create `definitions/skills/<name>/SKILL.md` (the entry point).
2. Optionally add supporting files (scripts, examples, subdirectories).
3. For each filtered target, add `<name>` to the `skills = [...]` list in the relevant manifest or Copilot profile.
4. Run `agents_files_cp.sh` to propagate and deploy.

## Renaming or removing a skill

1. Rename the directory: `mv definitions/skills/<old> definitions/skills/<new>`.
2. Update the Pi manifest and Copilot profile references (`skills = [...]`).
3. Run `agents_files_cp.sh` to install the new directory. Its normal inner sync makes each active managed skill directory match its source. Run `agents_files_cp.sh --delete` only when ready to remove the retired top-level directory; that outer cleanup removes only directories carrying a matching generated ownership marker.