#!/usr/bin/env bash
#
# mayhem/test.sh — runs upstream's test suites (built with normal flags by mayhem/build.sh) with ctest,
# as upstream CI does: the Catch2 suites test_gringo, test_clingo, test_reify, test_clasp,
# test_lp/test_opts (libpotassco), and app/clingo/tests/run.py (clingo vs. the .sol golden models).
# Then 13 known-answer checks on the clingo/gringo/clasp/reify/lpconvert tools. Counts are Catch2
# test cases (and run.py cases) from each suite's own summary line, plus the known-answer checks.
# exit 0 = pass. Writes a CTRF report and prints a `CTRF {...}` marker (emit_ctrf below).
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}


B="$SRC/build/test/bin"
for t in clingo gringo clasp reify lpconvert; do
  [ -x "$B/$t" ] || { echo "missing $B/$t: mayhem/build.sh did not build it" >&2; emit_ctrf "ctest+clingo-golden" 0 1; exit 1; }
done
T="$SRC/build/test"
ntests="$(ctest --test-dir "$T" -N | sed -n 's/^Total Tests: //p')"
[ "${ntests:-0}" -ge 6 ] || { echo "ctest lists ${ntests:-0} tests in $T: mayhem/build.sh did not build the suites" >&2; emit_ctrf "ctest+clingo-golden" 0 1; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
ctest --test-dir "$T" -V -j"$MAYHEM_JOBS" > "$work/ctest.log" 2>&1
grep -E '^ *[0-9]+/[0-9]+ Test +#|tests passed|test cases|All tests passed|Some tests failed' "$work/ctest.log"
# Per ctest test: its suite's own counts (Catch2: "All tests passed (A assertions in N test cases)" /
# "test cases: N | P passed | F failed"; run.py: "All tests passed (N test cases)" / "Some tests failed
# (F of N test cases)"). A test that failed without such a summary (a crash) counts as one failure,
# and a failed ctest result is never counted as all-pass.
read -r passed failed < <(awk '
  match($0, /^ *[0-9]+: /) { n = substr($0, RSTART, RLENGTH) + 0; line = substr($0, RLENGTH + 1)
    if (match(line, /All tests passed \(([0-9]+) assertions? in ([0-9]+) test cases?\)/)) { split(substr(line, RSTART), a, /[( ]/); sp[n] = a[8]; sf[n] = 0; seen[n] = 1 }
    else if (match(line, /All tests passed \(([0-9]+) test cases?\)/)) { split(substr(line, RSTART), a, /[( ]/); sp[n] = a[5]; sf[n] = 0; seen[n] = 1 }
    else if (match(line, /Some tests failed \(([0-9]+) of ([0-9]+) test cases?\)/)) { split(substr(line, RSTART), a, /[( ]/); sf[n] = a[5]; sp[n] = a[7] - a[5]; seen[n] = 1 }
    else if (line ~ /^test cases: /) { gsub(/[|]/, " ", line); k = split(line, a, / +/); sp[n] = 0; sf[n] = 0
      for (i = 1; i < k; i++) { if (a[i+1] == "passed") sp[n] = a[i]; if (a[i+1] == "failed") sf[n] = a[i] } seen[n] = 1 }
    next }
  match($0, /Test +#[0-9]+: /) { split(substr($0, RSTART), b, /[#:]/); n = b[2] + 0; res[n] = ($0 ~ /Passed *[0-9.]* sec/) ? "P" : "F" }
  END { p = 0; f = 0
    for (n in res) {
      if (seen[n]) { p += sp[n]; f += sf[n]; if (res[n] == "F" && sf[n] == 0) f++ }
      else if (res[n] == "P") p++; else f++ }
    print p, f }' "$work/ctest.log")
echo "ctest suites: $passed passed, $failed failed (ctest ran $(grep -cE 'Test +#[0-9]+: ' "$work/ctest.log") of $ntests tests)"
ran="$(grep -cE 'Test +#[0-9]+: ' "$work/ctest.log")"
[ "$ran" -eq "$ntests" ] || { echo "ctest reported $ran of $ntests results" >&2; failed=$((failed+ntests-ran)); }
cd "$work"
# check <name> <expected> <actual>
check() {
  if [ "$2" == "$3" ]; then passed=$((passed+1)); echo "PASS $1"
  else failed=$((failed+1)); echo "FAIL $1"; echo "  expected: $(printf '%q' "$2")"; echo "  actual:   $(printf '%q' "$3")"; fi
}
nl=$'\n'
check "clingo enumerates choice models" "Models       : 8" \
  "$(echo '{a;b;c}.' | "$B/clingo" 0 | grep -E '^Models')"
check "clingo optimum" "Optimization : 2" \
  "$(echo '{a(1..3)}. :- not a(2). #minimize{X:a(X)}.' | "$B/clingo" | grep -E '^Optimization :')"
check "clingo 8-queens count" "Models       : 92" \
  "$(echo 'q(N,1..N) :- N=8. 1 { r(X,Y) : q(_,Y) } 1 :- q(_,X). :- r(X1,Y), r(X2,Y), X1<X2. :- r(X1,Y1), r(X2,Y2), X1<X2, |X1-X2| = |Y1-Y2|.' | "$B/clingo" 0 -q | grep -E '^Models')"
check "gringo interval" "p(1).${nl}p(2).${nl}p(3)." \
  "$(echo 'p(X):-X=1..3.' | "$B/gringo" --text)"
check "gringo linear bounds (IESolver)" "q(2).${nl}q(3).${nl}p(3).${nl}p(5).${nl}p(7)." \
  "$(echo 'p(S) :- S = 2*X+3, X=0..2. q(X) :- X=1..10, 3*X < 10, 2*X > 3.' | "$B/gringo" --text)"
check "clasp DIMACS unsat" "s UNSATISFIABLE" \
  "$(printf 'p cnf 1 2\n1 0\n-1 0\n' | "$B/clasp" | grep -E '^s ')"
check "clasp DIMACS model count" "c Models         : 3" \
  "$(printf 'p cnf 2 1\n1 2 0\n' | "$B/clasp" 0 | grep -E '^c Models')"
check "clasp OPB optimum" "o 3${nl}s OPTIMUM FOUND" \
  "$(printf '* #variable= 3 #constraint= 1\nmin: +1 x1 +2 x2 +3 x3 ;\n+1 x1 +1 x2 +1 x3 >= 2 ;\n' | "$B/clasp" | grep -E '^(o|s) ' | tail -2)"
echo 'a :- not b. b :- not a.' | "$B/gringo" > x.aspif
check "gringo aspif output" "asp 1 0 0${nl}1 0 1 1 0 1 -2${nl}1 0 1 2 0 1 -1${nl}4 1 b 1 1${nl}4 1 a 1 2${nl}0" "$(cat x.aspif)"
check "reify facts" "atom_tuple(0).${nl}atom_tuple(0,1).${nl}literal_tuple(0).${nl}literal_tuple(0,-2).${nl}rule(disjunction(0),normal(0)).${nl}atom_tuple(1).${nl}atom_tuple(1,2).${nl}literal_tuple(1).${nl}literal_tuple(1,-1).${nl}rule(disjunction(1),normal(1)).${nl}literal_tuple(2).${nl}literal_tuple(2,1).${nl}output(b,2).${nl}literal_tuple(3).${nl}literal_tuple(3,2).${nl}output(a,3)." \
  "$("$B/reify" < x.aspif)"
check "lpconvert aspif to smodels" "1 2 1 1 3${nl}1 3 1 1 2${nl}0${nl}2 b${nl}3 a${nl}0${nl}B+${nl}0${nl}B-${nl}1${nl}0${nl}1" \
  "$("$B/lpconvert" < x.aspif)"
check "lpconvert aspif to text" "b :- not a.${nl}a :- not b." "$("$B/lpconvert" --text < x.aspif)"
"$B/lpconvert" < x.aspif > x.sm
check "lpconvert smodels round trip" "b :- not a.${nl}a :- not b.${nl}:- x_1.${nl}#show b/0.${nl}#show a/0." "$("$B/lpconvert" --text < x.sm)"

cd "$SRC"
emit_ctrf "ctest+clingo-golden" "$passed" "$failed"
