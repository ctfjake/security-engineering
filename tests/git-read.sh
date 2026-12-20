#!/bin/bash
# tests/git-read.sh: tests for scripts/git-read in throwaway repositories.
# Covers the allowed commands, the refusal list in docs/spec.md section 12
# (git -c, --output, --ext-diff and friends), and that repository settings
# cannot make git run a program. Each "cannot run" case first shows that
# plain git does run the planted program, so the case proves something.
# Usage: tests/git-read.sh   Exit code: 0 when every case passes, 1 otherwise.

export LC_ALL=C
exec </dev/null # nothing a test starts may wait on the terminal
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
GR=$here/../scripts/git-read
T=$(mktemp -d "${TMPDIR:-/tmp}/git-read-test.XXXXXX") || exit 1
T=$(CDPATH= cd -- "$T" && pwd -P)
trap 'rm -rf "$T"' EXIT
export HOME=$T
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
printf '[user]\n\tname = Test\n\temail = test@example.invalid\n[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n[tag]\n\tgpgsign = false\n' >"$T/.gitconfig"

pass=0
fail=0
ok() { pass=$((pass + 1)); }
bad() {
	fail=$((fail + 1))
	printf 'FAIL: %s\n' "$1"
	[ -n "${2-}" ] && printf '      %s\n' "$2"
	return 0
}
run() { # command... -> OUT ERR RC
	"$@" >"$T/out" 2>"$T/err"
	RC=$?
	OUT=$(cat "$T/out")
	ERR=$(cat "$T/err")
}
expect_rc() { # name rc
	[ "$RC" = "$2" ] && ok || bad "$1" "exit $RC, wanted $2; stderr: $ERR"
}
expect_out() { # name substring
	case $OUT in *"$2"*) ok ;; *) bad "$1" "output lacks \"$2\": $OUT" ;; esac
}
refused() { # name args...: exit 2 with a refusal message
	local name=$1
	shift
	run "$GR" "$@"
	if [ "$RC" = 2 ] && case $ERR in *refused*) true ;; *) false ;; esac; then ok; else bad "$name" "exit $RC; stderr: $ERR"; fi
}
marker_script() { # path marker: a program that leaves a marker file
	printf '#!/bin/sh\ntouch "%s"\ncat\nexit 0\n' "$2" >"$1"
	chmod +x "$1"
}

R=$T/repo
git init -q "$R"
cd "$R" || exit 1
printf 'one\ntwo\n' >a.txt
git add a.txt
git commit -qm first
printf 'one\ntwo\nthree\n' >a.txt
git commit -qam second
printf 'one\ntwo\nthree\nfour\n' >a.txt

# --- allowed commands ---
run "$GR" -h
expect_rc "-h exits 0" 0
expect_out "-h prints the usage line" "Usage: git-read <diff|log|show|status|merge-base>"
run "$GR"
expect_rc "no arguments is a usage error" 2
run "$GR" status --porcelain
expect_rc "status --porcelain runs" 0
expect_out "status shows the modified file" " M a.txt"
run "$GR" diff
expect_out "diff shows the added line" "+four"
run "$GR" diff -U0 HEAD~1 -- a.txt
expect_out "diff -U0 with a revision and a path runs" "+three"
run "$GR" log --oneline -n 1
expect_out "log --oneline -n 1 shows the latest subject" "second"
run "$GR" log -1 --format=%s
[ "$OUT" = second ] && ok || bad "log -1 --format=%s prints only the subject" "$OUT"
run "$GR" show --stat HEAD
expect_out "show --stat runs" "a.txt"
run "$GR" merge-base HEAD HEAD~1
[ "$OUT" = "$(git rev-parse HEAD~1)" ] && ok || bad "merge-base prints the common commit" "$OUT"
run "$GR" merge-base --is-ancestor HEAD HEAD~1
expect_rc "merge-base --is-ancestor answers no with exit 1" 1
run "$GR" log HEAD..nonexistent-branch
expect_rc "a git error (unknown revision) exits 2" 2
"$GR" diff --name-only -z >"$T/z"
[ "$(od -An -c "$T/z" | tr -d ' \n')" = 'a.txt\0' ] && ok || bad "diff --name-only -z keeps the NUL separator" "$(od -c "$T/z")"

# --- refusals (docs/spec.md section 12, plus abbreviations and look-alikes) ---
refused "git -c is refused" -c core.pager=cat diff
refused "a git global option before the command is refused" --no-pager diff
for c in push fetch pull clone config checkout commit reset rev-parse ls-files grep apply am rebase; do
	refused "git $c is refused" "$c"
done
run "$GR" diff --output="$T/written"
expect_rc "diff --output is refused" 2
[ ! -e "$T/written" ] && ok || bad "diff --output never wrote its file"
run "$GR" diff --outp="$T/written2"
expect_rc "an abbreviated --outp is refused" 2
[ ! -e "$T/written2" ] && ok || bad "abbreviated --outp never wrote its file"
refused "log --output is refused" log --output="$T/written3"
refused "diff --ext-diff is refused" diff --ext-diff
refused "an abbreviated --ext is refused" diff --ext
refused "diff --textconv is refused" diff --textconv
refused "diff --no-index is refused" diff --no-index a.txt a.txt
refused "diff -c (combined) is refused" diff -c
refused "diff --color=always is refused" diff --color=always
refused "log --show-signature is refused" log --show-signature
refused "log --format with %G is refused" log --format=%G?
refused "log --pretty=format: with %GS is refused" log --pretty=format:%GS
refused "a named format from config is refused" log --format=evil
refused "status -v (shows a diff) is refused" status -v
refused "log -n with a non-number is refused" log -n x
refused "log --max-count with a non-number is refused" log --max-count=abc
refused "an absolute path is refused" diff /etc/passwd
refused "a path after -- that climbs out is refused" diff -- ../outside.txt
refused "a path that climbs out in the middle is refused" show HEAD -- a/../../x
refused "--end-of-options is refused" diff --end-of-options
refused "diff --src-prefix starting with - is refused" diff --src-prefix=-x
[ ! -e "$T/written3" ] && ok || bad "log --output never wrote its file"
printf 'tilde\n' >'~notes.txt'
printf 'dash\n' >'-dash.txt'
git add -- '~notes.txt' '-dash.txt'
run "$GR" diff --cached --name-only -- '~notes.txt' '-dash.txt'
[ "$OUT" = $'-dash.txt\n~notes.txt' ] && ok || bad "file names starting with ~ or - are allowed after --" "$OUT $ERR"
git rm -q --cached -- '~notes.txt' '-dash.txt'
rm -f -- '~notes.txt' '-dash.txt'

# --- repository settings cannot make git run a program ---
M=$T/marks
mkdir "$M"

# fsmonitor hook
marker_script "$T/fsmon.sh" "$M/fsmonitor"
git config core.fsmonitor "$T/fsmon.sh"
git status --porcelain >/dev/null 2>&1
[ -e "$M/fsmonitor" ] && ok || bad "setup: plain git status runs core.fsmonitor"
rm -f "$M/fsmonitor"
"$GR" status --porcelain >/dev/null 2>&1
"$GR" diff >/dev/null 2>&1
[ ! -e "$M/fsmonitor" ] && ok || bad "git-read status and diff do not run core.fsmonitor"
git config --unset core.fsmonitor

# clean filter, which status and diff run on a file whose timestamp changed
# but whose size did not (git must read it to compare)
marker_script "$T/clean.sh" "$M/clean"
printf 'same\n' >c.txt
git add c.txt
git commit -qm c
printf '*.txt filter=planted\n' >.gitattributes
git config filter.planted.clean "$T/clean.sh"
git config filter.planted.required true
sleep 1
touch c.txt
git status --porcelain >/dev/null 2>&1
[ -e "$M/clean" ] && ok || bad "setup: plain git status runs the clean filter"
rm -f "$M/clean"
sleep 1
touch c.txt
"$GR" status --porcelain >/dev/null 2>&1
"$GR" diff >/dev/null 2>&1
[ ! -e "$M/clean" ] && ok || bad "git-read status and diff do not run a clean filter"
git config --remove-section filter.planted
rm .gitattributes

# textconv driver
marker_script "$T/textconv.sh" "$M/textconv"
printf '*.txt diff=planted\n' >.gitattributes
git config diff.planted.textconv "$T/textconv.sh"
git diff >/dev/null 2>&1
[ -e "$M/textconv" ] && ok || bad "setup: plain git diff runs textconv"
rm -f "$M/textconv"
"$GR" diff >/dev/null 2>&1
"$GR" log -p -n 1 >/dev/null 2>&1
"$GR" show HEAD >/dev/null 2>&1
[ ! -e "$M/textconv" ] && ok || bad "git-read diff, log -p and show do not run textconv"
git config --remove-section diff.planted
rm .gitattributes

# diff.external
marker_script "$T/extdiff.sh" "$M/extdiff"
git config diff.external "$T/extdiff.sh"
git diff >/dev/null 2>&1
[ -e "$M/extdiff" ] && ok || bad "setup: plain git diff runs diff.external"
rm -f "$M/extdiff"
"$GR" diff >/dev/null 2>&1
"$GR" show HEAD >/dev/null 2>&1
[ ! -e "$M/extdiff" ] && ok || bad "git-read diff and show do not run diff.external"
GIT_EXTERNAL_DIFF=$T/extdiff.sh "$GR" diff >/dev/null 2>&1
[ ! -e "$M/extdiff" ] && ok || bad "git-read ignores GIT_EXTERNAL_DIFF from the caller"
git config --unset diff.external

# gpg via log.showSignature, format.pretty with %G, and a commit carrying a signature
marker_script "$T/gpg.sh" "$M/gpg"
tree=$(git rev-parse 'HEAD^{tree}')
parent=$(git rev-parse HEAD)
signed=$(printf 'tree %s\nparent %s\nauthor T <t@example.invalid> 1700000000 +0000\ncommitter T <t@example.invalid> 1700000000 +0000\ngpgsig -----BEGIN PGP SIGNATURE-----\n \n iQEzBAABCAAdFiEE\n -----END PGP SIGNATURE-----\n\nsigned\n' "$tree" "$parent" | git hash-object -t commit -w --stdin)
git update-ref refs/heads/signed "$signed"
git config gpg.program "$T/gpg.sh"
git config log.showSignature true
git log -n 1 signed >/dev/null 2>&1
[ -e "$M/gpg" ] && ok || bad "setup: plain git log runs gpg.program for log.showSignature"
rm -f "$M/gpg"
"$GR" log -n 1 signed >/dev/null 2>&1
"$GR" show signed >/dev/null 2>&1
[ ! -e "$M/gpg" ] && ok || bad "git-read log and show do not run gpg for log.showSignature"
git config --unset log.showSignature
git config format.pretty 'format:%G? %s'
git log -n 1 signed >/dev/null 2>&1
[ -e "$M/gpg" ] && ok || bad "setup: plain git log runs gpg.program for a %G format.pretty"
rm -f "$M/gpg"
"$GR" log -n 1 signed >/dev/null 2>&1
[ ! -e "$M/gpg" ] && ok || bad "git-read log does not run gpg for a %G format.pretty"
git config --unset format.pretty
git config pretty.evil 'format:%G?'
refused "a pretty alias that would run gpg is refused" log --pretty=evil signed
[ ! -e "$M/gpg" ] && ok || bad "the refused pretty alias never ran gpg"
git config --unset gpg.program

# inherited GIT_CONFIG_PARAMETERS cannot inject settings
GIT_CONFIG_PARAMETERS="'diff.external'='$T/extdiff.sh'" git diff >/dev/null 2>&1
[ -e "$M/extdiff" ] && ok || bad "setup: plain git honours GIT_CONFIG_PARAMETERS"
rm -f "$M/extdiff"
GIT_CONFIG_PARAMETERS="'diff.external'='$T/extdiff.sh'" "$GR" diff >/dev/null 2>&1
[ ! -e "$M/extdiff" ] && ok || bad "git-read ignores GIT_CONFIG_PARAMETERS from the caller"

# a partial clone cannot fetch: the lazy fetch would run an ext:: command
O=$T/origin
git init -q "$O"
printf 'v1\n' >"$O/f.txt"
git -C "$O" add f.txt
git -C "$O" commit -qm v1
git -C "$O" config uploadpack.allowFilter true
git clone -q --no-local --filter=blob:none --no-checkout "file://$O" "$T/partial" 2>/dev/null
printf '#!/bin/sh\ntouch "%s"\nexit 1\n' "$M/fetch" >"$T/fetch.sh"
chmod +x "$T/fetch.sh"
git -C "$T/partial" config remote.origin.url "ext::$T/fetch.sh"
git -C "$T/partial" config protocol.ext.allow always
(cd "$T/partial" && git show HEAD:f.txt >/dev/null 2>&1)
[ -e "$M/fetch" ] && ok || bad "setup: plain git show in a partial clone runs the ext:: fetch command"
rm -f "$M/fetch"
(cd "$T/partial" && "$GR" show HEAD:f.txt >/dev/null 2>&1)
[ ! -e "$M/fetch" ] && ok || bad "git-read show in a partial clone does not fetch"

# a submodule's own config (fsmonitor, clean filter) cannot run a program
SUBSRC=$T/subsrc
git init -q "$SUBSRC"
printf 'same\n' >"$SUBSRC/s.txt"
printf '*.txt filter=subplanted\n' >"$SUBSRC/.gitattributes"
git -C "$SUBSRC" add .
git -C "$SUBSRC" commit -qm sub
SP=$T/super
git init -q "$SP"
git -C "$SP" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1
git -C "$SP" commit -qm "add sub"
marker_script "$T/subfsmon.sh" "$M/subfsmonitor"
marker_script "$T/subclean.sh" "$M/subclean"
git -C "$SP/sub" config core.fsmonitor "$T/subfsmon.sh"
git -C "$SP/sub" config filter.subplanted.clean "$T/subclean.sh"
sleep 1
touch "$SP/sub/s.txt"
(cd "$SP" && git status --porcelain >/dev/null 2>&1)
[ -e "$M/subfsmonitor" ] && [ -e "$M/subclean" ] && ok || bad "setup: plain git status in the parent runs the submodule's fsmonitor and clean filter"
rm -f "$M/subfsmonitor" "$M/subclean"
sleep 1
touch "$SP/sub/s.txt"
(cd "$SP" && "$GR" status --porcelain >/dev/null 2>&1 && "$GR" diff >/dev/null 2>&1)
[ ! -e "$M/subfsmonitor" ] && [ ! -e "$M/subclean" ] && ok || bad "git-read status and diff in the parent do not run a submodule's programs"

# --- output is made safe for a terminal, and other text survives ---
cd "$R" || exit 1
printf 'esc \033[31m red\rcr bell\007 rlo \342\200\256 lri \342\201\246 c1 \302\233 keep caf\303\251 \342\202\254 tab\there\n' >show.txt
git add show.txt
git commit -qm show
"$GR" show HEAD -- show.txt >"$T/shown"
# one byte per token, with spaces around each, so matches cannot straddle bytes
hex=" $(od -An -v -tx1 "$T/shown" | tr -s ' \n' '  ') "
case $hex in *' 1b '* | *' 0d '* | *' 07 '*) bad "git-read removes ESC, CR and BEL" "$hex" ;; *) ok ;; esac
case $hex in *' e2 80 ae '* | *' e2 81 a6 '* | *' c2 9b '*) bad "git-read removes direction controls and C1 controls" "$hex" ;; *) ok ;; esac
case $hex in *' 63 61 66 c3 a9 20 e2 82 ac '*) ok ;; *) bad "git-read keeps other UTF-8 text (café €) intact" "$hex" ;; esac
case $hex in *' 74 61 62 09 68 65 72 65 '*) ok ;; *) bad "git-read keeps tabs" "$hex" ;; esac

# --- git missing ---
mkdir "$T/emptybin"
run env PATH="$T/emptybin" /bin/bash "$GR" status
expect_rc "git-read exits 127 when git is not installed" 127

printf '%s passed, %s failed\n' "$pass" "$fail"
[ $fail -eq 0 ]
