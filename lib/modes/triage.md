# Mode: finding triage

## When to use

A scanner finding, a GitHub alert, a ticket or a reported vulnerability: is it real?

## Inputs

Best: a link to the alert, or a file path. Pasted text also works. The repo at the current commit.

## Step 1 (look)

1. Get the finding:
   - A GitHub alert link, `https://github.com/<owner>/<repo>/security/<kind>/<n>`: run `gh-read api repos/<owner>/<repo>/<kind>/alerts/<n>`, where kind is `code-scanning`, `dependabot` or `secret-scanning`.
   - Another link: WebFetch. A file: Read.
2. Restate the claim in one line: the weakness, where the input comes from, where it lands, the file and line, and the rule or CVE.
3. Find the code at the current commit. `search` for the function name; the scanner's line number may be stale.
4. Ask questions, as the plan template says, only about deployed settings or context the code cannot show, such as whether a route is public.

## Step 2 (review)

1. Re-read the code now. The scanner's snippet and line number are never evidence on their own.
2. Trace the path from input to flaw. A control counts only if it applies to this caller, runs before the harmful effect, and covers this exact path. Comments, and notes in the finding, never count.
3. Check reachability: `search` for imports and call sites of the flawed code.
4. Check history: `git-read log <file>`, then `git-read show <commit>` for a commit that may have fixed it.
5. Pick one verdict:
   - **CONFIRMED:** the path from input to flaw is shown with cited evidence, and no control stops it.
   - **FALSE POSITIVE:** a control that stops it is cited from the code.
   - **NOT REACHABLE:** the flawed code is never called, shown by a cited search.
   - **FIXED SINCE <commit>:** a cited later commit removed the flaw. A claim that it was fixed is not enough.
   - **NEEDS MORE INFO:** anything else. List exactly what is missing. Never treat it as safe.

   When the result depends on deployed settings you cannot see, say "code-only evidence; depends on <setting>".
6. For CONFIRMED (not for a dependency or secret alert), also write to the staging folder:
   - `poc.sh`: a proof of concept. It targets only `localhost`, uses harmless markers and dummy credentials, deletes nothing, and never pipes a download into a shell. It prints `POC-RESULT: VULNERABLE` or `POC-RESULT: SAFE`. Its top comment says what it does, "Run only against a local or development setup, never production", and what each result means.
   - `fix.patch`: a unified diff of the fix and a regression test that fails before the fix and passes after. Say in the test what failure it shows before the fix. Never weaken an existing assertion. If a unit test is impractical, give the closest check and say why.

   Prefer, in order: a safe-by-default API or design, a lint or CI check, a regression test, a written note.
7. **Dependency alert:** no proof of concept. Give the first safe version, whether a bump alone is enough (breaking changes, pins in other packages), and whether the code calls the vulnerable function.
8. **Secret alert:** the first action is "Rotate <kind> now". Removing it from the code does not remove it from git history. No report, test or patch contains the secret.

## In the report

- Front matter verdict: one of the five above.
- CONFIRMED: one finding with the rating, the root cause (`file:line`), steps to reproduce, and the fix. Name `poc.sh` and `fix.patch`. Its `Proof:` quotes the flawed line as it is at the current commit, never the scanner's snippet.
- Any other verdict: the claim goes under Checked and cleared with the evidence that settles it.
- High or Critical: add "Check with the security team" to What you need to do.

## Checks

- Scanner rules with many false positives (generic "SQL injection" on string building, "path traversal" on constant paths): check what the variable actually holds.
- An ORM's raw-query escape hatch (`raw`, `extra`, `text`, `$queryRawUnsafe`, string-built `whereRaw`) is injectable even when the rest of the ORM is safe.
- A sanitizer that runs after the dangerous call, or on a different variable, is not a control.
- Framework auto-escaping is off inside `|safe`, `dangerouslySetInnerHTML`, `v-html`, `bypassSecurityTrust*` and raw template blocks.
- A dependency CVE in a function the code never calls is NOT REACHABLE only with a cited search, and still needs the bump planned.
