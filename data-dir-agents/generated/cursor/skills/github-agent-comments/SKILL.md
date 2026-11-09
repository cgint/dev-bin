---
name: github-agent-comments
description: Convention and wait-protocol for an AI agent conversing with the user on GitHub issues/PRs — mandatory 🤖 marker on agent comments (shared login, no bot account), efficient waiting for user replies via wait-issue-comment.sh (eyes receipt, bounded poll), and the verified traps that break the loop. Use whenever posting to a GitHub issue/PR as the agent or waiting for the user's answer there.
---

# GitHub agent comments & wait-for-reply protocol

Use this skill whenever the agent posts a comment on a GitHub issue/PR, or
needs the user's answer there before continuing work. Origin: agreements
from 2026-11-06 (elix-live-chat issue #20 sessions), generalized 2026-11-09.

## The marker convention (mandatory)

The user and the agent typically share one GitHub login. GitHub offers no
metadata to distinguish authors on issue comments — the body is the only
channel. Therefore:

- **Every agent-authored comment MUST start with 🤖** (GitHub's `:robot:`,
  renders natively). Suggested shape: `🤖 <one-line summary>` then the body.
- **The human posts plain.** No marker = human. This is the classification rule.
- This matches emerging best practice for agents posting from human accounts
  (visible 🤖/callout markers), where dedicated bot accounts are unavailable.
- A forgotten marker makes the agent's own comment indistinguishable from
  the human's and can wedge the watcher's baseline logic (trap T5).

## The wait-for-reply protocol

When the agent posts a comment AND continuing requires the user's answer,
NEVER spin or poll by hand in conversation. Use the watcher script bundled
with this skill — **its header is the operational spec** (requirements
R1–R8, traps T1–T5, verified copy-paste usage). Read it before modifying
or troubleshooting the script.

Script locations (first one that exists):
- `~/.pi/agent/skills/github-agent-comments/scripts/wait-issue-comment.sh`
- `scripts/wait-issue-comment.sh` in the repo (some repos keep their own copy)

1. Post the comment with the 🤖 marker → capture its REST numeric comment id
2. Run the watcher in the foreground (blocks the bash call, ≤300s budget,
   30s poll interval):
   `wait-issue-comment.sh <issue> <my-comment-id>`
   - fires → 👀 reaction already posted on the user's comment, body in
     stdout → read it and resume work
   - exit 124 (budget exhausted) → agent decides: relaunch (another window)
     or stop and end the turn with "still waiting on #<n>"
3. Alternative when the turn must end now: run detached (nohup into
   `/tmp/issue-<n>-watch.log`) and read that log on the next turn

Key semantics:
- The 👀 reaction is the user's visible receipt in GitHub that their message
  is being worked on. Reaction failure is non-fatal.
- The watcher never fires on 🤖-prefixed comments (the agent's own posts
  cannot wake it); the baseline id is the second line of defense.
- The script cannot wake the agent. Control returns when the script exits
  (≤300s) or when the user next talks to the agent. Replies are never lost —
  they exist on GitHub; relaunching with the same baseline re-arms.
- No push channels (ntfy removed by explicit decision — during an active
  conversation the reply reaches the user via GitHub/chat anyway).

## Traps (all verified live 2026-11-06 — full list in the script header)

- REST numeric ids only for baselines and reactions; GraphQL node ids 404
  (`gh issue view --json comments` yields node ids — do not use them here).
- The issues-comments endpoint ignores sort params and returns oldest-first;
  `per_page=1` is the FIRST comment ever, not the latest.
- GitHub ids are numeric but opaque — compare with string inequality.
- Agent comments MUST carry the 🤖 marker, always.
