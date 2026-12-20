# Getting started with /security

`/security` is a Claude Code plugin from your security team. It helps with security while you build: quick answers, reviews of a code change or a design, threat models, briefs, and checks of scanner findings. It gives advice, not sign-off.

You use it in the chat you are already working in. Anything untrusted that it reads (your code, documents, alerts, tickets) is read by a **helper**: a separate, temporary Claude that a **guard** keeps from editing files, running commands or sending anything out. The guard is a small script, part of the plugin, that checks every action the helper tries. Your own chat works as normal.

This page takes you from nothing to your first review in about ten minutes.

## 1. Check the requirements

| What | How to check | How to get it |
|---|---|---|
| A Mac | | 0.1.0 supports macOS only. |
| Claude Code 2.1.295 or later | `claude --version` | `claude update` |
| `jq`, a small tool for reading JSON | `jq --version` | `/security` offers to install it on your first run. |
| The GitHub command-line tool `gh`, signed in (only for GitHub alerts and pull requests) | `gh auth status` | `brew install gh`, then `gh auth login` |

## 2. Load the plugin

For now, the plugin loads straight from a copy of its repo. Start Claude Code in your project like this:

```
claude --plugin-dir <path to the security-engineering repo>
```

Do this each time you start Claude Code until the plugin is published. The command is `/security`. If another skill already uses that name, use `/security-engineering:security` instead.

## 3. Setup runs by itself

The first time you run `/security`, and after each update, it checks your setup before it starts. On a machine that has what it needs, that check now happens inside the run itself, so the run no longer stops to ask you for a setup round. Claude may still run the check in your chat of its own accord and show you its one line, `Setup OK. /security is ready.`

If something is missing, the run stops before it reads anything and your chat shows:

```
  First run: checking your setup…
```

It then tells you what it will install and the exact command, such as "I need to install jq. I'll run `brew install jq`." Claude Code asks you to allow the command. A problem it cannot fix for you comes with one line that says what to do.

To check again at any time, run `/security setup`. It prints the same single line when all is well. `/security setup --verbose` lists every check.

## 4. Your first review

On the branch you want checked, in your normal chat:

```
/security
```

A run has two steps, with your answers in between:

```
> /security review the export change and docs/export-design.md
  Step 1 of 2 · /security 0.1.0: reading what you gave me (about a minute)…
  <a short plan: what it will look at, then up to 8 questions>
> 1: billing admins only. 2: no, it is internal only.
  Checking your answers…
  <sometimes a few more questions, which you answer the same way>
  Step 2 of 2: 2 reviewers are checking this in parallel, then a checker re-checks every finding (a few minutes)…
  <the verdict, the findings in order of risk, the report path, and what to say next>
```

In step 2, several **reviewers** (separate locked-down helpers) review the same material at the same time, each with its own focus, such as "access and data exposure" or "untrusted input and execution". A small change (under about 200 changed lines) gets two, a bigger change three, and a whole codebase, a design or a threat model five. Working apart, they cover each other's blind spots. A **checker** then merges their findings, re-reads the code to try to disprove each one, and drops what it disproves, listing it under "Checked and cleared" with the reason.

It reviews every change on your branch, including files you have not committed yet. If the change is trivial, such as a typo fix, it says "No review needed" after step 1 and stops.

## 5. Answer the questions

The plan is short. It looks like this:

> **Plan:** change review of branch `add-export`, because you asked about the export change.
>
> **What I'll look at**
> - New export route and who may call it (`api/export.py`)
> - Export queries and how they pick the customer (`db/queries.sql`)
>
> **Questions.** Answer any by number, such as `2: admins only`. Skipped ones use my best guess.
>
> 1. Who should be allowed to export a customer's invoices?
>    *Best guess: only that customer's billing admins.*
> 2. Is the app reachable from the internet, with real customer data?
>    *Best guess: yes.*

Each question has a **best guess**, which is always the stricter option.

- Answer the questions you can, by number: `1: billing admins only. 2: no, it is internal only.` Any reply moves the run on.
- A question you skip, or answer "I don't know", keeps its best guess as an **assumption**: a fact the review could not confirm. Assumptions make the result stricter, and the report lists them so you can check them.
- If an answer raises something important, such as "support staff can export too", the helper asks a few more questions first. This happens at most two more times.
- In your answers you can also ask for another mode, such as "do a threat model instead", or name more files.
- To end the run instead, say `stop`.

## 6. Read the result

Step 2 ends with a short summary: the verdict, the findings in order of risk with "Done when" for each, and the path of the full report (`report.html` opens in your browser). A finding that two or more reviewers reached on their own says so, such as "found by 2 of 3 reviewers". The report lists findings highest risk first and quotes your answers under Assumptions. The verdicts are:

| Verdict | Means |
|---|---|
| NO BLOCKERS | Only low-risk findings, or none. |
| CONDITIONS | Fix the listed items before release. |
| CHANGES NEEDED | Fix the listed items before merging. |
| NEEDS MORE INFO | Key facts are missing; the report says which. Never a pass. |

Finding something before merging is the point; the security team expects it.

## 7. Fix findings in the same chat

Say `fix finding 1`. You can also say `fix 2 and 3`, `fix all` or `skip 2`. Claude takes one finding at a time:

1. It reads the finding in the report and checks that the cited code still says what the report quotes. If the code has changed, it says so, quotes the line as it is now, and moves on.
2. It shows a short card:

   > **Fix 1 · High** · Export route does not check the org
   >
   > - **Change:** `api/invoices.py`: return 403 when the org in the URL is not the caller's org.
   > - **Check:** a test where an admin of one org exports another org's invoices gets 403.

3. Under the card it shows the exact change as a diff, built from the lines it just read. Say `OK` to apply it, or say what to change.
4. It makes the change with Claude Code's edit tool, so you see the real diff.
5. It runs the check when it can: a search, or your repo's own test command. It quotes the result. Otherwise it tells you what to check.
6. It ends with `Finding 1: fixed in code.`, the steps that are still yours (such as rotating a key), and the next finding to fix.

It never runs a command or a proof of concept taken from a report. You run those yourself, against a local or development setup. For a leaked secret, it asks you to rotate the secret before it opens the file that holds it.

To fix findings in a new chat, give the report path: `/security fix 1 ~/.security/runs/<repo>/<run>/report.md`.

**If hidden instructions were found.** Sometimes code, a document or an alert contains text that tries to instruct AI assistants. The report says so, and its last line tells you to start clean. Run `/clear`, then `/security fix 1 <report path>`, with the `report.md` path from that line. Do that rather than fixing in the same chat.

## 8. Give a link or a path, not a paste

When you can, give `/security` a file path or a link instead of pasting an outside alert, ticket or document into the chat. A path or link is read only by the helper. Pasted text also lands in your own chat, outside the guard.

```
/security triage https://github.com/<org>/<repo>/security/code-scanning/42
/security design docs/export-design.md
```

When the helper asks to fetch a web address, approve only links you gave it.

## Which mode do I need?

| You have | Run | Example |
|---|---|---|
| A setup problem, or a run that stopped and said nothing was reviewed | `/security setup` | `/security setup` |
| Not sure what to use | `/security help` | `/security help I'm adding a CSV export` |
| A narrow question | `/security question` | `/security question is it fine to log the request ID?` |
| A code change on your branch | `/security review` | `/security review` |
| A design or architecture document | `/security design` | `/security design docs/export-design.md` |
| A new system, a new trust boundary, data from several customers in one system, a new third party, or AI | `/security threat-model` | `/security threat-model for the new billing webhook service` |
| Documents for a system you are taking over | `/security brief` | `/security brief docs/handover/` |
| A scanner finding or GitHub alert | `/security triage` | `/security triage https://github.com/<org>/<repo>/security/dependabot/7` |
| A report to fix, in a new chat | `/security fix` | `/security fix 1 ~/.security/runs/<repo>/<run>/report.md` |

A **trust boundary** is a line where the level of trust changes, such as between the internet and an internal service.

## Tips

- If Claude wrote the change in this chat, `/security review` still starts fresh: the helper does not see your conversation.
- Think a result is wrong? Add the missing fact and run it again, or tell the security team.
- Reports are saved under `~/.security/runs/`, outside your repo, so nothing is committed by accident.
