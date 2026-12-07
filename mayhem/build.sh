#!/usr/bin/env bash
# mayhem/build.sh — build clingo's fuzz harnesses (sanitized, asserts on) and a normal-flags build of
# upstream's test suites (gringo, clingo, reify, clasp, libpotassco, the clingo app tests) and the
# clingo/gringo/clasp/reify/lpconvert tools, which mayhem/test.sh runs.
# Runs in /mayhem as `mayhem`; re-runnable and offline (all sources are in the tree, incl. the
# clasp/libpotassco and third_party submodules; bison/re2c are not used: the pre-generated
# parsers in libgringo/gen are).
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export CC CXX
cd "$SRC"
# UBSan's vptr check is relaxed (only that check; ASan and the rest of UBSan stay halting): every
# clingo_control_new() trips it in ClingoControl's constructor (libclingo/src/clingocontrol.cc:179
# dereferences the ClaspFacade member before it is constructed), so no clingo C-API input could run.
case " $SANITIZER_FLAGS " in *undefined*) SANITIZER_FLAGS="$SANITIZER_FLAGS -fno-sanitize=vptr" ;; esac

common_cmake=(
  -G Ninja -DCMAKE_BUILD_TYPE=Release
  -DCLINGO_BUILD_STATIC=ON -DCLINGO_BUILD_SHARED=OFF -DCLINGO_BUILD_WITH_PYTHON=OFF -DCLINGO_BUILD_WITH_LUA=OFF
  -DCLINGO_BUILD_EXAMPLES=OFF
  -DCMAKE_DISABLE_FIND_PACKAGE_BISON=ON -DCMAKE_DISABLE_FIND_PACKAGE_RE2C=ON
)

# 1) The project, sanitized + coverage-instrumented (fuzzer-no-link) + DWARF 3 (`build/` is
#    gitignored upstream). Upstream forces Release when no build type is set, and Release's flags
#    carry -DNDEBUG; override them to plain -O2 so the libraries' asserts stay compiled in.
LIB_FLAGS="$SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS"
cmake -S . -B build/fuzz "${common_cmake[@]}" -DCLINGO_BUILD_APPS=OFF -DCLINGO_BUILD_TESTS=OFF -DCLASP_BUILD_WITH_THREADS=OFF \
  -DCMAKE_C_FLAGS_RELEASE=-O2 -DCMAKE_CXX_FLAGS_RELEASE=-O2 \
  -DCMAKE_C_FLAGS="$LIB_FLAGS" -DCMAKE_CXX_FLAGS="$LIB_FLAGS"
cmake --build build/fuzz -j"$MAYHEM_JOBS" --target libclingo libreify libclasp libpotassco

lib() { find "$SRC/build/fuzz" -name "lib$1.a" -print -quit; }
LIBS=("$(lib clingo)" "$(lib gringo)" "$(lib reify)" "$(lib clasp)" "$(lib potassco)")
CONFIG_DIR="$(dirname "$(dirname "$(find "$SRC/build/fuzz" -path '*/clasp/config.h' -print -quit)")")"
INC=(-I"$SRC/libclingo" -I"$SRC/clasp" -I"$SRC/clasp/libpotassco" -I"$SRC/libreify" -I"$SRC/libgringo" -I"$CONFIG_DIR")

# 2) Harnesses: libFuzzer binary + standalone reproducer each, LSan off.
mkdir -p build/harness
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o build/harness/lsan_off.o
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o build/harness/standalone_main.o
for h in clingo_ground clingo_solve clingo_ast clingo_term clasp_input reify lpconvert; do
  $CXX -std=c++17 $SANITIZER_FLAGS $DEBUG_FLAGS "${INC[@]}" -c "mayhem/harnesses/fuzz_$h.cc" -o "build/harness/fuzz_$h.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "build/harness/fuzz_$h.o" build/harness/lsan_off.o \
    "${LIBS[@]}" -o "$SRC/fuzz_$h"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS "build/harness/fuzz_$h.o" build/harness/standalone_main.o build/harness/lsan_off.o \
    "${LIBS[@]}" -o "$SRC/fuzz_$h-standalone"
done

# 3) Upstream's test suites (the options upstream CI's ctest run uses) and the tools, with the
#    project's normal flags, for mayhem/test.sh (it only runs them).
cmake -S . -B build/test "${common_cmake[@]}" -DCLINGO_BUILD_APPS=ON \
  -DCLINGO_BUILD_TESTS=ON -DCLASP_BUILD_TESTS=ON -DLIB_POTASSCO_BUILD_TESTS=ON \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS"
cmake --build build/test -j"$MAYHEM_JOBS"
