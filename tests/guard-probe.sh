#!/bin/bash
# Tests for scripts/guard-probe, the one command the locked-down helper runs
# to tell whether the /security guard is on. Each case writes a marker by
# hand, as the guard would, and checks the one line the probe prints.
#
# Usage: /bin/bash tests/guard-probe.sh
# Exit codes: 0 every case passed; 1 a case failed. Uses a temporary HOME;
# touches nothing else.

LC_ALL=C
export LC_ALL
unset CDPATH

ROOT=$(cd "$(dirname "$0")/.." && pwd -P) || exit 1
PROBE="$ROOT/scripts/guard-probe"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/guard-probe-test.XXXXXX") || exit 1
trap '/bin/rm -rf "$TMP"' EXIT
H="$TMP/home"
LIVE="$H/.security/guard-live"

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2"; }

# probe <session id>: run the probe, setting OUT and RC.
probe() { OUT=$(HOME="$H" CLAUDE_CODE_SESSION_ID="$1" "$PROBE" 2>"$TMP/err"); RC=$?; ERR=$(/bin/cat "$TMP/err"); }
# says <case> <wanted line> <wanted exit> <session id>
says() {
  probe "$4"
  if [ "$OUT" = "$2" ] && [ "$RC" = "$3" ] && [ -z "$ERR" ]; then ok
  else bad "$1" "want [$2] exit $3; got [$OUT] exit $RC, stderr [$ERR]"; fi
}
# mark <session id> <age in seconds>
mark() {
  /bin/mkdir -p "$LIVE" && /bin/chmod 700 "$H/.security" "$LIVE"
  printf 'live %s\n' "$(( $(/bin/date +%s) - $2 ))" > "$LIVE/$1"
  /bin/chmod 600 "$LIVE/$1"
}

/bin/mkdir -p "$H"

says "with no ~/.security at all the guard is off" "guard: off" 1 s1
mark s1 0
says "a marker written for this session just now means the guard is live" "guard: live" 0 s1
says "the same marker does not count for another session" "guard: off" 1 s2
says "a run with no session ID takes any fresh marker" "guard: live" 0 ""

mark s1 14
says "a marker 14 seconds old still counts" "guard: live" 0 s1
mark s1 16
says "a marker 16 seconds old is too old to prove anything" "guard: off" 1 s1
mark s1 86400
says "yesterday's marker proves nothing" "guard: off" 1 s1

printf 'live\n' > "$LIVE/s1"
says "a marker with no time proves nothing" "guard: off" 1 s1
printf 'live abc\n' > "$LIVE/s1"
says "a marker whose time is not a number proves nothing" "guard: off" 1 s1
printf 'off 123\n' > "$LIVE/s1"
says "a marker that does not say live proves nothing" "guard: off" 1 s1
: > "$LIVE/s1"
says "an empty marker proves nothing" "guard: off" 1 s1

/bin/rm -f "$LIVE/s1"
mark other 0
/bin/ln -s "$LIVE/other" "$LIVE/s1"
says "a symbolic link in place of this session's marker proves nothing" "guard: off" 1 s1
/bin/rm -f "$LIVE/s1" "$LIVE/other"

/bin/mkdir -p "$LIVE/s1"
says "a folder in place of the marker proves nothing" "guard: off" 1 s1
/bin/rmdir "$LIVE/s1"

# A session ID that could walk out of the folder is never used as a path.
mark walk 0
OUT=$(HOME="$H" CLAUDE_CODE_SESSION_ID=../../../etc/passwd "$PROBE" 2>/dev/null)
if [ "$OUT" = "guard: live" ]; then ok
else bad "an unusable session ID falls back to any fresh marker" "got [$OUT]"; fi
/bin/rm -f "$LIVE/walk"

mark nosession 0
says "a marker the guard could not name by session still counts" "guard: live" 0 s1
/bin/rm -f "$LIVE/nosession"
says "with only this session's name gone the guard is off again" "guard: off" 1 s1

/bin/rm -rf "$LIVE"
/bin/ln -s "$TMP/elsewhere" "$LIVE"
says "a symbolic link in place of the marker folder proves nothing" "guard: off" 1 s1
/bin/rm -f "$LIVE"

OUT=$(HOME= CLAUDE_CODE_SESSION_ID=s1 "$PROBE" 2>/dev/null); RC=$?
if [ "$OUT" = "guard: off" ] && [ "$RC" = 2 ]; then ok
else bad "with no HOME the probe says off, so the helper stops" "got [$OUT] exit $RC"; fi

# Old markers are swept up, and the fresh one is kept.
mark s1 0
mark old 200000
/usr/bin/touch -t 202001010000 "$LIVE/old"
probe s1
if [ ! -e "$LIVE/old" ] && [ -f "$LIVE/s1" ]; then ok
else bad "the probe removes markers older than a day and keeps this one" "$(/bin/ls "$LIVE" | /usr/bin/tr '\n' ' ')"; fi

OUT=$(HOME="$H" "$PROBE" -h 2>/dev/null); RC=$?
case "$RC:$OUT" in
  0:*"guard-probe: prove the /security guard"*) ok ;;
  *) bad "-h prints the help" "exit $RC: $OUT" ;;
esac
OUT=$(HOME="$H" "$PROBE" live 2>/dev/null); RC=$?
if [ "$RC" = 2 ] && [ -z "$OUT" ]; then ok
else bad "an argument is a usage error, not a verdict" "exit $RC: [$OUT]"; fi

echo "guard-probe tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
