#!/bin/bash
# Tests for scripts/search. Builds throwaway repos in a temporary folder (a
# repo is any folder holding .git; no git is run) and checks the exact output
# and exit status of each case.
#
# Usage: /bin/bash tests/search.sh
# Exit codes: 0 every case passed; 1 a case failed (each failure is printed).
# Touches nothing outside its temporary folder.

LC_ALL=C
export LC_ALL
unset CDPATH

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
SEARCH="$ROOT/scripts/search"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/search-test.XXXXXX") || exit 1
TMP=$(cd "$TMP" && pwd -P) || exit 1
trap '/bin/rm -rf "$TMP"' EXIT

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2" | /bin/cat -v; }

# A hang (such as opening a FIFO) becomes a failure after 20 seconds.
BOUND=()
[ -x /usr/bin/perl ] && BOUND=(/usr/bin/perl -e 'alarm 20; exec @ARGV or exit 127')

# run <folder> <args...>: run search from <folder>; sets OUT, ERR, RC.
run() {
  local d=$1
  shift
  (cd "$d" && exec "${BOUND[@]}" "$SEARCH" "$@") >"$TMP/stdout" 2>"$TMP/stderr"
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
  if [ "$RC" = 2 ] && [ -z "$OUT" ] && [ -n "$ERR" ]; then ok; else
    bad "$name" "want refusal; got exit $RC [$OUT] stderr [$ERR]"
  fi
}

lines() { printf '%s\n' "$@"; }

# --- The main repo -----------------------------------------------------------
R="$TMP/repo"
/bin/mkdir -p "$R/.git" "$R/src/api" "$R/node_modules/pkg" "$R/vendor" "$R/dist" "$R/build" "$R/tools" \
  "$R/sub/.git" "$R/docs" "$TMP/outside"
printf 'verify_token in git config\n' >"$R/.git/config"
printf 'import os\ndef verify_token(token):\n    return VERIFY_TOKEN == token\n' >"$R/src/api/auth.py"
printf 'from auth import verify_token\n' >"$R/src/api/views.py"
for f in node_modules/pkg/index.js vendor/v.go dist/out.js build/b.js sub/.git/config; do
  printf 'verify_token\n' >"$R/$f"
done
printf 'verify_token in a file named build\n' >"$R/tools/build"
printf 'abc\na.c\n' >"$R/docs/regex.txt"
printf 'verify_token\000binary\n' >"$R/bin.dat"
{ printf 'verify_token\n'; /usr/bin/head -c $((1048576 - 13)) /dev/zero | /usr/bin/tr '\0' a; } >"$R/exact.txt"
{ printf 'verify_token\n'; /usr/bin/head -c $((1048576 - 12)) /dev/zero | /usr/bin/tr '\0' a; } >"$R/big.txt"
printf 'verify_token secret\n' >"$TMP/outside/secret.txt"
/bin/ln -s "$TMP/outside" "$R/link"
/bin/ln -s "$TMP/outside/secret.txt" "$R/flink.txt"
/bin/ln -s src "$R/srclink"
/usr/bin/mkfifo "$R/fifo"
before=$(/bin/ls -lAR "$R")

sizes=$(/usr/bin/wc -c <"$R/exact.txt" | /usr/bin/tr -d ' '):$(/usr/bin/wc -c <"$R/big.txt" | /usr/bin/tr -d ' ')
[ "$sizes" = 1048576:1048577 ] || bad "test setup: exact.txt is 1 MiB and big.txt 1 MiB + 1" "sizes $sizes"

help=$("$SEARCH" -h)
rc=$?
case "$rc:$help" in
  0:*Usage:*) ok ;;
  *) bad "-h prints the usage and exits 0" "exit $rc" ;;
esac

expect "matches across the repo, sorted by path; skips .git, excluded folders, links, a FIFO, binary and big files" \
  0 "$(lines MATCHES 'exact.txt:1: verify_token' 'src/api/auth.py:2: def verify_token(token):' \
    'src/api/views.py:1: from auth import verify_token' 'tools/build:1: verify_token in a file named build')" \
  "$R" verify_token
case "$OUT" in *secret* | *link*) bad "a symbolic link to outside the repo is not followed" "[$OUT]" ;; *) ok ;; esac
expect "nothing found prints NONE and exits 1" 1 "NONE" "$R" no_such_text_anywhere
expect "case matters without -i" 0 "$(lines MATCHES 'src/api/auth.py:2: def verify_token(token):')" \
  "$R" verify_token --in src/api/auth.py
expect "-i ignores case" 0 "$(lines MATCHES 'src/api/auth.py:2: def verify_token(token):' 'src/api/auth.py:3:     return VERIFY_TOKEN == token')" \
  "$R" -i verify_token --in src/api/auth.py
expect "several words are one phrase, joined by a space" 0 "$(lines MATCHES 'src/api/views.py:1: from auth import verify_token')" \
  "$R" import verify_token
expect "words in another order do not match" 1 "NONE" "$R" verify_token import
expect "the words are fixed text, not a regex" 0 "$(lines MATCHES 'docs/regex.txt:2: a.c')" "$R" a.c --in docs
expect "--in a folder searches only that folder" 0 "$(lines MATCHES 'src/api/views.py:1: from auth import verify_token')" \
  "$R" import verify_token --in src
expect "an absolute --in inside the repo works" 0 "$(lines MATCHES 'src/api/views.py:1: from auth import verify_token')" \
  "$R" import verify_token --in "$R/src/api"
expect "run from a subfolder, paths are relative to the repo root" 0 "$(lines MATCHES 'src/api/views.py:1: from auth import verify_token')" \
  "$R/src/api" import verify_token --in src
expect "an excluded folder named with --in is searched" 0 "$(lines MATCHES 'vendor/v.go:1: verify_token')" "$R" verify_token --in vendor
expect "--in a binary file finds nothing" 1 "NONE" "$R" verify_token --in bin.dat
expect "--in a file over 1 MiB finds nothing" 1 "NONE" "$R" verify_token --in big.txt

# --- Refusals ----------------------------------------------------------------
refused "a path escaping with .. is refused" "$R" verify_token --in ../outside
refused "a path escaping with src/../.. is refused" "$R" verify_token --in src/../../outside
refused "any .. is refused, even one that stays inside" "$R" verify_token --in src/..
refused ".git is refused" "$R" verify_token --in .git
refused ".GIT is refused (macOS ignores case)" "$R" verify_token --in .GIT
refused "a file inside .git is refused" "$R" verify_token --in .git/config
refused "a nested .git is refused" "$R" verify_token --in sub/.git
refused "a symbolic link to a folder outside the repo is refused" "$R" verify_token --in link
refused "a symbolic link to a file outside the repo is refused" "$R" verify_token --in flink.txt
refused "a path through a symbolic link inside the repo is refused" "$R" verify_token --in srclink/api
refused "an absolute path outside the repo is refused" "$R" verify_token --in /etc
refused "an absolute path to the linked outside folder is refused" "$R" verify_token --in "$TMP/outside"
refused "a path that does not exist is refused" "$R" verify_token --in nope
refused "a FIFO is refused" "$R" verify_token --in fifo
refused "no arguments is a usage error" "$R"
refused "a newline in the words is refused (it would be a second pattern)" "$R" "$(printf 'zzz\nverify_token')"
for args in "--output x" "x --output" "-x verify_token" "-I verify_token" "verify_token -i" "-i -i verify_token" \
  "-- verify_token" "- verify_token" "-i" "--in src" "verify_token --in" "verify_token --in src extra" \
  "verify_token --in src --in docs" "--in=src verify_token" "-e verify_token" "verify_token -r"; do
  refused "bad arguments [$args] are refused" "$R" $args
done
/bin/mkdir -p "$TMP/norepo/inner"
printf 'verify_token\n' >"$TMP/norepo/inner/a.txt"
anc=$TMP/norepo
inside=
while :; do
  [ -e "$anc/.git" ] && inside=1
  [ "$anc" = / ] && break
  anc=$(/usr/bin/dirname "$anc")
done
if [ -z "$inside" ]; then
  refused "a folder outside any git repo is refused" "$TMP/norepo/inner" verify_token
else
  printf 'SKIP  not-in-a-repo case: the temporary folder is inside a git repo\n'
fi

# --- Truncation and line cutting -------------------------------------------------
R2="$TMP/many"
/bin/mkdir -p "$R2/.git"
/usr/bin/awk 'BEGIN { for (i = 1; i <= 150; i++) print "hit " i }' >"$R2/a.txt"
/usr/bin/awk 'BEGIN { for (i = 1; i <= 150; i++) print "hit " i }' >"$R2/b.txt"
printf 'one hit\n' >"$R2/c.txt"
run "$R2" hit
n=$(printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')
row2=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 2p)
row152=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 152p)
row201=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 201p)
last=$(printf '%s\n' "$OUT" | /usr/bin/tail -n 1)
if [ "$RC" = 0 ] && [ "$n" = 202 ] && [ "$row2" = "a.txt:1: hit 1" ] && [ "$row152" = "b.txt:1: hit 1" ] &&
  [ "$row201" = "b.txt:50: hit 50" ] && [ "$last" = "TRUNCATED 101 more" ]; then ok; else
  bad "301 matches print 200 lines in path and line order, then TRUNCATED 101 more" \
    "exit $RC, $n lines, line 2 [$row2], line 152 [$row152], line 201 [$row201], last [$last]"
fi

long="cutme$(/usr/bin/head -c 400 /dev/zero | /usr/bin/tr '\0' x)"
printf '%s\n' "$long" >"$R2/long.txt"
expect "each line's text is cut to 200 characters" 0 "$(lines MATCHES "long.txt:1: ${long:0:200}")" "$R2" cutme

# --- Control and direction characters in content and names --------------------
R3="$TMP/names"
/bin/mkdir -p "$R3/.git"
{
  printf 'pre \033[2J\033]0;title\007 mark \033[31mred\r\n'
  printf 'bidi \342\200\256 mark \342\201\246x\342\201\251 \330\234y\302\233z\n'
  printf 'join \342\200\342\200\256\256 mark\n'
} >"$R3/ctl.txt"
printf 'mark here\n' >"$R3/$(printf 'evil\nREADME.md:1: forged')"
printf 'mark\n' >"$R3/$(printf 'bi\342\200\256di.txt')"
printf 'mark\n' >"$R3/$(printf 'esc\033[2Jname.txt')"
expect "control and direction characters are stripped from text, names print ? for control characters, a newline forges no line" \
  0 "$(lines MATCHES 'bidi.txt:1: mark' 'ctl.txt:1: pre [2J]0;title mark [31mred' 'ctl.txt:2: bidi  mark x yz' \
    'ctl.txt:3: join  mark' 'esc?[2Jname.txt:1: mark' 'evil?README.md:1: forged:1: mark here')" "$R3" mark

# --- Read-only -----------------------------------------------------------------
after=$(/bin/ls -lAR "$R")
if [ "$before" = "$after" ]; then ok; else bad "search changes nothing in the repo" "the ls -lAR listing changed"; fi

echo "search tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
