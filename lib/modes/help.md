# Mode: help

## When to use

"How do I use this?" or "Which mode do I need?" The /security skill answers this itself, in the engineer's chat. No helper, no files.

## Inputs

The engineer's words after `help`, if any.

## Steps

1. Pick the mode that fits what the engineer described, using the table below. With nothing described, give the table.
2. Answer in a few lines:
   - the mode, and why it fits;
   - one ready-to-use example prompt for it;
   - the installed version, which the /security skill states;
   - the guide path.

## What /security does

It helps with security while you build. It reads what you give it inside a locked-down helper: a separate, temporary Claude that cannot edit files, run commands or send anything out. Its result comes back into your chat. It gives advice, not sign-off.

## Modes

| Mode | Use it for | Example |
|---|---|---|
| `setup` | Runs by itself inside your first run. Run it yourself if a run stops and says nothing was reviewed, or to see the checks. | `/security setup` |
| `help` | Which mode to use, or how a run works. | `/security help I'm adding a CSV export` |
| `question` | A narrow question with a short answer. | `/security question is it fine to log the request ID?` |
| `review` | A code change on your branch. The default. | `/security review` |
| `design` | A design or architecture document. | `/security design docs/export-design.md` |
| `threat-model` | A new system or a big change (see below). | `/security threat-model for the new billing webhook service` |
| `brief` | Documents for a system you are taking over. | `/security brief docs/handover/` |
| `triage` | A scanner finding, GitHub alert or reported vulnerability. | `/security triage https://github.com/<org>/<repo>/security/code-scanning/42` |
| `fix` | Fixing findings from a report, in a new chat. In the chat that ran the review, just say "fix finding 1". | `/security fix 1 ~/.security/runs/<repo>/<run>/report.md` |

## Which mode does a change need?

- A typo, comment or whitespace change: `/security review` says "No review needed" in seconds.
- An ordinary change: `/security review`.
- A new trust boundary (a line where the level of trust changes, such as internet to internal service), serving several customers from one system, a new store of sensitive data, a new third party handling your data, or a new use of an LLM or agent: `/security threat-model`.

## How a run works

1. On your first run, /security checks your setup by itself, inside the run. On a machine that has what it needs, the run no longer stops for a setup round, though you may still see the one line `Setup OK. /security is ready.` When something is missing, the run stops before it reads anything, says what it will install and the command, and Claude Code asks you to allow it. After that you see the same one line.
2. Step 1 of 2: the helper reads what you gave it and shows a short plan: what it will look at, then up to 8 questions. Each question has a best guess, which is always the stricter option.
3. Answer the questions you can, by number, such as `1: billing admins only. 3: no`. Any reply moves the run on. A question you skip, or answer "I don't know", keeps its best guess as an assumption, and assumptions make the result stricter. To end the run instead, say `stop`.
4. If an answer raises something important, the helper asks a few more questions, at most two more times.
5. Step 2 of 2: several reviewers (two for a small change, three for a bigger one, five for a whole codebase, a design or a threat model) each review it on their own, at the same time, each with its own focus. A checker then merges their findings, re-reads the code to try to disprove each one, drops what it disproves, and saves a report. A finding that two or more reviewers reached on their own says "found by 2 of 3 reviewers". You see the verdict, the findings in order of risk, and the report path.
6. Say "fix finding 1", "fix 2 and 3", "fix all" or "skip 2" in the same chat. For each finding, Claude first checks that the code still matches it. Then it shows a short card (the change, the steps only you can take, and the check) and the exact diff, and waits for your OK. It makes the change with Claude Code's edit tool, runs the check when it can, and tells you what is still yours to do.

## Tips

- Give a file path or a link instead of pasting an outside alert or document, when you can. Then only the helper reads it.
- In your answers you can also ask for another mode or name more files.
- When the helper asks to fetch a web address, approve only links you gave it.
- A run that stops and says nothing was reviewed: run `/security setup`, then run it again in a new chat.
- Think a result is wrong? Add the missing fact and run it again, or tell the security team.
