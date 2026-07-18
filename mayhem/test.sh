#!/usr/bin/env bash
#
# mayhem/test.sh — functional oracle for SENPAI. RUNS the prebuilt clean binaries from build.sh
# (never compiles). Two layers:
#   1. the project's EXISTING unit suite — build-oracle/test_senpai (upstream tests/vec3.c, 24 Criterion
#      tests, built against the offline shim). Requires the "CRITERION-DONE" completion sentinel so a
#      neutered binary that never runs the tests is a failure, not a silent pass.
#   2. an end-to-end simulation oracle — build-oracle/senpai runs a tiny seeded simulation on the shipped
#      water model and we assert the rendered XYZ trajectory is well-formed (atom count + coordinates).
# A neutered senpai that exits(0) without loading/simulating the model emits no valid trajectory, and
# the neutered test binary prints no sentinel — both FAIL here (anti-reward-hack, §6.3).
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "${SRC:-/mayhem}"

BIN=build-oracle/senpai
OUT=/tmp/senpai_render.xyz
passed=0; failed=0

check() { if [ "$2" -eq 0 ]; then echo "  ok   - $1"; passed=$((passed+1)); else echo "  FAIL - $1"; failed=$((failed+1)); fi; }

emit_ctrf() {
  local tool="$1" p="$2" f="$3" s="${4:-0}"; local tests=$(( p + f + s ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": { "tests": $tests, "passed": $p, "failed": $f, "pending": 0, "skipped": $s, "other": 0 }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":0,"skipped":%d,"other":0}}}\n' \
    "$tool" "$tests" "$p" "$f" "$s"
  [ "$f" -eq 0 ]
}

if [ ! -x "$BIN" ]; then
  echo "test.sh: $BIN missing — build.sh must build it (not rebuilding here)" >&2
  emit_ctrf senpai 0 1; exit 1
fi

# ── 1) upstream unit suite (tests/vec3.c via the offline Criterion shim) ───────────────────────────
TB=build-oracle/test_senpai
if [ ! -x "$TB" ]; then
  echo "test.sh: $TB missing — build.sh must build it (not rebuilding here)" >&2
  emit_ctrf senpai 0 1; exit 1
fi
tout="$("$TB" 2>&1)"; echo "$tout"
if printf '%s\n' "$tout" | grep -q '^CRITERION-DONE'; then
  vp=$(printf '%s\n' "$tout" | grep -c '^  ok   - ')
  vf=$(printf '%s\n' "$tout" | grep -c '^  FAIL - ')
  passed=$((passed+vp)); failed=$((failed+vf))
else
  # No sentinel = the suite never ran to completion (neutered / crashed) -> a failure, not a pass.
  check "unit suite (tests/vec3.c) completed" 1
fi

# ── 2) end-to-end simulation oracle ────────────────────────────────────────────────────────────────
# Tiny seeded simulation (--time small, fixed --srand) so it's fast and deterministic.
rm -f "$OUT"
"$BIN" --substrate examples/16-water/water.mds --solvent examples/16-water/void.mds \
       --out "$OUT" --model examples/16-water/model.mdm --time 0.00001 --srand 1337 \
       >/tmp/senpai_oracle.log 2>&1 || true

# 1) a trajectory was rendered and its first line is the atom count (3 = one water molecule: O + 2H).
first="$(head -n1 "$OUT" 2>/dev/null | tr -d '[:space:]')"
if [ -s "$OUT" ] && [ "$first" = "3" ]; then check "render.xyz frame declares 3 atoms" 0
else check "render.xyz frame declares 3 atoms" 1; fi

# 2) the trajectory actually contains oxygen coordinate rows (a neutered loader would emit none).
if [ -s "$OUT" ] && grep -qE '^O[[:space:]]' "$OUT"; then check "render.xyz contains oxygen atom rows" 0
else check "render.xyz contains oxygen atom rows" 1; fi

echo "test.sh: passed=$passed failed=$failed"
emit_ctrf senpai "$passed" "$failed"
