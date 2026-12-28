#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"

HEADLESS_ONLY=0
SKIP_VISION=0
RUN_PLAYTEST=1
PLAYTEST_ONLY=0

for arg in "$@"; do
  case "$arg" in
    --headless-only)
      HEADLESS_ONLY=1
      SKIP_VISION=1
      ;;
    --skip-vision)
      SKIP_VISION=1
      ;;
    --playtest)
      PLAYTEST_ONLY=1
      RUN_PLAYTEST=1
      ;;
    -h|--help)
      echo "Usage: $0 [--headless-only | --skip-vision | --playtest]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      echo "Usage: $0 [--headless-only | --skip-vision | --playtest]" >&2
      exit 2
      ;;
  esac
done

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="${HOME}/qa_reports/${TIMESTAMP}"
mkdir -p "${OUT_DIR}/screenshots"

# Keep Godot user:// writes working cleanly even if HOME/.local/share is read-only
if [[ -z "${XDG_DATA_HOME:-}" ]]; then
  if ! mkdir -p "${HOME}/.local/share" 2>/dev/null; then
    export XDG_DATA_HOME="/tmp/gattogadot_qa_xdg"
    mkdir -p "${XDG_DATA_HOME}"
  fi
fi

echo "=== GattoGadot 3-Tier Automated QA Suite ==="
echo "Output Directory: ${OUT_DIR}"

TIER1_RC=0
PLAYTEST_RC=0
TIER2_RC=0
TIER3_RC=0
ERROR_FLAG=0

# --- Tier 1: Headless Gameplay, UI-Bounds & World-Invariant Bot ---
if [[ "${PLAYTEST_ONLY}" -eq 0 ]]; then
  echo ""
  echo "--- Running Tier 1 (Headless Gameplay Bot) ---"
  "${GODOT_BIN}" --headless --path "${REPO_ROOT}" --script tests/qa/qa_gameplay_bot.gd \
    -- --report-json "${OUT_DIR}/tier1_results.json" 2>&1 | tee "${OUT_DIR}/tier1.log"
  TIER1_RC="${PIPESTATUS[0]}"
fi

# --- Autonomous Playtest Bot ---
if [[ "${RUN_PLAYTEST}" -eq 1 ]]; then
  echo ""
  echo "--- Running Autonomous Playtest Bot ---"
  if [[ "${HEADLESS_ONLY}" -eq 1 ]]; then
    "${GODOT_BIN}" --headless --path "${REPO_ROOT}" --script tests/qa/qa_playtest_bot.gd \
      -- --out-dir "${OUT_DIR}" --report-json "${OUT_DIR}/playtest_results.json" 2>&1 | tee "${OUT_DIR}/playtest.log"
  else
    "${GODOT_BIN}" --path "${REPO_ROOT}" --script tests/qa/qa_playtest_bot.gd \
      -- --out-dir "${OUT_DIR}" --report-json "${OUT_DIR}/playtest_results.json" 2>&1 | tee "${OUT_DIR}/playtest.log"
  fi
  PLAYTEST_RC="${PIPESTATUS[0]}"
fi

# --- Tier 2: Real-GPU Visual Capture & FPS Harness ---
if [[ "${HEADLESS_ONLY}" -eq 0 && "${PLAYTEST_ONLY}" -eq 0 ]]; then
  echo ""
  echo "--- Running Tier 2 (Real-GPU Visual Capture & FPS) ---"
  "${GODOT_BIN}" --path "${REPO_ROOT}" --script tests/qa/qa_visual_capture.gd \
    -- --out-dir "${OUT_DIR}" 2>&1 | tee "${OUT_DIR}/tier2.log"
  TIER2_RC="${PIPESTATUS[0]}"
else
  echo ""
  echo "--- Skipping Tier 2 ---"
fi

# --- Tier 3: Local AI Vision QA Reviewer & Markdown Report ---
echo ""
echo "--- Generating Report / Running Tier 3 (Vision QA) ---"
if [[ "${SKIP_VISION}" -eq 1 ]]; then
  python3 "${SCRIPT_DIR}/qa_vision_review.py" --out-dir "${OUT_DIR}" --skip-ollama 2>&1 | tee "${OUT_DIR}/tier3.log"
else
  python3 "${SCRIPT_DIR}/qa_vision_review.py" --out-dir "${OUT_DIR}" 2>&1 | tee "${OUT_DIR}/tier3.log"
fi
TIER3_RC="${PIPESTATUS[0]}"

# --- Scan Godot logs for ERROR: / SCRIPT ERROR: ---
echo ""
echo "--- Scanning Godot logs for errors ---"
LOG_ERR_COUNT=0
for logf in "${OUT_DIR}/tier1.log" "${OUT_DIR}/playtest.log" "${OUT_DIR}/tier2.log"; do
  if [[ -f "${logf}" ]]; then
    MATCHES="$(grep -E "ERROR:|SCRIPT ERROR:" "${logf}" || true)"
    if [[ -n "${MATCHES}" ]]; then
      CNT="$(printf '%s\n' "${MATCHES}" | wc -l)"
      LOG_ERR_COUNT=$((LOG_ERR_COUNT + CNT))
      echo "[WARN] Found ${CNT} ERROR line(s) in $(basename "${logf}")"
    fi
  fi
done
if [[ "${LOG_ERR_COUNT}" -gt 0 ]]; then
  ERROR_FLAG=1
fi

echo ""
echo "=== QA RUN COMPLETE ==="
echo "Tier 1 exit code: ${TIER1_RC}"
echo "Playtest exit code: ${PLAYTEST_RC}"
echo "Tier 2 exit code: ${TIER2_RC}"
echo "Tier 3 exit code: ${TIER3_RC}"
echo "Godot ERROR lines: ${LOG_ERR_COUNT}"
echo "Report path: ${OUT_DIR}/qa_report.md"

if [[ "${TIER1_RC}" -ne 0 || "${PLAYTEST_RC}" -ne 0 || "${TIER2_RC}" -ne 0 || "${TIER3_RC}" -ne 0 || "${ERROR_FLAG}" -ne 0 ]]; then
  echo "Overall Status: FAIL"
  exit 1
fi

echo "Overall Status: PASS"
exit 0
