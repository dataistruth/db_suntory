#!/usr/bin/env bash
# =============================================================================
# deploy.sh — Build wheel, deploy bundle, copy wheel to UC Volume
#
# Usage:
#   chmod +x deploy.sh
#   ./deploy.sh dev                          # deploy to dev (default profile)
#   ./deploy.sh prod --profile prod_w        # deploy to prod with profile
#   ./deploy.sh qa   --profile qa_w --dry-run
#
# What it does:
#   1. Builds common_utils wheel via Poetry
#   2. Runs `databricks bundle deploy` for the given target
#   3. Reads catalog + libs_volume from bundle output JSON
#   4. Copies the wheel to the UC Volume using Databricks CLI
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Interactive prompts — target and profile
# ---------------------------------------------------------------------------
echo ""
echo "=============================================="
echo "  deploy.sh — Suntory DB Bundle Deployer"
echo "=============================================="
echo ""

# -- Target --
read -p "  Enter target  [dev/qa/prod]  (default: dev) : " INPUT_TARGET
TARGET="${INPUT_TARGET:-dev}"

# Validate target
if [[ ! "$TARGET" =~ ^(dev|qa|prod)$ ]]; then
    echo "ERROR: Invalid target '${TARGET}'. Must be dev, qa, or prod."
    exit 1
fi

# -- Profile --
read -p "  Enter profile (e.g. dev_w / qa_w / prod_w)  (leave blank to use default) : " INPUT_PROFILE
PROFILE="${INPUT_PROFILE:-}"

# Build EXTRA_ARGS from profile
EXTRA_ARGS=()
if [[ -n "$PROFILE" ]]; then
    EXTRA_ARGS+=("--profile" "${PROFILE}")
fi

echo ""
echo "=============================================="
echo "  Target   : ${TARGET}"
echo "  Profile  : ${PROFILE:-<default>}"
echo "=============================================="

# ---------------------------------------------------------------------------
# Step 1 — Build common_utils wheel
# ---------------------------------------------------------------------------
echo ""
echo "[1/4] Building common_utils wheel..."

COMMON_UTILS_DIR="../common_utils"

if [[ ! -d "$COMMON_UTILS_DIR" ]]; then
    echo "ERROR: common_utils directory not found at ${COMMON_UTILS_DIR}"
    echo "       Expected sibling directory: $(realpath ${COMMON_UTILS_DIR} 2>/dev/null || echo ${COMMON_UTILS_DIR})"
    exit 1
fi

pushd "$COMMON_UTILS_DIR" > /dev/null
    poetry build --format wheel 2>&1 | tail -5
    # Find the wheel just built (most recent .whl in dist/)
    WHEEL_PATH=$(ls -t dist/*.whl | head -1)
    WHEEL_FILE=$(basename "$WHEEL_PATH")
    WHEEL_ABS=$(realpath "$WHEEL_PATH")
popd > /dev/null

echo "  Built : ${WHEEL_ABS}"
echo "  File  : ${WHEEL_FILE}"

# ---------------------------------------------------------------------------
# Step 2 — databricks bundle deploy
# ---------------------------------------------------------------------------
echo ""
echo "[2/4] Running: databricks bundle deploy --target ${TARGET} ${EXTRA_ARGS[*]:-}"

databricks bundle deploy \
    --target "${TARGET}" \
    "${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}"
echo "  Deploy complete."

# ---------------------------------------------------------------------------
# Step 3 — Read catalog + libs_volume from bundle output JSON
# ---------------------------------------------------------------------------
echo ""
echo "[3/4] Reading resolved variables from bundle..."

# `databricks bundle validate --output json` resolves all var substitutions
# for the given target — we parse catalog and libs_volume from it
BUNDLE_JSON=$(databricks bundle validate \
    --target "${TARGET}" \
    --output json \
    "${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}" 2>/dev/null)

# Parse with python (ships with macOS/Linux, no jq dependency needed)
read CATALOG LIBS_VOLUME <<< $(python3 - <<PYEOF
import json, sys
data = json.loads('''${BUNDLE_JSON}''')
variables = data.get("variables", {})
catalog      = variables.get("catalog",      {}).get("value", "")
libs_volume  = variables.get("libs_volume",  {}).get("value", "")
print(catalog, libs_volume)
PYEOF
)

if [[ -z "$CATALOG" || -z "$LIBS_VOLUME" ]]; then
    echo "ERROR: Could not parse catalog or libs_volume from bundle output."
    echo "       Raw JSON snippet:"
    echo "$BUNDLE_JSON" | python3 -m json.tool 2>/dev/null | grep -E '"catalog"|"libs_volume"' | head -10
    exit 1
fi

echo "  catalog      : ${CATALOG}"
echo "  libs_volume  : ${LIBS_VOLUME}"

# ---------------------------------------------------------------------------
# Step 4 — Copy wheel to UC Volume
# ---------------------------------------------------------------------------
echo ""
echo "[4/4] Copying wheel to UC Volume..."
#Fix the wheel file name to avoid chnaging job definition
WHEEL_FILE=common_utils-1.0.0-py3-none-any.whl

VOLUME_DEST="${LIBS_VOLUME}/${WHEEL_FILE}"

echo "  src  : ${WHEEL_ABS}"
echo "  dest : ${VOLUME_DEST}"

databricks fs cp \
    --overwrite \
    "${WHEEL_ABS}" \
    "dbfs:${VOLUME_DEST}" \
    "${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}"
echo "  Upload complete."

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "=============================================="
echo "  Done!"
echo "  Target       : ${TARGET}"
echo "  Wheel        : ${WHEEL_FILE}"
echo "  Volume path  : ${VOLUME_DEST}"
echo "  Catalog      : ${CATALOG}"
echo "=============================================="
echo ""
