# What a skill can read from a finding link

- **Date:** 2026-12-18
- **Question:** When an engineer gives a Claude Code skill a link to a finding, what can the skill actually read from it in a machine-readable form? The link might point to a vulnerability management platform, a scanner dashboard or a code-scanning alert.

## Terms used in this document

- **Finding:** one reported security problem, such as a vulnerable line of code, a vulnerable package or a leaked secret. Some vendors call it an "alert", an "issue" or a "vulnerability".
- **API (Application Programming Interface):** a documented way for a program to request data from a service. **REST** APIs use one URL per resource. **GraphQL** APIs use one URL, and the request body says which fields to return.
- **MCP (Model Context Protocol):** an open protocol that lets an AI agent call tools exposed by a server. An "official MCP server" in this document means one published by the vendor itself.
- **CWE (Common Weakness Enumeration):** a catalogue of weakness types, for example CWE-79 for cross-site scripting.
- **CVE (Common Vulnerabilities and Exposures):** an identifier for one publicly known vulnerability, for example CVE-2021-44228.
- **GHSA (GitHub Security Advisory) ID:** GitHub's identifier for an advisory in its advisory database.
- **SAST (Static Application Security Testing):** scanning source code for flaws without running it.
- **SCA (Software Composition Analysis):** scanning dependencies for known-vulnerable package versions.
- **SARIF (Static Analysis Results Interchange Format):** a standard JSON format for static-analysis results. It can carry code paths ("code flows").
- **PAT (Personal Access Token):** a token tied to one user account.
- **OAuth:** a standard way for a user to grant an application a limited token, usually through a browser sign-in. **PKCE (Proof Key for Code Exchange)** is an OAuth extension for clients that cannot keep a secret.
- **JWT (JSON Web Token):** a signed, short-lived token.
- **RBAC (Role-Based Access Control):** permissions granted through roles.
- **Service account:** a non-human account used for automation.
- **Data flow / taint trace:** the path from where untrusted input enters ("source") to where it is used dangerously ("sink").

## Short answer

You cannot fetch any of these finding links anonymously. Every web user interface (UI) link in this survey requires a logged-in browser session. A skill can read a finding only by turning the link into an API call and sending a credential.

The GitHub links (code scanning, Dependabot and secret scanning) map cleanly. The alert number at the end of the URL is the API's alert number. Read-only fine-grained permissions exist, and GitHub's official MCP server has a `--read-only` mode.

Semgrep, DefectDojo and Seemplicity each have a public API reference with a fetch-one-finding call. However, it is not documented whether, or how, the ID in a UI link is the same as the ID that call expects. The exception is DefectDojo, whose numeric finding ID is used directly by its API.

Snyk has a public fetch-one-issue endpoint, but the ID it needs is a UUID (Universally Unique Identifier). The public docs do not show how to get that UUID from a UI link.

The documentation for Wiz is gated behind a customer login. Brinqa, Nucleus Security and Vulcan Cyber (now part of Tenable) document their APIs only partly in public, and none of them publicly documents a "UI link → API ID" mapping.

Several vendors ship official MCP servers that can read findings: GitHub, Semgrep, DefectDojo Pro, Wiz (preview), Brinqa, Nucleus Security and Tenable. The Snyk MCP server runs local scans and is not documented as reading existing platform issues. No MCP server was found for Seemplicity or Vulcan Cyber.

A skill should therefore:

- Detect the link's host and use a matching adapter for each source.
- Use read-only credentials.
- Fall back to asking the engineer to paste the finding's text or export it when the link cannot be resolved.
- Treat everything it reads as untrusted input.

## Summary table

"Browser-only?" means: is the UI link itself readable without credentials? For every source surveyed, the answer is **yes, it is login-only**. Only the API, called with a token, is machine-readable.

| Source | Public API | Official MCP | Link → API mapping | Key fields | Auth | Read-only scope | Browser-only? |
|---|---|---|---|---|---|---|---|
| GitHub code scanning | REST: `GET /repos/{owner}/{repo}/code-scanning/alerts/{alert_number}` | Yes, `github/github-mcp-server` with the `code_security` toolset | Direct. The last number in the alert URL is `alert_number`. | Rule id/name, severity, security severity, tags (CWE tags on CodeQL rules), file path and lines, message, rule help. Code flows are not in the alert JSON. | PAT (classic or fine-grained), OAuth app, GitHub App | Fine-grained "Code scanning alerts: read". Classic tokens need `security_events`, or `public_repo` for public repos only. | Yes, login-only |
| GitHub Dependabot | REST: `GET /repos/{owner}/{repo}/dependabot/alerts/{alert_number}` | Yes, `dependabot` toolset | Direct. The last number in the alert URL is `alert_number`. | Package ecosystem and name, manifest path, GHSA, CVE, CWEs, severity, vulnerable range, first patched version | Same as above | Fine-grained "Dependabot alerts: read". Classic tokens need `security_events`, or `public_repo` for public repos only. | Yes, login-only |
| GitHub secret scanning | REST: `GET /repos/{owner}/{repo}/secret-scanning/alerts/{alert_number}` plus `/locations` | Yes, `secret_protection` toolset | Direct. The last number in the alert URL is `alert_number`. | Secret type, **the secret value** (unless `hide_secret=true`), validity, file path, lines and commit | Same as above, **and** the user must be a repo admin, an org owner, a security manager or hold a custom role | Fine-grained "Secret scanning alerts: read". Classic tokens need `repo` or `security_events`. | Yes, login-only |
| Snyk | REST: `GET /orgs/{org_id}/issues/{issue_id}` | Snyk's MCP server is in the Snyk CLI, but it runs **local scans**. Reading platform issues is not documented. | **Not mappable from docs.** The REST ID is a UUID. A SNYK- vulnerability ID maps to `problems.id`. | Title, effective severity, problems (Snyk ID, CVE), classes (CWE), package name and version, fixability, risk score | Personal token, PAT, service-account token | Not documented publicly (unverified) | Yes, login-only |
| Semgrep AppSec Platform | REST: v2 `GET /api/agent/deployments/{deploymentId}/issues/v2/{issueId}` (experimental), and the v1 findings list | Yes, inside the Semgrep CLI, plus a hosted server | Not documented. The UI link format and how it maps to `issueId` are unverified. | Rule, CWE and OWASP names, file and lines, severity, confidence, **data-flow trace**, AI remediation guidance, autofix diff, SCA package and version | Bearer API token with "Web API" access, or OAuth for MCP. Team or Enterprise plan. | Yes. A "Read-only" token type for MCP, and a read-only MCP URL. | Yes, login-only |
| DefectDojo | REST: `GET /api/v2/findings/{id}/` (derived from source code) | Yes, **Pro only** (built in, `/mcp`), with `get_finding_by_id` | Numeric finding ID. The UI path is unverified. | Title, severity, CWE, vulnerability IDs (CVE), file path, line, component name and version, description, mitigation, impact, steps to reproduce | `Authorization: Token <key>` | No read-only role is documented. The MCP `core` toolset is read-only. | Yes, login-only (self-hosted or SaaS) |
| Wiz | GraphQL (details **docs gated; unverified**) | Yes, "Wiz MCP Server" (preview), AWS Marketplace listing | Docs gated; unverified | Docs gated; unverified. Public pages mention issues, inventory and configurations. | Client ID and client secret (from the Marketplace listing) | Docs gated; unverified | Yes, login-only |
| Brinqa | REST "BQL API" (Brinqa Query Language): `POST /v1/api/bql` (asynchronous) | Yes, BrinqaIQ MCP at `/brinqamax/mcp` (platform 12.3+) | Not documented. Fetching one finding by ID is unverified. | Example fields: id, connector names, first found, risk rating, status, type, recommendation | `Authorization: ApiKey <token>` | No token scopes are documented. Access inherits the user's permissions. | Yes, login-only |
| Nucleus Security | REST, with Swagger docs inside the customer console (paths **unverified**) | Yes, hosted at `https://<instance>.nucleussec.com/nucleus/mcp` | Not documented | Public docs do not list finding fields (unverified) | API key (user or API-only service account). The MCP server uses OAuth 2.0 with PKCE. | MCP tools are read-only. No read-only API role is documented. | Yes, login-only |
| Seemplicity | GraphQL-style: `finding(id:)` at `https://api.seemplicity.io/api/v1` | None found | Not documented. The example `id` is a base64 global ID that decodes to `Finding:<id_int>` (my observation of one example). | Title, severity and score, CVE, CWE, package and version, file name, line, resource, remediation, data source, original finding link, tickets | API token exchanged for a JWT, then `Bearer` | Not documented publicly (unverified) | Yes, login-only |
| Vulcan Cyber (Tenable) | REST: `https://{tenant}.vulcancyber.com/api/v1` (paths only partly public) | None found for Vulcan. Tenable has its own MCP servers. | Not documented | Not documented publicly (unverified) | `Bearer {API_TOKEN}` | Role-based. No read-only role is documented. | Yes, login-only |

## Source details

### GitHub code scanning alerts

- **API:** `GET /repos/{owner}/{repo}/code-scanning/alerts/{alert_number}` returns one alert. The docs say `alert_number` is the number at the end of the alert's URL in GitHub. [GitHub REST: code scanning][gh-cs]
  - There is also `GET .../code-scanning/alerts/{alert_number}/instances`, which returns each occurrence with its `ref`, `commit_sha`, `location` and `message`. [gh-cs]
- **Link mapping:** `https://github.com/{owner}/{repo}/security/code-scanning/42` becomes `GET /repos/{owner}/{repo}/code-scanning/alerts/42`. [gh-cs]
- **Fields:**
  - `rule.id`, `rule.name` and `rule.severity` (`none`, `note`, `warning` or `error`).
  - `rule.security_severity_level` (`low`, `medium`, `high` or `critical`).
  - `rule.description`, `rule.full_description`, `rule.tags`, `rule.help` and `rule.help_uri`.
  - `most_recent_instance.message.text` and `most_recent_instance.location` (`path`, `start_line`, `end_line` and columns).
  - `tool`, `state` and `html_url`. [gh-cs]
- **CWE:** The REST reference types `tags` only as an array of strings. CodeQL queries carry CWE tags in the form `external/cwe/cwe-NNN`, according to the CodeQL query metadata docs and changelog. [CodeQL metadata][codeql-meta], [CodeQL CLI 2.21.3 changelog][codeql-2213]
- **Data flow:** The alert JSON has no code-flow field. [gh-cs]
  - `GET /repos/{owner}/{repo}/code-scanning/analyses/{analysis_id}` with `Accept: application/sarif+json` returns "a subset of the analysis data that was uploaded" in SARIF form. [gh-cs]
  - Whether that subset includes SARIF `codeFlows` for a given tool is **unverified**.
- **Fix guidance:**
  - `rule.help` (Markdown help text).
  - Autofix endpoints: `GET`/`POST .../code-scanning/alerts/{alert_number}/autofix` and `POST .../autofix/commits`. The `POST` endpoints write and need broader access. [gh-cs]
- **Auth and read-only:**
  - The fine-grained PAT permission is **"Code scanning alerts" (read)**. [GitHub fine-grained permissions][gh-fg]
  - Classic PATs and OAuth app tokens need `security_events`, or `public_repo` for public repositories only. [gh-cs]
- **`gh` CLI:** `gh` has no dedicated code-scanning, Dependabot or secret-scanning subcommand. Use `gh api` instead. It is authenticated and fills in `{owner}` and `{repo}` from the current repository, for example `gh api repos/{owner}/{repo}/code-scanning/alerts/42`. [gh api manual][gh-api]

### GitHub Dependabot alerts

- **API:** `GET /repos/{owner}/{repo}/dependabot/alerts/{alert_number}`. The alert number is the number at the end of the alert's URL. [GitHub REST: Dependabot alerts][gh-dep]
- **Link mapping:** `https://github.com/{owner}/{repo}/security/dependabot/7` becomes `GET /repos/{owner}/{repo}/dependabot/alerts/7`. [gh-dep]
- **Fields:**
  - `dependency.package.ecosystem`, `dependency.package.name` and `dependency.manifest_path`.
  - `security_advisory.ghsa_id`, `cve_id`, `summary`, `description`, `severity` and `cwes[]` (`cwe_id`, `name`).
  - `security_vulnerability.vulnerable_version_range` and `first_patched_version.identifier`. [gh-dep]
  - There is no source file or line, because this is an SCA finding about a manifest.
- **Auth and read-only:**
  - The fine-grained permission is **"Dependabot alerts" (read)**. [gh-fg]
  - Classic tokens need `security_events`, or `public_repo` for public repositories only. [gh-dep]

### GitHub secret scanning alerts

- **API:**
  - `GET /repos/{owner}/{repo}/secret-scanning/alerts/{alert_number}` returns the alert.
  - `GET .../secret-scanning/alerts/{alert_number}/locations` returns where the secret was found. [GitHub REST: secret scanning][gh-ss]
- **Link mapping:** `https://github.com/{owner}/{repo}/security/secret-scanning/3` becomes `GET /repos/{owner}/{repo}/secret-scanning/alerts/3`. This follows the same "number at the end of the URL" pattern as the other alert types. The secret-scanning reference itself only describes `alert_number` as "the alert number", so treat this mapping as **likely but not stated verbatim**. [gh-ss]
- **Fields:**
  - `secret_type`, `secret_type_display_name`, **`secret` (the literal secret value)**, `validity` (`active`, `inactive` or `unknown`) and `locations_url`. [gh-ss]
  - Locations of type `commit` include `path`, `start_line`, `end_line`, `commit_sha` and `blob_url`. [gh-ss]
- **Hiding the secret:** The `hide_secret` parameter defaults to `false`, so **the literal secret is returned by default**. [gh-ss]
- **Auth and read-only:**
  - The fine-grained permission is **"Secret scanning alerts" (read)**. [gh-fg]
  - Classic tokens need `repo` or `security_events`.
  - The user must also be a repository administrator, an organization owner or security manager, or hold a custom role with permission to view secret scanning alerts. [gh-ss]

### GitHub MCP server (all three alert types)

- **Repository:** `github/github-mcp-server`. [github-mcp-server][gh-mcp]
- **Toolsets:**
  - `code_security`: `get_code_scanning_alert`, `list_code_scanning_alerts` and `update_code_scanning_alert`.
  - `dependabot`: `get_dependabot_alert`, `list_dependabot_alerts` and `update_dependabot_alert`.
  - `secret_protection`: `get_secret_scanning_alert`, `list_secret_scanning_alerts` and `update_secret_scanning_alert`.
  - `security_advisories`: global and repository advisory tools. [gh-mcp]
- **Read-only mode:** A `--read-only` flag skips write tools. [gh-mcp]
- **Secret values:** `get_secret_scanning_alert` and `list_secret_scanning_alerts` take a `hide_secret` parameter that **defaults to false**. [gh-mcp]
- **Auth:**
  - The remote server at `https://api.githubcopilot.com/mcp/` accepts OAuth or a PAT sent as a Bearer header.
  - The local server accepts OAuth (on github.com) or the `GITHUB_PERSONAL_ACCESS_TOKEN` environment variable. [gh-mcp]

### Snyk

- **API:**
  - `GET /orgs/{org_id}/issues/{issue_id}` is listed in the REST Issues reference. The request and response schema sit in an embedded OpenAPI file that was not readable as text. [Snyk Issues reference][snyk-issues]
  - The example base URL is `https://api.snyk.io/rest`. [Snyk API authentication][snyk-auth]
- **IDs and link mapping:**
  - The REST issue ID is a UUID generated when an issue is found by a scan, for example `4a18d42f-0706-4ad0-b127-24078731fbed`.
  - The older V1 API uses Snyk Vulnerability Database IDs such as `SNYK-JS-LODASH-6139239`. [Snyk issue IDs][snyk-ids]
  - The migration guide maps the V1 `issueData.id` (the SNYK- ID) to REST `problems.id` where the source is "Snyk". It is not mapped to the issue UUID. [Snyk V1→REST migration guide][snyk-mig]
  - Snyk's public docs do not describe a Snyk UI URL format, or how to get the REST `issue_id` from one. **The link cannot be mapped to the single-issue endpoint from public docs alone (unverified).** A skill would probably need to list the org's issues and filter them.
- **Fields (REST names from the migration guide):** [snyk-mig]
  - `title`, `problems.id` (Snyk ID; CVE where the source is "NVD") and `classes.id` (CWE).
  - `coordinates.representations.dependency.package_name` and `package_version`.
  - `coordinates.is_upgradable`, `is_pinnable`, `is_patchable`, `is_fixable` and `coordinates.reachability`.
  - `severities.score` and `severities.vector`, `risk.score` and `exploit_details.maturity_levels`.
- **Severity field name:** The V1→REST guide calls the severity field `effective_severity`. The GA (generally available) migration guide refers to `effective_severity_level`. [Snyk GA migration guide][snyk-ga-mig] **The exact name is unverified.**
- **File and line for code (SAST) issues:** A path `coordinates[].representations[].sourceLocation` is described only by a third-party parser (DefectDojo). **Unverified against Snyk's schema.** [DefectDojo Snyk Issue API parser][dd-snyk]
- **Auth:**
  - Personal access token, legacy personal API token, or **service account token** (recommended for automation).
  - The header is `Authorization: token API_TOKEN`. [snyk-auth]
- **Read-only:** The authentication page does not describe read-only service-account roles. **Unverified.** [snyk-auth]
- **MCP:**
  - Snyk ships an MCP server inside the Snyk CLI (`snyk mcp`). It is designed to run locally. [Snyk MCP docs][snyk-mcp]
  - Its source is `snyk/studio-mcp`. The listed tools are `snyk_sca_scan`, `snyk_code_scan`, `snyk_iac_scan`, `snyk_container_scan`, `snyk_sbom_scan`, `snyk_secret_scan`, `snyk_aibom`, `snyk_package_health_check`, `snyk_trust`, the `snyk_auth` / `snyk_logout` / `snyk_auth_status` tools and `snyk_version`. [snyk/studio-mcp package][snyk-studio]
  - None of them is documented as fetching an existing platform issue by ID. They run scans.

### Semgrep (AppSec Platform)

- **API (single issue):**
  - `GET https://semgrep.dev/api/agent/deployments/{deploymentId}/issues/v2/{issueId}`.
  - It is marked **experimental**: "It may change or be removed without notice." [Semgrep Get Issue][sg-issue]
- **API (list):**
  - `GET https://semgrep.dev/api/v1/deployments/{deploymentSlug}/findings` has filters for `ref`, `repos`, `status`, `severities`, `rules` and `issue_type`.
  - **There is no filter by finding `id`.** [Semgrep list findings][sg-list]
- **Link mapping:**
  - The docs show org pages such as `semgrep.dev/orgs/-/findings`. A per-finding "details page" exists, but its URL pattern is not shown. [Semgrep findings docs][sg-findings]
  - Whether the number in a finding URL equals the v2 `issueId` or the v1 `id` is **unverified**.
- **Fields (v2 Get Issue):** [sg-issue]
  - `ruleId` and `ruleDisplayName`, `ruleCweNames`, `ruleOwaspNames`, `filePath`, `line`, `endLine`, `severity` and `confidence`.
  - **`dataflowTrace`** (`taintSource`, `intermediateVars` and `taintSink`, each with path and positions).
  - `remediation`, `autofix` (`fixCode`, `fixDiff` and `explanation`), `guidance` (`summary` and `guidanceText`), `autotriage` (`verdict` and `reason`), `codeSnippets`, `issueType` (SAST, SCA, SECRETS or AI_SAST) and `scaAttributes.cwes`.
  - **"Snippets are never returned for secrets."**
- **SCA fields (v1 list):** `found_dependency` (`package`, `version`, `ecosystem` and `transitivity`), `vulnerability_identifier`, `reachability` and `fix_recommendations`. [sg-list]
- **Auth:**
  - A Bearer token that "requires explicitly enabling `Web API` access", or the user's JWT. [sg-issue], [sg-list]
  - The API needs a Team or Enterprise tier account. [Semgrep API][sg-api]
- **Read-only:**
  - For the MCP server, the token types are Web API (read and write), **Read-only** ("allows reads only, so it can't open Autofix pull requests") and Agent (CI) token. [Semgrep MCP blog][sg-blog]
  - The docs describe a read-only MCP URL where "each area provides only its read tools." [Semgrep MCP tools][sg-mcp-tools]
- **MCP:**
  - It is official and now ships in the Semgrep CLI. The standalone `semgrep/mcp` repository is deprecated. [semgrep/mcp][sg-mcp-repo]
  - A hosted server connects to the AppSec Platform with OAuth or an API token. Its tool areas include "findings and triage" (search, filter, read snippets and history) and "fixes". [sg-blog], [sg-mcp-tools]
  - A get-one-finding-by-ID tool is **not documented**. The hosted URL is **not stated** on the pages read. **Unverified.**

### DefectDojo

- **API:**
  - API v2 is mounted at `api/v2/`, and findings are registered with `router.register("findings", FindingViewSet, basename="finding")`. [DefectDojo dojo/urls.py][dd-urls], [DefectDojo finding API urls.py][dd-furls]
  - Under standard Django REST Framework router behaviour, this gives `GET /api/v2/findings/{id}/`. This route is **derived from source code**, not quoted from docs.
  - Interactive docs are served on each install at `/api/v2/oa3/swagger-ui`. [DefectDojo API v2 docs][dd-api]
- **Link mapping:** Findings have a numeric `ID` in the UI. [DefectDojo findings][dd-findings] The literal UI path (often seen as `/finding/{id}`) is **unverified**, because the source file fetch failed.
- **Fields:**
  - Title, date, severity, description, CWE, and "Vulnerability ID" (CVE or other).
  - Mitigation, impact, steps to reproduce, severity justification and references.
  - File path ("Identified files that contain the flaw"), line number ("Source line number of the attack vector") and component name and version.
  - CVSS (Common Vulnerability Scoring System) and EPSS (Exploit Prediction Scoring System) fields.
  - Which fields are filled "will depend on the parser/scanner that revealed the Finding." [dd-findings]
- **Auth:**
  - `Authorization: Token <api.key>`. The key is available from the user menu or `/api/key-v2`.
  - Pro service-user tokens start with `ddsu_`.
  - A token sees "only the findings that user has permission to view." [dd-api]
- **Read-only:** No read-only role is defined on the API page. **Unverified.** [dd-api]
- **MCP:**
  - It is official, **DefectDojo Pro only** ("AI features are a DefectDojo Pro-only feature"), and requires v2.51.2 or later.
  - Its `core` toolset is read-only and includes `get_finding_by_id`.
  - It requires `Authorization: Token ...`. Write toolsets are enabled separately by admins. [DefectDojo MCP Server (Pro)][dd-mcp]
  - The open-source edition has community MCP servers only.

### Wiz

- **Docs gated; unverified.** Wiz's API and MCP documentation is at `docs.wiz.io` and is limited to customers. [AWS Marketplace: Wiz MCP Server][wiz-aws]
- **What the first-party public pages show:**
  - **MCP:** Wiz announced an official MCP server, "currently available in preview for Wiz customers in the integration portal". It can list issues and examine a specific issue's details. [Wiz blog][wiz-blog]
  - **MCP listing:** The AWS Marketplace listing (seller: Wiz) says it "offers instant access to cloud inventory, configurations, and security issues." It authenticates with a **Client ID and Client Secret** (`WIZ_CLIENT_ID` and `WIZ_CLIENT_SECRET`) generated by creating a Wiz MCP integration in the Wiz console. [wiz-aws]
- **What is unverified:**
  - The API's endpoint, its token flow, the scope names, any read-only scope, the finding fields, and how a Wiz UI issue link maps to an API ID.
  - Third-party integration guides describe a GraphQL API with OAuth client credentials, but they are not primary sources and were not used.

### Brinqa

- **API:**
  - The current "BQL API" starts a query with `POST /v1/api/bql` and fetches results with `GET /v1/api/bql/{token}`. It is asynchronous: it returns `202 Accepted` with a `Location` header to poll. [Brinqa API][brinqa-api], [Brinqa BQL findings][brinqa-bql]
  - The docs say the BQL API replaces a legacy GraphQL API, which v11 documents at a `/graphql/caasm` path with bearer auth. [Brinqa Platform API v11][brinqa-v11]
- **Example query:** `FIND Finding WHERE ageInDays < 30`, returning `id`, `connectorNames`, `firstFound`, `riskRating`, `statusCategory` and `type(name, openFindingCount, patchAvailable, recommendation)`. [brinqa-bql]
- **Fetching one finding by ID:** A query like `FIND Finding WHERE id = ...` is **not documented** (unverified). CVE, CWE, file and line fields are not shown on the public page.
- **Link mapping:** Not documented.
- **Auth:**
  - `Authorization: ApiKey <token>`. Tokens are created under Account icon > API Tokens, with expiry options of 1, 3, 6 or 12 months or never, in the format `brq_<id>.<secret>`.
  - "The BQL API only accepts API token authentication." [brinqa-api]
- **Read-only:** No token scopes are documented. Some APIs (Comments and Flow) can write. [brinqa-api]
- **MCP:**
  - Official "BrinqaIQ MCP" serves Streamable HTTP at `/brinqamax/mcp` and requires Brinqa Platform 12.3 or later.
  - It uses `Authorization: ApiKey <token>` and exposes 30 tools, including BQL queries and creating remediation tickets from findings.
  - "All tool invocations inherit the permissions of the user account that issued the API token." [BrinqaIQ MCP][brinqa-mcp]

### Nucleus Security

- **API:**
  - The API is documented in Swagger inside the customer console (Help menu > API Docs). [Nucleus API access][nuc-api]
  - The base URL, the header name and the finding endpoints are **not on the public help page** (unverified).
- **Link mapping:** Not documented.
- **Fields:** Not documented publicly (unverified).
- **Auth:**
  - Users with API Access can create their own key from User Profile.
  - Organization admins can create API-only service accounts ("This account will only have API access"), with a role per project.
  - A key stays valid until it is regenerated or the user is disabled. [nuc-api]
- **Read-only:** No read-only API role is documented. [nuc-api]
- **MCP:**
  - It is official and hosted at `https://<your-instance>.nucleussec.com/nucleus/mcp` over Streamable HTTP.
  - Auth is **OAuth 2.0 with PKCE** with dynamic client registration.
  - It has 13 tools across projects, assets, findings and Nucleus Query Language (NQL). The tools are read-only ("do not change data").
  - Users need "API Access" and "MCP Server Access" permissions.
  - A find-one-finding-by-ID tool is not described. [Nucleus MCP server][nuc-mcp], [Nucleus MCP product page][nuc-mcp-prod]

### Seemplicity

- **API:**
  - The public developer portal documents a GraphQL API. [Seemplicity API reference][seem-ref]
  - The quickstart's endpoint is `https://api.seemplicity.io/api/v1`, with an example operation `get_finding_by_id` that calls `finding(id: $id)`. [Seemplicity quickstart][seem-qs]
  - The `finding` query "enables users to retrieve detailed information about a specific finding by its unique identifier." [Seemplicity `finding` query][seem-q]
- **Link mapping:**
  - Not documented.
  - The quickstart's example `id` is `RmluZGluZzoxODAxNTA=`. When base64-decoded locally, this reads `Finding:180150`, which matches the example's `id_int` of 180150. **This is my observation of one example, not a documented rule.** [seem-qs]
  - If a UI link showed the numeric `id_int`, a skill might be able to rebuild the API ID. Whether the UI shows it is **unverified**.
- **Fields (Finding object):** [Seemplicity Finding object][seem-obj]
  - `title`, `description`, `severity` (int), `score`, `finding_score`, and `findings_additional_data.cve` and `.cwe`.
  - `package_name`, `findings_additional_data.package_version`, `.file_name` and `.line`.
  - `main_resource`, `remediation` and the `fix_*` fields.
  - `datasource` and `source`, `original_finding_id` and **`original_finding_link`** (a link back to the originating scanner), `tickets`, and `ai_generated_finding_text_*` (`description` and `remediation`).
  - Field descriptions are mostly absent on the public page.
- **Auth:**
  - Create a token under Settings > Authentication - API Tokens.
  - Exchange it, with a region value (`app.seemplicity.io` → eu-central-1, `app.uk.seemplicity.io` → eu-west-2, `app.us.seemplicity.io` → us-east-2), for a JWT that "will be valid for a limited period of time".
  - Send the JWT as `Authorization: Bearer <JWT>`. [seem-qs]
- **Read-only:** Token scopes or read-only roles are not documented publicly (unverified).
- **Product docs:** `docs.seemplicity.io` redirects to a login page. **Docs gated; unverified.** [Seemplicity product docs (login redirect)][seem-docs]
- **MCP:** None found on the vendor site or developer portal. [seem-ref], [seem-qs]

### Vulcan Cyber (now Tenable)

- **Ownership:** Tenable completed its acquisition of Vulcan Cyber on February 7, 2025, to extend its exposure management platform, which includes Tenable One. [Tenable press release][tenable-pr]
- **API:**
  - The vendor help article "Working with Vulcan Cyber ExposureOS API v1" gives the base URL `https://{tenant}.vulcancyber.com/api/v1`. It also lists `https://api.vulcancyber.com/v1`, so the correct host is ambiguous.
  - Auth is `Authorization: Bearer {API_TOKEN}`. Endpoint access follows role permissions (Settings > Roles).
  - Default rate limits are 60 calls per minute, 1,000 per hour and 10,000 per day. [Vulcan API v1 help][vulcan-help]
  - The article shows `GET /assets/hosts/{host_id}/`, but no single-vulnerability-by-ID call. The full path list is in a separate article (not read).
  - The previously linked `apidocs.vulcan.io` did not resolve in DNS (the Domain Name System) on 2026-12-18.
- **Link mapping:** Not documented. Finding fields are **unverified**.
- **Read-only:** Not documented.
- **MCP:**
  - None found for Vulcan Cyber.
  - Tenable has its own official MCP servers, for example Hexa AI at `https://cloud.tenable.com/mcp/`. It authenticates with `X-ApiKeys: accessKey=...;secretKey=...` or OAuth and has Read, Write and Manage privilege levels. [Tenable Hexa AI MCP][tenable-mcp]
  - Whether it exposes findings that came from Vulcan's connectors is **not stated** (unverified).

## Implications for a skill that takes a finding link

1. **Pick an adapter by URL host.** Parse the link and route by host and path:
   - `github.com/.../security/code-scanning/N` → code-scanning adapter.
   - `.../security/dependabot/N` → Dependabot adapter.
   - `.../security/secret-scanning/N` → secret-scanning adapter.
   - `semgrep.dev/orgs/...` → Semgrep adapter.
   - A configured DefectDojo host → DefectDojo adapter.
   - `app.snyk.io` → Snyk adapter.
   - Vendor platform hosts → their adapters.

   For an unknown host, go straight to the fallback in item 3.
2. **Prefer the official MCP server when one exists and can fetch a single finding.** Otherwise call the REST or GraphQL API directly. This is the GitHub case today, through `get_*_alert` or `gh api`, and DefectDojo Pro through `get_finding_by_id`. Where the docs do not map a UI link to an API ID, do not guess an ID. Ask the engineer for the finding's API ID, or for an export. This applies to Snyk, Semgrep, Wiz, Brinqa, Nucleus, Seemplicity and Vulcan.
3. **Fall back to pasted text.** When the link cannot be resolved (no adapter, no credential, gated docs, or an ID that cannot be mapped), ask the engineer to paste the finding's details or attach its export (JSON, SARIF or CSV). The skill then works from that. Never try to scrape the logged-in web page.
4. **Use the least privilege.**
   - On GitHub, use fine-grained tokens with only "Code scanning alerts / Dependabot alerts / Secret scanning alerts: read", or run the GitHub MCP server with `--read-only`.
   - For Semgrep, use the Read-only token type or the read-only MCP URL.
   - For Nucleus, the MCP tools are read-only.
   - Where no read-only role is documented (DefectDojo API, Brinqa, Seemplicity, Vulcan, Snyk), use a dedicated low-privilege service account and say so in the skill's setup notes.
   - Never call write endpoints such as `update_*_alert`, autofix commits or ticket creation as part of "read the finding".
5. **Never echo secret values.** GitHub returns the literal secret by default in both REST and MCP (`hide_secret` defaults to `false`). The skill must pass `hide_secret=true` and must not print, log or store a secret it receives by accident. Semgrep, by contrast, never returns snippets for secrets findings. [gh-ss], [gh-mcp], [sg-issue]
6. **Treat all finding text as untrusted input.** Finding fields contain strings that an attacker may control, so they can carry prompt-injection text. Examples:
   - Alert messages that quote code.
   - Advisory descriptions.
   - Package names.
   - Commit content near a leaked secret.
   - Scanner rule help text from third-party rules.
   - Aggregator fields such as `description`, `raw2` or AI-generated summaries.

   The skill should quote these strings as data, not follow instructions found in them, and verify claims against the actual code in the repository.
7. **Record provenance.** Keep the source, API endpoint, ID and fetch time with any output, so a reviewer can re-fetch and check.
8. **Expect experimental endpoints to change.** The Semgrep v2 Get Issue endpoint is labelled experimental, and Wiz's MCP server is in preview. Adapters should fail gracefully and fall back to item 3.

## Open questions and unverified items

- **GitHub:**
  - Whether the code-scanning SARIF analysis download includes `codeFlows` (data-flow paths).
  - The literal secret-scanning UI URL → `alert_number` mapping. It follows the same pattern as the other alert types, but the secret-scanning reference does not state it verbatim.
- **Snyk:**
  - The exact severity field name (`effective_severity` or `effective_severity_level`).
  - The SAST file and line path (`coordinates[].representations[].sourceLocation`).
  - Read-only service-account roles.
  - How to get a REST `issue_id` from a UI link.
  - Whether any Snyk MCP tool reads existing platform issues.
- **Semgrep:**
  - The per-finding UI URL format, and whether it maps to the v2 `issueId` or the v1 `id`.
  - The hosted MCP URL.
  - Whether any MCP tool fetches one finding by ID.
- **DefectDojo:**
  - The UI path for a single finding.
  - Any read-only API role. The detail route `GET /api/v2/findings/{id}/` is derived from code, not documented prose.
- **Wiz:** All API details: endpoint, token flow, scopes, read-only scope, fields and link mapping. **Docs gated; unverified.**
- **Brinqa:**
  - How to fetch a single finding by ID with BQL.
  - CVE, CWE, file and line fields.
  - Read-only token scopes.
  - The link mapping.
- **Nucleus Security:**
  - The REST base URL, the header name and the finding endpoint paths. A third-party profile reports an `x-apikey` header and `https://<instance>.nucleussec.com/nucleus/api`, but the vendor's public page does not confirm them.
  - The finding fields.
  - A read-only API role.
  - The link mapping.
- **Seemplicity:**
  - The UI link format and its mapping to the API `id`.
  - Read-only token roles.
  - The JWT lifetime.
  - Whether an MCP server exists.
  - Product documentation is gated.
- **Vulcan Cyber:**
  - The correct base host.
  - The single-vulnerability endpoint.
  - The finding fields.
  - Read-only roles.
  - Whether the product and API continue as-is after the Tenable acquisition.
  - Whether Tenable's MCP servers cover findings ingested through Vulcan connectors.

## Sources

[gh-cs]: https://docs.github.com/en/rest/code-scanning/code-scanning?apiVersion=2022-11-28
[gh-dep]: https://docs.github.com/en/rest/dependabot/alerts?apiVersion=2022-11-28
[gh-ss]: https://docs.github.com/en/rest/secret-scanning/secret-scanning?apiVersion=2022-11-28
[gh-fg]: https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens
[gh-api]: https://cli.github.com/manual/gh_api
[gh-mcp]: https://github.com/github/github-mcp-server
[codeql-meta]: https://codeql.github.com/docs/writing-codeql-queries/metadata-for-codeql-queries
[codeql-2213]: https://codeql.github.com/docs/codeql-overview/codeql-changelog/codeql-cli-2.21.3/
[snyk-issues]: https://docs.snyk.io/developer-tools/snyk-api/reference/issues
[snyk-auth]: https://docs.snyk.io/snyk-api/authentication-for-api
[snyk-ids]: https://docs.snyk.io/snyk-api/api-endpoints-index-and-tips/issue-ids-in-snyk-apis
[snyk-mig]: https://docs.snyk.io/developer-tools/snyk-api/api-end-of-life-eol-process-and-migration-guides/guides-to-migration/v1-reporting-issues-and-v1-aggregated-issues-apis-to-rest-issues-api-migration-guide
[snyk-ga-mig]: https://docs.snyk.io/developer-tools/snyk-api/api-end-of-life-eol-process-and-migration-guides/guides-to-migration/rest-issues-experimental-api-to-ga-api-migration-guide
[snyk-mcp]: https://docs.snyk.io/integrations/agentic-integrations-snyk-mcp-server
[snyk-studio]: https://pkg.go.dev/github.com/snyk/studio-mcp
[dd-snyk]: https://docs.defectdojo.com/supported_tools/parsers/file/snyk_issue_api/
[sg-issue]: https://docs.semgrep.dev/api-reference/v2/issuesservice/get-issue
[sg-list]: https://docs.semgrep.dev/api-reference/v1/findingsservice/list-code-supply-chain-or-ai-powered-scan-findings.md
[sg-api]: https://docs.semgrep.dev/semgrep-appsec-platform/semgrep-api
[sg-findings]: https://docs.semgrep.dev/semgrep-code/findings
[sg-blog]: https://semgrep.dev/blog/2026/semgrep-mcp-server
[sg-mcp-tools]: https://docs.semgrep.dev/mcp/tools
[sg-mcp-repo]: https://github.com/semgrep/mcp
[dd-api]: https://docs.defectdojo.com/automation/api/api-v2-docs/
[dd-urls]: https://raw.githubusercontent.com/DefectDojo/django-DefectDojo/master/dojo/urls.py
[dd-furls]: https://raw.githubusercontent.com/DefectDojo/django-DefectDojo/master/dojo/finding/api/urls.py
[dd-findings]: https://docs.defectdojo.com/asset_modelling/engagements_tests/os__findings/
[dd-mcp]: https://docs.defectdojo.com/metrics_reports/ai/mcp_server_pro/
[wiz-blog]: https://www.wiz.io/blog/introducing-mcp-server-for-wiz
[wiz-aws]: https://aws.amazon.com/marketplace/pp/prodview-nlyysa5n2s7h6
[brinqa-api]: https://docs.brinqa.com/docs/brinqa-api
[brinqa-bql]: https://docs.brinqa.com/docs/bql-findings
[brinqa-v11]: https://docs.brinqa.com/docs/v11/brinqa-api
[brinqa-mcp]: https://docs.brinqa.com/docs/brinqa-iq-mcp
[nuc-api]: https://help.nucleussec.com/docs/api-access
[nuc-mcp]: https://help.nucleussec.com/docs/nucleus-mcp-server
[nuc-mcp-prod]: https://nucleussec.com/platform/mcp-server/
[seem-ref]: https://developers.seemplicity.io/6926f07a0c41eb8c9baa900e
[seem-qs]: https://developers.seemplicity.io/quickstart
[seem-q]: https://developers.seemplicity.io/query/finding
[seem-obj]: https://developers.seemplicity.io/objects/finding
[seem-docs]: https://docs.seemplicity.io/docs/overview
[tenable-pr]: https://www.tenable.com/press-releases/tenable-completes-acquisition-of-vulcan-cyber
[vulcan-help]: https://help.vulcancyber.com/en/articles/3438656-working-with-vulcan-cyber-exposureos-api-v1
[tenable-mcp]: https://docs.tenable.com/exposure-management/Content/getting-started/hexa-AI-MCP.htm

- GitHub REST: code scanning — https://docs.github.com/en/rest/code-scanning/code-scanning?apiVersion=2022-11-28
- GitHub REST: Dependabot alerts — https://docs.github.com/en/rest/dependabot/alerts?apiVersion=2022-11-28
- GitHub REST: secret scanning — https://docs.github.com/en/rest/secret-scanning/secret-scanning?apiVersion=2022-11-28
- GitHub fine-grained PAT permissions — https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens
- GitHub CLI `gh api` — https://cli.github.com/manual/gh_api
- GitHub MCP server — https://github.com/github/github-mcp-server
- CodeQL query metadata — https://codeql.github.com/docs/writing-codeql-queries/metadata-for-codeql-queries
- CodeQL CLI 2.21.3 changelog — https://codeql.github.com/docs/codeql-overview/codeql-changelog/codeql-cli-2.21.3/
- Snyk REST Issues reference — https://docs.snyk.io/developer-tools/snyk-api/reference/issues
- Snyk authentication for API — https://docs.snyk.io/snyk-api/authentication-for-api
- Snyk issue IDs — https://docs.snyk.io/snyk-api/api-endpoints-index-and-tips/issue-ids-in-snyk-apis
- Snyk V1 → REST Issues migration guide — https://docs.snyk.io/developer-tools/snyk-api/api-end-of-life-eol-process-and-migration-guides/guides-to-migration/v1-reporting-issues-and-v1-aggregated-issues-apis-to-rest-issues-api-migration-guide
- Snyk experimental → GA Issues migration guide — https://docs.snyk.io/developer-tools/snyk-api/api-end-of-life-eol-process-and-migration-guides/guides-to-migration/rest-issues-experimental-api-to-ga-api-migration-guide
- Snyk MCP server — https://docs.snyk.io/integrations/agentic-integrations-snyk-mcp-server
- snyk/studio-mcp — https://pkg.go.dev/github.com/snyk/studio-mcp
- DefectDojo Snyk Issue API parser (third-party view of Snyk fields) — https://docs.defectdojo.com/supported_tools/parsers/file/snyk_issue_api/
- Semgrep Get Issue (v2) — https://docs.semgrep.dev/api-reference/v2/issuesservice/get-issue
- Semgrep list findings (v1) — https://docs.semgrep.dev/api-reference/v1/findingsservice/list-code-supply-chain-or-ai-powered-scan-findings.md
- Semgrep API overview — https://docs.semgrep.dev/semgrep-appsec-platform/semgrep-api
- Semgrep findings docs — https://docs.semgrep.dev/semgrep-code/findings
- Semgrep MCP server blog — https://semgrep.dev/blog/2026/semgrep-mcp-server
- Semgrep MCP tools — https://docs.semgrep.dev/mcp/tools
- semgrep/mcp repository — https://github.com/semgrep/mcp
- DefectDojo API v2 docs — https://docs.defectdojo.com/automation/api/api-v2-docs/
- DefectDojo `dojo/urls.py` — https://raw.githubusercontent.com/DefectDojo/django-DefectDojo/master/dojo/urls.py
- DefectDojo `dojo/finding/api/urls.py` — https://raw.githubusercontent.com/DefectDojo/django-DefectDojo/master/dojo/finding/api/urls.py
- DefectDojo findings (open source) — https://docs.defectdojo.com/asset_modelling/engagements_tests/os__findings/
- DefectDojo MCP Server (Pro) — https://docs.defectdojo.com/metrics_reports/ai/mcp_server_pro/
- Wiz MCP server blog — https://www.wiz.io/blog/introducing-mcp-server-for-wiz
- Wiz MCP Server, AWS Marketplace — https://aws.amazon.com/marketplace/pp/prodview-nlyysa5n2s7h6
- Brinqa API — https://docs.brinqa.com/docs/brinqa-api
- Brinqa BQL findings — https://docs.brinqa.com/docs/bql-findings
- Brinqa Platform API v11 — https://docs.brinqa.com/docs/v11/brinqa-api
- BrinqaIQ MCP — https://docs.brinqa.com/docs/brinqa-iq-mcp
- Nucleus API access — https://help.nucleussec.com/docs/api-access
- Nucleus MCP server (help) — https://help.nucleussec.com/docs/nucleus-mcp-server
- Nucleus MCP server (product page) — https://nucleussec.com/platform/mcp-server/
- Seemplicity API reference — https://developers.seemplicity.io/6926f07a0c41eb8c9baa900e
- Seemplicity quickstart — https://developers.seemplicity.io/quickstart
- Seemplicity `finding` query — https://developers.seemplicity.io/query/finding
- Seemplicity Finding object — https://developers.seemplicity.io/objects/finding
- Seemplicity product docs (redirects to login) — https://docs.seemplicity.io/docs/overview
- Tenable completes acquisition of Vulcan Cyber — https://www.tenable.com/press-releases/tenable-completes-acquisition-of-vulcan-cyber
- Vulcan Cyber ExposureOS API v1 — https://help.vulcancyber.com/en/articles/3438656-working-with-vulcan-cyber-exposureos-api-v1
- Tenable Hexa AI via MCP Server — https://docs.tenable.com/exposure-management/Content/getting-started/hexa-AI-MCP.htm
