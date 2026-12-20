# Mode: quick question

## When to use

A narrow question with a short answer, such as "Is it fine to log the request ID?"

## Inputs

The question, and any file, function, setting or link it names.

## Step 1: answer here

1. Read only what the answer needs: the files the question names, and a `search` for the function or setting name.
2. Answer in your reply. Write no plan and no files.
   - First line: the answer, yes or no where possible.
   - Then up to five short reasons or conditions, citing `file:line` for code you read.
   - If the answer turns on a fact you cannot see, name the fact and answer for the stricter case.
3. If the question touches an area that needs a closer look (login, permissions, secrets, input handling, data stores, CI/CD, infrastructure, dependencies, AI or agents, agent instruction files, or a weakened control) and the honest answer depends on code you were not shown, end with a ready-to-use command, such as `/security review` or `/security threat-model for <the system>`.

## Step 2

None. A quick question never reaches step 2.

## Checks: common quick answers

- **Logging.** Never log passwords, tokens, session IDs, API keys, `Authorization` or `Cookie` headers, or full card numbers. Emails, names and IP addresses are personal data: log them only where policy allows. Request, user and tenant IDs are fine.
- **Storing passwords.** Argon2id, scrypt or bcrypt through a maintained library. Never MD5, SHA-1, or a plain or salted SHA-256.
- **Random tokens.** A cryptographically secure generator (`secrets` in Python, `crypto.randomBytes` in Node, `crypto/rand` in Go, `SecureRandom` in Java), at least 128 bits. Never `Math.random` or `random`.
- **Comparing secrets.** Constant-time comparison, such as `hmac.compare_digest` or `crypto.timingSafeEqual`.
- **Session cookies.** `HttpOnly`, `Secure`, `SameSite=Lax` or `Strict`; a new session ID after login.
- **CORS.** Allow exact origins from a list. Never reflect the request's `Origin` while allowing credentials, and never trust `null`.
- **JWT.** Verify the signature with a fixed list of algorithms; check `exp`, `iss` and `aud`; reject `alg: none`; never decode without verifying.
- **Encryption.** Authenticated encryption from a vetted library (AES-GCM or ChaCha20-Poly1305) with a unique nonce. No ECB, no home-made schemes. Keys come from a secrets manager or KMS.
- **Redirects.** Allowlist destinations or use relative paths. Never redirect to a URL taken from the request.
- **File paths from users.** Resolve the path and check it stays inside the intended folder, or map IDs to files on the server.
- **Fetching a URL from users.** This is server-side request forgery (SSRF): the server is tricked into calling internal addresses. Allowlist hosts and block private, loopback and metadata addresses (such as `169.254.169.254`) after DNS resolution, on every redirect.
- **Webhooks.** Verify the signature (HMAC over the raw body, constant-time compare) and a timestamp to stop replays.
- **Rate limits.** Login, password reset, sign-up, invite and any endpoint that sends email or SMS.
