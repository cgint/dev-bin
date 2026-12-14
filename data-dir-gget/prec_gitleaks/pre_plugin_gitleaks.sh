#!/bin/bash

set -euo pipefail

PLUGIN_NAME="Gitleaks"
echo
echo "Running Plugin $PLUGIN_NAME..."

GITLEAKS_IMAGE="ghcr.io/gitleaks/gitleaks:latest"

docker pull "$GITLEAKS_IMAGE"

ARGS=(git)
if [ -f "$PWD/.gitleaks.toml" ]; then
    ARGS+=(--config /repo/.gitleaks.toml)
    echo "Using config: .gitleaks.toml"
else
    echo "No .gitleaks.toml found — using gitleaks built-in config"
fi

MOUNTS=(-v "$PWD:/repo")

# Handle git worktrees: the .git is a file pointing at a gitdir outside /repo.
# Mount the gitdir (and its commondir) at the same absolute host path so git
# resolves inside the container instead of reporting 0 commits scanned.
if [ -f "$PWD/.git" ]; then
    GITDIR="$(sed -n 's/^[[:space:]]*gitdir:[[:space:]]*//p' "$PWD/.git" | head -n1)"
    if [ -n "$GITDIR" ] && [ -d "$GITDIR" ]; then
        MOUNTS+=(-v "$GITDIR:$GITDIR")
        if [ -f "$GITDIR/commondir" ]; then
            COMMON="$(tr -d '[:space:]' < "$GITDIR/commondir")"
            COMMON_ABS="$(cd "$GITDIR" && cd "$COMMON" && pwd)"
            if [ "$COMMON_ABS" != "$GITDIR" ] && [ -d "$COMMON_ABS" ]; then
                MOUNTS+=(-v "$COMMON_ABS:$COMMON_ABS")
            fi
        fi
        echo "Worktree detected — mounting gitdir: $GITDIR"
    fi
fi

ARGS+=(--report-format json --report-path /repo/.scan-results/gitleaks.json /repo)

OUT="$(mktemp)"
set +e
docker run --rm \
    "${MOUNTS[@]}" \
    "$GITLEAKS_IMAGE" \
    "${ARGS[@]}" >"$OUT" 2>&1
gitleaks_status=$?
set -e
cat "$OUT"

# Distinguish a genuine "no leaks" from a silent failure to scan at all.
if grep -qE "not a git repository|fatal: not a git" "$OUT"; then
    echo "ERROR: gitleaks could not resolve the git repo at /repo — this does NOT mean no secrets." >&2
    rm -f "$OUT"
    exit 2
fi
# The digit boundary keeps the guard on the whole number: an unbounded
# "0 commits scanned" also matches the trailing 0 of e.g. "5810 commits
# scanned" and falsely flags clean scans (2026-12-14).
if [ "$gitleaks_status" -eq 0 ] && grep -qE "(^|[^0-9])0 commits scanned" "$OUT"; then
    echo "ERROR: gitleaks scanned 0 commits — the scan is vacuous, not clean." >&2
    rm -f "$OUT"
    exit 2
fi
rm -f "$OUT"

if [ "$gitleaks_status" -ne 0 ]; then
    echo "Plugin $PLUGIN_NAME reported status $gitleaks_status" >&2
fi

exit "$gitleaks_status"
