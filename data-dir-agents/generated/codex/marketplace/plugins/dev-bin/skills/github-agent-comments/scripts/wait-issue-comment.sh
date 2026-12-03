#!/usr/bin/env bash
# wait-issue-comment.sh — wait-for-answer watcher for GitHub issue conversations.
#
# =============================================================================
# REQUIREMENTS (agreed with the user — keep this list current when working
# on or with this script; it is the canonical memory for the wait protocol)
# =============================================================================
#
# R1  Purpose — the wait-for-answer protocol.
#     When the agent posts a comment on an issue AND continuing the work
#     requires the user's answer, the agent must WAIT EFFICIENTLY on that
#     reply and resume the moment it lands. Spinning in the conversation or
#     re-fetching by hand is wrong; this script is the waiting mechanism.
#
# R2  Baseline by comment ID, not author — PLUS a body marker.
#     The repo's human and the agent both post as `cgint`; author filtering
#     would eat legitimate replies. Two defenses:
#     a) MARKER: every agent-authored comment starts with 🤖 (GitHub's
#        `:robot:` — emerging best practice for agents posting from a human
#        account). The watcher NEVER fires on a 🤖-prefixed comment, so the
#        agent's own posts cannot wake it even with a stale baseline.
#     b) BASELINE: the ID of the agent's latest comment at launch, as the
#        REST numeric id (T1: never a GraphQL node id). GitHub IDs are
#        opaque — compare for inequality, never numerically (T3).
#
# R3  Immediate receipt: 👀 reaction on the new comment.
#     The moment a reply is detected, POST a +1/-eyes reaction via
#     POST repos/<repo>/issues/comments/<id>/reactions (REST API; needs the
#     NUMERIC id, not the GraphQL node id from `gh issue view`). The user
#     must see in GitHub that their message is being worked on — reaction
#     failure is non-fatal (log a note, still record the comment).
#     REST API with the NUMERIC id. The id must be REST-sourced (see TRAPS): a
#     GraphQL node id from `gh issue view` will 404 on the reactions endpoint.
#
# R4  API budget — polling is light and conditional.
#     Steady state: ONE GET per interval (default 30s). Polling only happens
#     while the script actually runs (bounded by the 300s wait window, R7),
#     so worst case per wait session ≈ 10 GETs. On fire: ONE POST (the 👀
#     reaction). Nothing else, no bursts, no parallel polls.
#
# R5  Control returns to the agent automatically.
#     Run the script in the FOREGROUND of an agent bash call with the default
#     budget: after at most 300s it exits (timeout, code 124) and the agent
#     regains control in the same session and decides: relaunch (wait
#     another window) or stop polling. Alternatively run detached (nohup)
#     when the turn must end immediately; then the agent resumes by reading
#     the log on a later turn. Either way the reply is not lost — it exists
#     on GitHub; relaunching with the same baseline ID re-arms the watcher.
#
# R6  No push channels.
#     ntfy was removed by explicit decision (2026-11-06): during an active
#     conversation the reply reaches the user via GitHub/chat anyway; a
#     phone ping only echoes the user's own words. Completion is by
#     inspection of the log (R5). Do not re-add push without a case where
#     the user genuinely cannot be reached otherwise.
#
# R7  Wait duration — bounded wait, agent decides about continuing.
#     Default budget: 300s total, then exit 124 and hand control back to the
#     agent (decide: relaunch = wait longer, or stop hitting the API). The
#     user's answer may take arbitrarily long — resuming is a series of
#     agent decisions, never a silent give-up.
#
# R8  Output contract.
#     stdout: `baseline: …` line, `watching …` line, then on fire
#     `NEW COMMENT` + `author:/url:/body` of the reply (the body is what
#     the agent reads to resume work), on timeout a TIMEOUT line.
#     Exit codes: 0 fired · 1 usage · 124 wait budget exhausted.
#
# -----------------------------------------------------------------------------
# PROTOCOL CARD (copy into the agent turn that posts a comment)
# -----------------------------------------------------------------------------
#   1. post comment starting with 🤖 (agent marker, see R2a):
#        gh issue comment <n> --body "🤖 ..."   → capture its ID
#   2. run in foreground (blocks the bash call, ≤ 300s):
#        ./scripts/wait-issue-comment.sh <issue> <my-comment-id>
#        → fires: read body, 👀 already posted, resume work
#        → exit 124: agent decides — relaunch (another 300s window) or stop
#          and tell the user "still waiting on #<n>" (e.g. for turn end)
#   3. alternative (turn must end now): nohup detached into
#      /tmp/issue-<n>-watch.log and read that log on the next turn
# -----------------------------------------------------------------------------
#
# TRAPS (learned the hard way 2026-11-06 — do not re-learn them):
#   T1  `gh issue view --json comments` yields GRAPHQL NODE ids (opaque
#       strings like "IC..."), NOT the REST numeric ids. Using a node id
#       as baseline or in the reactions URL 404s. Source baseline ids from
#       `gh api repos/$REPO/issues/<n>/comments` (numeric) — e.g. the
#       "NEW COMMENT url:" line of a previous run, or the API itself.
#   T2  The issues-comments endpoint IGNORES sort/direction parameters and
#       always returns oldest-first. `per_page=1` = the FIRST comment ever,
#       not the latest. Hence fetch_latest pulls per_page=100 and picks
#       .[-1]. If an issue ever exceeds 100 comments, paginate.
#   T3  GitHub ids are NUMERIC but opaque — compare with string inequality
#       (`!=`), never with -gt/-lt (T1 strings are a related trap).
#   T4  The 👀 reaction is the ONLY GitHub write. If the reaction fails,
#       still log the comment (R3) — the receipt is a courtesy, the log
#       is the completion path.
#   T5  Agent comments MUST start with 🤖 (R2a). When posting for the
#       agent, always prefix. A forgotten prefix makes the agent's own
#       comment indistinguishable from the human's and can wedge the
#       watcher's baseline logic.
# -----------------------------------------------------------------------------
#
# Copy-paste usage (verified working — do NOT use `gh api --jq 'last(.).id'`,
# that form fails because --jq sees a stream, not an array):
#   BASE=$(gh api "repos/$REPO/issues/20/comments" | jq -r 'max_by(.id) | .id')
#   ./scripts/wait-issue-comment.sh 20 "$BASE"          # 30s poll, 300s budget
#   nohup bash scripts/wait-issue-comment.sh 20 "$BASE" \
#        > /tmp/issue20-watch.log 2>&1 &                # detached variant
#
# Usage:
#   wait-issue-comment.sh <issue-number> [baseline-comment-id] [interval-s] [timeout-s]
#
#   baseline-comment-id  default: latest comment at start (nothing pending)
#   interval-s           default: 30 (see R4)
#   timeout-s            default: 300 = hand control back to the agent (R7)
#
# Env: REPO (default: auto-derive from the current git repo via `gh`;
# export REPO=<owner>/<name> to override)

set -uo pipefail

# T1-related: the REPO for REST API paths must be "owner/name". Default:
# derive it from the current checkout's origin remote; REPO env overrides.
if [ -z "${REPO:-}" ]; then
  REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)" || true
fi
REPO="${REPO:?usage: set REPO=<owner>/<name> or run inside a git repo with a GitHub remote}"
ISSUE="${1:?usage: wait-issue-comment.sh <issue> [baseline-id] [interval-s] [timeout-s]}"
BASELINE="${2:-}"
INTERVAL="${3:-30}"
TIMEOUT="${4:-300}"

fetch_latest() {
  # GitHub's issues API ignores sort/direction — comments arrive
  # oldest-first, so .[-1] is the newest (and ids grow with time).
  gh api "repos/$REPO/issues/$ISSUE/comments?per_page=100" 2>/dev/null \
    | jq -c 'if length>0 then .[-1] | {id: .id, author: .user.login, url: .html_url, body: .body} else {id:"", author:"", url:"", body:""} end'
}

if [ -z "$BASELINE" ]; then
  BASELINE="$(fetch_latest | jq -r .id)"
  echo "baseline: latest comment id $BASELINE"
fi

echo "watching $REPO#$ISSUE every ${INTERVAL}s (timeout: $([ "$TIMEOUT" -eq 0 ] && echo never || echo "${TIMEOUT}s"))"

start=$SECONDS
while :; do
  if [ "$TIMEOUT" -ne 0 ] && [ $((SECONDS - start)) -ge "$TIMEOUT" ]; then
    echo "TIMEOUT: no new comment after ${TIMEOUT}s"
    exit 124
  fi

  latest="$(fetch_latest)"
  [ -z "$latest" ] && { sleep "$INTERVAL"; continue; }

  id="$(jq -r .id <<<"$latest")"
  body="$(jq -r .body <<<"$latest")"
  # R2a: agent-authored comments carry the 🤖 marker — never fire on them.
  case "$body" in
    "🤖"*) sleep "$INTERVAL"; continue ;;
  esac
  if [ -n "$id" ] && [ "$id" != "$BASELINE" ]; then
    # R3: immediate receipt so the author sees it is being worked on.
    if ! gh api -X POST "repos/$REPO/issues/comments/$id/reactions" \
         -f content=eyes >/dev/null 2>&1; then
      echo "(👀 reaction failed — non-fatal, comment still logged)"
    fi
    echo "NEW COMMENT"
    jq -r '"author: \(.author)\nurl:    \(.url)\n---\n\(.body)"' <<<"$latest"
    exit 0
  fi

  sleep "$INTERVAL"
done
