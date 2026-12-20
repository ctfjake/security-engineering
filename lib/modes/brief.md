# Mode: security brief

## When to use

Documents handed over with no clear question, such as when taking over a system.

## Inputs

Document paths, a folder, links, or pasted text. The system's code, if it is in the repo.

## Step 1 (look)

1. List every document handed over. For a folder in the repo, run `list-files <folder>`; for a folder outside the repo, ask the engineer to name its files. Say which documents you will read, and which you will skip and why.
2. Skim for the system's purpose, its data, its components and its third parties.
3. Ask questions, as the plan template says, only to fill gaps the brief cannot work around, such as which environment matters or who owns the system now.

## Step 2 (review)

1. Read every listed document in full.
2. Pull out:
   - what data the system holds, and what it is worth;
   - who talks to whom;
   - how users and services log in;
   - third parties, and what they receive;
   - where documents disagree with each other or with the code;
   - red flags (checks below);
   - open questions.
3. Recommend the next mode (`design`, `threat-model` or `review`), with the reason.

## In the report

- Front matter verdict: `none`.
- At a glance: one short paragraph each for data, who talks to whom, login and third parties. Then "Recommended next: `/security <mode>`, because <reason>."
- What you need to do: the recommended next mode first, then who should answer each open question.
- Findings: red flags only, each rated, cited to a document heading or `file:line`, and proven with a `Proof:` quote from there (or `Proof: your request: "<their words>"` for pasted text). A red flag that something is missing needs `Searched:`. A document you could not quote stays under Assumptions.
- Checked and cleared: worries the documents answer, with where.
- Assumptions: where documents disagree (cite both sides), and the open questions.

## Checks: red flags

- Shared or long-lived credentials, secrets written in documents, or no rotation.
- An admin path, debug endpoint or internal tool reachable from the internet.
- No statement of how customers' data is kept apart.
- Personal or payment data with no rule for keeping and deleting it.
- A third party with broad access and no review of it.
- No audit log for admin actions, permission changes or data exports.
- An LLM or agent with tools and access to untrusted text.
- Single points of control: one person or one key that can change production with no review.
- A document that contradicts the code. Trust the code and say so.
- Nobody named as owner, or an owner who has left.
