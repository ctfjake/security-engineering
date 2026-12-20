#!/bin/bash
# Tests for dev/check-chat-text.
#
# Usage: /bin/bash tests/check-chat-text.sh
#
# Runs the checker over the recorded chats in tests/fixtures/check-chat-text:
# clean.jsonl, where the router wrote only a fixed line and a helper's reply
# word for word; added-text.jsonl, which adds the three kinds of line the
# router must never write; fix-card.jsonl, a fix card and closing block whose
# every field is copied from the report; fix-card-added-text.jsonl, which adds
# a sentence to a copied field; fix-card-own-words.jsonl, whose Change: line
# describes the fix in the router's own words instead of copying the finding's
# Fix:; guard-false-alarm.jsonl, where the router blames the guard in a run
# whose helper read "guard: live"; echoed.jsonl, which shows a fixed
# line with echo; bare-echo.jsonl, whose echo prints nothing at all; and
# outside-bash.jsonl, whose only stray command came from another plugin in
# the engineer's session.
#
# Prints one FAIL block per failing case. Exits 0 when every case passes,
# 1 when any fails.

set -u
LC_ALL=C
export LC_ALL
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
FIX=$HERE/fixtures/check-chat-text
NCASE=0
NFAIL=0

run() { OUT=$(cd "$ROOT" && python3 -I dev/check-chat-text "$1" 2>&1); RC=$?; }
check() { # check <what it shows> <wanted exit code> <text the output must hold>...
  what=$1 want=$2
  shift 2
  NCASE=$((NCASE + 1))
  bad=
  [ "$RC" = "$want" ] || bad="exit code $RC, wanted $want"
  for t in "$@"; do
    case $OUT in *"$t"*) ;; *) bad="$bad${bad:+; }output lacks: $t" ;; esac
  done
  if [ -n "$bad" ]; then
    NFAIL=$((NFAIL + 1))
    printf 'FAIL: %s\n    %s\n    output:\n%s\n' "$what" "$bad" "$(printf '%s\n' "$OUT" | sed 's/^/      /')"
  fi
}

command -v python3 > /dev/null || { echo "FAIL: python3 is not installed, so dev/check-chat-text cannot run"; exit 1; }

run "$FIX/clean.jsonl"
check "a chat of fixed lines and a helper reply word for word passes" 0 "CLEAN (0 unaccounted lines)"

run "$FIX/added-text.jsonl"
check "a chat with added text fails, naming each line" 1 \
  "ADDED TEXT (3 unaccounted lines)" \
  'a line the router must never show: Setup needed.' \
  'not a fixed line, a helper reply or a card field: The role check stays as is.' \
  'a line the router must never show: Run: 1'

run "$FIX/fix-card.jsonl"
check "a fix card and closing block copied from the report pass" 0 "CLEAN (0 unaccounted lines)"

run "$FIX/fix-card-added-text.jsonl"
check "a closing block with a sentence added to its copied check fails" 1 \
  "ADDED TEXT (1 unaccounted lines)" \
  'a You check: line that is not the Done when: line of finding 1 in the report'

run "$FIX/fix-card-own-words.jsonl"
check "a Change: line in the router's own words fails, even when it names the right file" 1 \
  "ADDED TEXT (1 unaccounted lines)" \
  'a Change: line that is not the Fix: line of finding 1 in the report'

run "$FIX/guard-false-alarm.jsonl"
check "blaming the guard fails when a helper read guard: live in the same run" 1 \
  "ADDED TEXT (1 unaccounted lines)" \
  'a line blaming the guard, in a run where a helper read "guard: live"'

run "$FIX/bare-echo.jsonl"
check "a bare echo fails too: the router writes its lines, it never runs a shell to speak" 1 \
  "ADDED TEXT (1 unaccounted lines)" \
  'the router reached for a shell to say something, which the engineer never sees: echo'

run "$FIX/echoed.jsonl"
check "a fixed line printed with echo fails, because Bash output is not the chat" 1 \
  "ADDED TEXT (1 unaccounted lines)" \
  'the router reached for a shell to say something, which the engineer never sees: echo'

# A Bash call from another plugin in the engineer's session is listed and not
# counted: the router did not ask for it and cannot stop it.
run "$FIX/outside-bash.jsonl"
check "a Bash call another plugin asked for is listed, not counted" 0 \
  "CLEAN (0 unaccounted lines)" \
  'driven by the environment, not counted: rex session rename a-b'

printf 'check-chat-text tests: %d of %d passed\n' "$((NCASE - NFAIL))" "$NCASE"
[ "$NFAIL" = 0 ]
