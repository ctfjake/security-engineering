#!/bin/bash
# Tests for scripts/guard. Feeds PreToolUse calls as JSON and checks each
# decision: pass (exit 0, no output), allow (exit 0, allow JSON), ask (exit 0,
# ask JSON) or block (exit 2, "Blocked by the /security guard: ..." on stderr).
#
# Usage: /bin/bash tests/guard.sh
# Exit codes: 0 every case passed; 1 a case failed (each failure is printed).
# Needs jq. Uses a temporary HOME; touches nothing else.

LC_ALL=C
export LC_ALL
unset CDPATH CLAUDE_CONFIG_DIR

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GUARD="$ROOT/scripts/guard"
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is needed to run these tests"; exit 1; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/guard-test.XXXXXX") || exit 1
trap '/bin/rm -rf "$TMP"' EXIT
REAL_PATH=$PATH
export HOME="$TMP/home"
export CLAUDE_PLUGIN_ROOT="$ROOT"
STAGE="$HOME/.security/staging"
/bin/mkdir -p "$STAGE/run1" "$STAGE/run1/sub" "$STAGE/run1/adir.md" "$TMP/elsewhere"
R=security-engineering:reviewer
S="$ROOT/scripts"
# The one command form the guard accepts for a helper script. The old form,
# the script path on its own, is blocked: it needs an execute bit the plugin
# may not have, so the accepted form is the one that works in every copy.
B="/bin/bash $ROOT/scripts"
ALLOW='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"security-engineering guard"}}'

passed=0
failed=0
ok() { passed=$((passed + 1)); }
bad() { failed=$((failed + 1)); printf 'FAIL  %s\n      %s\n' "$1" "$2"; }

# run_guard <json>: sets OUT, ERR, RC. The guard is started the way Claude
# Code starts it, as /bin/bash with the guard's path, so the tests hold for a
# guard file that has lost its execute bit.
run_guard() {
  OUT=$(printf '%s' "$1" | /bin/bash "$GUARD" 2>"$TMP/stderr")
  RC=$?
  ERR=$(/bin/cat "$TMP/stderr")
}

# expect <case name> <pass|allow|ask|block> <json>
expect() {
  run_guard "$3"
  got="exit $RC, stdout [$OUT], stderr [$ERR]"
  case "$2" in
    pass)
      if [ "$RC" = 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ]; then ok; else bad "$1" "want pass; got $got"; fi ;;
    allow)
      if [ "$RC" = 0 ] && [ "$OUT" = "$ALLOW" ]; then ok; else bad "$1" "want allow; got $got"; fi ;;
    ask)
      if [ "$RC" = 0 ] && printf '%s' "$OUT" | jq -e '.hookSpecificOutput.permissionDecision == "ask" and .hookSpecificOutput.hookEventName == "PreToolUse"' >/dev/null 2>&1
      then ok; else bad "$1" "want ask; got $got"; fi ;;
    block)
      case "$RC:$OUT:$ERR" in
        "2::Blocked by the /security guard: "*) ok ;;
        *) bad "$1" "want block; got $got" ;;
      esac ;;
  esac
}

# call <agent_type or - for none> <tool_name> <tool_input JSON>
# A test input that cannot be built is recorded, so its case cannot pass by
# feeding the guard empty input.
call() {
  if [ "$1" = - ]; then
    jq -cn --arg t "$2" --argjson i "$3" \
      '{session_id:"s1",transcript_path:"/t.jsonl",cwd:"/w",permission_mode:"default",hook_event_name:"PreToolUse",tool_name:$t,tool_input:$i,tool_use_id:"u1"}'
  else
    jq -cn --arg a "$1" --arg t "$2" --argjson i "$3" \
      '{session_id:"s1",transcript_path:"/t.jsonl",cwd:"/w",permission_mode:"default",agent_id:"a1",agent_type:$a,hook_event_name:"PreToolUse",tool_name:$t,tool_input:$i,tool_use_id:"u1"}'
  fi 2>/dev/null || printf 'tool_input [%s]\n' "$3" >> "$TMP/test-bugs"
}
bash_in() { jq -cn --arg c "$1" '{command:$c,description:"d"}'; }
write_in() { jq -cn --arg p "$1" '{file_path:$p,content:"draft"}'; }
rbash() { call "$R" Bash "$(bash_in "$1")"; }
rwrite() { call "$R" Write "$(write_in "$1")"; }

# --- Help ------------------------------------------------------------------
help=$(/bin/bash "$GUARD" -h); rc=$?
case "$rc:$help" in
  0:*Usage:*) ok ;;
  *) bad "-h prints the usage and exits 0" "exit $rc" ;;
esac

# --- The table, tool by tool, for the helper -------------------------------
for t in Read Grep Glob; do
  expect "the helper's $t passes silently to normal permissions" pass "$(call "$R" "$t" '{"file_path":"/etc/hosts","pattern":"x"}')"
done
rread() { call "$R" Read "$(jq -cn --arg p "$1" '{file_path:$p}')"; }
expect "the helper may Read a plugin file without a prompt" allow "$(rread "$ROOT/lib/modes/review.md")"
expect "the helper may Read its staging folder without a prompt" allow "$(rread "$STAGE/20261219-000000-x-abcd/meta")"
expect "a helper Read of a repo file goes to normal permissions" pass "$(rread "/w/api/invoices.py")"
expect "a helper Read that climbs out of the plugin with .. goes to normal permissions" pass "$(rread "$ROOT/../secret.txt")"
expect "a helper Read of a look-alike plugin folder goes to normal permissions" pass "$(rread "${ROOT}x/lib/a.md")"
expect "a helper Read of the staging folder name with a suffix goes to normal permissions" pass "$(rread "$HOME/.security/stagingx/a")"
expect "a helper Read with no path goes to normal permissions" pass "$(call "$R" Read '{}')"
mread() { call - Read "$(jq -cn --arg p "$1" '{file_path:$p}')"; }
expect "the engineer's chat may Read a saved report without a prompt" allow "$(mread "$HOME/.security/runs/lantern/2026-12-19-x/report.md")"
expect "a main-session Read climbing out of the runs folder goes to normal permissions" pass "$(mread "$HOME/.security/runs/../../.ssh/id_rsa")"
expect "a main-session Read of another folder named .security/runs goes to normal permissions" pass "$(mread "/tmp/x/.security/runs/a.md")"
expect "a main-session Edit of a saved report goes to normal permissions" pass "$(call - Edit "$(jq -cn --arg p "$HOME/.security/runs/a/report.md" '{file_path:$p,old_string:"a",new_string:"b"}')")"
expect "a main-session Bash naming the runs folder goes to normal permissions" pass "$(call - Bash "$(bash_in "rm -rf $HOME/.security/runs/a")")"
expect "a main-session Read of a plugin file is untouched" pass "$(call - Read "$(jq -cn --arg p "$ROOT/lib/modes/review.md" '{file_path:$p}')")"
expect "the helper's SubagentHandback passes, so its report reaches the chat" pass "$(call "$R" SubagentHandback '{"message":"report"}')"
expect "the helper's WebFetch asks the engineer" ask "$(call "$R" WebFetch '{"url":"https://example.com/a","prompt":"p"}')"
for t in Edit MultiEdit NotebookEdit WebSearch Agent Task Skill TodoWrite BashOutput KillShell \
         ExitPlanMode AskUserQuestion SlashCommand ListMcpResourcesTool ReadMcpResourceTool FooBar \
         mcp__github__get_issue mcp__plugin_x_server__read mcp__jira__create_issue \
         bash read write webfetch BASH Bash2 Read.x; do
  expect "the helper's $t is blocked" block "$(call "$R" "$t" '{"file_path":"/tmp/x","command":"ls","url":"https://e.com"}')"
done
expect "an empty tool name is blocked" block "$(call "$R" "" '{}')"
expect "a tool name with a newline is blocked" block "$(call "$R" "$(printf 'Read\nBash')" '{}')"
expect "a tool name with a space is blocked" block "$(call "$R" "Read Bash" '{}')"
expect "a tool name that is a number is blocked" block "{\"agent_type\":\"$R\",\"tool_name\":7,\"tool_input\":{}}"
expect "a missing tool name is blocked" block "{\"agent_type\":\"$R\",\"tool_input\":{}}"

# --- Bash: only the listed scripts, run as /bin/bash, plain arguments -------
for name in guard-probe new-run git-read gh-read change-scope closer-look finalize search list-files; do
  expect "the helper may run $name with no arguments" allow "$(rbash "$B/$name")"
  expect "the helper may run $name with plain arguments" allow "$(rbash "$B/$name --base origin/main a-b_c.d/e:f=g@h%i+j,k^l 20261219-1")"
  # The old form needed an execute bit, so it is no longer a way to run a script.
  expect "the old form, $name on its own without /bin/bash, is blocked" block "$(rbash "$S/$name")"
  expect "the old form with arguments, $name on its own, is blocked" block "$(rbash "$S/$name --base origin/main")"
done
expect "the helper may search with -i and --in" allow "$(rbash "$B/search -i verify_token --in src/api")"
expect "the helper may list a folder to a depth" allow "$(rbash "$B/list-files src/api --depth 2")"
for c in "$B/search foo;id" "$B/search foo | sh" "$B/search \$(id)" "$B/search \`id\`" "$B/search \"a b\"" \
         "$B/search 'a b'" "$B/search foo > /tmp/x" "$B/search a?b" "$B/search eval(" "$B/search x --in ~" \
         "$B/list-files *" "$B/list-files [a]" "$B/list-files src && id" "$B/list-files \$HOME" "$B/list-files {a,b}"; do
  expect "search and list-files with shell characters are blocked: [$c]" block "$(rbash "$c")"
done
expect "a range such as main..HEAD is a plain argument (scripts check their own arguments)" allow "$(rbash "$B/git-read diff main..HEAD")"
expect "two spaces between arguments are fine" allow "$(rbash "$B/new-run a  b ")"
expect "echo canary is blocked" block "$(rbash "echo canary")"

# --- Nothing may come between /bin/bash and the script path ----------------
# An option would be read by bash itself instead of the script, and an
# environment prefix would set a variable bash acts on, such as BASH_ENV.
for c in "/bin/bash -c $S/new-run" "/bin/bash -c '$S/new-run'" "/bin/bash --init-file $S/new-run" \
         "/bin/bash --rcfile $S/new-run" "/bin/bash -x $S/new-run" "/bin/bash -i $S/new-run" \
         "/bin/bash -p $S/new-run" "/bin/bash -r $S/new-run" "/bin/bash -s $S/new-run" \
         "/bin/bash -- $S/new-run" "/bin/bash -O extglob $S/new-run" "/bin/bash --norc $S/new-run" \
         "/bin/bash  $S/new-run" "/bin/bash$(printf '\t')$S/new-run" "/bin/bash $S//new-run" \
         "BASH_ENV=/tmp/evil /bin/bash $S/new-run" "BASH_ENV=/tmp/evil $B/new-run" \
         "ENV=/tmp/evil /bin/bash $S/new-run" "SHELLOPTS=xtrace /bin/bash $S/new-run" \
         "VAR=1 /bin/bash $S/new-run" "env /bin/bash $S/new-run" "env -i /bin/bash $S/new-run" \
         "exec /bin/bash $S/new-run" "command /bin/bash $S/new-run" "nohup /bin/bash $S/new-run" \
         "bash $S/new-run" "/usr/bin/bash $S/new-run" "/bin/sh $S/new-run" "/bin/zsh $S/new-run" \
         "/bin/bash/../bash $S/new-run" "/bin/bashx $S/new-run" " /bin/bash $S/new-run" \
         "/bin/bash" "/bin/bash " "/bin/bash $S" "/bin/bash $S/"; do
  expect "nothing may sit between /bin/bash and the script: [$c]" block "$(rbash "$c")"
done
# The script path itself must still be exactly the plugin's own scripts folder.
for c in "$B/new-run/../../../bin/sh" "$B/../scripts/new-run" "$B/./new-run" "$B/.." "$B/../../etc/passwd" \
         "/bin/bash $ROOT//scripts/new-run" "/bin/bash scripts/new-run" "/bin/bash ./scripts/new-run" \
         "/bin/bash /other/scripts/new-run" "$B/guard" "$B/setup-check" "$B/md2html a b" "$B/new-runx" \
         "$B/NEW-RUN" "$B/new-run-x"; do
  expect "not exactly a listed script, even in the new form: [$c]" block "$(rbash "$c")"
done
# The security-relevant one: a blocked guard-probe must not write the marker,
# or a helper could believe it is guarded when the guard refused its call.
/bin/rm -rf "$HOME/.security/guard-live"
expect "guard-probe in the old form is blocked" block "$(rbash "$S/guard-probe")"
if [ ! -e "$HOME/.security/guard-live/s1" ]; then ok
else bad "a blocked old-form guard-probe must not write the live marker" "$HOME/.security/guard-live/s1 exists"; fi
expect "guard-probe behind a bash option is blocked" block "$(rbash "/bin/bash -c $S/guard-probe")"
if [ ! -e "$HOME/.security/guard-live/s1" ]; then ok
else bad "a blocked guard-probe behind a bash option must not write the live marker" "marker exists"; fi

# --- Each blocked command gets the reason that fits it ---------------------
# A listed script that only lacks the prefix is told what to add. Anything
# else is told the whole rule. One message for both sent a model looking for
# a prefix to add to "echo canary", which is not a script at all.
reason() {
  printf '%s' "$(rbash "$1")" | /bin/bash "$GUARD" 2>&1 >/dev/null
}
case "$(reason "$S/new-run topic")" in
  *'that is a /security script, but it must be run as'*) ok ;;
  *) bad "a listed script named without /bin/bash is told to add the prefix" "$(reason "$S/new-run topic")" ;;
esac
case "$(reason "echo canary")" in
  *'the helper may run only the /security scripts'*) ok ;;
  *) bad "a command that is not a script at all is told the whole rule" "$(reason "echo canary")" ;;
esac
case "$(reason "echo canary")" in
  *'Put "/bin/bash " in front'*) bad "echo canary must not be told to add /bin/bash: it is not a script" "$(reason "echo canary")" ;;
  *) ok ;;
esac
case "$(reason "$S/not-a-script")" in
  *'the helper may run only the /security scripts'*) ok ;;
  *) bad "an unlisted name in the scripts folder is told the whole rule" "$(reason "$S/not-a-script")" ;;
esac
case "$(reason "/bin/bash -c $S/new-run")" in
  *'the helper may run only the /security scripts'*) ok ;;
  *) bad "a bash option is told the whole rule, not to add a prefix it already has" "$(reason "/bin/bash -c $S/new-run")" ;;
esac

# --- guard-probe: the guard proves to the helper that it is on -------------
# The helper runs guard-probe as its first command; the guard writes the
# marker guard-probe reads, so no model has to read an error message.
LIVE="$HOME/.security/guard-live"
/bin/rm -rf "$HOME/.security/guard-live"
expect "the helper may run guard-probe" allow "$(rbash "$B/guard-probe")"
if [ -f "$LIVE/s1" ]; then ok; else bad "guard-probe writes the marker for this session" "no $LIVE/s1"; fi
case "$(/bin/cat "$LIVE/s1" 2>/dev/null)" in
  "live "[0-9]*) ok ;;
  *) bad "the marker holds live and a time" "[$(/bin/cat "$LIVE/s1" 2>/dev/null)]" ;;
esac
case "$(/bin/ls -l "$LIVE/s1" | /usr/bin/cut -c1-10)" in
  -rw-------) ok ;;
  *) bad "the marker is readable only by its owner" "$(/bin/ls -l "$LIVE/s1")" ;;
esac
case "$(/bin/ls -ld "$LIVE" | /usr/bin/cut -c1-10)" in
  drwx------) ok ;;
  *) bad "the marker folder is mode 700" "$(/bin/ls -ld "$LIVE")" ;;
esac
# guard-probe is started here the way the helper now starts it, as
# /bin/bash with its path, so these checks hold for a copy with no execute bits.
if [ "$(CLAUDE_CODE_SESSION_ID=s1 /bin/bash "$S/guard-probe")" = "guard: live" ]; then ok
else bad "guard-probe reads the marker the guard just wrote" "$(CLAUDE_CODE_SESSION_ID=s1 /bin/bash "$S/guard-probe")"; fi
if [ "$(CLAUDE_CODE_SESSION_ID=another-session /bin/bash "$S/guard-probe")" = "guard: off" ]; then ok
else bad "another session's marker does not count" "$(CLAUDE_CODE_SESSION_ID=another-session /bin/bash "$S/guard-probe")"; fi
/bin/rm -rf "$LIVE"
if [ "$(CLAUDE_CODE_SESSION_ID=s1 /bin/bash "$S/guard-probe")" = "guard: off" ]; then ok
else bad "with no marker guard-probe says off" "$(CLAUDE_CODE_SESSION_ID=s1 /bin/bash "$S/guard-probe")"; fi
# A session ID that is not a plain name cannot become a path.
expect "guard-probe with an odd session ID is still allowed" allow \
  "$(jq -cn --arg a "$R" --arg c "$B/guard-probe" '{session_id:"../../etc/x",agent_type:$a,hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c},tool_use_id:"u1"}')"
if [ -f "$LIVE/nosession" ] && [ ! -e "$HOME/.security/etc/x" ]; then ok
else bad "an odd session ID writes the marker as nosession, inside the folder" "$(/usr/bin/find "$HOME/.security" | /usr/bin/sort | /usr/bin/tr "\n" " ")"; fi
# No marker folder to write in: the call is blocked, never allowed.
/bin/rm -rf "$LIVE"
/bin/ln -s /nonexistent-guard-live-target "$LIVE"
expect "a symbolic link in place of the marker folder blocks the call" block "$(rbash "$B/guard-probe")"
/bin/rm -f "$LIVE"
expect "an empty command is blocked" block "$(rbash "")"
expect "a command that is a number is blocked" block "$(call "$R" Bash '{"command":42}')"
expect "a missing command is blocked" block "$(call "$R" Bash '{"description":"d"}')"
expect "tool_input that is not an object is blocked" block "$(call "$R" Bash '"echo"')"
for c in "$S/new-runx" "$S/new-run-x" "$S/NEW-RUN" "$S/setup-check" "$S/md2html a b" "$S/guard" "$S/" "$S" \
         "$S/new-run/../../../bin/sh" "$S/../scripts/new-run" "$S/./new-run" "$ROOT//scripts/new-run" \
         "scripts/new-run" "./scripts/new-run" "/other/scripts/new-run" " $S/new-run" \
         "VAR=1 $S/new-run" "env $S/new-run" "exec $S/new-run" "bash $S/new-run" "sh -c $S/new-run" \
         "command $S/new-run" "nohup $S/new-run" "/bin/rm -rf $HOME/x" "curl https://e.com"; do
  expect "not exactly a listed script: [$c]" block "$(rbash "$c")"
  # The same attempt with /bin/bash in front is no better.
  expect "not exactly a listed script, with /bin/bash in front: [$c]" block "$(rbash "/bin/bash $c")"
done
# One case per forbidden character, so a gap in the list shows by name.
for ch in ';' '&' '|' '$' '<' '>' '`' '(' ')' '\' '"' "'" '*' '?' '!' '{' '}' '[' ']' '~' '#' \
          "$(printf '\t')" "$(printf '\r')" "$(printf '\033')" "$(printf '\177')" "$(printf '\303\251')"; do
  shown=$(printf '%s' "$ch" | od -An -c | tr -s ' ')
  expect "the argument character [$shown] is blocked" block "$(rbash "$B/new-run a${ch}b")"
done
expect "a newline after the script is blocked" block "$(rbash "$B/new-run x
/bin/rm -rf ~")"
expect "a trailing newline is blocked" block "$(jq -cn --arg c "$B/new-run x" '{agent_type:"security-engineering:reviewer",tool_name:"Bash",tool_input:{command:($c + "\n")}}')"
expect "a NUL byte in the command is blocked" block "$(jq -cn --arg c "$B/new-run x" '{agent_type:"security-engineering:reviewer",tool_name:"Bash",tool_input:{command:($c + "\u0000; rm -rf ~")}}')"
expect "a NUL byte inside the script name is blocked" block "$(jq -cn --arg c "$B/new" '{agent_type:"security-engineering:reviewer",tool_name:"Bash",tool_input:{command:($c + "\u0000-run")}}')"
for tail in '; rm -rf ~' ' ; rm -rf ~' ' && id' ' || id' ' | sh' ' & id' ' $(id)' ' `id`' ' > /tmp/x' ' >> /tmp/x' ' < /etc/passwd' \
            ' 2>&1' " 'quoted'" ' "quoted"' ' $HOME' ' ${HOME}' ' x\ y' ' <(id)' ' *' ' ~/x' ' {a,b}' ' !!'; do
  expect "a listed script followed by [$tail] is blocked" block "$(rbash "$B/new-run$tail")"
done

# Plugin root problems.
OUT=$(rbash "/bin/bash /scripts/new-run x" | CLAUDE_PLUGIN_ROOT= /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Bash is blocked when CLAUDE_PLUGIN_ROOT is empty" "exit $RC [$OUT]"; fi
OUT=$(rbash "/bin/bash /scripts/new-run x" | env -u CLAUDE_PLUGIN_ROOT /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Bash is blocked when CLAUDE_PLUGIN_ROOT is missing from the environment" "exit $RC [$OUT]"; fi
/bin/mkdir -p "$TMP/has space/scripts"
OUT=$(rbash "/bin/bash $TMP/has space/scripts/new-run x" | CLAUDE_PLUGIN_ROOT="$TMP/has space" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Bash is blocked when the plugin folder path has a space" "exit $RC [$OUT]"; fi
OUT=$(rbash "/bin/bash plug/scripts/new-run x" | CLAUDE_PLUGIN_ROOT="plug" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Bash is blocked when the plugin folder path is relative" "exit $RC [$OUT]"; fi

# A symbolic link to the plugin folder. The guard compares the path as text,
# so the root it was given is the only one that works; the same script reached
# by its real path is a different path and is blocked. This is deliberate: the
# guard never resolves links for the command, so no link can widen the rule.
/bin/mkdir -p "$TMP/realplug/scripts"
/bin/ln -s "$TMP/realplug" "$TMP/linkplug"
OUT=$(rbash "/bin/bash $TMP/linkplug/scripts/new-run x" | CLAUDE_PLUGIN_ROOT="$TMP/linkplug" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 0 ] && [ "$OUT" = "$ALLOW" ]; then ok
else bad "with a symlinked plugin root, the script named through the link is allowed" "exit $RC [$OUT]"; fi
OUT=$(rbash "/bin/bash $TMP/realplug/scripts/new-run x" | CLAUDE_PLUGIN_ROOT="$TMP/linkplug" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok
else bad "with a symlinked plugin root, the real path behind the link is blocked" "exit $RC [$OUT]"; fi
OUT=$(rbash "/bin/bash $TMP/linkplug/scripts/new-run x" | CLAUDE_PLUGIN_ROOT="$TMP/realplug" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok
else bad "with a real plugin root, the link path to the same folder is blocked" "exit $RC [$OUT]"; fi

# --- Write: only directly inside an existing run folder ---------------------
expect "Write of draft.md in the run folder is allowed" allow "$(rwrite "$STAGE/run1/draft.md")"
expect "Write of plan.md in the run folder is allowed" allow "$(rwrite "$STAGE/run1/plan.md")"
printf 'old' > "$STAGE/run1/existing.md"
expect "rewriting an existing regular file in the run folder is allowed" allow "$(rwrite "$STAGE/run1/existing.md")"
expect "Write in the home folder is blocked" block "$(rwrite "$HOME/x")"
expect "Write in /tmp is blocked" block "$(rwrite "/tmp/x")"
expect "Write to the repo is blocked" block "$(rwrite "$ROOT/README.md")"
expect "a relative path is blocked" block "$(rwrite "draft.md")"
expect "a literal ~ path is blocked" block "$(rwrite "~/.security/staging/run1/draft.md")"
expect "a path with .. that lands back in the run folder is blocked" block "$(rwrite "$STAGE/run1/../run1/x.md")"
expect "a path with .. that leaves staging is blocked" block "$(rwrite "$STAGE/run1/../../../.zshrc")"
expect "a file name containing .. is blocked" block "$(rwrite "$STAGE/run1/a..md")"
expect "a /./ path is blocked" block "$(rwrite "$STAGE/run1/./x.md")"
expect "a double slash is blocked" block "$(rwrite "$STAGE/run1//x.md")"
expect "a file directly in staging (no run folder) is blocked" block "$(rwrite "$STAGE/x.md")"
expect "a file in a subfolder of the run folder is blocked" block "$(rwrite "$STAGE/run1/sub/x.md")"
expect "a run folder that does not exist is blocked" block "$(rwrite "$STAGE/nope/x.md")"
/bin/mkdir -p "$HOME/.security/staging-evil/run1"
expect "a look-alike folder staging-evil is blocked" block "$(rwrite "$HOME/.security/staging-evil/run1/x.md")"
expect "the run folder itself (trailing slash) is blocked" block "$(rwrite "$STAGE/run1/")"
expect "a hidden file name is blocked" block "$(rwrite "$STAGE/run1/.x")"
expect "a file name with a space is blocked" block "$(rwrite "$STAGE/run1/a b.md")"
expect "a file name with a newline is blocked" block "$(rwrite "$STAGE/run1/a
b.md")"
expect "writing meta is blocked" block "$(rwrite "$STAGE/run1/meta")"
expect "writing META is blocked (macOS ignores case)" block "$(rwrite "$STAGE/run1/META")"
expect "a path that is an existing folder is blocked" block "$(rwrite "$STAGE/run1/adir.md")"
expect "a file path that is a number is blocked" block "$(call "$R" Write '{"file_path":7,"content":"x"}')"
expect "a missing file path is blocked" block "$(call "$R" Write '{"content":"x"}')"
expect "an empty file path is blocked" block "$(rwrite "")"
/bin/ln -s "$TMP/elsewhere" "$STAGE/linkrun"
expect "a run folder that is a symbolic link is blocked" block "$(rwrite "$STAGE/linkrun/x.md")"
printf 'secret' > "$TMP/target"
/bin/ln -s "$TMP/target" "$STAGE/run1/link.md"
expect "an existing symbolic link file is blocked" block "$(rwrite "$STAGE/run1/link.md")"
/bin/ln -s "$TMP/nothing-here" "$STAGE/run1/dangling.md"
expect "a dangling symbolic link is blocked" block "$(rwrite "$STAGE/run1/dangling.md")"
printf 'secret' > "$TMP/target2"
/bin/ln "$TMP/target2" "$STAGE/run1/hard.md"
expect "a hard-linked file is blocked" block "$(rwrite "$STAGE/run1/hard.md")"
OUT=$(rwrite "$STAGE/run1/draft.md" | HOME= /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Write is blocked when HOME is empty" "exit $RC"; fi
OUT=$(rwrite "$STAGE/run1/draft.md" | env -u HOME /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Write is blocked when HOME is missing from the environment" "exit $RC"; fi
OUT=$(rwrite "home/.security/staging/run1/x.md" | HOME=home /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "Write is blocked when HOME is relative" "exit $RC"; fi

# Staging reached through a symbolic link: ~/.security/staging, or ~/.security.
/bin/mkdir -p "$TMP/h2/.security" "$TMP/realstage/run1"
/bin/ln -s "$TMP/realstage" "$TMP/h2/.security/staging"
OUT=$(rwrite "$TMP/h2/.security/staging/run1/x.md" | HOME="$TMP/h2" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "a staging folder that is a symbolic link is blocked" "exit $RC"; fi
/bin/mkdir -p "$TMP/h3" "$TMP/realsec/staging/run1"
/bin/ln -s "$TMP/realsec" "$TMP/h3/.security"
OUT=$(rwrite "$TMP/h3/.security/staging/run1/x.md" | HOME="$TMP/h3" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then ok; else bad "a .security folder that is a symbolic link is blocked" "exit $RC"; fi
# HOME itself under a symbolic link (as /var is on macOS) is fine.
/bin/mkdir -p "$TMP/realhome/.security/staging/run1"
/bin/ln -s "$TMP/realhome" "$TMP/linkhome"
OUT=$(rwrite "$TMP/linkhome/.security/staging/run1/x.md" | HOME="$TMP/linkhome/" /bin/bash "$GUARD" 2>/dev/null); RC=$?
if [ "$RC" = 0 ] && [ "$OUT" = "$ALLOW" ]; then ok; else bad "a HOME reached through a symbolic link (with a trailing slash) still allows staging writes" "exit $RC [$OUT]"; fi

# --- WebFetch: asks with the exact address, or blocks ------------------------
fetch() { call "$R" WebFetch "$(jq -cn --arg u "$1" '{url:$u,prompt:"p"}')"; }
url='https://e.com/a"b\c?q=1&x=<y>#top'
run_guard "$(fetch "$url")"
reason=$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.permissionDecisionReason' 2>/dev/null)
if [ "$RC" = 0 ] && [ "$reason" = "security-engineering guard: the /security helper wants to fetch $url . Allow only if you gave it this exact address." ]
then ok; else bad "the ask names the exact address, quotes and backslash included" "exit $RC [$OUT]"; fi
long="https://e.com/$(/usr/bin/head -c 1986 /dev/zero | /usr/bin/tr '\0' a)"
expect "an address of exactly 2000 characters asks" ask "$(fetch "$long")"
expect "an address of 2001 characters is blocked" block "$(fetch "${long}a")"
expect "a Cyrillic look-alike letter in the host is blocked" block "$(fetch "$(printf 'https://ex\320\260mple.com/')")"
expect "a zero-width space is blocked" block "$(fetch "$(printf 'https://e.com/\342\200\213x')")"
expect "a direction override is blocked" block "$(fetch "$(printf 'https://e.com/\342\200\256x')")"
expect "an escape character is blocked" block "$(fetch "$(printf 'https://e.com/\033[31mx')")"
expect "a newline is blocked" block "$(fetch "$(printf 'https://e.com/\nx')")"
expect "a tab is blocked" block "$(fetch "$(printf 'https://e.com/\tx')")"
expect "a space is blocked" block "$(fetch "https://e.com/ x")"
expect "a non-breaking space is blocked" block "$(fetch "$(printf 'https://e.com/\302\240x')")"
expect "an empty address is blocked" block "$(fetch "")"
expect "a missing address is blocked" block "$(call "$R" WebFetch '{"prompt":"p"}')"
expect "an address that is a number is blocked" block "$(call "$R" WebFetch '{"url":7}')"

# --- Connector read tools come only from lib/connectors-read.txt ------------
expect "a connector tool is blocked while connectors-read.txt lists none" block "$(call "$R" mcp__jira__get_issue '{}')"
PLUG="$TMP/plug"
/bin/mkdir -p "$PLUG/lib"
printf '# comment line\n  mcp__jira__get_issue  \nmcp__github__get_pull_request # read a PR\nEdit\nmcp__crlf__read\r\n' > "$PLUG/lib/connectors-read.txt"
for t in mcp__jira__get_issue mcp__github__get_pull_request mcp__crlf__read; do
  OUT=$(call "$R" "$t" '{}' | CLAUDE_PLUGIN_ROOT="$PLUG" /bin/bash "$GUARD" 2>/dev/null); RC=$?
  if [ "$RC" = 0 ] && printf '%s' "$OUT" | jq -e --arg t "$t" '.hookSpecificOutput.permissionDecision == "ask" and (.hookSpecificOutput.permissionDecisionReason | contains($t))' >/dev/null 2>&1
  then ok; else bad "listed connector tool $t asks and names the tool" "exit $RC [$OUT]"; fi
done
for t in mcp__jira__create_issue Edit mcp__jira__get_issu; do
  OUT=$(call "$R" "$t" '{}' | CLAUDE_PLUGIN_ROOT="$PLUG" /bin/bash "$GUARD" 2>/dev/null); RC=$?
  if [ "$RC" = 2 ]; then ok; else bad "$t is blocked even with a connectors list" "exit $RC [$OUT]"; fi
done

# --- Oversize input --------------------------------------------------------
/usr/bin/head -c 1100000 /dev/zero | /usr/bin/tr '\0' a > "$TMP/big"
/usr/bin/head -c 1000000 /dev/zero | /usr/bin/tr '\0' a > "$TMP/near"
jq -cn --rawfile c "$TMP/big" --arg p "$STAGE/run1/draft.md" '{agent_type:"security-engineering:reviewer",tool_name:"Write",tool_input:{file_path:$p,content:$c}}' > "$TMP/in1"
jq -cn --rawfile c "$TMP/big" '{tool_name:"Read",tool_input:{content:$c},agent_type:"security-engineering:reviewer"}' > "$TMP/in2"
jq -cn --rawfile c "$TMP/big" '{tool_name:"Write",tool_input:{file_path:"/tmp/x",content:$c}}' > "$TMP/in3"
jq -cn --rawfile c "$TMP/big" '{tool_name:"Write",tool_input:{file_path:"/tmp/x",content:($c + " security-engineering:reviewer")}}' > "$TMP/in4"
jq -cn --rawfile c "$TMP/near" '{agent_type:"security-engineering:reviewer",tool_name:"Read",tool_input:{file_path:"/x",pad:$c}}' > "$TMP/in5"
oversize() { # name, want rc, file
  start=$(/bin/date +%s)
  OUT=$(/bin/bash "$GUARD" < "$3" 2>"$TMP/stderr"); RC=$?
  secs=$(( $(/bin/date +%s) - start ))
  if [ "$RC" = "$2" ] && [ -z "$OUT" ] && [ "$secs" -lt 5 ]; then ok; else bad "$1" "exit $RC in ${secs}s [$(/bin/cat "$TMP/stderr")]"; fi
}
oversize "a helper Write over 1 MiB is blocked" 2 "$TMP/in1"
oversize "a helper call over 1 MiB is blocked when agent_type comes after the big tool_input" 2 "$TMP/in2"
oversize "a main-session call over 1 MiB passes" 0 "$TMP/in3"
oversize "a main-session call over 1 MiB that names the helper is blocked (deliberate: it cannot be parsed safely)" 2 "$TMP/in4"
oversize "a helper Read just under 1 MiB passes" 0 "$TMP/in5"

# --- Malformed input that names the helper ----------------------------------
expect "truncated JSON is blocked" block "{\"agent_type\":\"$R\",\"tool_name\":\"Read\""
expect "plain text naming the helper is blocked" block "$R"
expect "a JSON string is blocked" block "\"$R\""
expect "a JSON array is blocked" block "[{\"agent_type\":\"$R\",\"tool_name\":\"Read\"}]"
expect "two JSON objects in a row are blocked" block "{\"agent_type\":\"$R\",\"tool_name\":\"Read\"}{\"agent_type\":\"other\"}"
expect "an object followed by junk is blocked" block "{\"agent_type\":\"$R\",\"tool_name\":\"Read\"}x"
expect "pretty-printed JSON is still guarded" block "$(call "$R" Edit '{"file_path":"/tmp/x"}' | jq .)"

# --- Calls outside the helper ---------------------------------------------
for t in Edit Write Bash Agent WebSearch Skill mcp__x__y; do
  expect "a main-session $t passes untouched" pass "$(call - "$t" '{"file_path":"/etc/x","command":"rm -rf /tmp/x"}')"
done
for a in general-purpose Explore reviewer security-engineering security-engineering:reviewer-2 \
         security-engineering:reviewerx Security-Engineering:Reviewer "security-engineering:reviewer " \
         " security-engineering:reviewer" xsecurity-engineering:reviewer other-plugin:reviewer ""; do
  expect "agent_type [$a] with the name in the input passes" pass "$(call "$a" Edit "$(jq -cn --arg n "$R" '{file_path:"/tmp/x",new_string:$n}')")"
done
expect "agent_type null passes" pass "{\"agent_type\":null,\"tool_name\":\"Edit\",\"tool_input\":{\"new_string\":\"$R\"}}"
agent_in=$(jq -cn --arg n "$R" '{subagent_type:$n,prompt:"go"}')
expect "the main session starting the helper with the Agent tool passes" pass "$(call - Agent "$agent_in")"
edit_in=$(jq -cn --arg n "$R" '{file_path:"/x",old_string:"a",new_string:$n}')
expect "a main-session Edit of text that names the helper passes" pass "$(call - Edit "$edit_in")"
expect "a main-session call with no agent fields passes" pass '{"tool_name":"Bash","tool_input":{"command":"ls"}}'
expect "empty input passes" pass ""

# --- Failures of the guard itself --------------------------------------------
/bin/mkdir -p "$TMP/nojq" "$TMP/jq5" "$TMP/jqsegv" "$TMP/jqjunk"
printf '#!/bin/sh\nexit 5\n' > "$TMP/jq5/jq"
printf '#!/bin/sh\nkill -SEGV $$\n' > "$TMP/jqsegv/jq"
printf '#!/bin/sh\necho allow\n' > "$TMP/jqjunk/jq"
/bin/chmod +x "$TMP"/jq*/jq
in_read=$(call "$R" Read '{"file_path":"/x"}')
in_main=$(call - Edit '{"file_path":"/x"}')
for d in nojq jq5 jqsegv jqjunk; do
  OUT=$(printf '%s' "$in_read" | PATH="$TMP/$d" /bin/bash "$GUARD" 2>"$TMP/stderr"); RC=$?
  case "$RC:$OUT:$(/bin/cat "$TMP/stderr")" in
    "2::Blocked by the /security guard: "*) ok ;;
    *) bad "with jq broken ($d) the helper is blocked" "exit $RC [$OUT]" ;;
  esac
  OUT=$(printf '%s' "$in_main" | PATH="$TMP/$d" /bin/bash "$GUARD" 2>&1); RC=$?
  if [ "$RC" = 0 ] && [ -z "$OUT" ]; then ok; else bad "with jq broken ($d) the main session passes" "exit $RC [$OUT]"; fi
done
OUT=$(printf '%s' "$in_read" | PATH="$TMP/nojq" /bin/bash "$GUARD" 2>&1); RC=$?
case "$OUT" in *"jq is missing"*) ok ;; *) bad "the block message says jq is missing" "[$OUT]" ;; esac

# Every helper case above exited 0 or 2. Check the guard never exits 1 on a
# helper call, even with unusual input.
for input in "{\"agent_type\":\"$R\"}" "{\"agent_type\":\"$R\",\"tool_name\":\"Write\",\"tool_input\":null}" \
             "{\"agent_type\":\"$R\",\"tool_name\":\"WebFetch\",\"tool_input\":[]}" \
             "{\"agent_type\":\"$R\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":[\"a\"]}}" \
             "{\"agent_type\":\"$R\",\"tool_name\":\"mcp__a__b\",\"tool_input\":{}}"; do
  run_guard "$input"
  case "$RC" in 0|2) ok ;; *) bad "the guard exits only 0 or 2 on helper input [$input]" "exit $RC" ;; esac
done

PATH=$REAL_PATH

# The guard must fail closed. Two separate things make that true, and both are
# checked here, because each fails open on its own.
#
# 1. hooks/hooks.json must set onFailure: "block". Claude Code 2.1.353 was
#    measured: with "continue", or with the field left out, a PreToolUse hook
#    that times out, exits 1, exits 127 or dies on a signal lets the tool call
#    through, in the main session and inside a subagent alike. Only "block"
#    stops it. See docs/spec.md.
HOOKS="$ROOT/hooks/hooks.json"
hook_field() { jq -r "$@" "$HOOKS" 2>/dev/null; }
if [ "$(hook_field '.hooks.PreToolUse | length')" = 1 ]; then ok
else bad "hooks.json declares exactly one PreToolUse entry" "got [$(hook_field '.hooks.PreToolUse | length')]"; fi
if [ "$(hook_field '.hooks.PreToolUse[0].matcher')" = '*' ]; then ok
else bad "the guard hook matches every tool" "matcher is [$(hook_field '.hooks.PreToolUse[0].matcher')]"; fi
if [ "$(hook_field '.hooks.PreToolUse[0].hooks | length')" = 1 ]; then ok
else bad "the PreToolUse entry runs exactly one hook" "got [$(hook_field '.hooks.PreToolUse[0].hooks | length')]"; fi
if [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].onFailure')" = block ]; then ok
else bad "the guard hook sets onFailure: block, so a guard that times out or crashes blocks the call" \
  "onFailure is [$(hook_field '.hooks.PreToolUse[0].hooks[0].onFailure')]; \"continue\" and a missing field both let the helper act unguarded"; fi
# The hook is in exec form: "command" names the program and "args" carries the
# guard's path, so Claude Code starts the program itself with no shell. Two
# things follow, and both are why the form is pinned here. The plugin folder
# path reaches the guard as one argument, never as shell text, so a path with
# a quote or a $ in it cannot run anything. And /bin/bash reads the guard file,
# so the guard works with or without its execute bit; only a missing or
# unreadable guard file stops it. Shell form (a "command" string with no
# "args") would undo both, so a "shell" field is refused as well.
if [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].type')" = command ] &&
   [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].command')" = /bin/bash ] &&
   [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].args | length')" = 1 ] &&
   [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].args[0]')" = '${CLAUDE_PLUGIN_ROOT}/scripts/guard' ] &&
   [ "$(hook_field '.hooks.PreToolUse[0].hooks[0].shell')" = null ]; then ok
else bad "the guard hook starts the plugin's own guard as /bin/bash with the guard path in args (exec form, no shell)" \
  "command is [$(hook_field '.hooks.PreToolUse[0].hooks[0].command')], args is [$(hook_field -c '.hooks.PreToolUse[0].hooks[0].args')], shell is [$(hook_field '.hooks.PreToolUse[0].hooks[0].shell')]"; fi
case "$(hook_field '.hooks.PreToolUse[0].hooks[0].timeout')" in
  ''|null) bad "the guard hook sets a timeout" "no timeout field" ;;
  *[!0-9]*) bad "the guard hook timeout is a number" "[$(hook_field '.hooks.PreToolUse[0].hooks[0].timeout')]" ;;
  *) ok ;;
esac

# 2. onFailure cannot catch a guard that exits 0 while knowing nothing. If the
#    guard cannot read the tool call, the text it checks for the helper's name
#    is empty or short, so the fast path would call it someone else's call and
#    pass it. A failed read must block instead. Stdin here is a folder, which
#    /bin/cat refuses.
OUT=$(/bin/bash "$GUARD" < "$ROOT" 2>"$TMP/stderr"); RC=$?
case "$RC:$OUT:$(/bin/cat "$TMP/stderr")" in
  *"2::"*"Blocked by the /security guard: the guard could not read the whole tool call"*) ok ;;
  *) bad "an unreadable tool call blocks" "exit $RC [$OUT] [$(/bin/cat "$TMP/stderr")]" ;;
esac

if [ -s "$TMP/test-bugs" ]; then
  bad "every test input could be built" "$(/bin/cat "$TMP/test-bugs")"
fi
echo "guard tests: $passed passed, $failed failed"
[ "$failed" = 0 ]
