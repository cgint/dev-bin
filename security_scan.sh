#!/bin/bash
# security_scan.sh — run Gitleaks + Trivy via Docker, save raw output
#
# Usage:
#   ./security_scan.sh                    # scan current directory
#   ./security_scan.sh /path/to/project   # scan specified project
#
# Output (per tool, raw):
#   .scan-results/gitleaks.json
#   .scan-results/trivy.json
#
# Exit codes:
#   0 — clean (no findings above threshold)
#   1 — Gitleaks found secrets
#   2 — Trivy found HIGH/CRITICAL vulnerabilities
#   3 — both found issues
#   4 — scan INCOMPLETE (Docker unavailable — nothing was scanned)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GITLEAKS_PLUGIN="$SCRIPT_DIR/data-dir-gget/prec_gitleaks/pre_plugin_gitleaks.sh"
TRIVY_PLUGIN="$SCRIPT_DIR/data-dir-gget/prec_trivy/pre_plugin_trivy.sh"

PROJECT_ROOT="${1:-$PWD}"
cd "$PROJECT_ROOT"
mkdir -p .scan-results

# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'
YELLOW='\033[1;33m'; BOLD='\033[1m'; NC='\033[0m'

echo -e "${BOLD}Security Scan — $PROJECT_ROOT${NC}"
echo "  $(date -u +%Y-%m-%dT%H:%M:%SZ)"

DOCKER_OK=1
docker info >/dev/null 2>&1 || DOCKER_OK=0

if [ "$DOCKER_OK" -eq 0 ]; then
    echo ""
    echo -e "${RED}${BOLD}======================================================${NC}"
    echo -e "${RED}${BOLD}  DOCKER UNAVAILABLE — SCAN NOT RUN               ${NC}"
    echo -e "${RED}${BOLD}======================================================${NC}"
    echo -e "${RED}Both scanners were skipped. Results below are NOT a clean pass.${NC}"
fi

# ─── Gitleaks ──────────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}--- Gitleaks (secrets) ---${NC}"
GITLEAKS_EXIT=0
GITLEAKS_SKIPPED=0

if [ "$DOCKER_OK" -eq 1 ]; then
    set +e
    bash "$GITLEAKS_PLUGIN" 2>&1
    GITLEAKS_EXIT=$?
    set -e

    if [ "$GITLEAKS_EXIT" -eq 0 ]; then
        echo -e "${GREEN}No secrets found${NC}"
    else
        COUNT=$(python3 -c "import json; print(len(json.load(open('.scan-results/gitleaks.json'))))" 2>/dev/null)
        if [ -n "$COUNT" ] && [ "$COUNT" != "0" ]; then
            echo -e "${RED}Found $COUNT secret(s)${NC}"
        else
            echo -e "${RED}Gitleaks reported status $GITLEAKS_EXIT — see .scan-results/gitleaks.json${NC}"
            echo -e "${YELLOW}Note: no findings parsed from the report (missing/corrupt file?)${NC}"
        fi
    fi
else
    echo -e "${YELLOW}SKIPPED — Docker unavailable${NC}"
    GITLEAKS_SKIPPED=1
fi

# ─── Trivy ─────────────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}--- Trivy (dependencies) ---${NC}"
TRIVY_EXIT=0
TRIVY_SKIPPED=0

if [ "$DOCKER_OK" -eq 1 ]; then
    set +e
    bash "$TRIVY_PLUGIN" 2>&1
    TRIVY_EXIT=$?
    set -e

    if [ "$TRIVY_EXIT" -eq 0 ]; then
        echo -e "${GREEN}No vulnerabilities above threshold${NC}"
    else
        echo -e "${RED}Vulnerabilities found (status $TRIVY_EXIT) — see .scan-results/trivy.json${NC}"
    fi
else
    echo -e "${YELLOW}SKIPPED — Docker unavailable${NC}"
    TRIVY_SKIPPED=1
fi

# ─── Result ─────────────────────────────────────────────────────────────────

echo ""
FINAL_EXIT=0
[ "$GITLEAKS_EXIT" -ne 0 ] && FINAL_EXIT=$((FINAL_EXIT + 1))
[ "$TRIVY_EXIT" -ne 0 ] && FINAL_EXIT=$((FINAL_EXIT + 2))

if [ "$GITLEAKS_SKIPPED" -eq 1 ] || [ "$TRIVY_SKIPPED" -eq 1 ]; then
    echo -e "${RED}${BOLD}SCAN INCOMPLETE — Docker unavailable; not a clean pass.${NC}"
    echo "  Do NOT trust this result as a pass. Fix Docker and re-run."
    exit 4
fi

if [ "$FINAL_EXIT" -eq 0 ]; then
    echo -e "${GREEN}Scan passed${NC}"
else
    echo -e "${RED}Scan found issues (exit $FINAL_EXIT)${NC}"
    echo "  .scan-results/gitleaks.json"
    echo "  .scan-results/trivy.json"
fi

exit "$FINAL_EXIT"
