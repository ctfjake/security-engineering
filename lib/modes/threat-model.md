# Mode: threat model

## When to use

A new system or a big change: a new trust boundary, a move to serving several customers from one system, a new store of sensitive data, a new third party handling the system's data, or a new use of an LLM or agent.

## Inputs

A description, design documents, a link, and the code if it exists. An earlier threat model is background only, with its date.

## Step 1 (look)

1. Read what was handed over. Draft the scope: what is in, and what is out.
2. List the data and what it is worth (secrets, customer data, personal data, payment data, internal data), the actors (users, admins, support staff, other services, third parties, attackers) and the entry points.
3. Sketch the data flows and trust boundaries you will draw.
4. Ask questions, as the plan template says, about scope, users, where it runs and which data matters most.

## Step 2 (review)

1. Draw one data-flow diagram in a mermaid code block, following the Diagrams rules in the report template: `flowchart LR`, one subgraph per trust boundary titled with what it separates, every arrow labeled with the data that moves, 15 nodes or fewer. Show each process, data store and outside actor.
2. For each flow that crosses a trust boundary, and each data store, walk STRIDE:
   - **Spoofing:** can someone pretend to be another user or service?
   - **Tampering:** can data be changed in transit or at rest without anyone noticing?
   - **Repudiation:** can someone deny an action because nothing recorded it?
   - **Information disclosure:** can data reach someone who should not see it?
   - **Denial of service:** can one caller exhaust it or run up its costs?
   - **Elevation of privilege:** can someone gain rights they should not have?
3. Keep only threats that apply to this system, each with a concrete attacker and path. Put a threat that a cited control already stops under Checked and cleared. Drop generic ones.
4. Rate each threat and give a fix. Prefer a safe-by-default design over a procedure, and a check in code or CI over a written note.
5. Use the packs for the technologies in scope.

## In the report

- At a glance: the scope (in and out), the data and what it is worth, the diagram, then the verdict.
- Findings: one per threat, titled with its STRIDE kind, such as "F2. Information disclosure: exports readable across customers".
- Where: the diagram flow or store, plus the document heading or `file:line`.
- Proof: the code or document line that the threat runs through, such as the line that sends user text to the model. For a deployed setting, quote the engineer's answer. A threat with no such line and no such answer is a guess: list it under Assumptions, with `Missing:` when the verdict depends on it. A threat that says a control is missing in code needs `Searched:`; a control you assume is absent but could not search for, such as a console setting, goes under Assumptions and still counts as absent in the rating.
- Assumptions: every scope guess, and every control assumed but not seen. An assumed control counts as absent.

## Checks

- Every trust boundary has authentication on the receiving side, and every flow across it is encrypted.
- Every data store has an owner, a short list of who can read it, and encryption at rest.
- Customers' data stays separate everywhere it goes, including caches, queues, search, exports, backups and model prompts.
- Admin and support paths are as well protected as user paths, and audited.
- Third parties get the minimum data and a scoped, revocable credential.
- Webhooks in and out are signed, and outbound calls cannot be pointed at internal addresses.
- Secrets live in a secrets manager and rotate; nothing long-lived sits in code, images or CI.
- Expensive operations (exports, reports, model calls) have per-caller limits.
- Any LLM or agent passes the Rule of Two in the llm-agents-mcp pack.
