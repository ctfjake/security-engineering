#!/bin/bash
# Tests for scripts/finalize.
#
# Usage: /bin/bash tests/finalize.sh
#
# Each case runs finalize from a temporary plugin folder (copies of finalize,
# md2html, git-read, search and list-files, stub change-scope and closer-look
# scripts that print what tests/fixtures/... sets up, and the fixture secret
# patterns), with HOME set to a temporary folder, so the real ~/.security is
# never touched. The fake repository is a git copy of
# tests/fixtures/finalize/repo on branch main, plus a branch fix/dates whose
# one commit changes api/lib/dates.ts.
#
# Prints one FAIL block per failing case. Exits 0 when every case passes,
# 1 when any fails.

set -u
LC_ALL=C
export LC_ALL
HERE=$(cd "$(dirname "$0")" && pwd -P)
ROOT=$(cd "$HERE/.." && pwd -P)
FIX=$HERE/fixtures/finalize
TMP=$(mktemp -d "${TMPDIR:-/tmp}/finalize-tests.XXXXXX") || exit 2
trap 'rm -rf "$TMP"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
TODAY=$(date +%Y-%m-%d)
TAB=$(printf '\t')
NL='
'

# ---- a temporary plugin folder with stub helpers
PLUG=$TMP/plugin
mkdir -p "$PLUG/scripts" "$PLUG/lib" "$PLUG/.claude-plugin" "$PLUG/stub"
cp "$ROOT/scripts/finalize" "$ROOT/scripts/md2html" "$ROOT/scripts/git-read" "$ROOT/scripts/search" "$ROOT/scripts/list-files" "$PLUG/scripts/"
cp "$FIX/secret-patterns.txt" "$PLUG/lib/secret-patterns.txt"
printf '{\n  "name": "security-engineering",\n  "version": "0.1.0"\n}\n' > "$PLUG/.claude-plugin/plugin.json"
for s in change-scope closer-look; do
  printf '#!/bin/bash\nd=%s\npwd -P > "$d/%s.cwd"\nprintf "%%s\\n" "$*" > "$d/%s.args"\ncat "$d/%s.out"\nexit "$(cat "$d/%s.rc")"\n' \
    "$PLUG/stub" "$s" "$s" "$s" "$s" > "$PLUG/scripts/$s"
done
# No execute bit on any script in the test plugin, and finalize is started as
# /bin/bash with its path, the way the helper starts it. finalize must start
# its own siblings (change-scope, closer-look, search, git-read, md2html) the
# same way, so the whole run has to work with no executable file anywhere.
# This is the copied, unpacked or synced install an engineer really gets, and
# the only way to catch a sibling call that quietly needs an execute bit.
chmod a-x "$PLUG/scripts/"*
[ -z "$(find "$PLUG/scripts" -type f -perm +111)" ] || { echo "FAIL  the test plugin still holds an executable script"; exit 1; }
FIN=$PLUG/scripts/finalize

# ---- the repository: the fixture files committed on main, and fix/dates
cp -R "$FIX/repo" "$TMP/repo"
REPO=$(cd "$TMP/repo" && pwd -P)
g() { HOME=$TMP XDG_CONFIG_HOME= git -C "$REPO" -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
g init -q && g symbolic-ref HEAD refs/heads/main && g add -A && g commit -qm fixture || exit 2
g checkout -q -b fix/dates && printf '// the range is capped\n' >> "$REPO/api/lib/dates.ts" && g commit -qam "cap the range" || exit 2
FIXH=$(g rev-parse --short=7 HEAD)
g checkout -q main || exit 2
g branch done/merged || exit 2
DATES_LINE="Other branches: fix/dates changes api/lib/dates.ts (commit $FIXH, not merged into main)."

scope() { printf '%s\n' "$@" > "$PLUG/stub/change-scope.out"; echo 0 > "$PLUG/stub/change-scope.rc"; }
closer() { printf '%s\n' "$@" > "$PLUG/stub/closer-look.out"; echo "${CLOSER_RC:-1}" > "$PLUG/stub/closer-look.rc"; }
lantern_helpers() {
  scope 'base: origin/main @ 3f2a9c1' OK api/invoices/export.ts api/invoices/csv.ts api/middleware/roles.ts db/migrations/0042_export_jobs.sql
  closer MATCHES "api/invoices/export.ts:39${TAB}authorization" "api/middleware/roles.ts:0${TAB}authorization" "db/migrations/0042_export_jobs.sql:0${TAB}data stores"
}

# ---- case lifecycle
NCASE=0
NFAIL=0
start() { # start "<what the case shows>" [draft file]
  CASE=$1
  REASONS=
  NCASE=$((NCASE + 1))
  H=$TMP/home$NCASE
  RUN=20261219-120000-case$NCASE-ab12
  ST=$H/.security/staging/$RUN
  mkdir -p "$ST"
  chmod 700 "$H/.security"
  printf 'repo_root=%s\nrepo_name=lantern\ncreated=2026-12-19T12:00:00\n' "$REPO" > "$ST/meta"
  printf 'Round 1: 1: billing managers may export.\n\nRound 2: 2: the export runs on the\npublic API, behind no VPN.\n' > "$ST/answers.md"
  printf 'Review this design.\n\nExports: admins and billing managers download an organization'"'"'s invoices as CSV.\n' > "$ST/request.md"
  cp "${2:-$FIX/lantern-review.md}" "$ST/draft.md"
  lantern_helpers
}
edit() { sed -e "$1" "$ST/draft.md" > "$ST/draft.tmp" && mv "$ST/draft.tmp" "$ST/draft.md"; }
# plan_scope <whole-codebase|change>: the plan look wrote, whose Run: line
# tells finalize what the run covers.
plan_scope() {
  printf '**Plan:** %s review of lantern.\n\nRun: %s · Mode: review · Scope: %s · Packs: none · Reviewers: access-data · Questions: 0 · Round: 1 · Staging: %s\n' \
    "$1" "$RUN" "$1" "$ST" > "$ST/plan.md"
}
run() { # run [run-id]
  rm -rf "$TMP/snap"
  cp -R "$ST" "$TMP/snap" 2> /dev/null
  OUT=$(HOME=$H /bin/bash "$FIN" "${1:-$RUN}" 2>&1)
  RC=$?
}
finish() {
  if [ -n "$REASONS" ]; then
    NFAIL=$((NFAIL + 1))
    printf 'FAIL: %s\n%s' "$CASE" "$REASONS"
    printf '    output:\n%s\n' "$(printf '%s\n' "$OUT" | sed 's/^/      /')"
  fi
}

# ---- assertions
bad() { REASONS="$REASONS    $1$NL"; }
rc() { [ "$RC" = "$1" ] || bad "exit code $RC, wanted $1"; }
has() { case $OUT in *"$1"*) ;; *) bad "output lacks: $1" ;; esac; }
lacks() { case $OUT in *"$1"*) bad "output has: $1" ;; esac; }
file_has() { grep -qF -- "$2" "$1" 2> /dev/null || bad "$(basename "$1") lacks: $2"; }
file_lacks() { if grep -qF -- "$2" "$1" 2> /dev/null; then bad "$(basename "$1") has: $2"; fi; }
dest() { echo "$H/.security/runs/lantern/$TODAY-${1:-invoice-export}"; }
nothing_saved() {
  [ -z "$(find "$H/.security/runs" -type f 2> /dev/null)" ] || bad "a file was saved under runs/"
  diff -r "$TMP/snap" "$ST" > /dev/null 2>&1 || bad "the staging folder changed"
}
fails_with() { rc 1; has "FAIL$NL"; has "$1"; nothing_saved; }
refused() { rc 2; has "refused: $1"; nothing_saved; }
passes() { rc 0; has "PASS$NL"; [ -f "$(dest "${1:-invoice-export}")/report.html" ] || bad "no report.html saved"; }
# want reads the exact expected output from stdin, with @TODAY@ for the date
# and @DEST@ for $1. Write ~ as it should appear; it is never expanded.
want() { IFS= read -r -d '' WANT; WANT=${WANT%"$NL"}; WANT=${WANT//@TODAY@/$TODAY}; WANT=${WANT//@DEST@/${1:-}}; }
same() { [ "$OUT" = "$WANT" ] || bad "output differs from the expected text:$NL$(diff <(printf '%s\n' "$WANT") <(printf '%s\n' "$OUT") | sed 's/^/      /')"; }

# answers_line: what the first Assumptions line quotes, built from
# answers.md: each round, its lines joined by spaces, or "none" without it.
answers_line() {
  if [ ! -f "$ST/answers.md" ]; then echo 'none, so every best guess was used.'; return; fi
  awk 'function flush() { if (cur != "") out = out (out == "" ? "" : " then ") "\"" cur "\"" }
    /^Round [0-9]+:/ { flush(); cur = $0; sub(/^Round [0-9]+:[ \t]*/, "", cur); next }
    NF { cur = cur " " $0 }
    END { flush(); print out }' "$ST/answers.md"
}

# gen <mode> <verdict> <ratings: "-" or "3x2,1x1"> writes a minimal draft.
# MISSING=1 adds a "- Missing:" line; CLEARED sets Checked and cleared; WHERE
# and PROOF set Where: and Proof:; TITLE, WHY, FIX and DONE set every
# finding's title, Why it matters:, Fix: and Done when:; SEARCHED, OTHER and
# YOUDO add a Searched:, Other branches: or You do: line; STATUS sets
# change-scope's status (EMPTY lists no changed files).
gen() {
  {
    printf -- '---\nmode: %s\ntopic: table-case\nverdict: %s\ninjection: %s\n---\n\n' "$1" "$2" "${INJ:-no}"
    printf '## At a glance\n\nGenerated case.\n\n## What you need to do\n\n'
    if [ "$3" = - ]; then printf 'None.\n\n'; else printf '1. Fix it. Done when: the regression test passes.\n\n'; fi
    printf '## Findings\n\n'
    if [ "$3" = - ]; then printf 'None.\n\n'; fi
    i=0
    for r in $(echo "$3" | tr ',-' '  '); do
      i=$((i + 1))
      imp=${r%x*} lik=${r#*x}
      p=$((imp * lik))
      case $p in 1 | 2) lab=Low ;; 3 | 4) lab=Medium ;; 6) lab=High ;; 9) lab=Critical ;; esac
      printf '### F%d. %s\n\nRating: Impact %d × Likelihood %d = %d (%s)\n' $i "${TITLE:-Generated finding $i}" "$imp" "$lik" $p "$lab"
      printf 'Reason: Impact %d because of a fact; Likelihood %d because of a fact; would drop if a fact changed.\n' "$imp" "$lik"
      printf 'Where: %s\nProof: %s\n' "${WHERE:-api/invoices/export.ts:39}" "${PROOF:-\`const orgId = req.params.orgId;\`}"
      [ -n "${SEARCHED:-}" ] && printf 'Searched: %s\n' "$SEARCHED"
      [ -n "${OTHER:-}" ] && printf '%s\n' "$OTHER"
      printf 'Why it matters: %s\nFix: %s\n' "${WHY:-harm.}" "${FIX:-a fix.}"
      [ -n "${YOUDO:-}" ] && printf '%s\n' "$YOUDO"
      printf 'Done when: %s\n\n' "${DONE:-a test passes.}"
    done
    printf '## Checked and cleared\n\n%s\n\n' "${CLEARED:-None.}"
    printf '## Assumptions\n\n- Your answers: %s\n' "$(answers_line)"
    if [ "${MISSING:-0}" = 1 ]; then printf -- '- Missing: who may call the route.\n'; fi
    printf '\n## Sources read\n\n- api/invoices/export.ts\n- Not read: none.\n'
  } > "$ST/draft.md"
  if [ "${STATUS:-OK}" = EMPTY ]; then scope 'base: origin/main @ 3f2a9c1' EMPTY
  else scope 'base: origin/main @ 3f2a9c1' "${STATUS:-OK}" api/invoices/export.ts; fi
  closer NONE
}

# ======================================================================
# A clean change review
# ======================================================================
start "a clean change review prints PASS and exactly the terminal summary: one block per finding, the first Where: place, no actions"
run
want << 'EOF'
PASS
**CHANGES NEEDED** · 1 High · 1 Medium · 0 Low
Finding these before merging is the point. The security team expects them.

**1 · High** · Cross-organization invoice export
`api/invoices/export.ts:39`
Done when: the test `export rejects another org's id` fails before the fix and passes after.

**2 · Medium** · CSV formula injection
`api/invoices/csv.ts:19`
Done when: a test exporting an invoice named `=HYPERLINK("x")` shows the cell as text.

**Report:** `~/.security/runs/lantern/@TODAY@-invoice-export/report.html`
**Next:** say "fix finding 1".
EOF
rc 0
same
finish

start "a passing run saves report.md and report.html and removes the staging folder"
run
D=$(dest)
passes
[ -f "$D/report.md" ] || bad "no report.md"
[ ! -e "$ST" ] || bad "staging folder still there"
[ "$(ls "$D" | tr '\n' ' ')" = "report.html report.md " ] || bad "unexpected files: $(ls "$D")"
finish

start "report.md gets the title, the banner fields and the footer, and loses the guidance comments"
run
M=$(dest)/report.md
file_has "$M" "# Change review: invoice-export"
file_has "$M" "verdict: CHANGES NEEDED"
file_has "$M" "base: origin/main @ 3f2a9c1"
file_has "$M" "counts: 1 High, 1 Medium, 0 Low"
file_has "$M" "**Talk to the security team before merging.** Message ready to send: \"Change review of lantern (invoice-export): CHANGES NEEDED, 1 High, 1 Medium, 0 Low. Report: ~/.security/runs/lantern/$TODAY-invoice-export/report.md\""
file_has "$M" "Pull request line: \`Security self-check: change review, CHANGES NEEDED, $TODAY, skill 0.1.0. Advice, not sign-off.\`"
file_has "$M" "Think this is wrong? Add the missing fact and run it again, or tell the security team."
file_has "$M" "Advice, not sign-off."
file_lacks "$M" "<!--"
file_lacks "$M" "Confidential"
file_lacks "$M" "guard"
finish

start "report.html has the CSP meta and no script, link, image or other outside resource"
run
P=$(dest)/report.html
file_has "$P" "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'\">"
for s in "<script" "<SCRIPT" "href=" "src=" "url(" "@import" "<link" "<base" "<img" "<iframe" "<object"; do file_lacks "$P" "$s"; done
file_has "$P" "&quot;https://example.test/?d=&quot;&amp;A1"
finish

start "change-scope and closer-look run from repo_root with no --base by default"
run
[ "$(cat "$PLUG/stub/change-scope.cwd")" = "$REPO" ] || bad "change-scope ran in $(cat "$PLUG/stub/change-scope.cwd")"
[ "$(cat "$PLUG/stub/closer-look.cwd")" = "$REPO" ] || bad "closer-look ran in $(cat "$PLUG/stub/closer-look.cwd")"
[ -z "$(cat "$PLUG/stub/change-scope.args")" ] || bad "change-scope got arguments"
finish

start "a base: line in the front matter is passed to both helpers as --base"
edit 's/^injection: no$/injection: no\
base: origin\/release-2/'
run
passes
[ "$(cat "$PLUG/stub/change-scope.args")" = "--base origin/release-2" ] || bad "change-scope args: $(cat "$PLUG/stub/change-scope.args")"
[ "$(cat "$PLUG/stub/closer-look.args")" = "--base origin/release-2" ] || bad "closer-look args: $(cat "$PLUG/stub/closer-look.args")"
finish

start "a second run with the same topic on the same day is saved with -2"
mkdir -p "$(dest)"
run
rc 0
has "**Report:** \`~/.security/runs/lantern/$TODAY-invoice-export-2/report.html\`"
[ -f "$(dest invoice-export-2)/report.md" ] || bad "nothing in the -2 folder"
finish

start "plan.md, answers.md and request.md are not saved, and are removed with the staging folder"
echo "plan" > "$ST/plan.md"
echo "request" > "$ST/request.md"
run
passes
[ ! -e "$ST" ] || bad "staging folder still there"
[ ! -e "$(dest)/plan.md" ] || bad "plan.md was saved"
finish

# ======================================================================
# Summary variants and near-misses
# ======================================================================
start "a NO BLOCKERS review has no expects-these line and no talk-to-the-security-team line"
gen review "NO BLOCKERS" 1x1
run
want << 'EOF'
PASS
**NO BLOCKERS** · 0 High · 0 Medium · 1 Low

**1 · Low** · Generated finding 1
`api/invoices/export.ts:39`
Done when: a test passes.

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** say "fix finding 1".
EOF
same
D=$(dest table-case)
file_lacks "$D/report.md" "Talk to the security team"
file_has "$D/report.md" "Security self-check: change review, NO BLOCKERS, $TODAY, skill 0.1.0. Advice, not sign-off."
finish

start "injection: yes changes the Next line to the clean-chat line with the absolute report.md path, and adds a warning"
edit 's/^injection: no$/injection: yes/'
run
D=$(dest)
want "$D" << 'EOF'
PASS
**CHANGES NEEDED** · 1 High · 1 Medium · 0 Low
Finding these before merging is the point. The security team expects them.

**1 · High** · Cross-organization invoice export
`api/invoices/export.ts:39`
Done when: the test `export rejects another org's id` fails before the fix and passes after.

**2 · Medium** · CSV formula injection
`api/invoices/csv.ts:19`
Done when: a test exporting an invoice named `=HYPERLINK("x")` shows the cell as text.

**Report:** `~/.security/runs/lantern/@TODAY@-invoice-export/report.html`
**Next:** this chat now holds text that tried to instruct AI assistants. Fix it in a clean chat: run `/clear`, then say `/security fix 1 @DEST@/report.md`.
EOF
rc 0
same
file_has "$D/report.md" "**Warning:** something you handed over contained text that tried to instruct AI assistants."
file_has "$D/report.md" "The material contained text that tried to instruct AI assistants."
file_has "$D/report.html" '<p class="warn">'
finish

start "injection: yes with no findings says to run /clear"
INJ=yes gen review "NO BLOCKERS" -
run
want << 'EOF'
PASS
**NO BLOCKERS** · 0 High · 0 Medium · 0 Low

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** this chat now holds text that tried to instruct AI assistants. Run /clear before you do anything else in it.
EOF
rc 0
same
file_has "$(dest table-case)/report.md" "Talk to the security team before merging."
finish

start "footer: a design review with a High finding says to talk to the team before building, not before merging"
gen design "CHANGES NEEDED" 3x2
run
rc 0
file_has "$(dest table-case)/report.md" "**Talk to the security team before you build or ship this.** Message ready to send:"
file_lacks "$(dest table-case)/report.md" "before merging"
finish

start "footer: a threat model with a High finding says to talk to the team before building"
gen threat-model "CHANGES NEEDED" 3x2
run
rc 0
file_has "$(dest table-case)/report.md" "**Talk to the security team before you build or ship this.**"
finish

start "footer: a whole-codebase review (no changed files) with a High finding says to talk to the team about this report"
STATUS=EMPTY gen review "CHANGES NEEDED" 3x2
run
rc 0
file_has "$(dest table-case)/report.md" "**Talk to the security team about this report.**"
file_lacks "$(dest table-case)/report.md" "before merging"
finish

start "scope: a whole-codebase review on a branch with changes is titled and footed as one, not as a change review"
gen review "CHANGES NEEDED" 3x2
plan_scope whole-codebase
run
rc 0
M=$(dest table-case)/report.md
file_has "$M" "# Whole-codebase review: table-case"
file_has "$M" "about: Whole-codebase review · lantern · base origin/main @ 3f2a9c1 · /security 0.1.0"
file_has "$M" "**Talk to the security team about this report.** Message ready to send: \"Whole-codebase review of lantern (table-case):"
file_has "$M" 'Pull request line: `Security self-check: whole-codebase review, CHANGES NEEDED,'
file_lacks "$M" "before merging"
lacks "Finding these before merging"
finish

start "title: a topic that only repeats the label is replaced by the repo name, in the title and in the message"
gen review "CHANGES NEEDED" 3x2
edit 's/^topic: table-case$/topic: whole-codebase/'
plan_scope whole-codebase
run
rc 0
M=$(dest whole-codebase)/report.md
file_has "$M" "# Whole-codebase review: lantern"
file_lacks "$M" "# Whole-codebase review: whole-codebase"
file_has "$M" 'Message ready to send: "Whole-codebase review of lantern: CHANGES NEEDED'
file_lacks "$M" "(whole-codebase)"
finish

start "title: a change review whose topic repeats the label names the repo too"
gen review "CHANGES NEEDED" 3x2
edit 's/^topic: table-case$/topic: change-review/'
plan_scope change
run
rc 0
M=$(dest change-review)/report.md
file_has "$M" "# Change review: lantern"
file_lacks "$M" "# Change review: change-review"
finish

start "title: a topic that says more than the label stays in the title and the message"
gen review "CHANGES NEEDED" 3x2
edit 's/^topic: table-case$/topic: invoice-export/'
plan_scope whole-codebase
run
rc 0
M=$(dest invoice-export)/report.md
file_has "$M" "# Whole-codebase review: invoice-export"
file_has "$M" 'Message ready to send: "Whole-codebase review of lantern (invoice-export): CHANGES NEEDED'
finish

start "scope: Scope: change in the plan keeps the change-review title and the merge line"
gen review "CHANGES NEEDED" 3x2
plan_scope change
run
rc 0
file_has "$(dest table-case)/report.md" "# Change review: table-case"
file_has "$(dest table-case)/report.md" "**Talk to the security team before merging.**"
has "Finding these before merging is the point."
finish

start "no findings gives Next: nothing to fix"
gen design "NO BLOCKERS" -
run
want << 'EOF'
PASS
**NO BLOCKERS** · 0 High · 0 Medium · 0 Low

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** nothing to fix.
EOF
rc 0
same
file_has "$(dest table-case)/report.html" "No findings"
finish

start "a Critical finding is counted on the first summary line and labelled in its block"
gen review "CHANGES NEEDED" 3x3
run
rc 0
has "PASS${NL}**CHANGES NEEDED** · 1 Critical · 0 High · 0 Medium · 0 Low${NL}Finding these before merging is the point. The security team expects them.${NL}${NL}**1 · Critical** · Generated finding 1${NL}"
finish

start "a security brief prints no verdict, the report and the next step, and its pull request line says no verdict"
gen brief none -
run
want << 'EOF'
PASS
**SECURITY BRIEF** · no verdict

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** nothing to fix.
EOF
rc 0
same
file_has "$(dest table-case)/report.md" "Security self-check: security brief, no verdict, $TODAY"
finish

start "a security brief with red flags still prints only no verdict, the report and the next step"
gen brief none 3x2
run
want << 'EOF'
PASS
**SECURITY BRIEF** · no verdict

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** say "fix finding 1".
EOF
rc 0
same
finish

start "triage: CONFIRMED prints the verdict in bold, then the finding block, with no merge line (triage is not a change review)"
gen triage CONFIRMED 3x2
run
want << 'EOF'
PASS
**CONFIRMED** · 1 High · 0 Medium · 0 Low

**1 · High** · Generated finding 1
`api/invoices/export.ts:39`
Done when: a test passes.

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** say "fix finding 1".
EOF
rc 0
same
finish

start "triage: FIXED SINCE prints the whole verdict in bold and no blocks"
gen triage "FIXED SINCE 3f2a9c1" -
run
rc 0
has "PASS${NL}**FIXED SINCE 3f2a9c1** · 0 High · 0 Medium · 0 Low${NL}${NL}**Report:** "
finish

start "more than 8 findings: the first 8 get blocks, then one line counts the rest"
gen review "NO BLOCKERS" 1x1,1x1,1x1,1x1,1x1,1x1,1x1,1x1,1x1,1x1
run
WANT="PASS${NL}**NO BLOCKERS** · 0 High · 0 Medium · 10 Low"
for i in 1 2 3 4 5 6 7 8; do
  WANT="$WANT${NL}${NL}**$i · Low** · Generated finding $i${NL}\`api/invoices/export.ts:39\`${NL}Done when: a test passes."
done
WANT="$WANT${NL}${NL}+2 more in the report.${NL}${NL}**Report:** \`~/.security/runs/lantern/$TODAY-table-case/report.html\`${NL}**Next:** say \"fix finding 1\"."
rc 0
same
file_has "$(dest table-case)/report.md" "### F10. Generated finding 10"
finish

start "a long title is cut to 90 characters and a long Done when to 160, at a word boundary, counting characters, not bytes"
IFS= read -r TITLE_LONG << 'EOF'
Naïve café export trusts the org IDs in the URL × the role check, so any admin reads every résumé and invoice
EOF
IFS= read -r DONE_LONG << 'EOF'
an export for another org's ID returns 404 × every role, the café and résumé fields stay escaped, and the test `export rejects another org's id` fails before the fix and passes after, in CI too
EOF
TITLE=$TITLE_LONG DONE=$DONE_LONG gen design CONDITIONS 2x2
run
want << 'EOF'
PASS
**CONDITIONS** · 0 High · 1 Medium · 0 Low

**1 · Medium** · Naïve café export trusts the org IDs in the URL × the role check, so any admin reads…
`api/invoices/export.ts:39`
Done when: an export for another org's ID returns 404 × every role, the café and résumé fields stay escaped, and the test `export rejects another org's id` fails before…

**Report:** `~/.security/runs/lantern/@TODAY@-table-case/report.html`
**Next:** say "fix finding 1".
EOF
rc 0
same
file_has "$(dest table-case)/report.md" "### F1. $TITLE_LONG"
file_has "$(dest table-case)/report.md" "Done when: $DONE_LONG"
finish

start "a title cut inside a \`code span\` is cut before the span, so its backtick cannot swallow the next line"
TITLE='Export trusts the org ID in the URL, so any admin of any org can call `export(org, range, format, locale)` today' gen design CONDITIONS 2x2
run
rc 0
has "${NL}**1 · Medium** · Export trusts the org ID in the URL, so any admin of any org can call…${NL}"
finish

start "order: a finding rated above the one before it fails, naming both"
gen review "CHANGES NEEDED" 1x1,3x2
run
fails_with "findings: F2 is High but comes after F1, which is Low; put findings highest rating first (Critical, High, Medium, Low) and number them F1, F2, F3... in that order."
finish

start "order (near-miss): two findings with the same label pass in either product order"
gen design CONDITIONS 3x1,2x2
run
rc 0
finish

# ======================================================================
# The verdict mapping table (spec section 6), for every review-family mode
# ======================================================================
while IFS='|' read -r ratings verdict missing expect; do
  case $ratings in '' | '#'*) continue ;; esac
  for mode in review design threat-model; do
    start "verdict table: $mode, ratings $ratings, verdict $verdict, missing lines $missing: $expect"
    MISSING=$missing gen "$mode" "$verdict" "$ratings"
    run
    if [ "$expect" = pass ]; then rc 0; else fails_with "verdict: "; fi
    finish
  done
done << 'EOF'
# ratings|verdict|Missing lines|expected
-|NO BLOCKERS|0|pass
1x2|NO BLOCKERS|0|pass
1x2|CONDITIONS|0|fail
2x2|CONDITIONS|0|pass
2x2|NO BLOCKERS|0|fail
2x2|CHANGES NEEDED|0|fail
3x1|CONDITIONS|0|pass
3x2|CHANGES NEEDED|0|pass
3x2|CONDITIONS|0|fail
3x2|NO BLOCKERS|0|fail
3x3|CHANGES NEEDED|0|pass
3x3|CONDITIONS|0|fail
3x2|NEEDS MORE INFO|1|fail
2x2|NEEDS MORE INFO|1|pass
1x1|NEEDS MORE INFO|1|pass
-|NEEDS MORE INFO|1|pass
1x1|NEEDS MORE INFO|0|fail
3x1,2x1,1x1|CONDITIONS|0|pass
3x2,1x1|CHANGES NEEDED|0|pass
1x1|PASS|0|fail
EOF

start "verdict table: a TOO-BIG change is never NO BLOCKERS"
STATUS=TOO-BIG gen review "NO BLOCKERS" 1x1
run
fails_with "verdict: the highest rating is Low and change-scope says the change is TOO-BIG, so the verdict must be NEEDS MORE INFO"
finish

start "verdict table: a TOO-BIG change may be NEEDS MORE INFO with Missing lines"
STATUS=TOO-BIG MISSING=1 gen review "NEEDS MORE INFO" 1x1
run
rc 0
finish

# ======================================================================
# Triage verdicts (spec section 8) and the brief
# ======================================================================
CONTROL='- The query is parameterized at api/invoices/export.ts:45, so the ID never reaches the SQL text.'
while IFS='|' read -r verdict ratings missing cleared expect tag; do
  case $verdict in '' | '#'*) continue ;; esac
  [ "$cleared" = - ] && cleared=None.
  start "triage: verdict $verdict, ratings $ratings, cleared \"$cleared\": $expect"
  MISSING=$missing CLEARED=$cleared gen triage "$verdict" "$ratings"
  run
  if [ "$expect" = pass ]; then rc 0; else fails_with "$tag"; fi
  finish
done << EOF
# verdict|ratings|Missing lines|Checked and cleared|expected|FAIL tag
CONFIRMED|3x2|0|-|pass|
CONFIRMED|-|0|-|fail|triage: CONFIRMED needs the confirmed finding
FALSE POSITIVE|-|0|$CONTROL|pass|
FALSE POSITIVE|-|0|- The ID is validated upstream.|fail|triage: FALSE POSITIVE needs the control
FALSE POSITIVE|2x2|0|$CONTROL|fail|triage: FALSE POSITIVE leaves nothing to fix
FALSE POSITIVE|-|0|- The query is parameterized at api/invoices/export.ts:99.|fail|where: Checked and cleared cites api/invoices/export.ts:99
NOT REACHABLE|-|0|- Nothing imports toCsv outside api/invoices/export.ts (searched imports and call sites).|pass|
NOT REACHABLE|-|0|-|fail|triage: NOT REACHABLE needs the search
FIXED SINCE 3f2a9c1|-|0|-|pass|
FIXED SINCE main|-|0|-|fail|triage: write the fixing commit as a 7 to 40 character hash
NEEDS MORE INFO|-|1|-|pass|
NEEDS MORE INFO|-|0|-|fail|triage: NEEDS MORE INFO needs
CONDITIONS|-|0|-|fail|triage: a triage verdict must be
EOF

start "triage: CONFIRMED adds the confidential line"
gen triage CONFIRMED 3x2
run
rc 0
file_has "$(dest table-case)/report.md" "**Confidential: share only with the security team.**"
finish

start "brief: a verdict other than none fails"
gen brief CONDITIONS 2x2
run
fails_with 'verdict: a security brief has no verdict; write "verdict: none".'
finish

# ======================================================================
# Sections
# ======================================================================
start "sections: a missing section is named with where it goes"
edit '/^## Sources read/,$d'
run
fails_with 'sections: add the section "## Sources read" after "## Assumptions".'
finish

start "sections: sections out of order fail"
edit 's/^## Checked and cleared$/## TEMP/;s/^## Assumptions$/## Checked and cleared/;s/^## TEMP$/## Assumptions/'
run
fails_with 'sections: move "## Assumptions" after "## Checked and cleared"'
finish

start "sections: a repeated section fails"
printf '\n## Findings\n\nNone.\n' >> "$ST/draft.md"
run
fails_with 'sections: keep one "## Findings" section, not 2.'
finish

start "sections: an empty section fails"
edit '/^- `db\/migrations/d;/^- `api\/middleware/d;/^- Date range input/d'
run
fails_with 'sections: "## Checked and cleared" is empty; write None.'
finish

start "sections: text before the first section fails"
edit 's/^<!-- A realistic.*$/Stray text./'
run
fails_with "sections: line 8 is outside any section"
finish

start "sections: a --- line in the body fails, since finalize adds the footer"
edit 's/^## Checked and cleared$/---\
\
## Checked and cleared/'
run
fails_with 'sections: remove the "---" line'
finish

start "sections: a code block that is never closed fails, naming its line"
edit 's/^## Assumptions$/```\
## Assumptions/'
run
fails_with 'sections: the code block opened on line 53 is never closed'
finish

start "sections: a comment that is never closed fails"
edit 's/^## Assumptions$/<!-- note\
## Assumptions/'
run
fails_with 'sections: the "<!--" comment on line'
finish

start "sections (near-miss): an extra section between the required ones passes"
edit 's/^## Checked and cleared$/## Data flow\
\
Browser to API to database.\
\
## Checked and cleared/'
run
passes
file_has "$(dest)/report.html" "<h2>Data flow</h2>"
finish

# ======================================================================
# Front matter
# ======================================================================
start "front-matter: a draft without front matter fails"
edit '1,6d'
run
fails_with "front-matter: start the draft with a --- line"
finish

start "front-matter: a missing injection line fails"
edit '/^injection:/d'
run
fails_with 'front-matter: add a "injection:" line.'
finish

start "front-matter: injection other than yes or no fails"
edit 's/^injection: no$/injection: maybe/'
run
fails_with "front-matter: injection must be yes or no."
finish

start "front-matter: an unknown field fails"
edit 's/^injection: no$/injection: no\
owner: someone/'
run
fails_with "front-matter: remove the unknown field(s) owner"
finish

start "front-matter: a mode that saves no report fails"
edit 's/^mode: review$/mode: help/'
run
fails_with 'front-matter: mode must be review, design, threat-model, brief or triage, not "help".'
finish

start "front-matter: a base that is not a plain ref fails"
edit 's/^injection: no$/injection: no\
base: --output=x/'
run
fails_with "front-matter: base must be the ref given with --base"
finish

# ======================================================================
# Findings and ratings
# ======================================================================
start "rating: a wrong product is corrected in the message"
edit 's/= 6 (High)/= 5 (High)/'
run
fails_with 'rating: F1 says "Impact 3 × Likelihood 2 = 5 (High)"; 3 × 2 = 6, which is High, so write "Rating: Impact 3 × Likelihood 2 = 6 (High)".'
finish

start "rating: a wrong label fails"
edit 's/= 4 (Medium)/= 4 (High)/'
run
fails_with 'rating: F2 says "Impact 2 × Likelihood 2 = 4 (High)"; 2 × 2 = 4, which is Medium'
finish

start "rating: Impact out of range fails"
edit 's/Impact 2 × Likelihood 2 = 4 (Medium)/Impact 4 × Likelihood 2 = 8 (High)/'
run
fails_with "rating: F2 Impact and Likelihood must each be 1, 2 or 3."
finish

start "rating: an x instead of the × sign fails with the expected form, and the unrated finding adds no order failure"
edit 's/Impact 3 × Likelihood 2/Impact 3 x Likelihood 2/'
run
fails_with 'rating: F1 must read "Rating: Impact N × Likelihood M = P (Label)"'
lacks "comes after"
finish

start "findings: a missing Reason line fails"
edit '/^Reason: Impact 2/d'
run
fails_with 'findings: F2 has no "Reason:" line.'
finish

start "findings: a missing Proof line fails"
edit '/^Proof: `return quote/d'
run
fails_with 'findings: F2 has no "Proof:" line.'
finish

start "findings: a finding numbered out of order fails"
edit 's/^### F2\. /### F3. /'
run
fails_with "findings: finding 2 is numbered F3"
finish

start "findings: a heading not in F<n>. form fails"
edit 's/^### F2\. /### Finding 2: /'
run
fails_with 'findings: line 35: a finding heading must read "### F<n>. <title>".'
finish

# ======================================================================
# Proof: every finding quotes what proves it, and finalize finds the quote
# ======================================================================
start "proof: a quote that is not in the cited lines fails, naming them"
edit 's/^Proof: `return quote(text);`$/Proof: `return text.trim();`/'
run
fails_with 'proof: F2 quotes `return text.trim();`, but that text is not within 2 lines of api/invoices/csv.ts:19; copy the words exactly from the cited lines (spacing may differ), or fix Where: to the lines that hold them.'
finish

start "proof: a quote from the same file but outside the cited lines fails"
edit 's/^Proof: `return quote(text);`$/Proof: `export function toCsv(columns`/'
run
fails_with 'proof: F2 quotes `export function toCsv(columns`, but that text is not within 2 lines of api/invoices/csv.ts:19'
finish

start "proof (near-miss): a quote 2 lines past the cited line passes, with other spacing"
WHERE='api/invoices/csv.ts:17' PROOF='`return   quote(text);`' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof: a quote with other characters, not only other spacing, fails"
WHERE='api/invoices/csv.ts:17' PROOF='`return quote( text);`' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes `return quote( text);`'
finish

start "proof: a quote 3 lines past the cited line fails"
WHERE='api/invoices/csv.ts:16' PROOF='`return quote(text);`' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes `return quote(text);`, but that text is not within 2 lines of api/invoices/csv.ts:16'
finish

start "proof (near-miss): a quote is found anywhere in a cited range"
WHERE='api/invoices/export.ts:39-47' PROOF='`[orgId, range.from, range.to]`' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof: a quote under 8 characters fails"
PROOF='`cell(x)`' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes `cell(x)`, which is 7 characters; quote at least 8 characters'
finish

start "proof: a Proof line that is not one quote fails, naming the three forms"
PROOF='the code at line 39 takes the org from the URL' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 Proof: must hold one exact quote and nothing else: Proof: `<a fragment of the cited lines'
has 'Proof: your answer to question 2: "<their words>"'
has 'Proof: your request: "<the words>"'
finish

start "proof: text after the backticks fails, with the backtick advice"
PROOF='`const orgId = req.params.orgId;` (the org from the URL)' gen design CONDITIONS 2x2
run
fails_with 'Put the code in one pair of backticks; if it holds a backtick, quote a fragment without one.'
finish

start "proof (near-miss): a quote under a cited document heading passes"
WHERE='docs/export-design.md#Invoice export' PROOF='`Admins and billing managers download`' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof: a quote from another section of the cited document fails"
WHERE='docs/export-design.md#Invoice export' PROOF='`Export jobs are stored in the export_jobs table.`' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes `Export jobs are stored in the export_jobs table.`, but that text is not under the heading "Invoice export" in docs/export-design.md'
finish

start "proof: an answer quote is found in answers.md, even across one of its line breaks"
WHERE='the deploy settings' PROOF='your answer to question 2: "the export runs on the public API"' gen design CONDITIONS 2x2
run
rc 0
file_has "$(dest table-case)/report.md" 'Proof: your answer to question 2: "the export runs on the public API"'
finish

start "proof: an answer quote that answers.md does not hold fails"
WHERE='the deploy settings' PROOF='your answer to question 1: "only admins can export"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes "only admins can export" as your answer to question 1, but the answer after "1:" in answers.md does not hold those words; copy them exactly from that answer, or cite the code instead.'
finish

start "proof: words from another question's answer fail"
WHERE='the deploy settings' PROOF='your answer to question 2: "billing managers may export"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes "billing managers may export" as your answer to question 2, but the answer after "2:" in answers.md does not hold those words'
finish

start "proof (near-miss): a short answer is found under its own number"
printf 'Round 3: 3: yes\n' >> "$ST/answers.md"
WHERE='the deploy settings' PROOF='your answer to question 3: "yes"' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof: a short answer quoted under another number fails"
printf 'Round 3: 3: yes\n' >> "$ST/answers.md"
WHERE='the deploy settings' PROOF='your answer to question 1: "yes"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes "yes" as your answer to question 1, but the answer after "1:" in answers.md does not hold those words'
finish

start "proof: a short quote for a question answers.md does not number fails"
WHERE='the deploy settings' PROOF='your answer to question 5: "Ro"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes "Ro" as your answer to question 5, but answers.md marks no answer with "5:", so the quote must be at least 8 characters to pin it'
finish

start "proof (near-miss): an answer with no number is found by a quote of 8 characters or more"
printf 'Round 3: the bucket is private\n' >> "$ST/answers.md"
WHERE='the deploy settings' PROOF='your answer to question 4: "the bucket is private"' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof (near-miss): an answer that starts \"4.\" on its line counts as answer 4"
printf 'Round 3: 4. no\n' >> "$ST/answers.md"
WHERE='the deploy settings' PROOF='your answer to question 4: "no"' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof (near-miss): with the real secret patterns, the code beside a secret value is found"
cp "$PLUG/lib/secret-patterns.txt" "$TMP/patterns.bak"
cp "$ROOT/lib/secret-patterns.txt" "$PLUG/lib/secret-patterns.txt"
WHERE='config/export.ts:2' PROOF='`const token =`' gen design CONDITIONS 2x2
run
mv "$TMP/patterns.bak" "$PLUG/lib/secret-patterns.txt"
rc 0
finish

start "proof: with the real secret patterns, a quote that looks like a secret says to quote the code beside it"
cp "$PLUG/lib/secret-patterns.txt" "$TMP/patterns.bak"
cp "$ROOT/lib/secret-patterns.txt" "$PLUG/lib/secret-patterns.txt"
WHERE='config/export.ts:2' PROOF='`const token = process.env.EXPORT_TOKEN;`' gen design CONDITIONS 2x2
run
mv "$TMP/patterns.bak" "$PLUG/lib/secret-patterns.txt"
fails_with "proof: F1's Proof: quote looked like a secret to finalize's secret patterns, which removed part of it."
finish

start "proof: an answer quote with no answers.md fails"
rm "$ST/answers.md"
WHERE='the deploy settings' PROOF='your answer to question 2: "behind no VPN"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes an answer, but this run has no answers.md to check it in; cite the code instead, or move the claim to ## Assumptions.'
finish

start "proof (near-miss): a request quote is found in request.md"
WHERE='the pasted design, section Exports' PROOF='your request: "billing managers download an organization'"'"'s invoices"' gen design CONDITIONS 2x2
run
rc 0
finish

start "proof: a request quote that request.md does not hold fails"
WHERE='the pasted design, section Exports' PROOF='your request: "support staff download invoices"' gen design CONDITIONS 2x2
run
fails_with 'proof: F1 quotes "support staff download invoices", but request.md does not hold those words'
finish

start "proof: a secret in the quote is checked after redaction, and never reaches the report"
WHERE='config/app.env:2' PROOF='`EXPORT_TOKEN=SEKRET_FAKE0TEST0ONLY000002`' gen design CONDITIONS 2x2
run
rc 0
file_has "$(dest table-case)/report.md" 'Proof: `EXPORT_TOKEN=[REDACTED: Test token]`'
file_lacks "$(dest table-case)/report.md" 'SEKRET_FAKE0TEST0ONLY000002'
finish

# ======================================================================
# Searched: a claimed absence is proven by searches finalize runs again
# ======================================================================
start "searched: a title saying a control is missing needs a Searched line"
TITLE='No org check on invoice export' gen design CONDITIONS 2x2
run
fails_with "searched: F1's title says something is missing (\"no\"); prove it: run search -i"
finish

start "searched (near-miss): the same title passes with searches that find nothing, kept in the report"
TITLE='No org check on invoice export' SEARCHED='`user.orgId`, `orgId ===` in `api` → no match' gen design CONDITIONS 2x2
run
rc 0
file_has "$(dest table-case)/report.md" 'Searched: `user.orgId`, `orgId ===` in `api` → no match'
finish

start "searched (near-miss): an absence the engineer stated needs no search"
TITLE='No VPN in front of the export API' WHERE='the deploy settings' PROOF='your answer to question 2: "behind no VPN"' gen design CONDITIONS 2x2
run
rc 0
finish

start "searched (near-miss): a title word that only starts like an absence word needs no search"
TITLE='Notification export trusts the org ID' gen design CONDITIONS 2x2
run
rc 0
finish

start "searched: a search that now finds a match fails, ignoring case, naming only the path and line"
TITLE='No org check on invoice export' SEARCHED='`user.orgId` in `api` → no match; `PARAMS.ORGID` in `api/invoices` → no match' gen design CONDITIONS 2x2
run
fails_with 'searched: F1 says `PARAMS.ORGID` has no match in `api/invoices`, but search -i finds it at api/invoices/export.ts:39. Read those lines'
lacks 'const orgId'
finish

start "searched: an arrow written -> works the same"
SEARCHED='`requireRole` in `api/middleware` -> no match' gen design CONDITIONS 2x2
run
fails_with 'searched: F1 says `requireRole` has no match in `api/middleware`, but search -i finds it at api/middleware/roles.ts:4.'
finish

while IFS='|' read -r searched why; do
  case $searched in '' | '#'*) continue ;; esac
  start "searched: $why fails with the form"
  SEARCHED=$searched gen design CONDITIONS 2x2
  run
  fails_with "searched: F1 Searched: \""
  has 'is not a search finalize can run again; write it as: Searched: `maxLength`, `.max` in `src/app/api` → no match'
  finish
done << 'TABLE'
# Searched: value|what is wrong with it
`max(` in `api` → no match|a term with a character the guard blocks
`rm -rf` in `api` → no match|a word starting with -
"maxLength" in src/app/api → no match|quotes instead of backticks
`maxLength` in `src/app/*` → no match|a path with a character no path holds
`maxLength` in `/etc` → no match|an absolute path
`maxLength` in `api/../..` → no match|a path that climbs out
`maxLength` in `api` → found nothing|an ending other than no match
TABLE

start "searched: a path with [id] in it is searched, and a match there fails"
SEARCHED='`req.json` in `src/app/api/projects/[id]/chat` → no match' gen design CONDITIONS 2x2
run
fails_with 'searched: F1 says `req.json` has no match in `src/app/api/projects/[id]/chat`, but search -i finds it at src/app/api/projects/[id]/chat/route.ts:3.'
finish

start "searched (near-miss): searches in [id] and (group) folders that find nothing pass"
SEARCHED='`maxLength` in `src/app/api/projects/[id]/chat` → no match; `notFound` in `src/app/(marketing)` → no match' gen design CONDITIONS 2x2
run
rc 0
finish

start "searched: a path that is not in the repository fails with search's reason"
SEARCHED='`maxLength` in `nope` → no match' gen design CONDITIONS 2x2
run
fails_with 'searched: F1 cannot search `nope`: nope does not exist in the repo'
finish

start "searched (near-miss): a search of your request that finds nothing passes"
SEARCHED='`retention` in your request → no match' gen design CONDITIONS 2x2
run
rc 0
finish

start "searched: a search of your request that finds the words fails, ignoring case"
SEARCHED='`INVOICES as csv` in your request → no match' gen design CONDITIONS 2x2
run
fails_with 'searched: F1 says `INVOICES as csv` is not in your request, but it is'
finish

# ======================================================================
# Other branches: a cited file changed on another local branch is a fact
# the finding must state, exactly as git shows it
# ======================================================================
start "branches: a finding citing a file another branch changes fails without the line, and is given the exact line"
WHERE='api/lib/dates.ts:12' PROOF='`if (!ISO_DAY.test(from) || !ISO_DAY.test(to)) {`' gen design CONDITIONS 2x2
run
fails_with "branches: another local branch changes a file that F1 cites. Add this line to F1: \"$DATES_LINE\" Then read each commit with git-read show <commit> and say in F1 what it changes."
finish

start "branches (near-miss): with the exact line it passes, the merged branch is not named, and the report keeps the line"
WHERE='api/lib/dates.ts:12' PROOF='`if (!ISO_DAY.test(from) || !ISO_DAY.test(to)) {`' OTHER=$DATES_LINE gen design CONDITIONS 2x2
run
rc 0
file_has "$(dest table-case)/report.md" "$DATES_LINE"
file_lacks "$(dest table-case)/report.md" "done/merged"
finish

start "branches: a wrong commit fails, showing the line git shows"
WHERE='api/lib/dates.ts:12' PROOF='`if (!ISO_DAY.test(from) || !ISO_DAY.test(to)) {`' OTHER='Other branches: fix/dates changes api/lib/dates.ts (commit 0000000, not merged into main).' gen design CONDITIONS 2x2
run
fails_with "branches: F1 says \"Other branches: fix/dates changes api/lib/dates.ts (commit 0000000, not merged into main).\", but git shows \"$DATES_LINE\"; write the line git shows."
finish

start "branches: an Other branches line on a finding no branch touches fails"
OTHER=$DATES_LINE gen design CONDITIONS 2x2
run
fails_with 'branches: F1 has an "Other branches:" line, but no other local branch has a commit, missing from main, that changes a file its Where: line cites; remove the line.'
finish

start "branches: with no repository, an Other branches line fails"
printf 'repo_root=\nrepo_name=\ncreated=2026-12-19T12:00:00\n' > "$ST/meta"
WHERE='the deploy settings' PROOF='your answer to question 2: "behind no VPN"' OTHER=$DATES_LINE gen design CONDITIONS 2x2
run
fails_with 'branches: F1 has an "Other branches:" line, but this run has no git history to check it against; remove the line.'
finish

# ======================================================================
# Hedging: findings and Checked and cleared state only checked facts
# ======================================================================
while IFS='|' read -r var value tag; do
  case $var in '' | '#'*) continue ;; esac
  start "hedging: a guess in $tag fails"
  case $var in
    TITLE) TITLE=$value gen design CONDITIONS 2x2 ;;
    WHY) WHY=$value gen design CONDITIONS 2x2 ;;
    FIX) FIX=$value gen design CONDITIONS 2x2 ;;
    DONE) DONE=$value gen design CONDITIONS 2x2 ;;
    YOUDO) YOUDO=$value gen design CONDITIONS 2x2 ;;
    CLEARED) CLEARED=$value gen design CONDITIONS 2x2 ;;
  esac
  run
  fails_with "hedging: $tag says"
  has 'State only what you checked: check it and write the fact, or move the guess to ## Assumptions.'
  finish
done << 'TABLE'
# variable|value|where the guess is
TITLE|Export may leak other orgs' invoices|F1's title
WHY|another org's invoices might be exposed.|F1 Why it matters:
FIX|possibly add an org check.|F1 Fix:
DONE|the export is Likely fixed.|F1 Done when:
YOUDO|You do: rotate the key; it Appears to be shared.|F1 You do:
CLEARED|- SQL injection: unlikely, the query looks parameterized.|## Checked and cleared
TABLE

start "hedging (near-miss): Reason, Assumptions, \`code\` and \"quotes\" may hold the words, and Likelihood is not likely"
FIX='rename `mayExport` to `canExport`, and drop the comment "may be null".' gen design CONDITIONS 2x2
edit 's/^Reason: Impact 2 because of a fact;/Reason: Impact 2 because a logged-in user may change the ID;/'
edit 's/^\(- Your answers: .*\)$/\1\
- Production may use the owner role (not checked)./'
run
rc 0
file_has "$(dest table-case)/report.md" 'a logged-in user may change the ID'
file_has "$(dest table-case)/report.md" '- Production may use the owner role (not checked).'
finish

# ======================================================================
# You do: steps only the engineer can take, kept apart from Fix:
# ======================================================================
start "you do: several You do lines are accepted and kept in the report, one step each"
YOUDO='You do: rotate the export key in the billing console.
You do: tell the security team which orgs exported invoices.' gen design CONDITIONS 2x2
run
rc 0
file_has "$(dest table-case)/report.md" 'You do: rotate the export key in the billing console.'
file_has "$(dest table-case)/report.md" 'You do: tell the security team which orgs exported invoices.'
file_has "$(dest table-case)/report.html" '<dt>You do</dt><dd>rotate the export key in the billing console.</dd>'
finish

start "you do: an empty You do line fails"
YOUDO='You do:' gen design CONDITIONS 2x2
run
fails_with 'findings: F1 has an empty "You do:" line; fill it in or remove it.'
finish

# ======================================================================
# The merge line belongs to a change review only
# ======================================================================
start "summary: a whole-codebase review (change-scope EMPTY) with a High finding has no merge line"
STATUS=EMPTY gen review "CHANGES NEEDED" 3x2
run
rc 0
has "PASS${NL}**CHANGES NEEDED** · 1 High · 0 Medium · 0 Low${NL}${NL}**1 · High** · Generated finding 1${NL}"
lacks "Finding these before merging"
finish

start "summary: a threat model with a High finding has no merge line"
gen threat-model "CHANGES NEEDED" 3x2
run
rc 0
lacks "Finding these before merging"
finish

start "summary: a design review with a High finding has no merge line"
gen design "CHANGES NEEDED" 3x2
run
rc 0
lacks "Finding these before merging"
finish

# ======================================================================
# Actions, assumptions, sources
# ======================================================================
start "actions: an action without Done when fails"
edit 's/ Done when: a test exporting.*$//'
run
fails_with 'actions: action 2 needs "Done when:'
finish

start "actions: actions numbered 1, 3 fail"
edit 's/^2\. Stop CSV/3. Stop CSV/'
run
fails_with "actions: action 2 is numbered 3"
finish

start "actions: a wrapped action line fails"
edit 's/^2\. Stop CSV cells that start with/2. Stop CSV cells\
   that start with/'
run
fails_with "actions: line 18 under ## What you need to do is not an action"
finish

start "actions: CHANGES NEEDED with no actions fails"
edit '/^[12]\. /d;s/^## What you need to do$/## What you need to do\
\
None./'
run
fails_with "actions: list at least one action"
finish

start "assumptions: the engineer's answers must come first"
edit '/^- Your answers: "1: billing/d'
run
fails_with 'assumptions: make the first line under ## Assumptions "- Your answers: " and each round of the engineer'"'"'s answers, quoted exactly, or "- Your answers: none, so every best guess was used."'
finish

start "assumptions: the old \"Your reply to the plan\" line fails"
edit 's/^- Your answers: "1: billing/- Your reply to the plan: "go. 1: billing/'
run
fails_with 'assumptions: make the first line under ## Assumptions "- Your answers: '
finish

start "assumptions (near-miss): answers over several rounds on the one line pass"
edit 's/^- Your answers: .*$/- Your answers: "1: billing managers may export." then "2: the export runs on the public API, behind no VPN."/'
run
passes
finish

start "assumptions: \"none\" fails when answers.md holds answers, and finalize gives the line to write"
edit 's/^- Your answers: .*$/- Your answers: none, so every best guess was used./'
run
fails_with 'assumptions: answers.md holds 2 rounds of the engineer'"'"'s answers, and the first line under ## Assumptions must quote each one exactly. Write it as: - Your answers: "1: billing managers may export." then "2: the export runs on the public API, behind no VPN."'
finish

start "assumptions: a round of answers left out fails"
edit 's/^- Your answers: .*$/- Your answers: "1: billing managers may export."/'
run
fails_with 'assumptions: answers.md holds 2 rounds of the engineer'
finish

start "assumptions: quoting answers when there is no answers.md fails"
rm "$ST/answers.md"
run
fails_with 'assumptions: this run has no answers.md, so make the first line under ## Assumptions "- Your answers: none, so every best guess was used."'
finish

start "assumptions (near-miss): no answers.md and \"none\" pass"
rm "$ST/answers.md"
gen review "NO BLOCKERS" -
run
rc 0
file_has "$(dest table-case)/report.md" "- Your answers: none, so every best guess was used."
finish

# ======================================================================
# Found by: how many reviewers found a finding on their own
# ======================================================================
two_drafts() { printf '## Findings\n\nNone.\n' > "$ST/draft-access-data.md"; printf '## Findings\n\nNone.\n' > "$ST/draft-input-exec.md"; }
found_by() { edit "s/^### F1\\. \\(.*\\)\$/### F1. \\1\\
Found by: $1/"; }

start "found by: a Found by line passes with 2 reviewer drafts, shows in the summary and the report, and the drafts go with the staging folder"
two_drafts
found_by '2 of 2 reviewers'
run
passes
has "${NL}**1 · High** · Cross-organization invoice export · found by 2 of 2 reviewers${NL}"
has "${NL}**2 · Medium** · CSV formula injection${NL}"
file_has "$(dest)/report.md" "Found by: 2 of 2 reviewers"
[ ! -e "$ST" ] || bad "staging folder still there"
finish

start "found by: a line not in the form N of M reviewers fails"
two_drafts
found_by 'two reviewers'
run
fails_with 'found-by: F1 must read "Found by: N of M reviewers", such as "Found by: 2 of 3 reviewers".'
finish

start "found by: found by 1 reviewer fails"
two_drafts
found_by '1 of 2 reviewers'
run
fails_with 'found-by: F1 says found by 1 of 2 reviewers; write a Found by: line only when 2 or more reviewers found it, and remove this one.'
finish

start "found by: N more than M fails"
two_drafts
found_by '3 of 2 reviewers'
run
fails_with 'found-by: F1 says 3 of 2 reviewers; the first number cannot be more than the second.'
finish

start "found by: M must be the number of reviewer drafts in the staging folder"
two_drafts
found_by '2 of 3 reviewers'
run
fails_with 'found-by: F1 says 2 of 3 reviewers, but the staging folder holds 2 reviewer drafts (draft-<lens>.md); M is the number of drafts you read.'
finish

start "found by: an empty draft does not count, so one real draft cannot back a Found by line"
printf '## Findings\n\nNone.\n' > "$ST/draft-access-data.md"
: > "$ST/draft-input-exec.md"
found_by '2 of 2 reviewers'
run
fails_with 'found-by: F1 says 2 of 2 reviewers, but the staging folder holds 1 reviewer draft (draft-<lens>.md); M is the number of drafts you read, so remove the Found by: line.'
finish

start "found by: two Found by lines in one finding fail"
two_drafts
found_by '2 of 2 reviewers'
found_by '2 of 2 reviewers'
run
fails_with 'findings: F1 has 2 "Found by:" lines; keep one.'
finish

start "sources: Sources read must end with Not read lines"
edit '/^- Not read: none\.$/d'
run
fails_with 'sources: end ## Sources read with "- Not read:'
finish

start "sources: a source listed after Not read fails"
printf -- '- docs/export-design.md\n' >> "$ST/draft.md"
run
fails_with 'sources: move the "- Not read:" lines to the end'
finish

# ======================================================================
# Where: citations
# ======================================================================
start "where: a cited file that does not exist fails"
edit 's|^Where: api/invoices/csv.ts:19$|Where: api/invoices/cvs.ts:19|'
run
fails_with "where: F2 cites api/invoices/cvs.ts, which is not a file in the repository"
finish

start "where: a line past the end of the file fails"
edit 's|^Where: api/invoices/csv.ts:19$|Where: api/invoices/csv.ts:19-80|'
run
fails_with "where: F2 cites api/invoices/csv.ts:80, but api/invoices/csv.ts has 20 lines."
finish

start "where: an absolute path fails"
edit "s|^Where: api/invoices/csv.ts:19\$|Where: $REPO/api/invoices/csv.ts:19|"
run
fails_with "use a path relative to the repository root, or for a file outside the repository name it without a path:line or path#heading form"
finish

start "where: a path with .. fails"
edit 's|^Where: api/invoices/csv.ts:19$|Where: api/../../outside.ts:1|'
run
fails_with "where: F2 cites api/../../outside.ts:1; remove the .."
finish

start "where: a backwards line range fails"
edit 's|^Where: api/invoices/csv.ts:19$|Where: api/invoices/csv.ts:19-3|'
run
fails_with "where: F2 cites api/invoices/csv.ts:19-3; lines start at 1"
finish

start "where: a document heading that exists passes in a design review and is the summary's place"
WHERE='docs/export-design.md#Invoice export' PROOF='`The organization comes from the URL.`' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`docs/export-design.md#Invoice export\`${NL}Done when: "
finish

start "where: with several places, the summary shows the first one, a heading or a path:line"
WHERE='docs/export-design.md#Invoice export; the parse at api/lib/dates.ts:12' PROOF='`The organization comes from the URL.`' OTHER=$DATES_LINE gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`docs/export-design.md#Invoice export\`${NL}Done when: "
finish

start "where: a Next.js dynamic route path with [id] is cited whole, checked and shown"
WHERE='src/app/api/projects/[id]/chat/route.ts:3' PROOF='`const { message } = await req.json();`' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`src/app/api/projects/[id]/chat/route.ts:3\`${NL}Done when: "
finish

start "where: a route group and a [...slug] folder are cited whole"
WHERE='src/app/(marketing)/blog/[...slug]/page.tsx:2' PROOF='`export default function Page()`' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`src/app/(marketing)/blog/[...slug]/page.tsx:2\`${NL}Done when: "
finish

start "where: a Pages-router [id].tsx file is cited whole"
WHERE='pages/posts/[id].tsx:2' PROOF='`export default function Post()`' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`pages/posts/[id].tsx:2\`${NL}Done when: "
finish

start "where: a cited path longer than 90 characters is shown whole, never cut"
P='src/app/api/organizations/[orgId]/projects/[projectId]/environments/[envId]/secrets/route.ts:2'
WHERE="$P (the GET handler)" PROOF='`export async function GET()`' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`$P\`${NL}Done when: "
finish

start "where (near-miss): an index such as servers[0]:8080 is not a file citation"
WHERE='the servers[0]:8080 entry in the deploy settings' PROOF='your answer to question 2: "the export runs on the public API"' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`the servers[0]:8080 entry in the deploy settings\`${NL}Done when: "
finish

start "where: a line past the end of a file under a [id] folder fails, naming the whole path"
WHERE='src/app/api/projects/[id]/chat/route.ts:9' gen design CONDITIONS 2x2
run
fails_with "where: F1 cites src/app/api/projects/[id]/chat/route.ts:9, but src/app/api/projects/[id]/chat/route.ts has 5 lines."
finish

start "where: a document heading that does not exist fails"
WHERE='docs/export-design.md#Billing roles' gen design CONDITIONS 2x2
run
fails_with 'where: F1 cites the heading "Billing roles", which is not a heading in docs/export-design.md.'
finish

start "where (near-miss): a configuration location and a URL with a port are not file citations"
WHERE='repository settings, branch protection for main (see https://example.test:8443/settings)' PROOF='your answer to question 2: "behind no VPN"' gen design CONDITIONS 2x2
run
rc 0
has "${NL}\`repository settings, branch protection for main\`${NL}Done when: "
finish

start "where: with no repository, a path#heading citation fails with a way out"
printf 'repo_root=\nrepo_name=\ncreated=2026-12-19T12:00:00\n' > "$ST/meta"
WHERE='docs/export-design.md#Invoice export' gen design CONDITIONS 2x2
run
fails_with 'where: F1 cites docs/export-design.md, but this run has no repository to check it in; name the source without a path:line or path#heading form, such as: design.md, section "Auth".'
finish

start "where (near-miss): with no repository, naming the source without a path form passes and saves under no-repo"
printf 'repo_root=\nrepo_name=\ncreated=2026-12-19T12:00:00\n' > "$ST/meta"
WHERE='export-design.md, section "Invoice export"' PROOF='your request: "billing managers download an organization'"'"'s invoices"' gen design CONDITIONS 2x2
run
rc 0
[ -f "$H/.security/runs/no-repo/$TODAY-table-case/report.html" ] || bad "not saved under runs/no-repo"
finish

# ======================================================================
# Coverage: closer-look files and changed files (change review)
# ======================================================================
start "coverage: a closer-look file under neither Findings nor Checked and cleared fails"
closer MATCHES "api/invoices/export.ts:39${TAB}authorization" "api/invoices/index.ts:5${TAB}input handling"
run
fails_with "coverage: closer-look matched api/invoices/index.ts (input handling); name it under ## Findings, or under ## Checked and cleared"
finish

start "coverage (near-miss): a longer path that contains the file does not count"
edit 's|`api/middleware/roles.ts`: the role check at api/middleware/roles.ts:7|`api/middleware/roles.tsx`: the role check|'
run
fails_with "coverage: closer-look matched api/middleware/roles.ts (authorization)"
finish

start "coverage: a closer-look file named under Checked and cleared passes"
closer MATCHES "db/migrations/0042_export_jobs.sql:3${TAB}data stores"
run
rc 0
finish

start "coverage: a changed file missing from Sources read fails"
scope 'base: origin/main @ 3f2a9c1' OK api/invoices/export.ts api/invoices/csv.ts api/middleware/roles.ts db/migrations/0042_export_jobs.sql api/invoices/index.ts
run
fails_with "coverage: api/invoices/index.ts is in the change but not under ## Sources read"
finish

start "coverage: a binary changed file is matched without its binary marker"
scope 'base: origin/main @ 3f2a9c1' OK api/invoices/export.ts api/invoices/csv.ts api/middleware/roles.ts db/migrations/0042_export_jobs.sql "docs/logo.png${TAB}binary"
printf -- '- Not read: docs/logo.png. It is an image. Paste it to include it.\n' >> "$ST/draft.md"
run
rc 0
finish

# ======================================================================
# Secrets, control characters and HTML escaping
# ======================================================================
FAKE=SEKRET_FAKE0TEST0ONLY000001
start "secrets: a fake secret in the draft never reaches report.md, report.html or the summary"
edit "s|^1\. Check that the org|1. Rotate the key $FAKE, then check that the org|"
edit "s|^### F1\. Cross-organization invoice export\$|### F1. Cross-organization invoice export with key $FAKE|"
edit "s|^Done when: the test |Done when: $FAKE is rotated and the test |"
edit "s|^- Your answers: \"1: billing managers may export.\"|- Your answers: \"1: billing managers may export. token $FAKE\"|"
run
D=$(dest)
rc 0
lacks "$FAKE"
has "${NL}**1 · High** · Cross-organization invoice export with key [REDACTED: Test token]${NL}"
has "${NL}Done when: [REDACTED: Test token] is rotated and the test "
file_lacks "$D/report.md" "$FAKE"
file_has "$D/report.md" "1. Rotate the key [REDACTED: Test token]"
file_lacks "$D/report.html" "$FAKE"
file_lacks "$D/report.html" "SEKRET_"
file_has "$D/report.md" "A possible secret was found and removed from the report; it may need rotating."
finish

start "secrets: a fake secret never reaches the FAIL output, even in a line that quotes the draft"
edit "s|^mode: review\$|mode: $FAKE|"
run
fails_with 'front-matter: mode must be review, design, threat-model, brief or triage, not "[REDACTED: Test token]".'
lacks "$FAKE"
finish

start "secrets: a private key block is removed whole"
BEGIN_LINE=$(printf '%s RSA %s' '-----BEGIN' 'PRIVATE KEY-----')
END_LINE=$(printf '%s RSA %s' '-----END' 'PRIVATE KEY-----')
edit "s|^## Checked and cleared\$|\`\`\`\\
$BEGIN_LINE\\
FAKEKEYBODYLINEONE\\
FAKEKEYBODYLINETWO\\
$END_LINE\\
\`\`\`\\
\\
## Checked and cleared|"
run
D=$(dest)
rc 0
file_lacks "$D/report.md" "FAKEKEYBODYLINE"
file_lacks "$D/report.md" "PRIVATE KEY"
file_has "$D/report.md" "[REDACTED: private key]"
file_lacks "$D/report.html" "FAKEKEYBODYLINE"
finish

start "secrets: a fake secret in poc.sh fails, names only the pattern, and saves nothing"
gen triage CONFIRMED 3x2
printf '#!/bin/bash\ncurl -s http://localhost:8080/ -H "X-Token: %s"\n' "$FAKE" > "$ST/poc.sh"
run
fails_with 'secrets: poc.sh line 2 matches the "Test token" secret pattern'
lacks "$FAKE"
finish

start "files: poc.sh and fix.patch are copied as written, with the confidential line"
gen triage CONFIRMED 3x2
printf '#!/bin/bash\necho POC-RESULT: SAFE\n' > "$ST/poc.sh"
printf -- '--- a/x\n+++ b/x\n' > "$ST/fix.patch"
run
D=$(dest table-case)
rc 0
cmp -s "$TMP/snap/poc.sh" "$D/poc.sh" || bad "poc.sh not copied as written"
cmp -s "$TMP/snap/fix.patch" "$D/fix.patch" || bad "fix.patch not copied as written"
file_has "$D/report.md" "**Confidential: share only with the security team.**"
finish

start "files: a control character in poc.sh fails"
gen triage CONFIRMED 3x2
printf '#!/bin/bash\necho hi\033[8m hidden\n' > "$ST/poc.sh"
run
fails_with "files: poc.sh line 2 has a control or direction-override character"
finish

ESC=$(printf '\033')
RLO=$(printf '\342\200\256')
start "control characters and direction overrides are removed from the summary and the report"
edit "s|^### F1\. Cross-organization invoice|### F1. ${ESC}[31mCross${ESC}[0m-organization ${RLO}invoice|"
run
D=$(dest)
rc 0
lacks "$ESC"
lacks "$RLO"
has "${NL}**1 · High** · [31mCross[0m-organization invoice export${NL}"
file_lacks "$D/report.md" "$ESC"
file_lacks "$D/report.md" "$RLO"
finish

start "html: <script> in the draft is escaped everywhere in report.html"
edit 's|^Any admin or billing manager|<script>alert(1)</script> Any admin or billing manager|'
edit 's|^### F2\. CSV formula injection|### F2. CSV <script>x</script> injection|'
edit 's|^## Checked and cleared$|\| Cell \| Value \|\
\|---\|---\|\
\| <img src=x onerror=alert(1)> \| `<script>` \|\
\
## Checked and cleared|'
run
P=$(dest)/report.html
rc 0
file_lacks "$P" "<script"
file_lacks "$P" "<img"
file_has "$P" "&lt;script&gt;alert(1)&lt;/script&gt; Any admin"
file_has "$P" "CSV &lt;script&gt;x&lt;/script&gt; injection"
file_has "$P" "<td>&lt;img src=x onerror=alert(1)&gt;</td>"
finish

# ======================================================================
# Refusals: exit 2, nothing saved, staging left as it was
# ======================================================================
start "refusal: a symbolic link for the runs folder is refused"
mkdir -p "$TMP/elsewhere$NCASE"
ln -s "$TMP/elsewhere$NCASE" "$H/.security/runs"
run
refused "$H/.security/runs is a symbolic link."
[ -z "$(ls "$TMP/elsewhere$NCASE")" ] || bad "wrote through the link"
finish

start "refusal: a symbolic link for the repo's runs folder is refused"
mkdir -p "$H/.security/runs" "$TMP/elsewhere$NCASE"
ln -s "$TMP/elsewhere$NCASE" "$H/.security/runs/lantern"
run
refused "$H/.security/runs/lantern is a symbolic link."
[ -z "$(ls "$TMP/elsewhere$NCASE")" ] || bad "wrote through the link"
finish

start "refusal: a symbolic link for the destination folder is refused"
mkdir -p "$H/.security/runs/lantern" "$TMP/elsewhere$NCASE"
ln -s "$TMP/elsewhere$NCASE" "$(dest)"
run
refused "$(dest) is a symbolic link."
[ -z "$(ls "$TMP/elsewhere$NCASE")" ] || bad "wrote through the link"
finish

start "refusal: a symbolic link for the staging folder is refused"
mv "$ST" "$TMP/real$NCASE"
ln -s "$TMP/real$NCASE" "$ST"
run
rc 2
has "refused: $ST is a symbolic link."
[ -f "$TMP/real$NCASE/draft.md" ] || bad "the real staging draft is gone"
finish

start "refusal: a run ID with a path in it is refused"
run "../../etc"
rc 2
has "refused: the run ID may use only"
finish

start "refusal: a missing secret patterns file is refused"
mv "$PLUG/lib/secret-patterns.txt" "$TMP/patterns.bak"
run
refused "the secret patterns file"
mv "$TMP/patterns.bak" "$PLUG/lib/secret-patterns.txt"
finish

start "refusal: a secret pattern using \\d is refused, since awk would never match it"
cp "$PLUG/lib/secret-patterns.txt" "$TMP/patterns.bak"
printf 'Bad\tkey-\\d{8}\n' >> "$PLUG/lib/secret-patterns.txt"
run
refused "secrets could not be removed: lib/secret-patterns.txt line 8 uses"
mv "$TMP/patterns.bak" "$PLUG/lib/secret-patterns.txt"
finish

start "refusal: a change-scope error is refused, not reported as a draft problem"
echo 2 > "$PLUG/stub/change-scope.rc"
run
refused "change-scope failed (exit 2)"
finish

start "refusal: unexpected change-scope output is refused"
scope 'something else' OK
run
refused "change-scope printed an unexpected first line."
finish

start "refusal: a missing meta file is refused"
rm "$ST/meta"
run
refused "there is no meta file"
finish

start "draft: a missing draft.md is a FAIL the helper can fix"
rm "$ST/draft.md"
run
fails_with "draft: there is no draft.md"
finish

start "usage: -h prints the usage and exits 0"
OUT=$(/bin/bash "$FIN" -h 2>&1)
RC=$?
rc 0
has "Usage: finalize <run-id>"
has "Exit codes: 0 PASS, 1 FAIL"
finish

start "usage: no arguments exits 2"
OUT=$(HOME=$H /bin/bash "$FIN" 2>&1)
RC=$?
rc 2
has "Usage: finalize <run-id>"
finish

# ======================================================================
# The template and the parser agree
# ======================================================================
start "template: the unfilled template fails only on its placeholder citation and its placeholder answers"
cp "$ROOT/lib/templates/report.md" "$ST/draft.md"
edit 's/^mode: review$/mode: design/'
run
rc 1
LEFT=$(printf '%s\n' "$OUT" | grep -v '^FAIL$' | grep -v '^where: ' | grep -v '^assumptions: answers.md holds ' | grep -v '^Nothing was saved')
[ -z "$LEFT" ] || bad "unexpected FAIL lines: $LEFT"
has "where: F1"
finish

echo "finalize tests: $((NCASE - NFAIL)) of $NCASE passed"
[ "$NFAIL" -eq 0 ]
