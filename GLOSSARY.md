# Glossary

**Skill**:
A packaged set of instructions that guides Claude through one kind of task, with a person in the loop.

**`/security`**:
The one skill engineers install, in the plugin `security-engineering`. It gives security help through a set of modes. If another skill already uses the name, the full form is `/security-engineering:security`.

**Mode**:
One kind of help inside `/security`: help, quick question, change review, design review, threat model, security brief or finding triage. Engineers name a mode, or the skill picks one from what it is given and says why.

**Change review**:
A security review of a code change on the current branch.

**No review needed**:
The answer to a trivial code change. Whitespace-only changes qualify; typo, comment and log-wording changes qualify only if the closer-look script found nothing. Shown in the terminal only, with no files. When unsure, the skill does a change review instead.

**Design review**:
A security review of a design or architecture document.

**Threat model**:
A structured look at a system: what data it holds, where trust changes, what could go wrong, and how to prevent it.

**Security brief**:
A one-page security summary of documents handed over, ending with a recommended next step. It has no verdict.

**Finding triage**:
Checking one scanner finding, alert or reported vulnerability against the actual code or configuration to decide whether it is real.

**Area that needs a closer look**:
A kind of change that carries more risk, such as authentication, secrets, CI/CD workflows or AI agent code. The skill reviews these more closely.

**Trust boundary**:
A line where the level of trust changes, such as between the internet and an internal service, or between two customers' data.

**Multi-tenant**:
One system serving several customers (tenants), whose data must stay separate.

**STRIDE**:
A checklist of six threat kinds: Spoofing, Tampering, Repudiation, Information disclosure, Denial of service and Elevation of privilege.

**Pack**:
A short checklist of common security problems for one technology, such as AWS or GitHub CI/CD. Loaded only when that technology is present. It suggests; it never proves.

**Lens**:
A checklist that applies to any technology when a system has a certain trait, such as user roles or several customers.

**LLM**:
Large language model.

**Agent**:
An LLM that can call tools and take actions, not only answer.

**MCP (Model Context Protocol)**:
The standard way AI tools such as Claude connect to outside tools and data. An MCP server provides such tools.

**Prompt injection**:
Instructions hidden in content an AI reads, such as a web page or tool output, that try to make it do something it should not.

**Rule of Two**:
An agent should not combine all three of: reading untrusted input, access to sensitive data or systems, and the ability to act or send data out.

**Finding**:
A security problem the skill reports, with what it is, why it matters, where it is, a fix and a rating.

**Rating**:
Impact times Likelihood, each from 1 to 3: 1 to 2 Low, 3 to 4 Medium, 6 High, 9 Critical. Written on one fixed line, such as `Rating: Impact 3 × Likelihood 2 = 6 (High)`.

**Verdict**:
The outcome of a review: NO BLOCKERS, CONDITIONS, CHANGES NEEDED or NEEDS MORE INFO, chosen by the rules in spec section 6. Finding triage uses CONFIRMED, FALSE POSITIVE, NOT REACHABLE, FIXED SINCE <commit> or NEEDS MORE INFO. Verdicts are advice.

**Assumption**:
A fact the skill could not confirm, for example after an "I don't know" answer. Assumptions are listed and always make the result stricter.

**Proof of concept (PoC)**:
A small script that shows a confirmed finding is real. The skill writes it; the engineer runs it, never against production.

**Plugin**:
An installable package of skills and hooks for Claude Code. `/security` ships in the plugin `security-engineering`.

**Hook**:
A small script that Claude Code runs before each tool use, such as a command, a file write, a web fetch, a subagent or an MCP tool call, and that can block it.

**Guard hook**:
The `/security` hook that checks every tool use. Claude Code starts it as `/bin/bash` with the path of `scripts/guard`, with no shell in between, so the plugin's folder path is only ever a path and the guard file needs no execute bit. It leaves Read, Grep and Glob to the normal permission rules, lets Bash run only the skill's own scripts, without a prompt, asks the engineer to confirm each web fetch and each listed connector read, and blocks everything else, including when it fails. A script counts as the skill's own only in one exact form, `/bin/bash <plugin folder>/scripts/<name> <plain arguments>`, with one space after `/bin/bash` and nothing between it and the path. That is the same reason the guard file itself needs no execute bit: a plugin copy can arrive without execute bits, and a script started this way still runs, so the only accepted form is the one that always works. Naming a script on its own, or putting a bash option or an environment variable in front of it, is blocked. It turns on when the engineer starts `/security` and stays on until `/clear` or exit. `/resume` drops it, so a `/security` session should not be resumed for other work.

**Guard check**:
The proof, taken at the start of every `/security` run, that the guard hook is on in this chat. The locked-down helper runs one command, `guard-probe`. The guard hook runs first, writes the marker `~/.security/guard-live/<session id>` and allows the command; `guard-probe` then reads the marker and prints `guard: live`. The helper goes on only on that exact line, so a script decides this, not a model reading an error message. Anything else stops the run and points the engineer to `/security setup`.

**Setup record**:
The file `~/.security/setup-ok`, holding `version=<plugin version>`. `setup-check` writes it when every one of its checks passes and removes it when any check fails, so the record is the one durable answer to "has setup passed on this machine, for this version of the plugin?". `new-run` reads it before it makes a run folder. When it is missing, or names another version, `new-run` runs `setup-check` itself and reads the record again, so a healthy machine puts its own setup in place without a setup round in the engineer's chat; only if the record is still missing does the run stop and the engineer see the setup steps. The record counts as missing when it is absent, is a symbolic link, is not a plain file the engineer owns, or does not hold exactly that one line.

**Guard-live marker**:
The file `~/.security/guard-live/<session id>`, holding the word `live` and the time in seconds. The guard hook writes it when it decides a `guard-probe` call, and it is the one file the guard ever writes. `guard-probe` accepts it only when it is less than 15 seconds old, so only the guard that decided this very call can have written it.

**Wrapper script**:
A small script that runs another program with only an approved list of commands and options. `git-read` and `gh-read` are the only way the skill runs git and `gh`.

**Connector**:
An MCP server that gives Claude access to an outside tool. In 1.0.0 the skill may use only the GitHub, Jira and Slack read tools listed in `connectors-read.txt`.

**finalize**:
The script that turns Claude's draft report into saved files: it removes secrets, runs every check, builds the HTML page and moves the files into the run folder. Claude writes only the draft, in the staging folder.

**Staging file**:
The draft report Claude writes in `~/.security/staging/`, the only place it may write. `finalize` checks it before anything is moved into the run folder.

**Checked and cleared**:
A report section listing each possible problem the skill looked at and dropped, with the control that cleared it.

**Near-miss**:
A test case that looks like a problem but is not, used to check that a rule does not fire when it should not.

**Exit code**:
The number a program returns when it finishes. The skill's scripts use 0 for OK, 1 for "found something" and 2 for an error. The guard hook exits 2 to block; to allow or ask, it exits 0 with a decision.

**Subagent**:
A helper agent that Claude starts for part of a task. `/security` uses none in 1.0.0, and the guard blocks them.

**Merge-base**:
The commit where a branch split off from the default branch.

**Base**:
What a change review compares the branch with: the merge-base with `origin/HEAD`, else `origin/main`, else `origin/master`, unless the engineer gives `--base`. The plan shows it.

**Run folder**:
The folder outside any repo where one run's files are saved: `report.html`, the main view for the engineer, and `report.md`, the same content for Claude or another tool to read.

**Paste line**:
The last line of the terminal summary, for the engineer to paste into their working session, such as "Read <path>/report.md and fix finding 1."

**Advice, not sign-off**:
Every output is guidance for the engineer, not a security approval. Serious results tell the engineer to talk to the security team.

**Security platform**:
A separate, later effort that will handle storing, sharing and tracking results. The skill itself stores and sends nothing.

**Sample system**:
A fictional system with security problems planted on purpose, used to test the skill.
