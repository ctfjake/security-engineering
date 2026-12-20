#!/bin/bash
# Tests for scripts/new-run: topic cleaning, folders and their modes, meta,
# cleanup of old staging folders (never following symbolic links), refusals,
# which setup records it trusts, that a missing record makes it run
# setup-check rather than ask the chat for a setup round, that a run whose
# setup cannot be put right prints "setup: needed" alone and leaves no run
# folder behind, and that the guard accepts a Write into the folder new-run
# made.
#
# A setup that cannot be put right is forced with SECURITY_MANAGED_SETTINGS_DIR,
# which setup-check reads: a managed settings file that switches every hook off
# fails its hooks check, and no machine can be made to pass it from here.
#
# Usage: /bin/bash tests/new-run.sh
# Exit codes: 0 every case passed; 1 a case failed (each failure is printed).
# Uses a temporary HOME; touches nothing else.

LC_ALL=C
export LC_ALL
unset CDPATH

ROOT=$(cd "$(dirname "$0")/.." && pwd)
NEW_RUN="$ROOT/scripts/new-run"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/new-run-test.XXXXXX") || exit 1
trap '/bin/chmod -R u+w "$TMP" 2>/dev/null; /bin/rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2"; }
check() { if [ "$2" = "$3" ]; then ok; else bad "$1" "want [$3], got [$2]"; fi; }
mode() { /bin/ls -ld "$1" | /usr/bin/cut -c1-10; }

# run_new <home> <folder to run in> <args...>: sets OUT, RC, RUN_ID, RUN_DIR.
# The setup-check that new-run now runs reads the machine's own settings, so
# every case here points it at temporary folders instead: an empty managed
# settings folder and a Claude Code config folder that does not exist. A
# healthy case must not turn on what this Mac happens to have in them.
run_new() {
  h=$1; d=$2; shift 2
  OUT=$(cd "$d" && HOME="$h" CLAUDE_CONFIG_DIR="$TMP/noconfig" \
    SECURITY_MANAGED_SETTINGS_DIR="$TMP/nosettings" "$NEW_RUN" "$@" 2>&1)
  RC=$?
  set_run_fields
}
# run_new_badsetup <home> <folder> <args...>: the same, with a setup that no
# run can put right, so setup-check fails however often it is run.
run_new_badsetup() {
  h=$1; d=$2; shift 2
  OUT=$(cd "$d" && HOME="$h" CLAUDE_CONFIG_DIR="$TMP/noconfig" \
    SECURITY_MANAGED_SETTINGS_DIR="$TMP/badsetup" "$NEW_RUN" "$@" 2>&1)
  RC=$?
  set_run_fields
}
set_run_fields() {
  RUN_ID=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 's/^run: //p')
  RUN_DIR=$(printf '%s\n' "$OUT" | /usr/bin/sed -n 's/^staging: //p')
}

/bin/mkdir -p "$TMP/home" "$TMP/repo/.git" "$TMP/repo/src/deep" "$TMP/plain" "$TMP/wt/sub"
printf 'gitdir: /elsewhere\n' > "$TMP/wt/.git"
/bin/mkdir -p "$TMP/badsetup" "$TMP/nosettings"
printf '{ "disableAllHooks": true }\n' > "$TMP/badsetup/managed-settings.json"

# --- Help and usage --------------------------------------------------------
out=$("$NEW_RUN" -h); rc=$?
case "$rc:$out" in 0:*Usage:*) ok ;; *) bad "-h prints the usage and exits 0" "exit $rc" ;; esac
run_new "$TMP/home" "$TMP/plain"
check "no topic is a usage error (exit 2)" "$RC" 2
[ ! -e "$TMP/home/.security" ] && ok || bad "a usage error creates nothing" "found $TMP/home/.security"

# --- A normal run ----------------------------------------------------------
run_new "$TMP/home" "$TMP/repo/src/deep" Export change review
check "a normal run exits 0" "$RC" 0
check "with no setup record, the run still starts: two lines, no setup round" "$(printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')" 2
case "$OUT" in *'setup: needed'*) bad "a healthy machine never asks the chat for setup" "[$OUT]" ;; *) ok ;; esac
[ -f "$TMP/home/.security/setup-ok" ] && ok || bad "the setup-check new-run ran wrote the setup record" "no record at $TMP/home/.security/setup-ok"
case "$RUN_ID" in
  [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]-Export-change-review-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ok ;;
  *) bad "the run ID is YYYYMMDD-HHMMSS-<topic>-<4 hex>" "[$RUN_ID]" ;;
esac
check "the staging path is HOME/.security/staging/<run-id>" "$RUN_DIR" "$TMP/home/.security/staging/$RUN_ID"
check "~/.security has mode 700" "$(mode "$TMP/home/.security")" drwx------
check "the staging folder has mode 700" "$(mode "$TMP/home/.security/staging")" drwx------
check "the run folder has mode 700" "$(mode "$RUN_DIR")" drwx------
check "meta is read-only for the owner" "$(mode "$RUN_DIR/meta")" -r--------
check "meta has exactly three lines" "$(/usr/bin/wc -l < "$RUN_DIR/meta" | /usr/bin/tr -d ' ')" 3
check "meta repo_root is the folder holding .git" "$(/usr/bin/sed -n 1p "$RUN_DIR/meta")" "repo_root=$TMP/repo"
check "meta repo_name is its last part" "$(/usr/bin/sed -n 2p "$RUN_DIR/meta")" "repo_name=repo"
case "$(/usr/bin/sed -n 3p "$RUN_DIR/meta")" in
  created=[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9][+-][0-9][0-9][0-9][0-9]) ok ;;
  *) bad "meta created is a local ISO time" "[$(/usr/bin/sed -n 3p "$RUN_DIR/meta")]" ;;
esac
check "the run ID and the meta date agree" "$(/usr/bin/sed -n 's/^created=\([0-9]*\)-\([0-9]*\)-\([0-9]*\)T.*/\1\2\3/p' "$RUN_DIR/meta")" "${RUN_ID%%-*}"

run_new "$TMP/home" "$TMP/wt/sub" worktree
check "a .git file (worktree) also marks the repo root" "$(/usr/bin/sed -n 1p "$RUN_DIR/meta")" "repo_root=$TMP/wt"
run_new "$TMP/home" "$TMP/plain" plain
if [ -e "$TMP/.git" ] || (cd "$TMP" && git rev-parse --git-dir >/dev/null 2>&1); then
  printf 'SKIP  outside a repo, repo_root and repo_name are empty (the temp folder is inside a git repo)\n'
else
  check "outside a repo, repo_root is empty" "$(/usr/bin/sed -n 1p "$RUN_DIR/meta")" "repo_root="
  check "outside a repo, repo_name is empty" "$(/usr/bin/sed -n 2p "$RUN_DIR/meta")" "repo_name="
  check "outside a repo, meta still has three lines" "$(/usr/bin/wc -l < "$RUN_DIR/meta" | /usr/bin/tr -d ' ')" 3
fi
run_new "$TMP/home" "$TMP/plain" one
first=$RUN_ID
run_new "$TMP/home" "$TMP/plain" one
[ "$first" != "$RUN_ID" ] && [ -d "$TMP/home/.security/staging/$first" ] && ok || bad "two runs in the same second get different folders" "[$first] [$RUN_ID]"

# --- Topic cleaning --------------------------------------------------------
topic_of() { run_new "$TMP/home" "$TMP/plain" "$@"; t=${RUN_ID#*-*-}; printf '%s' "${t%-*}"; }
check "words are joined with -" "$(topic_of fix login bug)" fix-login-bug
check "punctuation becomes -" "$(topic_of 'Export change review!')" Export-change-review
check "a .. never survives" "$(topic_of 'a..b')" a.b
check "runs of . and - squeeze to one" "$(topic_of 'a...b---c')" a.b-c
check "slashes and dots cannot climb out" "$(topic_of '../../etc/passwd')" etc-passwd
check "shell text is reduced to plain characters" "$(topic_of '$(rm -rf ~); `id`')" rm-rf-id
check "a leading dot is trimmed" "$(topic_of '.hidden')" hidden
check "non-ASCII letters are dropped" "$(topic_of "$(printf 'caf\303\251 \342\230\225')")" caf
check "terminal escapes are dropped" "$(topic_of "$(printf '\033[31mred\033[0m')")" 31mred-0m
check "a newline becomes -" "$(topic_of "$(printf 'a\nb')")" a-b
check "a topic with nothing left becomes run" "$(topic_of '!!!')" run
check "a long topic is cut to 40 characters" "$(topic_of aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
check "a cut that ends in - is trimmed" "$(topic_of aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bbb)" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
check "the repo name is reduced the same way" "$(/bin/mkdir -p "$TMP/My Repo!/.git" && run_new "$TMP/home" "$TMP/My Repo!" x && /usr/bin/sed -n 2p "$RUN_DIR/meta")" "repo_name=My-Repo"

# The guard accepts a Write into a folder new-run made, even for a topic
# with dots, because the run ID never contains "..".
run_new "$TMP/home" "$TMP/plain" 'a..b'
guard_out=$(/usr/bin/jq -cn --arg p "$RUN_DIR/draft.md" \
  '{agent_type:"security-engineering:reviewer",tool_name:"Write",tool_input:{file_path:$p,content:"x"}}' |
  HOME="$TMP/home" CLAUDE_PLUGIN_ROOT="$ROOT" "$ROOT/scripts/guard" 2>&1)
case "$guard_out" in *'"permissionDecision":"allow"'*) ok ;; *) bad "the guard allows a Write into the new run folder" "[$guard_out]" ;; esac
guard_out=$(/usr/bin/jq -cn --arg p "$RUN_DIR/meta" \
  '{agent_type:"security-engineering:reviewer",tool_name:"Write",tool_input:{file_path:$p,content:"x"}}' |
  HOME="$TMP/home" CLAUDE_PLUGIN_ROOT="$ROOT" "$ROOT/scripts/guard" 2>&1)
case "$guard_out" in "Blocked by the /security guard: "*) ok ;; *) bad "the guard blocks a Write to the new run's meta" "[$guard_out]" ;; esac

# --- The setup record ----------------------------------------------------
# Which records new-run trusts. A record it trusts means setup-check is never
# run, which is what makes the common run cheap; a record it does not trust
# means setup-check runs. Both are read from behaviour, with a setup that
# cannot be put right: a trusted record then still starts the run, and an
# untrusted one cannot, because the setup-check it triggers must fail.
#
# with_record <how>: set up $TMP/hrec/.security/setup-ok, run new-run with
# that broken setup, and set TRUSTED to yes or no. <how> is a shell command
# run with M set to the record's path.
V=$(/usr/bin/jq -r .version "$ROOT/.claude-plugin/plugin.json")
with_record() {
  /bin/rm -rf "$TMP/hrec"
  /bin/mkdir -p "$TMP/hrec/.security"
  M="$TMP/hrec/.security/setup-ok"
  eval "$1"
  run_new_badsetup "$TMP/hrec" "$TMP/plain" rec
  case "$OUT" in *'setup: needed'*) TRUSTED=no ;; *) TRUSTED=yes ;; esac
}
with_record 'printf "version=%s\n" "$V" > "$M"'
check "a record with this version is trusted, so setup-check never runs" "$TRUSTED" yes
check "a trusted record: exactly two lines" "$(printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')" 2
[ "$RC" = 0 ] && [ -f "$RUN_DIR/meta" ] && ok || bad "the run still starts" "exit $RC, [$RUN_DIR]"
check "new-run leaves the record as it was" "$(/bin/cat "$M")" "version=$V"
with_record 'printf "version=%s" "$V" > "$M"'
check "a record with no final newline is trusted" "$TRUSTED" yes
with_record 'printf "version=0.0.0-older\n" > "$M"'
check "a record from another version is not trusted" "$TRUSTED" no
with_record ':'
check "no record at all is not trusted" "$TRUSTED" no
with_record ': > "$M"'
check "an empty record is not trusted" "$TRUSTED" no
with_record 'printf "version=%s\nextra=1\n" "$V" > "$M"'
check "a record with an extra line is malformed, so not trusted" "$TRUSTED" no
with_record 'printf "other=1\nversion=%s\n" "$V" > "$M"'
check "a record with another key first is malformed, so not trusted" "$TRUSTED" no
with_record 'printf " version=%s\n" "$V" > "$M"'
check "a record with a leading space is malformed, so not trusted" "$TRUSTED" no
with_record 'printf "version=%s\n" "$V" > "$TMP/elsewhere-record"; /bin/ln -s "$TMP/elsewhere-record" "$M"'
check "a record that is a symbolic link is not trusted" "$TRUSTED" no
# Nothing is written through the link: the file it points at is untouched.
# The link itself is the setup-check's to remove, since a planted link is how
# a record would be faked.
check "nothing is written through a linked record" "$(/bin/cat "$TMP/elsewhere-record")" "version=$V"
with_record '/bin/mkdir "$M"'
check "a folder in place of the record is not trusted" "$TRUSTED" no
with_record '/usr/bin/mkfifo "$M"'
check "a pipe in place of the record is not trusted (and nothing hangs)" "$TRUSTED" no

# --- A setup that cannot be put right --------------------------------------
# The engineer's chat is told setup is needed, and nothing is left behind in
# staging: an empty run folder from an abandoned run would otherwise sit there
# until the next run's cleanup removed it, a day later.
/bin/mkdir -p "$TMP/hbad"
run_new_badsetup "$TMP/hbad" "$TMP/plain" export change
check "a setup that cannot be put right exits 0" "$RC" 0
check "it prints exactly one line" "$(printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')" 1
check "that line asks for setup" "$OUT" "setup: needed"
check "no run folder is left in staging" "$(/bin/ls -A "$TMP/hbad/.security/staging" 2>/dev/null | /usr/bin/wc -l | /usr/bin/tr -d ' ')" 0
[ ! -e "$TMP/hbad/.security/setup-ok" ] && ok || bad "a failed setup-check leaves no record" "found one"

# --- Existing folders ------------------------------------------------------
/bin/mkdir -p "$TMP/h755/.security"
/bin/chmod 755 "$TMP/h755/.security"
run_new "$TMP/h755" "$TMP/plain" x
check "an existing ~/.security with mode 755 is set to 700" "$(mode "$TMP/h755/.security")" drwx------

# --- Refusals ----------------------------------------------------------------
/bin/mkdir -p "$TMP/hsec" "$TMP/outside-sec"
/bin/ln -s "$TMP/outside-sec" "$TMP/hsec/.security"
run_new "$TMP/hsec" "$TMP/plain" x
check "a ~/.security symbolic link is refused (exit 2)" "$RC" 2
[ ! -e "$TMP/outside-sec/staging" ] && ok || bad "nothing is made through the ~/.security link" "found $TMP/outside-sec/staging"

/bin/mkdir -p "$TMP/hstage/.security" "$TMP/outside-stage"
/bin/ln -s "$TMP/outside-stage" "$TMP/hstage/.security/staging"
run_new "$TMP/hstage" "$TMP/plain" x
check "a staging symbolic link is refused (exit 2)" "$RC" 2
check "nothing is made through the staging link" "$(/bin/ls -A "$TMP/outside-stage")" ""

/bin/mkdir -p "$TMP/hfile"
printf 'x' > "$TMP/hfile/.security"
run_new "$TMP/hfile" "$TMP/plain" x
check "a ~/.security that is a file is refused (exit 2)" "$RC" 2

run_new "" "$TMP/plain" x
check "an empty HOME is refused (exit 2)" "$RC" 2
run_new "relative/home" "$TMP/plain" x
check "a relative HOME is refused (exit 2)" "$RC" 2
run_new "$TMP/no-such-home" "$TMP/plain" x
check "a missing HOME folder is refused (exit 2)" "$RC" 2

nl_dir="$TMP/bad"$'\n'"name"
/bin/mkdir -p "$nl_dir/.git"
before=$(/bin/ls "$TMP/home/.security/staging" | /usr/bin/wc -l)
run_new "$TMP/home" "$nl_dir" x
check "a repo folder path with a newline is refused (exit 2)" "$RC" 2
check "that refusal leaves no run folder behind" "$(/bin/ls "$TMP/home/.security/staging" | /usr/bin/wc -l)" "$before"

# --- Cleanup of old staging folders ----------------------------------------
H="$TMP/hclean"
ST="$H/.security/staging"
/bin/mkdir -p "$ST/old1/inner" "$ST/old2" "$ST/fresh1/oldnested" "$TMP/outside-old" "$TMP/outside-old2"
printf 'keep' > "$TMP/outside-old/keep.txt"
printf 'keep' > "$TMP/outside-old2/keep.txt"
printf 'precious' > "$TMP/precious.txt"
printf 'x' > "$ST/old1/inner/file"
/bin/ln -s "$TMP/precious.txt" "$ST/old2/link-to-file"
/bin/ln -s "$TMP/outside-old2" "$ST/old2/link-to-dir"
/bin/ln -s "$TMP/outside-old" "$ST/oldlink"
printf 'x' > "$ST/oldfile"
/usr/bin/touch -t 202001010000 "$ST/old1/inner" "$ST/old1" "$ST/old2" "$ST/fresh1/oldnested" "$ST/oldfile" "$TMP/outside-old"
/usr/bin/touch -h -t 202001010000 "$ST/oldlink" "$ST/old2/link-to-file" "$ST/old2/link-to-dir"
/bin/chmod 400 "$ST/old1/inner/file"
run_new "$H" "$TMP/plain" clean
check "the cleanup run exits 0" "$RC" 0
[ ! -e "$ST/old1" ] && ok || bad "a staging folder older than a day is removed" "old1 still there"
[ ! -e "$ST/old2" ] && ok || bad "an old folder holding symbolic links is removed" "old2 still there"
check "a link inside an old folder is not followed (file target kept)" "$(/bin/cat "$TMP/precious.txt")" precious
check "a link inside an old folder is not followed (folder target kept)" "$(/bin/cat "$TMP/outside-old2/keep.txt")" keep
[ -d "$ST/fresh1/oldnested" ] && ok || bad "a fresh folder is kept, with old folders inside it" "fresh1/oldnested gone"
[ -f "$ST/oldfile" ] && ok || bad "an old plain file in staging is left alone (folders only)" "oldfile gone"
check "an old link to a folder outside is not followed" "$(/bin/cat "$TMP/outside-old/keep.txt")" keep
[ -d "$RUN_DIR" ] && ok || bad "the new run folder exists after cleanup" "[$RUN_DIR]"

echo "new-run tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
