#!/bin/bash
# tests/secret-patterns.sh: checks lib/secret-patterns.txt with the macOS
# grep -E, sed -E and awk (scripts/finalize redacts with awk gsub). Every
# pattern must load, contain no "/" or tab, not match empty text, avoid the
# Perl-only escapes awk lacks, and have a case below that fires (the secret is
# replaced with [REDACTED: <name>]) and a near-miss that does not match.
# Sample secrets are put together at run time, so no real-looking secret is
# stored in this repository.
# Usage: tests/secret-patterns.sh   Exit code: 0 when every case passes, 1 otherwise.

export LC_ALL=C
exec </dev/null # nothing a test starts may wait on the terminal
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
F=$here/../lib/secret-patterns.txt
GREP=/usr/bin/grep
SED=/usr/bin/sed
AWK=/usr/bin/awk
pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() {
	fail=$((fail + 1))
	printf 'FAIL: %s\n' "$1"
	[ -n "${2-}" ] && printf '      %s\n' "$2"
	return 0
}
rep() { # text count
	local s= i=0
	while [ $i -lt "$2" ]; do
		s=$s$1
		i=$((i + 1))
	done
	printf '%s' "$s"
}

# name | firing line | secret text that must be gone after redaction | near-miss line
AK='AK''IA'
CASES=(
	"aws-access-key-id|key_id = ${AK}IOSFODNN7EXAMPLE|${AK}IOSFODNN7EXAMPLE|key_id = ${AK}short"
	"aws-secret-access-key|aws_secret_access_key = wJalrXUtnFEMI/K7MDENG/""bPxRfiCYEXAMPLEKEY|bPxRfiCYEXAMPLEKEY|aws_secret_access_key = \${AWS_SECRET}"
	"github-token|token: gh""p_$(rep a1 18)|$(rep a1 18)|see gh""p_short123 in the docs"
	"github-fine-grained-token|github_""pat_$(rep Ab9 9)|$(rep Ab9 9)|github_""pat_x"
	"slack-token|SLACK=xo""xb-1234567890-abcdefghij|1234567890-abcdefghij|xoxz-1234567890-abcdefghij"
	"slack-app-token|xa""pp-1-A0123456789-abcdefghij|A0123456789-abcdefghij|xapp-x-A0123456789"
	"slack-webhook|url: https://hooks.sla""ck.com/services/T000/B000/XXXXYYYYZZZZ|T000/B000/XXXXYYYYZZZZ|see https://slack.com/help"
	"private-key|-----BEGIN RSA PRI""VATE KEY-----|PRIVATE KEY|-----BEGIN PUBLIC KEY-----"
	"jwt|Cookie: session=ey""JhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJlX3g|eyJzdWIiOiIxMjM0In0|header ey""JhbGciOiJIUzI1NiJ9 only"
	"signed-url-parameter|https://b.s3.amazonaws.com/f?X-Amz-Algorithm=AWS4&X-Amz-Signature=$(rep 0a1b 16)|$(rep 0a1b 16)|https://example.com/list?page=2&sort=name"
	"url-credentials|DATABASE_URL=postgres://admin:hunter2pass@db.internal:5432/app|hunter2pass|DATABASE_URL=postgres://db.internal:5432/app"
	"bearer-token|Authorization: Bearer abcdefghijklmnopqrstuvwxyz012345|abcdefghijklmnopqrstuvwxyz012345|the API uses bearer tokens"
	"basic-auth|Authorization: Basic dXNlcjpwYXNzd29yZA==|dXNlcjpwYXNzd29yZA==|basic auth is disabled"
	"google-api-key|key=AI""za$(rep Sy0 11)AB|$(rep Sy0 11)AB|key=AIzaShort"
	"stripe-key|STRIPE=sk""_live_$(rep Ab1 8)|$(rep Ab1 8)|sk_live_short"
	"llm-api-key|api_key: \"sk-""ant-$(rep xY7 10)\"|$(rep xY7 10)|risk-assessment-framework-version-two"
	"npm-token|//registry.npmjs.org/:_authToken=npm""_$(rep Ab1 12)|$(rep Ab1 12)|npm_config_cache=/tmp/npm"
	"generic-secret-assignment|db_password = \"s3cr3t-value\"|s3cr3t-value|db_password = get_password()"
	"generic-secret-value|DB_PASSWORD=supersecret123|supersecret123|password: \${DB_PASSWORD}"
)

# Load the file and check its shape.
names=()
res=()
n=0
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	case $line in '' | '#'*) continue ;; esac
	name=${line%%$'\t'*}
	re=${line#*$'\t'}
	if [ "$name" = "$line" ] || [ -z "$re" ]; then
		bad "line $n is <name><TAB><regex>" "$line"
		continue
	fi
	case $name in *[!a-z0-9-]* | '') bad "line $n has a lower-case name of letters, digits and -" "$name" ;; *) ok ;; esac
	case $re in */* | *$'\t'*) bad "pattern $name has no / and no tab, so sed -E s/// can use it" ;; *) ok ;; esac
	printf 'x\n' | "$GREP" -E -e "$re" >/dev/null 2>&1
	[ $? -le 1 ] && ok || bad "pattern $name compiles in grep -E"
	printf 'x\n' | "$SED" -E "s/$re/[REDACTED: $name]/g" >/dev/null 2>&1 && ok || bad "pattern $name compiles in sed -E"
	# scripts/finalize loads patterns in awk and refuses these two shapes.
	case $re in *'\d'* | *'\D'* | *'\w'* | *'\W'* | *'\s'* | *'\S'* | *'\b'* | *'\B'* | *'(?'*) bad "pattern $name avoids \\d \\w \\s \\b and (?, which awk does not support" ;; *) ok ;; esac
	AWK_RE=$re "$AWK" 'BEGIN { exit ("" ~ ENVIRON["AWK_RE"]) ? 0 : 1 }' 2>/dev/null && bad "pattern $name does not match empty text" || ok
	names+=("$name")
	res+=("$re")
done <"$F"

pattern_of() { # name -> REPLY
	local i=0
	REPLY=
	while [ $i -lt ${#names[@]} ]; do
		if [ "${names[$i]}" = "$1" ]; then
			REPLY=${res[$i]}
			return 0
		fi
		i=$((i + 1))
	done
	return 1
}

# Every case fires, is redacted, and its near-miss does not fire.
tested=$'\n'
for c in "${CASES[@]}"; do
	name=${c%%|*}
	rest=${c#*|}
	fire=${rest%%|*}
	rest=${rest#*|}
	core=${rest%%|*}
	miss=${rest#*|}
	tested="$tested$name"$'\n'
	if ! pattern_of "$name"; then
		bad "the test case $name names a pattern in secret-patterns.txt"
		continue
	fi
	re=$REPLY
	printf '%s\n' "$fire" | "$GREP" -q -E -e "$re" && ok || bad "$name finds its firing case" "$fire"
	out=$(printf '%s\n' "$fire" | "$SED" -E "s/$re/[REDACTED: $name]/g")
	case $out in *"$core"*) bad "$name redaction removes the secret" "$out" ;; *) ok ;; esac
	case $out in *"[REDACTED: $name]"*) ok ;; *) bad "$name redaction leaves the [REDACTED: $name] placeholder" "$out" ;; esac
	printf '%s\n' "$miss" | "$GREP" -q -E -e "$re" && bad "$name does not fire on its near-miss" "$miss" || ok
	# The same checks in awk, the way scripts/finalize redacts (gsub with the
	# pattern read as a string).
	out=$(printf '%s\n' "$fire" | AWK_RE=$re AWK_NAME=$name "$AWK" '{ line = $0; gsub(ENVIRON["AWK_RE"], "[REDACTED: " ENVIRON["AWK_NAME"] "]", line); print line }')
	case $out in *"$core"*) bad "$name awk redaction removes the secret" "$out" ;; *"[REDACTED: $name]"*) ok ;; *) bad "$name awk redaction leaves the placeholder" "$out" ;; esac
	printf '%s\n' "$miss" | AWK_RE=$re "$AWK" '$0 ~ ENVIRON["AWK_RE"] { found = 1 } END { exit found ? 0 : 1 }' && bad "$name does not fire on its near-miss in awk" "$miss" || ok
done

# Every pattern has a case, and the kinds the spec names are all present.
for name in "${names[@]}"; do
	case $tested in *$'\n'"$name"$'\n'*) ok ;; *) bad "pattern $name has a test case in tests/secret-patterns.sh" ;; esac
done
for name in aws-access-key-id aws-secret-access-key github-token slack-token private-key jwt signed-url-parameter generic-secret-assignment; do
	pattern_of "$name" && ok || bad "secret-patterns.txt has a $name pattern"
done

# A multi-line private key: the BEGIN line is caught (the body is the caller's job).
printf '%s\n' "-----BEGIN OPENSSH PRI""VATE KEY-----" | "$GREP" -q -E -e "$(pattern_of private-key && printf '%s' "$REPLY")" && ok || bad "private-key finds an OPENSSH key header"

printf '%s passed, %s failed\n' "$pass" "$fail"
[ $fail -eq 0 ]
