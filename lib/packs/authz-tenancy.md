# Pack: authorization and multi-tenancy

Load whenever the system has user roles, takes object IDs from requests, or serves several customers (tenants) from one system. This applies to any technology. A check suggests where to look; it proves nothing on its own.

## Object and function checks

- **Does every lookup by ID check that the caller may access that object?** This weakness is called IDOR (insecure direct object reference) or BOLA (broken object level authorization): changing an ID in a request reaches someone else's data. Trace each ID taken from a path, query, body, header or GraphQL argument to the query that loads it. Why: it is the most common serious API flaw. Good: the query itself is scoped (`WHERE id = ? AND tenant_id = ?`), or one policy check runs before anything is returned or changed. A random UUID is not a control.
- **Do batch, bulk, export and nested-object paths check every ID?** Why: a check on the parent often skips the children, such as a GraphQL resolver for `invoice.customer` or `POST /bulk-delete` with a list. Good: the same check per object, or a scoped query.
- **Are privileged functions checked on the server?** This is broken function-level authorization: admin routes hidden only in the UI. Good: deny-by-default middleware with a role check per route, and a test that a normal user gets 403 on each admin route.
- **Can a request set fields it should not?** This is mass assignment: binding the request body straight to a model lets a caller set `role`, `is_admin`, `tenant_id`, `owner_id`, `price` or `status`. Good: an explicit list of writable fields per endpoint.
- **Does a response return more than the caller should see?** Whole-object serializers leak password hashes, internal notes, other users' emails or other tenants' fields. Good: an explicit response schema per endpoint.
- **Does the check run before the effect?** Why: a check after the write, or a check and a write in different transactions, can be raced. Good: check first, in the same transaction or with a conditional write.

## Keeping customers apart

- **Where does the tenant ID come from?** Why: a tenant ID from the request body, a header, a subdomain or a query parameter can be changed by the caller. Good: taken from the verified login token or session, and membership checked on the server.
- **Is the tenant part of every key and filter outside the main database?** Caches (keys must include the tenant), queues and background jobs (the job carries the tenant and re-checks access when it runs), search indexes (a tenant filter in every query), exports and reports, file storage paths (never built from user input), logs and analytics, and AI memory or retrieval. Why: these are where cross-customer leaks happen once the database is right.
- **If the database enforces tenancy (row-level security or an ORM default scope), what bypasses it?** Raw queries, admin or migration connections, `unscoped()` calls, connection pools that keep a previous request's tenant setting. Good: the tenant is set per transaction, bypasses are listed and reviewed, and a test proves one tenant cannot read another's rows.
- **Do webhooks and callbacks trust IDs in the payload?** Good: the signature is verified (HMAC over the raw body, constant-time compare, a timestamp to stop replays), then the object is looked up within the tenant the webhook belongs to.

## Login, roles and support access

- **Are tokens verified fully?** Good: the signature with a fixed algorithm list (never `none`, never a public key accepted as an HMAC secret), plus `exp`, `iss` and `aud`. Roles come from the server's records or a signed claim, never from a client-editable value.
- **Can someone join or reach another tenant through invites or email changes?** Single-use, expiring invite tokens bound to an email; verified email before auto-joining by domain; re-authentication before changing email or password.
- **Is admin impersonation or support access logged and limited?** Good: an audit entry with who, whom, why and when; time-limited; visible to the customer where the contract says so; no impersonation of other admins.

## Tests that prove it

- **Is there a test that user A in tenant 1 cannot read, change or delete tenant 2's object through each new route?** Good: one negative test per route and verb, plus one for a lower role on each privileged action.
