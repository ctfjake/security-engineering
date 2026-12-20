#!/bin/bash
# tests/gh-read.sh: tests for scripts/gh-read with a stub gh on PATH that logs
# its arguments and prints canned output. Allowed calls must reach gh with
# exactly the given arguments; refused calls (docs/spec.md section 12 and
# look-alikes) must exit 2 and never start gh.
# Usage: tests/gh-read.sh   Exit code: 0 when every case passes, 1 otherwise.

export LC_ALL=C
exec </dev/null # nothing a test starts may wait on the terminal
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
GHR=$here/../scripts/gh-read
T=$(mktemp -d "${TMPDIR:-/tmp}/gh-read-test.XXXXXX") || exit 1
T=$(CDPATH= cd -- "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() {
	fail=$((fail + 1))
	printf 'FAIL: %s\n' "$1"
	[ -n "${2-}" ] && printf '      %s\n' "$2"
	return 0
}

# The stub: logs one argument per line, then prints output chosen by $STUB_OUT.
mkdir "$T/bin" "$T/jqbin"
cat >"$T/bin/gh" <<'EOF'
#!/bin/sh
for a in "$@"; do printf '%s\n' "$a"; done >>"$STUB_LOG"
printf -- '--\n' >>"$STUB_LOG"
env | grep -E '^(GH_PAGER|NO_COLOR|GH_PROMPT_DISABLED|GH_DEBUG|GIT_OPTIONAL_LOCKS)=' | sort >"$STUB_ENV"
case $STUB_OUT in
json) printf '[{"number":1,"secret":"abc\\"def-SECRETVALUE","nested":{"secret":"other-SECRETVALUE","secret_type":"x"}}]\n' ;;
text) printf 'title:\tfix \033[31mred\033[0m\r carriage \342\200\256 rlo caf\303\251 \342\202\254\n' ;;
html) printf '<html>not json</html>\n' ;;
esac
exit ${STUB_RC:-0}
EOF
chmod +x "$T/bin/gh"
ln -s /usr/bin/jq "$T/jqbin/jq" 2>/dev/null || ln -s "$(command -v jq)" "$T/jqbin/jq"
export STUB_LOG=$T/log STUB_ENV=$T/env
STUB_PATH=$T/bin:$T/jqbin

call() { # args... -> OUT ERR RC, LOG (what gh received)
	: >"$STUB_LOG"
	PATH=$STUB_PATH:/usr/bin:/bin "$GHR" "$@" >"$T/out" 2>"$T/err"
	RC=$?
	OUT=$(cat "$T/out")
	ERR=$(cat "$T/err")
	LOG=$(cat "$STUB_LOG")
}
forwarded() { # name args...: allowed, and gh got exactly these arguments
	local name=$1 want
	shift
	call "$@"
	want=$(for a in "$@"; do printf '%s\n' "$a"; done; printf -- '--')
	if [ "$RC" = 0 ] && [ "$LOG" = "$want" ]; then ok; else bad "$name" "exit $RC; gh got: $(printf '%s' "$LOG" | tr '\n' ' '); stderr: $ERR"; fi
}
refused() { # name args...: exit 2, gh never started
	local name=$1
	shift
	call "$@"
	if [ "$RC" = 2 ] && [ -z "$LOG" ]; then ok; else bad "$name" "exit $RC; gh got: $(printf '%s' "$LOG" | tr '\n' ' ')"; fi
}

# --- allowed ---
forwarded "pr view with a number and --json reaches gh unchanged" pr view 12 --json title,body
forwarded "pr view --json=fields reaches gh unchanged" pr view --json=title,files
forwarded "pr view with a branch and --comments reaches gh" pr view feature/x --comments
forwarded "pr view -R owner/repo reaches gh" pr view 3 -R octo/hello-world
forwarded "pr diff --name-only reaches gh" pr diff 12 --name-only
forwarded "pr checks --required reaches gh" pr checks 12 --required
forwarded "run view --log-failed reaches gh" run view 123456 --log-failed
forwarded "run view --job and --attempt reach gh" run view 1 --job 22 --attempt 2
forwarded "run list with filters reaches gh" run list --limit 5 --branch main --workflow ci.yml --status failure --json databaseId,conclusion
forwarded "api with a plain GET path reaches gh" api repos/octo/hello/pulls/1
forwarded "api --paginate reaches gh" api repos/octo/hello/code-scanning/alerts --paginate
call api repos/octo/hello/secret-scanning/alerts
[ "$LOG" = $'api\nrepos/octo/hello/secret-scanning/alerts?hide_secret=true\n--' ] && ok || bad "a secret-scanning endpoint is sent with hide_secret=true" "$LOG"

# --- refused (docs/spec.md section 12) ---
refused "api -X POST is refused" api -X POST repos/o/r/issues
refused "api -XPOST is refused" api -XPOST repos/o/r/issues
refused "api -iXPOST is refused" api -iXPOST repos/o/r/issues
refused "api --method POST is refused" api --method POST repos/o/r/issues
refused "api --method=POST is refused" api --method=POST repos/o/r/issues
refused "api -f is refused" api repos/o/r/issues -f title=x
refused "api -fx=1 is refused" api repos/o/r/issues -fx=1
refused "api --raw-field is refused" api repos/o/r/issues --raw-field title=x
refused "api -F is refused" api repos/o/r/issues -F title=x
refused "api --field is refused" api repos/o/r/issues --field title=x
refused "api --input is refused" api repos/o/r/issues --input body.json
refused "api --hostname is refused" api repos/o/r --hostname evil.example
refused "api -H is refused" api repos/o/r -H Accept:x
refused "api --header is refused" api repos/o/r --header Accept:x
refused "api graphql is refused" api graphql
refused "api /graphql is refused" api /graphql
refused "api GraphQL in another case is refused" api GraphQL
refused "api with a full URL is refused" api https://evil.example/x
refused "api with a query string is refused" api repos/o/r/pulls?state=all
refused "api with .. is refused" api repos/o/r/../../user
refused "api with // is refused" api repos//o
refused "api --jq is refused" api repos/o/r --jq .
refused "api -q is refused" api repos/o/r -q .
refused "api --template is refused" api repos/o/r --template x
refused "api --verbose is refused" api repos/o/r --verbose
refused "api -- is refused" api -- -X
refused "api with no endpoint is refused" api
refused "api with two endpoints is refused" api repos/o/r repos/o/s
refused "pr comment is refused" pr comment 1 --body hi
refused "pr checkout is refused" pr checkout 1
refused "pr merge is refused" pr merge 1
refused "pr view --web is refused" pr view 1 --web
refused "pr view with a URL is refused" pr view https://github.com/o/r/pull/1
refused "pr view -R with a host is refused" pr view 1 -R evil.example/o/r
refused "pr view --repo= with a host is refused" pr view 1 --repo=evil.example/o/r
refused "pr view -R starting with - is refused" pr view 1 -R -X/r
refused "pr view -R without a value is refused" pr view 1 -R
refused "pr view with two numbers is refused" pr view 1 2
refused "pr checks --watch is refused" pr checks 1 --watch
refused "gh auth token is refused" auth token
refused "gh auth status is refused" auth status --show-token
refused "run download is refused" run download 1
refused "run rerun is refused" run rerun 1
refused "run view with a non-number id is refused" run view abc
refused "run list --limit with a non-number is refused" run list --limit many
refused "repo clone is refused" repo clone o/r
refused "an extension is refused" extension list
refused "an alias is refused" alias set x y
refused "secret list is refused" secret list
refused "no arguments is a usage error" ""

# --- output ---
STUB_OUT=json call api repos/o/r/secret-scanning/alerts
case $OUT in *SECRETVALUE*) bad "api output has every secret value redacted, escaped quotes included" "$OUT" ;; *) ok ;; esac
case $OUT in *'[REDACTED: secret]'*) ok ;; *) bad "api output shows where a secret was redacted" "$OUT" ;; esac
case $OUT in *secret_type*) ok ;; *) bad "api redaction keeps other keys" "$OUT" ;; esac
STUB_OUT=html call api repos/o/r/contents/x
[ "$RC" = 2 ] && ok || bad "a non-JSON api response exits 2" "$RC"
case $OUT in *html*) bad "a non-JSON api response is not printed" "$OUT" ;; *) ok ;; esac
STUB_OUT=text call pr view 1
hex=" $(printf '%s' "$OUT" | od -An -v -tx1 | tr -s ' \n' '  ') "
case $hex in *' 1b '* | *' 0d '* | *' e2 80 ae '*) bad "pr view output has control and direction characters removed" "$hex" ;; *) ok ;; esac
case $hex in *' 63 61 66 c3 a9 20 e2 82 ac '*) ok ;; *) bad "pr view output keeps other UTF-8 text" "$hex" ;; esac
case $OUT in *$'title:\tfix'*) ok ;; *) bad "pr view output keeps tabs" "$OUT" ;; esac
GH_DEBUG=api STUB_OUT= call pr view 1
expected_env=$'GH_PAGER=cat\nGH_PROMPT_DISABLED=1\nGIT_OPTIONAL_LOCKS=0\nNO_COLOR=1'
[ "$(cat "$STUB_ENV")" = "$expected_env" ] && ok || bad "gh runs with no pager, no prompts, no colour and no GH_DEBUG" "$(cat "$STUB_ENV")"

# --- exit codes ---
STUB_RC=1 call pr checks 12
[ "$RC" = 1 ] && ok || bad "failing checks (gh exit 1) give exit 1" "$RC"
STUB_RC=8 call pr checks 12
[ "$RC" = 1 ] && ok || bad "pending checks (gh exit 8) give exit 1" "$RC"
STUB_RC=1 call pr view 12
[ "$RC" = 2 ] && ok || bad "a gh error on pr view gives exit 2" "$RC"
call -h
[ "$RC" = 0 ] && ok || bad "-h exits 0"
case $OUT in *"Usage: gh-read pr view"*) ok ;; *) bad "-h prints the usage" "$OUT" ;; esac
mkdir "$T/empty"
RC=0
PATH=$T/empty /bin/bash "$GHR" pr view 1 >/dev/null 2>&1 || RC=$?
[ "$RC" = 127 ] && ok || bad "gh-read exits 127 when gh is not installed" "$RC"
RC=0
PATH=$T/bin /bin/bash "$GHR" api repos/o/r >/dev/null 2>&1 || RC=$?
[ "$RC" = 127 ] && ok || bad "gh-read api exits 127 when jq is not installed" "$RC"

printf '%s passed, %s failed\n' "$pass" "$fail"
[ $fail -eq 0 ]
