#!/usr/bin/env bash
#
# mayhem/build.sh — build the SENPAI molecular-dynamics engine as the `senpai-model` fuzz target
# (fuzzes the --model .mdm file parser) plus the functional oracle.
#
#   build/senpai         sanitized + DWARF  -> the Mayhem target (finds model-loader/sim defects)
#   build-oracle/senpai  normal flags       -> the mayhem/test.sh known-answer oracle
# Built straight from sources/*.c (upstream's Makefile uses gcc + OpenMP; we compile with clang and
# WITHOUT OpenMP — a pure perf feature, so the engine runs single-threaded, which is what we want for
# a deterministic fuzz target). No network, no upstream edits.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC MAYHEM_JOBS COVERAGE_FLAGS

cd "${SRC:-/mayhem}"

# Upstream CFLAGS: -std=c99 -U__STRICT_ANSI__ -I./headers (dropping -fopenmp and the -W warning wall;
# -w silences upstream warnings clang would escalate). main() lives in sources/main.c.
BASE_FLAGS="-std=c99 -U__STRICT_ANSI__ -I./headers -w"
SRCS=(sources/*.c)

# 1) Sanitized fuzz target — the whole engine is instrumented so ASan/UBSan see bugs inside the model
#    loader and simulation. $DEBUG_FLAGS after the sanitizer flags so -gdwarf-3 wins (DWARF < 4).
mkdir -p build
# shellcheck disable=SC2086
$CC $SANITIZER_FLAGS $DEBUG_FLAGS $BASE_FLAGS "${SRCS[@]}" -lm -o build/senpai

# 2) Clean oracle build (NO sanitizers) so mayhem/test.sh is an honest functional oracle.
mkdir -p build-oracle
# shellcheck disable=SC2086
$CC -O2 $COVERAGE_FLAGS $BASE_FLAGS "${SRCS[@]}" -lm -o build-oracle/senpai

# 3) Build the project's EXISTING unit test suite (tests/*.c) with upstream's normal test flags, so
#    mayhem/test.sh only RUNS it (never compiles). Upstream links these against libcriterion, which the
#    base image lacks; we compile the SAME unmodified test sources against an offline Criterion shim
#    (mayhem/senpai-model/criterion_shim) that runs the same Test()/cr_assert_* assertions. Mirrors
#    upstream's TEST_SRCS = tests/*.c + all sources except main.c.
SHIM=mayhem/senpai-model/criterion_shim
TEST_SRCS=(tests/*.c)
for s in "${SRCS[@]}"; do [ "$s" = sources/main.c ] || TEST_SRCS+=("$s"); done
# shellcheck disable=SC2086
$CC -O2 $COVERAGE_FLAGS $BASE_FLAGS -I"$SHIM" "${TEST_SRCS[@]}" "$SHIM/cr_main.c" -lm -o build-oracle/test_senpai

echo "build.sh: built build/senpai (sanitized), build-oracle/senpai (oracle), build-oracle/test_senpai (unit suite)"
