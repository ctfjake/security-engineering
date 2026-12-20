# Mode: change review

## When to use

A code change on the current branch. The default when `/security` is run with nothing else.

## Inputs

The current branch, compared with its base. The engineer may add `--base <ref>`, a pull request number or link, or files to focus on. Committed, staged, unstaged and untracked changes all count.

## Step 1 (look)

1. Run change-scope, with `--base <ref>` if the engineer gave one.
   - The engineer asked about the whole repo, project or codebase, whatever change-scope printed: plan a whole-codebase review. Say so in the plan header, and write `Scope: whole-codebase` on the plan's `Run:` line. Use list-files and search to group the code by area (entry points and routes, sign-in and roles, data stores, webhooks and third parties, LLM or agent calls, secrets and config, dependencies) and list those areas under "What I'll look at".
   - `EMPTY` otherwise: answer "Nothing to review: no changes since `<base>`. To review the whole codebase, say `/security review the whole codebase`." and stop.
   - `TOO-BIG`: say so in the plan. The review will read every closer-look file in full and list the rest as not read, and the verdict cannot be NO BLOCKERS.
2. Run closer-look with the same base.
3. Answer "No review needed" here, listing what you looked at, only when one of these is true:
   - the change is whitespace only;
   - closer-look printed `NONE`, and every changed line fixes a typo, a comment or log wording, and no log line newly includes an email, token, password, key or other personal data.

   When unsure, plan a review.
4. Read the diff with `git-read diff <base hash>`, and Read each untracked file. Say what the change does in one sentence.
5. For a pull request that is not the current branch, read it with `gh-read pr diff <number>`. closer-look covers only local changes, so match the areas yourself and say so.
6. Suggest a threat model only for a new trust boundary, a move to serving several customers from one system, a new store of sensitive data, a new third party handling the system's data, or a new use of an LLM or agent.
7. Ask questions, as the plan template says, only about what the code cannot show, such as who may call a new route, where it runs, or a deployed setting.

## Step 2 (review)

1. Run closer-look again, with `--base <ref>` if the engineer gave one. For a whole-codebase review, use the areas in the plan as well as any closer-look matches, read the files that handle each area in full, and list anything large you did not read under "Not read" in the report. Read every changed file in full, not only the diff. For each closer-look area, follow the data: where the input comes from, every check on the way, and where it lands (query, command, file, response, log, model prompt).
2. Read the callers and callees that cross a trust boundary, and the tests that cover the change.
3. Every closer-look match becomes a finding, or goes under Checked and cleared with the control that cleared it (`file:line`). You may add areas. Never drop a match without saying why.
4. Apply the packs from the plan and the checks below.
5. A new security-lint suppression (`nosec`, `nosemgrep`, `# noqa: S`, `//nolint:gosec`, an `eslint-disable` of a security rule, `@SuppressWarnings`) or a comment claiming safety ("validated upstream", "do not remove") is a claim. Verify it; if you cannot, list it under Assumptions.
6. An existing threat model is background, with its date. It never clears an area.

## In the report

- Sources read: the base line, every changed file, and anything else you read. For TOO-BIG, each unread file goes on a `Not read:` line.
- Findings: each `Proof:` quotes the changed file as it is now, as you Read it, never a diff line with its `+`. A missing check (no authorization, no limit) needs `Searched:` over the folders the request passes through.
- Checked and cleared: every closer-look file that has no finding.

## Checks

- **Authorization.** Every new route, handler, resolver or job checks who is calling and that they may act on this specific object. See the authz-tenancy pack.
- **Injection.** Input reaching SQL or NoSQL queries, shell commands, templates, file paths, server-side URL fetches, HTML, deserializers, XML parsers, regular expressions or a model prompt. Good: parameterized queries, argument arrays with no shell, auto-escaping templates, resolved and checked paths, URL allowlists, safe loaders (`yaml.safe_load`, no `pickle` of outside data).
- **Login and sessions.** Login, reset, invite and email-change flows; token expiry and revocation; a new session after login; rate limits.
- **Secrets.** None added to code, config, tests, fixtures, Dockerfiles or logs. Deleting a committed secret does not remove it from git history; rotation does.
- **Data exposure.** Responses and logs carry only the fields needed. Errors shown to users carry no stack traces, queries or internal hosts.
- **Dependencies.** A new package is the real one (check the name for typosquats), maintained, pinned in a lockfile, and has no unexpected install script. A major bump of an auth, crypto, parser or serialization library gets a closer read.
- **Weakened controls.** Deleted or bypassed checks, middleware, CSRF protection, validation, rate limits, audit logging or security tests; widened CORS, CSP, IAM or network rules; new feature flags that skip a check.
- **Infrastructure and containers.** Images pinned by digest or exact version, not running as root, no secrets in build arguments or layers. For AWS, the aws pack.
- **Agent instruction files.** A new hook, permission allow rule or MCP server in `CLAUDE.md`, `AGENTS.md`, `.claude/`, `.mcp.json` or `.cursor/` runs on every machine that opens the repo. Review it as code.
