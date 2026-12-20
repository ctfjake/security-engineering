# security-engineering

**Security help when you need it: quick answers and reviews in minutes, with the security team looped in whenever it matters.**

`/security` is a Claude Code plugin. It answers security questions, reviews code changes and designs, writes threat models and briefs, and checks whether a scanner finding is real. It gives advice, not sign-off.

## Load it

For now, start Claude Code with the plugin loaded from this repo:

```
claude --plugin-dir <path to this repo>
```

The first `/security` run checks your setup by itself and offers to install anything missing.

## Use it

Run `/security` on your branch. It shows a short plan and asks a few questions. Answer the ones you can. Then two to five reviewers, each with its own focus, review it at the same time, and a checker re-checks every finding before it saves a report. Then say "fix finding 1": it shows the change, waits for your OK, and checks the result.

The [getting started guide](docs/guide/getting-started.md) covers the rest.
