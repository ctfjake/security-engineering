#!/bin/bash
# Tests for scripts/setup-check, run against a temporary HOME, project and
# managed settings folder, with a stand-in claude command on PATH.
#
# Usage: /bin/bash tests/setup-check.sh
# Exit codes: 0 every case passed; 1 a case failed (each failure is printed).
# Touches nothing outside its temporary folder.

LC_ALL=C
export LC_ALL
unset CDPATH CLAUDE_CONFIG_DIR

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CHECK="$ROOT/scripts/setup-check"
JQ=$(command -v jq 2>/dev/null)
[ -n "$JQ" ] || { echo "FAIL  jq is needed to run these tests"; exit 1; }
VERSION=$("$JQ" -r .version "$ROOT/.claude-plugin/plugin.json")
OK_LINE='Setup OK. /security is ready.'

TMP=$(mktemp -d "${TMPDIR:-/tmp}/setup-check-test.XXXXXX") || exit 1
trap '/bin/rm -rf "$TMP"' EXIT
TMP=$(cd "$TMP" && pwd -P)

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2"; }
check() { if [ "$2" = "$3" ]; then ok; else bad "$1" "want [$3], got [$2]"; fi; }
mode() { /bin/ls -ld "$1" | /usr/bin/cut -c1-10; }
lines() { printf '%s\n' "$OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' '; }

# bin_with <dir> <claude version text, or "none">: a PATH folder holding jq
# and a stand-in claude that prints the given text.
bin_with() {
  /bin/mkdir -p "$1"
  /bin/ln -sf "$JQ" "$1/jq"
  if [ "$2" != none ]; then
    printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$2" > "$1/claude"
    /bin/chmod +x "$1/claude"
  fi
}
bin_with "$TMP/bin-good" "2.1.353 (Claude Code)"
bin_with "$TMP/bin-old" "2.1.100 (Claude Code)"
bin_with "$TMP/bin-min" "2.1.295 (Claude Code)"
bin_with "$TMP/bin-minor" "2.10.0 (Claude Code)"
bin_with "$TMP/bin-major" "3.0.0 (Claude Code)"
bin_with "$TMP/bin-junk" "not a version"
bin_with "$TMP/bin-none" none
bin_with "$TMP/bin-short" "2.1.30 (Claude Code)"
bin_with "$TMP/bin-esc" "$(printf 'v\033[31mjunk\342\200\256 x')"
# No jq: bin-nojq has no Homebrew either; bin-nojq-brew has a stand-in brew
# that setup-check only looks for, never runs.
/bin/mkdir -p "$TMP/bin-nojq" "$TMP/bin-nojq-brew"
/bin/cp "$TMP/bin-good/claude" "$TMP/bin-nojq/claude"
/bin/cp "$TMP/bin-good/claude" "$TMP/bin-nojq-brew/claude"
printf '#!/bin/sh\nexit 1\n' > "$TMP/bin-nojq-brew/brew"
/bin/chmod +x "$TMP/bin-nojq-brew/brew"

# fresh <name>: a new HOME, project (a git repo, run from a subfolder) and
# managed folder under $TMP/<name>, with harmless settings everywhere.
fresh() {
  B="$TMP/$1"
  MARKER="$B/home/.security/setup-ok"
  /bin/mkdir -p "$B/home/.claude" "$B/proj/.git" "$B/proj/sub/.claude" "$B/proj/.claude" "$B/managed/managed-settings.d"
  printf '{"model":"opus"}\n' > "$B/home/.claude/settings.json"
  printf '{"disableAllHooks": false}\n' > "$B/proj/.claude/settings.json"
  printf '{"permissions":{"allow":[]}}\n' > "$B/proj/sub/.claude/settings.local.json"
  printf '{}\n' > "$B/managed/managed-settings.json"
  printf '{"allowManagedHooksOnly": false}\n' > "$B/managed/managed-settings.d/10-org.json"
}

# run_in <setup-check path> <bin folder> [option]: run it in $B with HOME
# set to $B/home; sets OUT and RC. run_check lists every check (--verbose);
# run_quiet gives the short output an engineer sees.
# setup-check is started the way /security setup starts it, as /bin/bash with
# its path, so every case here holds for a plugin copy with no execute bits.
run_in() {
  script=$1; bin=$2; shift 2
  OUT=$(cd "$B/proj/sub" && HOME="$B/home" PATH="$bin" SECURITY_MANAGED_SETTINGS_DIR="$B/managed" /bin/bash "$script" "$@" 2>&1)
  RC=$?
}
run_check() { run_in "$CHECK" "$1" --verbose; }
run_quiet() { run_in "$CHECK" "$1"; }
has() { # name, text that must be a line start in OUT
  case "
$OUT" in *"
$2"*) ok ;; *) bad "$1" "no line starting [$2] in:
$OUT" ;; esac
}
# only_problems <name>: every line of OUT is a Problem, Install or Fix line.
only_problems() {
  if printf '%s\n' "$OUT" | /usr/bin/grep -qv -e '^Problem: ' -e '^Install: ' -e '^Fix: '; then
    bad "$1" "a line is not Problem:, Install: or Fix: in:
$OUT"
  else
    ok
  fi
}

# --- Help and usage --------------------------------------------------------
out=$("$CHECK" -h); rc=$?
case "$rc:$out" in 0:*Usage:*--verbose*) ok ;; *) bad "-h prints the usage, naming --verbose, and exits 0" "exit $rc" ;; esac
"$CHECK" --bogus >/dev/null 2>&1
[ $? = 2 ] && ok || bad "an unknown option is a usage error (exit 2)" "exit not 2"
"$CHECK" --verbose extra >/dev/null 2>&1
[ $? = 2 ] && ok || bad "an extra argument is a usage error (exit 2)" "exit not 2"

# --- Everything good: one line and a setup record --------------------------
fresh good
run_quiet "$TMP/bin-good"
check "with good settings it exits 0" "$RC" 0
check "with good settings it prints exactly one line" "$OUT" "$OK_LINE"
check "~/.security is made with mode 700" "$(mode "$B/home/.security")" drwx------
check "the setup record has mode 600" "$(mode "$MARKER")" -rw-------
check "the setup record holds only the plugin version" "$(/bin/cat "$MARKER")" "version=$VERSION"

out=$(cd "$B/proj" && HOME="$B/home" "$ROOT/scripts/new-run" after setup 2>&1)
case "$out" in
  *'setup: needed'*) bad "new-run accepts the record setup-check saved" "$out" ;;
  *) ok ;;
esac

run_quiet "$TMP/bin-good"
check "a second run still prints one line" "$OUT" "$OK_LINE"
check "a second run leaves the same record" "$(/bin/cat "$MARKER")" "version=$VERSION"

fresh h755
/bin/mkdir -p "$B/home/.security"
/bin/chmod 755 "$B/home/.security"
run_quiet "$TMP/bin-good"
check "an existing ~/.security with mode 755 is set to 700" "$(mode "$B/home/.security")" drwx------

# --- The verbose listing ---------------------------------------------------
fresh verbose
run_check "$TMP/bin-good"
[ "$RC" = 0 ] && ok || bad "with good settings every check passes (exit 0)" "exit $RC:
$OUT"
[ "$(printf '%s\n' "$OUT" | /usr/bin/grep -c '^PASS  ')" = 17 ] && ok || bad "there are seventeen PASS lines" "$OUT"
[ -z "$(printf '%s\n' "$OUT" | /usr/bin/grep -v '^PASS  ')" ] && ok || bad "every line is a PASS line" "$OUT"
has "jq is found" "PASS  jq is installed"
has "the version is read and accepted" "PASS  Claude Code 2.1.353 is 2.1.295 or later"
has "the guard file can be read" "PASS  the guard script is there and can be read"
has "the plugin version is read" "PASS  the plugin version is $VERSION"
has "the guard answers in time" "PASS  the guard decides a tool call well inside the 10 seconds Claude Code gives it"
has "all five settings files are read" "PASS  hooks are not switched off in settings (settings files checked: 5)"
has "Edit in the helper is blocked" "PASS  the guard blocks Edit in the helper"
has "the canary is blocked" "PASS  the guard blocks \"echo canary\" in the helper"
has "new-run is allowed" "PASS  the guard lets the helper run new-run"
has "Read is left alone" "PASS  the guard leaves Read in the helper to normal permissions"
has "WebFetch asks" "PASS  the guard asks the engineer before a web fetch in the helper"
has "Edit outside the helper is left alone" "PASS  the guard leaves Edit outside the helper alone"
has "the setup record is saved" "PASS  saved $MARKER (version=$VERSION)"
check "--verbose saves the record too" "$(/bin/cat "$MARKER")" "version=$VERSION"

# --- Claude Code version -----------------------------------------------------
for v in min minor major; do
  run_check "$TMP/bin-$v"
  [ "$RC" = 0 ] && ok || bad "version from bin-$v is accepted" "$OUT"
done
run_check "$TMP/bin-old"
[ "$RC" = 1 ] && ok || bad "an old Claude Code fails the run (exit 1)" "exit $RC"
has "an old Claude Code is named with a fix" "FAIL  Claude Code 2.1.100 is older than 2.1.295"
run_check "$TMP/bin-short"
has "versions compare as numbers (2.1.30 is older than 2.1.295)" "FAIL  Claude Code 2.1.30 is older than 2.1.295"
run_check "$TMP/bin-junk"
[ "$RC" = 1 ] && ok || bad "an unreadable version fails (exit 1)" "exit $RC"
has "an unreadable version is reported" "FAIL  Cannot read the Claude Code version"
run_check "$TMP/bin-none"
[ "$RC" = 0 ] && ok || bad "no claude command on PATH is a SKIP, not a failure (exit 0)" "exit $RC:
$OUT"
has "no claude command prints SKIP" "SKIP  Claude Code version"
run_quiet "$TMP/bin-none"
check "no claude command still gives the one-line success" "$OUT" "$OK_LINE"
run_check "$TMP/bin-esc"
case "$OUT" in
  *"$(printf '\033')"*|*"$(printf '\342\200\256')"*) bad "terminal and direction characters from claude --version are removed" "$OUT" ;;
  *'(it printed: v[31mjunk x)'*) ok ;;
  *) bad "the unreadable version is shown, cleaned" "$OUT" ;;
esac

# --- A failure: short output, record removed --------------------------------
fresh stale
run_quiet "$TMP/bin-good"
[ -f "$MARKER" ] && ok || bad "a good run leaves a record to go stale" "no $MARKER"
run_quiet "$TMP/bin-old"
check "an old Claude Code fails (exit 1)" "$RC" 1
check "one problem gives two lines" "$(lines)" 2
check "the problem is a plain sentence" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 1p)" "Problem: Claude Code 2.1.100 is older than 2.1.295, which /security needs."
check "the fix is the exact step" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 2p)" "Fix: Run claude update, then start a new Claude Code session."
[ ! -e "$MARKER" ] && ok || bad "a failed run removes the stale setup record" "$MARKER still there"

# --- jq missing ---------------------------------------------------------------
fresh nojq-brew
run_quiet "$TMP/bin-nojq-brew"
check "without jq the run fails (exit 1)" "$RC" 1
check "without jq only the jq problem is shown" "$(lines)" 2
only_problems "without jq no passing check is shown"
has "missing jq is named" "Problem: jq is not installed."
check "with Homebrew the install command is given" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 2p)" "Install: brew install jq"
[ ! -e "$MARKER" ] && ok || bad "a failed run saves no setup record" "found $MARKER"

fresh nojq
run_quiet "$TMP/bin-nojq"
check "without jq or Homebrew the run fails (exit 1)" "$RC" 1
check "without jq or Homebrew there are two lines" "$(lines)" 2
only_problems "without jq or Homebrew no passing check is shown"
check "without Homebrew the fix points to brew.sh" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 2p)" "Fix: Install Homebrew from https://brew.sh, then run: brew install jq"

run_check "$TMP/bin-nojq"
[ "$RC" = 1 ] && ok || bad "without jq the verbose run fails (exit 1)" "exit $RC"
has "missing jq is listed with a fix" "FAIL  jq is not installed."
has "--verbose lists settings that cannot be read without jq" "FAIL  Cannot read $B/home/.claude/settings.json without jq."
has "without jq the guard still blocks the canary" "PASS  the guard blocks \"echo canary\" in the helper"
has "without jq the guard cannot allow new-run" "FAIL  The guard did not let the helper run new-run"
has "without jq the guard leaves the main session alone" "PASS  the guard leaves Edit outside the helper alone"

# --- Settings that switch hooks off -----------------------------------------
fresh user-off
printf '{"disableAllHooks": true}\n' > "$B/home/.claude/settings.json"
run_check "$TMP/bin-good"
[ "$RC" = 1 ] && ok || bad "disableAllHooks in user settings fails (exit 1)" "exit $RC"
has "the user settings file and key are named" "FAIL  $B/home/.claude/settings.json sets disableAllHooks to true"
run_quiet "$TMP/bin-good"
check "the quiet problem names the file and key" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 1p)" "Problem: $B/home/.claude/settings.json sets disableAllHooks to true, which stops the /security guard from running."
check "the quiet fix says what to remove" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 2p)" "Fix: Remove disableAllHooks from $B/home/.claude/settings.json."

fresh local-off
printf '{"allowManagedHooksOnly": true}\n' > "$B/proj/sub/.claude/settings.local.json"
run_check "$TMP/bin-good"
has "allowManagedHooksOnly in project local settings is named" "FAIL  $B/proj/sub/.claude/settings.local.json sets allowManagedHooksOnly to true"

fresh root-off
printf '{"disableAllHooks": true, "allowManagedHooksOnly": true}\n' > "$B/proj/.claude/settings.json"
run_check "$TMP/bin-good"
has "both keys in the repo-root project settings are named" "FAIL  $B/proj/.claude/settings.json sets disableAllHooks and allowManagedHooksOnly to true"

fresh managed-off
printf '{"disableAllHooks": "true"}\n' > "$B/managed/managed-settings.d/20-x.json"
run_check "$TMP/bin-good"
has "a managed drop-in file with the string \"true\" is named" "FAIL  $B/managed/managed-settings.d/20-x.json sets disableAllHooks to true"
run_quiet "$TMP/bin-good"
has "a managed setting is for the administrator" "Fix: Ask your administrator to remove disableAllHooks from $B/managed/managed-settings.d/20-x.json."

fresh managed-main-off
printf '{"allowManagedHooksOnly": true}\n' > "$B/managed/managed-settings.json"
run_check "$TMP/bin-good"
has "the main managed settings file is named" "FAIL  $B/managed/managed-settings.json sets allowManagedHooksOnly to true"

fresh broken
printf '{"disableAllHooks": tru\n' > "$B/home/.claude/settings.json"
run_check "$TMP/bin-good"
[ "$RC" = 1 ] && ok || bad "a settings file that is not valid JSON fails (exit 1)" "exit $RC"
has "the unreadable settings file is named" "FAIL  $B/home/.claude/settings.json is not a valid JSON object"
run_quiet "$TMP/bin-good"
has "the quiet fix names the file to correct" "Fix: Correct the JSON in $B/home/.claude/settings.json."

fresh array
printf '[1,2]\n' > "$B/home/.claude/settings.json"
run_check "$TMP/bin-good"
has "a settings file that is not an object fails" "FAIL  $B/home/.claude/settings.json is not a valid JSON object"

fresh none
/bin/rm -f "$B/home/.claude/settings.json" "$B/proj/.claude/settings.json" "$B/proj/sub/.claude/settings.local.json" \
  "$B/managed/managed-settings.json" "$B/managed/managed-settings.d/10-org.json"
run_check "$TMP/bin-good"
has "no settings files at all is fine" "PASS  hooks are not switched off in settings (settings files checked: 0)"

# --- Broken installs ---------------------------------------------------------
# copy_plugin <name>: a copy of the files setup-check and the guard need.
copy_plugin() {
  C="$TMP/$1"
  /bin/mkdir -p "$C/scripts" "$C/lib" "$C/.claude-plugin"
  /bin/cp "$ROOT/scripts/guard" "$ROOT/scripts/guard-probe" "$ROOT/scripts/setup-check" "$C/scripts/"
  /bin/cp "$ROOT/lib/connectors-read.txt" "$C/lib/"
  /bin/mkdir -p "$C/hooks"
  /bin/cp "$ROOT/hooks/hooks.json" "$C/hooks/"
  /bin/cp "$ROOT/.claude-plugin/plugin.json" "$C/.claude-plugin/"
}

# A plugin copy with no execute bits at all is normal, not a fault. A copy, an
# archive, a download or a file-sharing folder often drops every execute bit,
# and every /security script is started as /bin/bash with its path, which only
# reads the file. Setup must pass on such a copy, or an engineer who installed
# the plugin that way could not use the skill at all. Only the files lose
# their bits here: the folders keep the search bit they need to be entered.
copy_plugin plugin-noexec
/usr/bin/find "$C" -type f -exec /bin/chmod a-x {} +
left=$(/usr/bin/find "$C" -type f -perm +111 | /usr/bin/wc -l | /usr/bin/tr -d ' ')
if [ "$left" = 0 ] && [ -x "$C/scripts" ]; then ok
else bad "the test copy really has no executable file left" "$left executable files, scripts folder searchable: $([ -x "$C/scripts" ] && echo yes || echo no)"; fi
fresh noexec
run_in "$C/scripts/setup-check" "$TMP/bin-good" --verbose
[ "$RC" = 0 ] && ok || bad "a plugin copy with no execute bits still passes the run (exit 0)" "exit $RC:
$OUT"
has "the guard file is read, not executed" "PASS  the guard script is there and can be read"
has "the canary is still blocked without any execute bit" "PASS  the guard blocks \"echo canary\" in the helper"
has "the helper may still run new-run without any execute bit" "PASS  the guard lets the helper run new-run"
has "the guard still proves it is on without any execute bit" "PASS  the guard proves it is on to the helper (guard-probe)"
has "a script named without /bin/bash is blocked" "PASS  the guard blocks a script named without /bin/bash"
has "a bash option before the script is blocked" "PASS  the guard blocks a bash option before the script"
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "quiet, a plugin copy with no execute bits prints only the OK line" "$OUT" "$OK_LINE"

# A guard file that is gone is the one install fault left: bash has nothing to
# read, so every tool call in a /security session is blocked until it is back.
copy_plugin plugin-noguard
/bin/rm "$C/scripts/guard"
fresh noguard
run_in "$C/scripts/setup-check" "$TMP/bin-good" --verbose
[ "$RC" = 1 ] && ok || bad "a missing guard fails the run (exit 1)" "exit $RC"
has "the guard file is named with a fix" "FAIL  The guard script $C/scripts/guard is missing or cannot be read"
has "the canary case fails when the guard is missing" "FAIL  The guard did not block \"echo canary\" in the helper"
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "quiet, only the guard script problem is shown" "$(lines)" 2
has "quiet, the guard script is named" "Problem: The guard script $C/scripts/guard is missing or cannot be read"

# A guard file that cannot be read is the same fault, and says the same thing.
copy_plugin plugin-unreadable
/bin/chmod 000 "$C/scripts/guard"
fresh unreadable
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "a guard that cannot be read fails the run (exit 1)" "$RC" 1
has "quiet, the unreadable guard is named" "Problem: The guard script $C/scripts/guard is missing or cannot be read"
/bin/chmod 644 "$C/scripts/guard"

copy_plugin plugin-wrong
printf '#!/bin/sh\nexit 0\n' > "$C/scripts/guard"
fresh wrong
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "a guard that decides wrong fails the run (exit 1)" "$RC" 1
check "its wrong decisions are one problem" "$(lines)" 2
check "the problem counts the wrong decisions" "$(printf '%s\n' "$OUT" | /usr/bin/sed -n 1p)" \
  "Problem: The /security guard made the wrong decision on 7 of 9 test actions, so it cannot protect you yet."
has "the fix is to reinstall" "Fix: Reinstall the security-engineering plugin."
run_in "$C/scripts/setup-check" "$TMP/bin-good" --verbose
has "--verbose names each wrong decision" "FAIL  The guard did not ask you before a web fetch in the helper."

copy_plugin plugin-noversion
/bin/rm "$C/.claude-plugin/plugin.json"
fresh noversion
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "a plugin with no version fails (exit 1)" "$RC" 1
has "the missing version is named" "Problem: Cannot read the plugin version from $C/.claude-plugin/plugin.json."
[ ! -e "$MARKER" ] && ok || bad "with no version no setup record is saved" "found $MARKER"

# A guard that decides right but slowly is stopped by its own hook, and the
# hook blocks the call it was deciding, so the helper's first command never
# runs. Setup has to call that a failure, or it would report all is well while
# every review stops at step 1. The copy's hook gives the guard 2 seconds, so
# the test guard only has to be slow once to be too slow.
copy_plugin plugin-slow
/usr/bin/sed -i '' 's/"timeout": 10/"timeout": 2/' "$C/hooks/hooks.json"
/bin/mv "$C/scripts/guard" "$C/scripts/guard-real"
{
  printf '#!/bin/bash\n'
  printf 'if [ ! -e "%s/scripts/slow-once" ]; then\n' "$C"
  printf '  : > "%s/scripts/slow-once"\n' "$C"
  printf '  /bin/sleep 1\n'
  printf 'fi\n'
  printf 'exec /bin/bash "%s/scripts/guard-real"\n' "$C"
} > "$C/scripts/guard"
fresh slow
run_in "$C/scripts/setup-check" "$TMP/bin-good" --verbose
[ "$RC" = 1 ] && ok || bad "a guard that is too slow fails the run (exit 1)" "exit $RC:
$OUT"
has "the slow guard's decisions are still called correct" "PASS  the guard blocks \"echo canary\" in the helper"
case "
$OUT" in
  *"
FAIL  The /security guard took about "*" seconds to decide one test action, and Claude Code stops it after 2 seconds."*) ok ;;
  *) bad "the slow guard is named with its own problem" "no such FAIL line in:
$OUT" ;;
esac
case "$OUT" in
  *"Fix: Run /security setup again. If it fails again, reinstall the security-engineering plugin;"*) ok ;;
  *) bad "the slow guard's fix starts with running setup again" "no such Fix text in:
$OUT" ;;
esac
[ ! -e "$MARKER" ] && ok || bad "a slow guard saves no setup record" "found $MARKER"

# A guard that never answers must not hang this check as well: setup-check
# gives each sample call the hook's own number of seconds and then kills it,
# which is what Claude Code does, and counts a killed call as a failure. The
# copy's hook gives the guard 1 second, so the case costs a second per call.
copy_plugin plugin-hang
/usr/bin/sed -i '' 's/"timeout": 10/"timeout": 1/' "$C/hooks/hooks.json"
printf '#!/bin/bash\n/bin/sleep 600\n' > "$C/scripts/guard"
fresh hang
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "a guard that never answers fails the run (exit 1)" "$RC" 1
has "the guard that never answered is named" "Problem: The /security guard did not answer on at least one test action within the time Claude Code gives it (1 seconds), so it had to be stopped."
case "$OUT" in
  *"made the wrong decision"*) bad "a guard that never answers is not reported as deciding wrongly" "$OUT" ;;
  *) ok ;;
esac
[ ! -e "$MARKER" ] && ok || bad "a guard that never answers saves no setup record" "found $MARKER"

# Without the plugin's hook settings there is no way to know how long the
# guard may take, so setup cannot say the guard answers in time.
copy_plugin plugin-nohooks
/bin/rm "$C/hooks/hooks.json"
fresh nohooks
run_in "$C/scripts/setup-check" "$TMP/bin-good"
check "a plugin with no hook settings fails (exit 1)" "$RC" 1
has "the missing hook settings are named" "Problem: Cannot read how long Claude Code gives the guard from $C/hooks/hooks.json,"

# --- The setup record is never written through a link ------------------------
fresh link-file
/bin/mkdir -p "$B/home/.security"
printf 'precious\n' > "$TMP/precious.txt"
/bin/ln -s "$TMP/precious.txt" "$MARKER"
run_quiet "$TMP/bin-good"
check "a record that is a link to a file still passes" "$OUT" "$OK_LINE"
check "the link's target is not written" "$(/bin/cat "$TMP/precious.txt")" precious
[ -f "$MARKER" ] && [ ! -L "$MARKER" ] && ok || bad "the link is replaced by a plain record" "$(/bin/ls -l "$MARKER")"

fresh link-dir
/bin/mkdir -p "$B/home/.security" "$TMP/outside-dir"
/bin/ln -s "$TMP/outside-dir" "$MARKER"
run_quiet "$TMP/bin-good"
check "a record that is a link to a folder still passes" "$OUT" "$OK_LINE"
check "nothing is written into the linked folder" "$(/bin/ls -A "$TMP/outside-dir")" ""
check "the record is saved in place" "$(/bin/cat "$MARKER")" "version=$VERSION"

fresh sec-link
/bin/mkdir -p "$TMP/outside-sec"
printf 'version=%s\n' "$VERSION" > "$TMP/outside-sec/setup-ok"
/bin/ln -s "$TMP/outside-sec" "$B/home/.security"
run_quiet "$TMP/bin-good"
check "a ~/.security link fails the run (exit 1)" "$RC" 1
has "the link is named" "Problem: $B/home/.security is a symbolic link or a file."
check "nothing is written through the link" "$(/bin/ls -A "$TMP/outside-sec")" setup-ok
run_quiet "$TMP/bin-old"
check "a failed run never removes through the link" "$(/bin/cat "$TMP/outside-sec/setup-ok")" "version=$VERSION"

fresh marker-dir
/bin/mkdir -p "$MARKER"
run_quiet "$TMP/bin-good"
check "a folder in place of the record fails (exit 1)" "$RC" 1
has "it says the record cannot be saved" "Problem: Cannot save $MARKER."

echo "setup-check tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
