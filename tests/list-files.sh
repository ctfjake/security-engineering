#!/bin/bash
# Tests for scripts/list-files. Builds throwaway repos in a temporary folder (a
# repo is any folder holding .git; no git is run) and checks the exact output
# and exit status of each case.
#
# Usage: /bin/bash tests/list-files.sh
# Exit codes: 0 every case passed; 1 a case failed (each failure is printed).
# Touches nothing outside its temporary folder.

LC_ALL=C
export LC_ALL
unset CDPATH

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
LIST="$ROOT/scripts/list-files"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/list-files-test.XXXXXX") || exit 1
TMP=$(cd "$TMP" && pwd -P) || exit 1
trap '/bin/rm -rf "$TMP"' EXIT

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2" | /bin/cat -v; }

# A hang (such as opening a FIFO) becomes a failure after 20 seconds.
BOUND=()
[ -x /usr/bin/perl ] && BOUND=(/usr/bin/perl -e 'alarm 20; exec @ARGV or exit 127')

# run <folder> <args...>: run list-files from <folder>; sets OUT, ERR, RC.
run() {
  local d=$1
  shift
  (cd "$d" && exec "${BOUND[@]}" "$LIST" "$@") >"$TMP/stdout" 2>"$TMP/stderr"
  RC=$?
  OUT=$(/bin/cat "$TMP/stdout")
  ERR=$(/bin/cat "$TMP/stderr")
}

# expect <case> <want exit> <want stdout> <folder> <args...>
expect() {
  local name=$1 rc=$2 want=$3 d=$4
  shift 4
  run "$d" "$@"
  if [ "$RC" = "$rc" ] && [ "$OUT" = "$want" ]; then ok; else
    bad "$name" "want exit $rc [$want]; got exit $RC [$OUT] stderr [$ERR]"
  fi
}

# refused <case> <folder> <args...>: exit 2, nothing on stdout, a reason on stderr.
refused() {
  local name=$1 d=$2
  shift 2
  run "$d" "$@"
  case "$RC:$OUT:$ERR" in
    "2::list-files: "*) ok ;;
    *) bad "$name" "want refusal; got exit $RC [$OUT] stderr [$ERR]" ;;
  esac
}

lines() { printf '%s\n' "$@"; }

# --- The main repo -----------------------------------------------------------
R="$TMP/repo"
/bin/mkdir -p "$R/.git" "$R/.github/workflows" "$R/src/lib/deep/d4" "$R/node_modules/pkg" "$R/vendor" \
  "$R/dist" "$R/build" "$R/tools" "$R/sub/.git" "$R/empty-dir" "$TMP/outside/inner"
printf '[core]\n' >"$R/.git/config"
printf 'on: push\n' >"$R/.github/workflows/ci.yml"
printf '# readme\n' >"$R/README.md"
printf 'print(1)\n' >"$R/src/app.py"
printf 'x = 1\n' >"$R/src/lib/util.py"
printf 'deep\n' >"$R/src/lib/deep/d4/x.py"
printf 'module.exports = 1\n' >"$R/node_modules/pkg/index.js"
printf 'package v\n' >"$R/vendor/v.go"
printf 'out\n' >"$R/dist/out.js"
printf 'b\n' >"$R/build/b.js"
printf '#!/bin/sh\n' >"$R/tools/build"
printf 'ref: x\n' >"$R/sub/.git/HEAD"
printf 'sub\n' >"$R/sub/s.txt"
printf 'text\000binary\n' >"$R/bin.dat"
/usr/bin/head -c 1048576 /dev/zero | /usr/bin/tr '\0' a >"$R/exact.txt"
/usr/bin/head -c 1048577 /dev/zero | /usr/bin/tr '\0' a >"$R/big.txt"
: >"$R/empty.txt"
printf 'secret\n' >"$TMP/outside/secret.txt"
/bin/ln -s "$TMP/outside" "$R/link"
/bin/ln -s "$TMP/outside/secret.txt" "$R/flink.txt"
/bin/ln -s src "$R/srclink"
/usr/bin/mkfifo "$R/fifo"
before=$(/bin/ls -lAR "$R")

help=$("$LIST" -h)
rc=$?
case "$rc:$help" in
  0:*Usage:*) ok ;;
  *) bad "-h prints the usage and exits 0" "exit $rc" ;;
esac

DEFAULT=$(lines .github/ .github/workflows/ .github/workflows/ci.yml README.md empty-dir/ empty.txt exact.txt \
  src/ src/app.py src/lib/ src/lib/deep/ src/lib/util.py sub/ sub/s.txt tools/ tools/build)
expect "default listing: depth 3, sorted; skips .git, node_modules, vendor, dist, build folders, links, a FIFO, binary and big files" \
  0 "$DEFAULT" "$R"
case "$OUT" in *secret* | *link*) bad "a symbolic link to outside the repo is not followed or listed" "[$OUT]" ;; *) ok ;; esac
expect "a path of . is the repo root" 0 "$DEFAULT" "$R" .
expect "an absolute path equal to the repo root works" 0 "$DEFAULT" "$R" "$R"
expect "--depth 1 lists only the top level" 0 "$(lines .github/ README.md empty-dir/ empty.txt exact.txt src/ sub/ tools/)" "$R" --depth 1
SRC_ALL=$(lines src/app.py src/lib/ src/lib/deep/ src/lib/deep/d4/ src/lib/deep/d4/x.py src/lib/util.py)
expect "a folder to depth 6, paths still relative to the repo root" 0 "$SRC_ALL" "$R" src --depth 6
expect "--depth may come before the path" 0 "$SRC_ALL" "$R" --depth 6 src
expect "a trailing slash on the path is fine" 0 "$(lines src/app.py src/lib/)" "$R" src/ --depth 1
expect "a leading ./ on the path is fine" 0 "$(lines src/app.py src/lib/)" "$R" ./src --depth 1
expect "an absolute path inside the repo works" 0 "$(lines src/app.py src/lib/)" "$R" "$R/src" --depth 1
expect "run from a subfolder, the path is still relative to the repo root" 0 "$(lines src/app.py src/lib/)" "$R/src/lib" src --depth 1
expect "an excluded folder named as the path is listed" 0 "vendor/v.go" "$R" vendor
expect "a folder with a .git inside lists everything but .git" 0 "sub/s.txt" "$R" sub
expect "an empty folder prints NONE and exits 1" 1 "NONE" "$R" empty-dir

# --- Refusals ----------------------------------------------------------------
refused "a path escaping with .. is refused" "$R" ../outside
refused "a path escaping with src/../.. is refused" "$R" src/../../outside
refused "any .. is refused, even one that stays inside" "$R" src/..
refused ".git is refused" "$R" .git
refused ".GIT is refused (macOS ignores case)" "$R" .GIT
refused "a nested .git is refused" "$R" sub/.git
refused "a symbolic link to a folder outside the repo is refused" "$R" link
refused "a symbolic link to a folder inside the repo is refused" "$R" srclink
refused "a path through a symbolic link is refused" "$R" srclink/lib
refused "a symbolic link to a file is refused" "$R" flink.txt
refused "an absolute path outside the repo is refused" "$R" /etc
refused "an absolute path to the linked outside folder is refused" "$R" "$TMP/outside"
refused "a path that does not exist is refused" "$R" nope
refused "a file is refused (not a folder)" "$R" src/app.py
refused "a FIFO is refused" "$R" fifo
refused "a path with a newline is refused" "$R" "$(printf 'src\nx')"
for args in "--depth 0" "--depth 7" "--depth x" "--depth" "--depth 2 --depth 3" "--depth=2" "--depth -1" \
  "--all" "-a" "-la" "--" "-" "src tools" "--output x"; do
  refused "bad arguments [$args] are refused" "$R" $args
done
/bin/mkdir -p "$TMP/norepo/inner"
anc=$TMP/norepo
inside=
while :; do
  [ -e "$anc/.git" ] && inside=1
  [ "$anc" = / ] && break
  anc=$(/usr/bin/dirname "$anc")
done
if [ -z "$inside" ]; then
  refused "a folder outside any git repo is refused" "$TMP/norepo/inner"
else
  printf 'SKIP  not-in-a-repo case: the temporary folder is inside a git repo\n'
fi

# --- Truncation --------------------------------------------------------------
R2="$TMP/many"
/bin/mkdir -p "$R2/.git"
i=0
while [ $i -lt 600 ]; do
  : >"$R2/$(printf 'f%03d' $i)"
  i=$((i + 1))
done
run "$R2"
n=$(printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')
first=$(printf '%s\n' "$OUT" | /usr/bin/head -n 1)
row500=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 500p)
last=$(printf '%s\n' "$OUT" | /usr/bin/tail -n 1)
if [ "$RC" = 0 ] && [ "$n" = 501 ] && [ "$first" = f000 ] && [ "$row500" = f499 ] && [ "$last" = "TRUNCATED 100 more" ]; then ok; else
  bad "600 entries print 500 lines then TRUNCATED 100 more" "exit $RC, $n lines, first [$first], line 500 [$row500], last [$last]"
fi

# --- Names that try to forge lines or hide text --------------------------------
R3="$TMP/names"
/bin/mkdir -p "$R3/.git"
: >"$R3/$(printf 'evil\nREADME.md')"
: >"$R3/$(printf 'esc\033[31mred.txt')"
: >"$R3/$(printf 'bi\342\200\256di.txt')"
: >"$R3/$(printf 'tab\tname.txt')"
: >"$R3/$(printf 'c1\302\233x.txt')"
expect "control characters in names become ?, direction and C1 controls are removed, a newline forges no line" \
  0 "$(lines bidi.txt c1x.txt 'esc?[31mred.txt' 'evil?README.md' 'tab?name.txt')" "$R3"

# --- Read-only -----------------------------------------------------------------
after=$(/bin/ls -lAR "$R")
if [ "$before" = "$after" ]; then ok; else bad "list-files changes nothing in the repo" "the ls -lAR listing changed"; fi

echo "list-files tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
