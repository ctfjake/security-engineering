#!/bin/bash
# tests/change-scope.sh: tests for scripts/change-scope in throwaway
# repositories with a local bare "origin". Covers base selection
# (origin/HEAD, origin/main, origin/master, --base, none), committed, staged,
# unstaged and untracked files, renames, deletions, binary files, names with
# spaces, newlines and other bytes (compared byte for byte with git's own
# quoting), EMPTY and TOO-BIG.
# Usage: tests/change-scope.sh   Exit code: 0 when every case passes, 1 otherwise.

export LC_ALL=C
exec </dev/null # nothing a test starts may wait on the terminal
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
CS=$here/../scripts/change-scope
T=$(mktemp -d "${TMPDIR:-/tmp}/change-scope-test.XXXXXX") || exit 1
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
run_in() { # dir command... -> OUT ERR RC, run from dir
	local d=$1
	shift
	(cd "$d" && "$@") >"$T/out" 2>"$T/err"
	RC=$?
	OUT=$(cat "$T/out")
	ERR=$(cat "$T/err")
}
expect_eq() { # name actual expected
	[ "$2" = "$3" ] && ok || bad "$1" "got:
$2
wanted:
$3"
}
short() { git rev-parse --short "$1"; }

# A bare origin with one commit on main, and a clone working on a branch.
git init -q --bare "$T/origin.git"
git clone -q "$T/origin.git" "$T/work" 2>/dev/null
W=$T/work
cd "$W" || exit 1
printf 'base\n' >kept.txt
printf 'gone\n' >removed.txt
printf 'old\n' >renamed-from.txt
printf 'tracked\n' >unstaged.txt
git add .
git commit -qm base
git push -q origin main 2>/dev/null
git remote set-head origin main >/dev/null
BASE=$(short HEAD)
git checkout -qb feature

run "$CS"
expect_eq "a branch with no changes prints the origin/HEAD base and EMPTY" "$OUT" "base: origin/HEAD @ $BASE
EMPTY"
expect_eq "EMPTY exits 0" "$RC" 0
run "$CS" --lines
expect_eq "--lines on a branch with no changes prints lines: 0" "$OUT" "lines: 0"

# committed, staged, unstaged, untracked, deleted and renamed files
printf 'base\nmore\n' >kept.txt
git rm -q removed.txt
git commit -qam "edit and delete"
printf 'new\n' >staged-new.txt
git add staged-new.txt
git mv renamed-from.txt renamed-to.txt
printf 'tracked\nchanged\n' >unstaged.txt
mkdir -p notes
printf 'untracked\n' >notes/untracked.txt
printf 'ignored\n' >ignored.log
printf '*.log\n' >.gitignore
git add .gitignore
run "$CS"
expect_eq "committed, staged, unstaged, untracked, deleted and both rename names are listed; ignored files are not" "$OUT" "base: origin/HEAD @ $BASE
OK
.gitignore
kept.txt
notes/untracked.txt
removed.txt
renamed-from.txt
renamed-to.txt
staged-new.txt
unstaged.txt"
# kept +1, removed -1, renamed-from -1, renamed-to +1, staged-new +1,
# unstaged +1, .gitignore +1, and the one line of the untracked file
run "$CS" --lines
expect_eq "--lines counts added and removed lines, and every line of an untracked file" "$OUT" "lines: 8"
expect_eq "--lines exits 0" "$RC" 0
run "$CS" --base main --lines
expect_eq "--lines works after --base too" "$OUT" "lines: 8"

mkdir -p deep/er
run_in deep/er "$CS"
expect_eq "it gives the same root-relative answer from a subdirectory" "$OUT" "$(cd "$W" && "$CS")"

# the base is the merge-base, not the tip of origin
git checkout -q main
printf 'later\n' >later.txt
git add later.txt
git commit -qm later
git push -q origin main 2>/dev/null
git checkout -q feature
git fetch -q origin
run "$CS"
case $OUT in "base: origin/HEAD @ $BASE"*) ok ;; *) bad "the base hash is the merge-base even when origin has moved on" "$OUT" ;; esac
case $OUT in *later.txt*) bad "files added on origin after the split are not listed" "$OUT" ;; *) ok ;; esac

# base fallbacks
git remote set-head origin -d
run "$CS"
case $OUT in "base: origin/main @ $BASE"*) ok ;; *) bad "without origin/HEAD the base falls back to origin/main" "$OUT" ;; esac
git update-ref refs/remotes/origin/master refs/remotes/origin/main
git update-ref -d refs/remotes/origin/main
run "$CS"
case $OUT in "base: origin/master @ $BASE"*) ok ;; *) bad "without origin/main the base falls back to origin/master" "$OUT" ;; esac
git update-ref -d refs/remotes/origin/master
run "$CS"
expect_eq "with no origin base at all it exits 2" "$RC" 2
case $ERR in *--base*) ok ;; *) bad "the no-base message says to pass --base" "$ERR" ;; esac
run "$CS" --base main
case $OUT in "base: main @ $BASE"*) ok ;; *) bad "--base main uses the merge-base with main" "$OUT" ;; esac
run "$CS" --base="$BASE"
case $OUT in "base: $BASE @ $BASE"*) ok ;; *) bad "--base=<hash> works" "$OUT" ;; esac
run "$CS" --base HEAD~1
case $OUT in "base: HEAD~1 @ $BASE"*) ok ;; *) bad "--base HEAD~1 works" "$OUT $ERR" ;; esac
run "$CS" --base 'main;id'
expect_eq "--base with a shell character is refused" "$RC" 2
run "$CS" --base -x
expect_eq "--base starting with - is refused" "$RC" 2
run "$CS" --base no-such-branch
expect_eq "--base with an unknown ref exits 2" "$RC" 2
run "$CS" --bogus
expect_eq "an unknown argument exits 2" "$RC" 2
run "$CS" --base
expect_eq "--base without a value exits 2" "$RC" 2
git update-ref refs/remotes/origin/main "$(git rev-parse main)"
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main

# binary files: committed and untracked
git reset -q --hard
git clean -qfd
printf 'a\000b\n' >blob.bin
git add blob.bin
git commit -qm blob
printf 'c\000d\n' >untracked.bin
run "$CS" --base "$BASE"
case $OUT in *"blob.bin	binary"*) ok ;; *) bad "a committed binary file carries the binary suffix" "$OUT" ;; esac
case $OUT in *"untracked.bin	binary"*) ok ;; *) bad "an untracked binary file carries the binary suffix" "$OUT" ;; esac
case $OUT in *"kept.txt	binary"*) bad "a text file has no binary suffix" "$OUT" ;; *) ok ;; esac
rm untracked.bin

# awkward file names, compared byte for byte with git's own quoting
git checkout -qb names "$BASE"
for n in 'sp ace.txt' $'new\nline.txt' $'tab\there.txt' $'caf\303\251-\342\202\254.txt' 'quo"te.txt' 'back\slash.txt' $'esc\033[31m.txt' $'rlo\342\200\256txt.py' $'esc\0331.txt' '-dash.txt'; do
	printf 'x\n' >"./$n"
done
run "$CS" --base "$BASE"
"$CS" --base "$BASE" | sed -n '3,$p' >"$T/mine"
git add -A
git -c core.quotePath=true diff --cached --name-only "$BASE" >"$T/gits"
cmp -s "$T/mine" "$T/gits" && ok || bad "untracked awkward names print exactly as git quotes them" "$(diff "$T/mine" "$T/gits")"
"$CS" --base "$BASE" | sed -n '3,$p' >"$T/mine2"
cmp -s "$T/mine2" "$T/gits" && ok || bad "staged awkward names print exactly as git quotes them" "$(diff "$T/mine2" "$T/gits")"
case $(cat "$T/mine") in *'"new\nline.txt"'*) ok ;; *) bad "a name with a newline prints on one line, quoted" ;; esac
git commit -qm names

# TOO-BIG
git checkout -qb big "$BASE"
i=0
while [ $i -le 100 ]; do
	printf 'x\n' >"many-$i.txt"
	i=$((i + 1))
done
run "$CS" --base "$BASE"
case $OUT in *$'\n'TOO-BIG$'\n'*) ok ;; *) bad "101 changed files is TOO-BIG" "$(printf '%s' "$OUT" | head -3)" ;; esac
rm -f many-*.txt
awk 'BEGIN { for (i = 1; i <= 3000; i++) print "line" }' >lines.txt
run "$CS" --base "$BASE"
case $OUT in *$'\n'OK$'\n'*) ok ;; *) bad "exactly 3000 changed lines is OK" "$(printf '%s' "$OUT" | head -3)" ;; esac
printf 'one more\n' >>lines.txt
run "$CS" --base "$BASE"
case $OUT in *$'\n'TOO-BIG$'\n'*) ok ;; *) bad "3001 changed lines is TOO-BIG" "$(printf '%s' "$OUT" | head -3)" ;; esac
rm lines.txt

# a worktree, where .git is a file
git checkout -q feature
git worktree add -q "$T/wt" -b wt-branch "$BASE" 2>/dev/null
printf 'in worktree\n' >"$T/wt/wt-file.txt"
run_in "$T/wt" "$CS"
case $OUT in *wt-file.txt*) ok ;; *) bad "it works in a git worktree, where .git is a file" "$OUT $ERR" ;; esac

# repository settings cannot make change-scope run a program, because it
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
git diff >/dev/null 2>&1
[ -e "$M/clean" ] && [ -e "$M/textconv" ] && [ -e "$M/fsmonitor" ] && ok || bad "setup: plain git runs the planted clean filter, textconv and fsmonitor" "$(ls "$M")"
rm -f "$M"/*
sleep 1
touch c.txt
run "$CS"
case $OUT in *m.txt*) ok ;; *) bad "change-scope lists the changed file in the planted repository" "$OUT $ERR" ;; esac
[ -z "$(ls "$M")" ] && ok || bad "change-scope runs no planted program" "$(ls "$M")"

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
run "$CS"
case $'\n'"$OUT"$'\n' in *$'\n'mod$'\n'*) ok ;; *) bad "a submodule pointer change lists the submodule path" "$OUT $ERR" ;; esac
case $'\n'"$OUT"$'\n' in *$'\n'nested/$'\n'*) ok ;; *) bad "an untracked nested repository is listed once, as nested/" "$OUT $ERR" ;; esac
case $OUT in *nested/x.py*) bad "files inside an untracked nested repository are not listed" "$OUT" ;; *) ok ;; esac
[ "$RC" = 0 ] && [ -z "$ERR" ] && ok || bad "change-scope handles both without errors" "exit $RC: $ERR"
cd "$W" || exit 1

# usage, outside a repository, git missing
run "$CS" -h
expect_eq "-h exits 0" "$RC" 0
case $OUT in *"Usage: change-scope [--base <ref>]"*) ok ;; *) bad "-h prints the usage line" "$OUT" ;; esac
case $OUT in *"more than 100 changed files or"*"3000 changed lines"*) ok ;; *) bad "-h states the TOO-BIG thresholds" "$OUT" ;; esac
mkdir "$T/plain"
run_in "$T/plain" "$CS"
expect_eq "outside a git repository it exits 2" "$RC" 2
mkdir "$T/emptybin"
run env PATH="$T/emptybin" /bin/bash "$CS"
expect_eq "it exits 127 when git is not installed" "$RC" 127

printf '%s passed, %s failed\n' "$pass" "$fail"
[ $fail -eq 0 ]
