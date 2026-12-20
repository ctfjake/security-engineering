#!/bin/bash
# tests/closer-look.sh: tests for scripts/closer-look and
# lib/closer-look-patterns.txt.
#   1. Registry: every pattern has a fire and a miss sample above it; the fire
#      sample matches the pattern and the miss sample matches no pattern of
#      that area (macOS grep -E -i); every area in docs/spec.md section 5 has
#      a pattern.
#   2. End to end: a throwaway repository whose branch adds every sample
#      (lines as one-line files, paths as files); closer-look reports each
#      fire sample under its area and no miss sample under its area.
#   3. Behaviour: untracked files are read in full, removed lines report
#      weakened-control, deleted and binary files, awkward names, exit codes,
#      and a broken pattern file.
# Usage: tests/closer-look.sh   Exit code: 0 when every case passes, 1 otherwise.

export LC_ALL=C
exec </dev/null # nothing a test starts may wait on the terminal
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH= cd -- "$here/.." && pwd -P)
CL=$ROOT/scripts/closer-look
P=$ROOT/lib/closer-look-patterns.txt
GREP=/usr/bin/grep
T=$(mktemp -d "${TMPDIR:-/tmp}/closer-look-test.XXXXXX") || exit 1
T=$(CDPATH= cd -- "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT
export HOME=$T
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
printf '[user]\n\tname = Test\n\temail = test@example.invalid\n[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n' >"$T/.gitconfig"

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() {
	fail=$((fail + 1))
	printf 'FAIL: %s\n' "$1"
	[ -n "${2-}" ] && printf '      %s\n' "$(printf '%s' "$2" | head -c 600)"
	return 0
}
run() { # command... -> OUT ERR RC
	"$@" >"$T/out" 2>"$T/err"
	RC=$?
	OUT=$(cat "$T/out")
	ERR=$(cat "$T/err")
}
has_line() { # name line: OUT contains exactly this line
	case $'\n'"$OUT"$'\n' in *$'\n'"$2"$'\n'*) ok ;; *) bad "$1" "missing \"$2\" in:
$OUT" ;; esac
}
lacks_line() { # name line
	case $'\n'"$OUT"$'\n' in *$'\n'"$2"$'\n'*) bad "$1" "unexpected \"$2\"" ;; *) ok ;; esac
}
TAB=$(printf '\t')

# --- 1. registry ---
AREAS=()
RES=()
FIRE=()
FKIND=()
MISS=()
MKIND=()
fire=
miss=
fkind=
mkind=
n=0
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	# A sample that is replaced before any pattern line means its pattern was
	# deleted while its samples were left behind.
	case $line in
	'# fire: '* | '# fire-path: '*)
		[ -n "$fire" ] && bad "the fire sample before line $n belongs to a pattern line" "$fire"
		;;
	'# miss: '* | '# miss-path: '*)
		[ -n "$miss" ] && bad "the miss sample before line $n belongs to a pattern line" "$miss"
		;;
	esac
	case $line in
	'# fire: '*)
		fire=${line#'# fire: '}
		fkind=line
		;;
	'# fire-path: '*)
		fire=${line#'# fire-path: '}
		fkind=path
		;;
	'# miss: '*)
		miss=${line#'# miss: '}
		mkind=line
		;;
	'# miss-path: '*)
		miss=${line#'# miss-path: '}
		mkind=path
		;;
	'#'* | '') ;;
	*)
		area=${line%%$'\t'*}
		re=${line#*$'\t'}
		if [ -z "$fire" ] || [ -z "$miss" ]; then
			bad "the pattern on line $n has fire and miss samples right above it"
		fi
		AREAS+=("$area")
		RES+=("$re")
		FIRE+=("$fire")
		FKIND+=("$fkind")
		MISS+=("$miss")
		MKIND+=("$mkind")
		fire=
		miss=
		;;
	esac
done <"$P"

i=0
while [ $i -lt ${#RES[@]} ]; do
	printf '%s\n' "${FIRE[$i]}" | "$GREP" -q -i -E -e "${RES[$i]}"
	[ $? = 0 ] && ok || bad "${AREAS[$i]} pattern $((i + 1)) fires on its sample" "${FIRE[$i]}"
	j=0
	while [ $j -lt ${#RES[@]} ]; do
		if [ "${AREAS[$j]}" = "${AREAS[$i]}" ]; then
			printf '%s\n' "${MISS[$i]}" | "$GREP" -q -i -E -e "${RES[$j]}"
			rc=$?
			[ $rc = 2 ] && bad "${AREAS[$j]} pattern $((j + 1)) is a valid regex"
			[ $rc = 0 ] && bad "${AREAS[$i]} near-miss of pattern $((i + 1)) matches no ${AREAS[$i]} pattern" "\"${MISS[$i]}\" matched pattern $((j + 1))"
		fi
		j=$((j + 1))
	done
	ok
	i=$((i + 1))
done
for a in authentication authorization secrets input-handling data-store ci-cd infrastructure dependencies ai-llm agent-instructions weakened-control lint-suppression safety-claim; do
	found=
	for b in "${AREAS[@]}"; do [ "$a" = "$b" ] && found=1; done
	[ -n "$found" ] && ok || bad "the spec section 5 area $a has a pattern"
done

# --- 2. end to end: every sample through closer-look ---
git init -q --bare "$T/origin.git"
git clone -q "$T/origin.git" "$T/e2e" 2>/dev/null
cd "$T/e2e" || exit 1
printf 'base\n' >base.txt
git add .
git commit -qm base
git push -q origin main 2>/dev/null
git remote set-head origin main >/dev/null
git checkout -qb samples
i=0
while [ $i -lt ${#RES[@]} ]; do
	if [ "${FKIND[$i]}" = line ]; then
		printf '%s\n' "${FIRE[$i]}" >"t-f$i"
	else
		mkdir -p "$(dirname "./${FIRE[$i]}")"
		printf 'x\n' >"./${FIRE[$i]}"
	fi
	if [ "${MKIND[$i]}" = line ]; then
		printf '%s\n' "${MISS[$i]}" >"t-m$i"
	else
		mkdir -p "$(dirname "./${MISS[$i]}")"
		printf 'x\n' >"./${MISS[$i]}"
	fi
	i=$((i + 1))
done
git add -A
git commit -qm samples
run "$CL"
[ "$RC" = 1 ] && ok || bad "closer-look exits 1 on MATCHES" "exit $RC: $ERR"
case $OUT in MATCHES$'\n'*) ok ;; *) bad "the first line is MATCHES" "$(printf '%s' "$OUT" | head -2)" ;; esac
i=0
while [ $i -lt ${#RES[@]} ]; do
	if [ "${FKIND[$i]}" = line ]; then loc="t-f$i:1"; else loc="${FIRE[$i]}:0"; fi
	has_line "closer-look reports the ${AREAS[$i]} sample of pattern $((i + 1))" "$loc$TAB${AREAS[$i]}"
	if [ "${MKIND[$i]}" = line ]; then loc="t-m$i:1"; else loc="${MISS[$i]}:0"; fi
	lacks_line "closer-look does not report the ${AREAS[$i]} near-miss of pattern $((i + 1))" "$loc$TAB${AREAS[$i]}"
	i=$((i + 1))
done

# --- 3. behaviour ---
git init -q --bare "$T/o2.git"
git clone -q "$T/o2.git" "$T/b" 2>/dev/null
cd "$T/b" || exit 1
printf 'Teh quick brown fox.\n' >README.md
printf 'line1\nline2\n@login_required\ndef view(request):\n    return ok()\n' >views.py
printf 'x = 1  # nosec\ny = 2\n' >tool.py
printf 'def check(user):\n    return user.is_admin\n' >perms.py
printf 'a\n' >plain.txt
git add .
git commit -qm base
git push -q origin main 2>/dev/null
git remote set-head origin main >/dev/null
git checkout -qb work

run "$CL"
[ "$OUT" = NONE ] && [ "$RC" = 0 ] && ok || bad "a branch with no changes prints NONE and exits 0" "$OUT ($RC)"

printf 'The quick brown fox.\n' >README.md
run "$CL"
[ "$OUT" = NONE ] && [ "$RC" = 0 ] && ok || bad "a typo-only change prints NONE and exits 0" "$OUT ($RC)"

printf 'a\nlogger.info("reset for %%s token %%s", email, token)\n' >plain.txt
run "$CL"
has_line "a log line that adds a token is a secrets match" "plain.txt:2${TAB}secrets"
git checkout -q -- plain.txt

mkdir -p notes
printf 'import os\n\nx = eval(y)\n' >notes/handler.py
run "$CL"
has_line "an untracked file is read in full: its line 3 is matched" "notes/handler.py:3${TAB}input-handling"

/usr/bin/sed -i '' '/login_required/d' views.py
run "$CL"
has_line "removing a login check reports weakened-control at the line where it was" "views.py:2${TAB}weakened-control"
lacks_line "a removed line is not reported under its own area" "views.py:2${TAB}authentication"

/usr/bin/sed -i '' 's/  # nosec//' tool.py
run "$CL"
lacks_line "removing a nosec comment is not weakened-control" "tool.py:1${TAB}weakened-control"

git rm -q perms.py
run "$CL"
has_line "a deleted file with an admin check reports weakened-control at line 0" "perms.py:0${TAB}weakened-control"

printf 'line1\nline2\nline3\nline4\nline5\nline6\nline7\nline8\nline9\nresult = eval(expr)\n' >plain.txt
run "$CL"
has_line "added lines carry their line number in the new file" "plain.txt:10${TAB}input-handling"

mkdir -p auth
printf 'pass\000word = "x"\nsubprocess.run(cmd)\n' >auth/blob.bin
run "$CL"
has_line "a binary file is matched by name" "auth/blob.bin:0${TAB}authentication"
case $OUT in *"auth/blob.bin:1"* | *"auth/blob.bin:2"*) bad "a binary file's content is not scanned" "$OUT" ;; *) ok ;; esac

printf 'eval(x)\n' >'my file.py'
printf 'eval(x)\n' >"$(printf 'new\nline.py')"
printf 'eval(x)\n' >"$(printf 'esc\033[31m.py')"
run "$CL"
has_line "a name with a space is read and printed as is" "my file.py:1${TAB}input-handling"
has_line "a name with a newline is read and printed quoted" "\"new\\nline.py\":1${TAB}input-handling"
has_line "a name with an escape character is read and printed quoted" "\"esc\\033[31m.py\":1${TAB}input-handling"
case $OUT in *$'\033'*) bad "no raw escape character reaches the output" ;; *) ok ;; esac

ln -s /etc/hosts linked.py
run "$CL"
case $OUT in *"linked.py:1"*) bad "an untracked symbolic link is not followed" "$OUT" ;; *) ok ;; esac

# repository settings cannot make closer-look run a program, because it
# calls git only through git-read; plain git is shown to run each one first
M=$T/marks
mkdir -p "$M"
marker_script() { # path marker
	printf '#!/bin/sh\ntouch "%s"\ncat\nexit 0\n' "$2" >"$1"
	chmod +x "$1"
}
git init -q --bare "$T/o3.git"
git clone -q "$T/o3.git" "$T/p3" 2>/dev/null
cd "$T/p3" || exit 1
printf 'same\n' >c.txt
printf 'one\n' >m.txt
printf '*.txt filter=planted diff=planted\n' >.gitattributes
git add .
git commit -qm base
git push -q origin main 2>/dev/null
git remote set-head origin main >/dev/null
git checkout -qb work
printf 'two\n' >m.txt
marker_script "$T/p-clean.sh" "$M/clean"
marker_script "$T/p-textconv.sh" "$M/textconv"
marker_script "$T/p-fsmon.sh" "$M/fsmonitor"
git config filter.planted.clean "$T/p-clean.sh"
git config diff.planted.textconv "$T/p-textconv.sh"
git config core.fsmonitor "$T/p-fsmon.sh"
sleep 1
touch c.txt
git status --porcelain >/dev/null 2>&1
git diff -U0 >/dev/null 2>&1
[ -e "$M/clean" ] && [ -e "$M/textconv" ] && [ -e "$M/fsmonitor" ] && ok || bad "setup: plain git runs the planted clean filter, textconv and fsmonitor" "$(ls "$M")"
rm -f "$M"/*
sleep 1
touch c.txt
run "$CL"
[ "$OUT" = NONE ] && [ "$RC" = 0 ] && ok || bad "closer-look reads the planted repository" "exit $RC: $OUT $ERR"
[ -z "$(ls "$M")" ] && ok || bad "closer-look runs no planted program" "$(ls "$M")"

# a submodule pointer change, and an untracked nested repository
git init -q "$T/subsrc"
printf 'v1\n' >"$T/subsrc/s.txt"
git -C "$T/subsrc" add s.txt
git -C "$T/subsrc" commit -qm v1
printf 'v2\n' >"$T/subsrc/s.txt"
git -C "$T/subsrc" commit -qam v2
git init -q --bare "$T/o4.git"
git clone -q "$T/o4.git" "$T/p4" 2>/dev/null
cd "$T/p4" || exit 1
git -c protocol.file.allow=always submodule add -q "$T/subsrc" mod >/dev/null 2>&1
git commit -qm "add mod"
git push -q origin main 2>/dev/null
git remote set-head origin main >/dev/null
git checkout -qb work
git -C mod checkout -q HEAD~1
git add mod
git commit -qm "move mod back"
git init -q nested
printf 'eval(x)\n' >nested/x.py
run "$CL"
[ "$RC" != 2 ] && ok || bad "closer-look handles a submodule change and a nested repository without failing" "exit $RC: $ERR"
case $ERR in *directory*) bad "closer-look does not try to read a directory" "$ERR" ;; *) ok ;; esac
case $OUT in *nested/x.py*) bad "closer-look does not read inside an untracked nested repository" "$OUT" ;; *) ok ;; esac
cd "$T/b" || exit 1

run "$CL" -h
[ "$RC" = 0 ] && ok || bad "-h exits 0"
case $OUT in *"Usage: closer-look [--base <ref>]"*) ok ;; *) bad "-h prints the usage line" "$OUT" ;; esac
run "$CL" --nope
[ "$RC" = 2 ] && ok || bad "an unknown argument exits 2" "$RC"
run "$CL" --base main
[ "$RC" = 1 ] && ok || bad "--base main works" "$RC $ERR"

# a broken pattern file, in a copy of the plugin
mkdir -p "$T/plugin/scripts" "$T/plugin/lib"
cp "$ROOT/scripts/git-read" "$ROOT/scripts/change-scope" "$ROOT/scripts/closer-look" "$T/plugin/scripts/"
printf 'input-handling\t(unclosed\n' >"$T/plugin/lib/closer-look-patterns.txt"
run "$T/plugin/scripts/closer-look"
[ "$RC" = 2 ] && ok || bad "an invalid regex in the pattern file exits 2" "$RC $OUT"
case $ERR in *"not a valid extended regex"*) ok ;; *) bad "the invalid-regex message names the problem" "$ERR" ;; esac
printf 'no tab here\n' >"$T/plugin/lib/closer-look-patterns.txt"
run "$T/plugin/scripts/closer-look"
[ "$RC" = 2 ] && ok || bad "a pattern line without a tab exits 2" "$RC"
rm "$T/plugin/lib/closer-look-patterns.txt"
run "$T/plugin/scripts/closer-look"
[ "$RC" = 2 ] && ok || bad "a missing pattern file exits 2" "$RC"

mkdir "$T/emptybin"
run env PATH="$T/emptybin" /bin/bash "$CL"
[ "$RC" = 127 ] && ok || bad "it exits 127 when git is not installed" "$RC"

printf '%s passed, %s failed\n' "$pass" "$fail"
[ $fail -eq 0 ]
