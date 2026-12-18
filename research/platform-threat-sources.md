# Public sources for platform reference packs: AWS, GitHub (incl. Actions), Okta, 1Password, Datadog

Research date: 2026-12-18. Method: primary-source fetches (vendor docs, repos, license files, standards bodies). Each claim carries a URL. "UNVERIFIED" marks anything I could not confirm from the primary page. Licensing notes are a reading of public text, not legal advice.

## Cross-cutting sources (apply to several platforms)

| Source | Covers | License / terms (quoted) | Currency |
|---|---|---|---|
| MITRE ATT&CK Cloud matrix, https://attack.mitre.org/matrices/enterprise/cloud/ | Sub-matrices Office Suite, Identity Provider, SaaS, IaaS; 12 tactics (Initial Access … Impact). SaaS examples: Spearphishing Link, Steal Application Access Token, Additional Cloud Credentials, Supply Chain Compromise (https://attack.mitre.org/matrices/enterprise/cloud/saas/) | "non-exclusive, royalty-free license to use ATT&CK® for research, development, and commercial purposes"; copies must reproduce MITRE's copyright designation and the license: "© 2026 The MITRE Corporation. This work is reproduced and distributed with the permission of The MITRE Corporation." (https://attack.mitre.org/resources/legal-and-branding/terms-of-use/) | Page footer shows "ATT&CK content v20.1" (fetched 2026-12-18) |
| OWASP Top 10 CI/CD Security Risks, https://owasp.org/www-project-top-10-ci-cd-security-risks/ | CICD-SEC-1 to 10: Insufficient Flow Control, Inadequate IAM, Dependency Chain Abuse, Poisoned Pipeline Execution, Insufficient PBAC, Insufficient Credential Hygiene, Insecure System Configuration, Ungoverned 3rd-Party Services, Improper Artifact Integrity Validation, Insufficient Logging and Visibility | The OWASP repo reports CC-BY-SA-4.0 (GitHub API on `OWASP/www-project-top-10-ci-cd-security-risks`). The web page itself only says "© 2026, OWASP Foundation Inc. All rights reserved." That is a conflict, so check before copying text. The original `cider-security-research/top-10-cicd-security-risks` repo has no license file (GitHub API returns `license: null`). | Page lists "Lab Project" status. The OWASP repo was last pushed 2025-12-22, and the original repo's last push was 2023-01-18 (GitHub API). |
| CIS Benchmarks (https://www.cisecurity.org/cis-benchmarks) | Prescriptive hardening checklists. The list shows GitHub 1.2.1 and GitLab 1.0.1 under "Software Supply Chain Security." Okta appears only as a DISA STIG ("Okta IDaaS STIG 1.0.0"), not as a CIS Benchmark. | "CIS Benchmarks are freely available in PDF format for non-commercial use" (https://www.cisecurity.org/benchmark/amazon_web_services). Terms index lists "CIS Benchmarks™ (Free PDF Use) – Creative Commons License," and the link URL indicates BY-NC-SA 4.0. I could not read the license text (https://www.cisecurity.org/terms-and-conditions-table-of-contents). | Versions are current as of the fetch. Release dates not shown. |
| Stratus Red Team (Datadog OSS), https://github.com/DataDog/stratus-red-team | Granular adversary-emulation techniques for AWS, Azure, GCP, Entra ID and Kubernetes, mapped to MITRE ATT&CK. | Apache-2.0 (GitHub page and API). | Last push 2026-12-14 (GitHub API). |

## AWS

**Best sources**
1. **Shared Responsibility Model.** https://aws.amazon.com/compliance/shared-responsibility-model/. Covers the trust boundary: AWS secures the cloud itself ("of" the cloud), and the customer secures what they configure ("in" the cloud). Its examples are EC2, where the customer manages the guest OS and security groups, and S3/DynamoDB, where the customer manages data, encryption and IAM. It also defines inherited, shared and customer-specific controls. The page has no last-updated date, only a 2026 copyright footer.
2. **Well-Architected Security Pillar.** https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html. Four areas: security governance and operations (incl. detection, incident response), identity and access management, data protection, and infrastructure and application protection. It says to start from the shared-responsibility model and to apply "trust boundaries" and defense in depth. No date shown on the page.
3. **MITRE ATT&CK IaaS matrix** (cross-cutting table above). Attack patterns in a shared vocabulary.
4. **CIS AWS Benchmarks.** https://www.cisecurity.org/benchmark/amazon_web_services. Foundations 7.1.0, Compute Services 2.0.1, Database Services 2.1.1, End User Compute Services 1.2.0, Storage Services 1.0.1. Concrete control checks.
5. Observed attacker behavior: Datadog Security Labs roundups, for example Q1 2025 stating cloud control-plane attacks were about 47% of findings, and Q4 2024 LLMjacking against AWS Bedrock via compromised access keys. These come from a search-result summary, so verify them against the articles (https://securitylabs.datadoghq.com/articles/2025-q2-threat-roundup/ and sibling pages).

**Licensing**
- The AWS Site Terms exclude "commercial use, derivative use, and data mining or scraping" from the limited site license (https://aws.amazon.com/terms/, as summarized by the fetch; I did not get the verbatim sentence).
- The same terms say documentation on docs.aws.amazon.com is licensed "CC-BY-SA-4.0," with code samples under MIT-0 (https://aws.amazon.com/terms/, summarized). Treat the exact wording as UNVERIFIED until read verbatim.
- The `awsdocs` GitHub repos carry a license set (LICENSE, LICENSE-SAMPLECODE, LICENSE-SUMMARY) and are archived: "This repository is archived, read-only, and no longer updated" (https://github.com/awsdocs/aws-security-hub-user-guide).
- Whether the Well-Architected whitepaper pages fall under the docs CC-BY-SA grant is UNVERIFIED.
- CC-BY-SA is share-alike, which would impose that license on any adapted text.

**Currency:** Good. Shared-responsibility and Well-Architected pages are live, and the Security Pillar text appears recently rewritten. The AWS-hosted docs repos are archived, so cite the live docs site, not the repos.

## GitHub (including Actions)

**Best sources**
1. **Security hardening for GitHub Actions.** https://docs.github.com/en/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions. Covers secrets handling; defaulting `GITHUB_TOKEN` to read-only; script injection via untrusted context values; `pull_request_target` and `workflow_run` running privileged, so never check out untrusted PR code in them; pinning third-party actions to a full commit SHA; OIDC for short-lived cloud credentials; avoiding self-hosted runners on public repos; CODEOWNERS on workflow files. No date on the page.
2. **OWASP Top 10 CI/CD Security Risks** (cross-cutting table). Maps well onto the above (Poisoned Pipeline Execution, Insufficient PBAC, Dependency Chain Abuse).
3. **CIS GitHub Benchmark** (cross-cutting table). Version 1.2.1 listed under Software Supply Chain Security. Searching reported v1.0.0 published February 2023 (https://www.cisecurity.org/insights/blog/cis-benchmarks-february-2023-update, from search summary, UNVERIFIED).
4. **Public incident: tj-actions/changed-files (CVE-2025-30066).** https://www.cisa.gov/news-events/alerts/2025/03/18/supply-chain-compromise-third-party-github-action-cve-2025-30066. A compromised action leaked secrets (access keys, PATs, npm tokens, RSA keys) from workflow logs. Affected window 2025-03-12 00:00 to 2025-03-15 12:00 UTC. Related reviewdog compromise CVE-2025-30154. CISA added both to KEV on 2025-03-26. CISA's page does not itself recommend SHA pinning (the fetch noted this), but GitHub's hardening guide does.
5. A second public example, via 1Password's own write-up, is a stolen GitHub CLI OAuth token used to tag unreviewed code as a release and trigger automated deployment (see the 1Password section).

**Licensing**
- GitHub Docs repo README: "Creative Commons Attribution 4.0 — for documentation and content in the assets, content, and data folders" and "MIT License — for code" (https://github.com/github/docs). Verified via raw README.
- GitHub's repo LICENSE is the CC BY 4.0 text, with "Patent and trademark rights are not licensed under this Public License" (https://github.com/github/docs/blob/main/LICENSE).
- CC BY 4.0 allows adaptation with attribution. It is the most permissive of the platform vendor sources.
- The GitHub Terms of Service CC0 clause covers only the Agreement itself, not the docs (https://docs.github.com/en/site-policy/github-terms/github-terms-of-service).
- OWASP and CIS terms are in the cross-cutting table.

**Currency:** The hardening page is live, but undated. The tj-actions incident is from March 2025. The CIS benchmark is maintained (1.2.1).

## Okta

**Best sources**
1. **Protecting Administrative Sessions in Okta** (Okta Security, 2024-03-21). https://sec.okta.com/articles/protectingadminsessions/. Covers reducing admin attack surface (group-based admin assignment, custom roles, zero standing privileges, break-glass controls, service-account security), preventing takeover (ThreatInsight in enforce mode, phishing-resistant FIDO2, managed devices, network zones, catch-all deny), limiting stolen-session impact (ASN/IP session binding, Protected Actions, re-auth every sign-in), and monitoring (System Log to SIEM, alert on `security.session.detect_client_roaming`).
2. **October 2023 support-system incident root cause** (2023-11-03). https://sec.okta.com/articles/2023/11/unauthorized-access-oktas-support-case-management-system-root-cause/. A service account saved to an employee's personal Google account via Chrome sign-in on a managed laptop. HAR files containing session tokens were exfiltrated. Detection was delayed because Files-tab downloads logged differently than case opens. Remediation included blocking personal Chrome profiles, new detections, and network-based admin session binding. A good worked example of a SaaS-vendor-to-customer trust boundary failure. Follow-ups: https://sec.okta.com/articles/harfiles/ and https://sec.okta.com/articles/october-security-incident-recommended-actions/ (URLs from search, not read).
3. **Okta Secure Identity Commitment whitepapers** (e.g. https://www.okta.com/sites/default/files/2024-12/Okta%20Secure%20Identity%20Commitment%20Whitepaper%20-%20December%202024.pdf, plus a 2026-05 edition listed in search). These describe Okta's own MFA enforcement timeline for the admin console, per search summaries only. The claim that MFA became required on all admin console access by March 2025 is from https://sec.okta.com/cisasecurebydesign1 via search summary, UNVERIFIED.
4. **MITRE ATT&CK Identity Provider and SaaS matrices** (cross-cutting).
5. **DISA STIG for Okta IDaaS.** Listed via https://www.cisecurity.org/cis-benchmarks, and a STIG viewer export appeared in search. It is a US-government publication. Licensing and content UNVERIFIED (I did not open it).
- Gap: I did not find a single official Okta admin-hardening checklist page. The Okta Help Center security overview URL I tried returned 404. Related Help pages (org-level security, HealthInsight recommendations, admin best practices) surfaced in search but were not read: https://help.okta.com/oie/en-us/content/topics/security/org-security.htm.

**Licensing:** The Okta terms-of-use fetch returned 404, so Okta's reuse terms are UNVERIFIED. The two Okta Security articles carry no copyright or terms footer in the fetched text. That is not a grant, so treat them as all rights reserved.

**Currency:** The core guidance is 2023-2024, and some defaults have since changed. Okta's Help Center is the live source for current feature names.

## 1Password

**Best sources**
1. **1Password Security Design White Paper.** https://agilebits.github.io/security-design/1Password_Security_Design.pdf. The PDF I downloaded says "Release 0.5.3, October 28, 2026." It covers key security features, the two-secret derivation (account password plus Secret Key), SRP authentication, an appendix on threats and limits ("Beware of the leopard", Appendix A), and an appendix on MitM threats (Appendix C). It also documents the SSO device key and trusted-channel design, and the Credential Broker, which says it "is only as trustworthy as the provider issuing the tokens." This is the strongest primary source on trust boundaries.
2. **Okta Support System incident and 1Password** (2023-10-23, updated 2023-10-25). https://blog.1password.com/okta-incident/. Suspicious activity detected on 1Password's Okta instance on 2023-09-29. Linked to Okta's support-system breach by 2023-10-20. 1Password reported no user data accessed (from search summary, UNVERIFIED in detail).
3. **November 2026 security incident root cause** (published 2026-12-17). https://1password.com/blog/security-incident-root-cause-remediation-nov-2026. A developer ran a "coding challenge" from a fake recruiter on a personal computer. The attacker pivoted to a corporate Linux device and stole a CLI OAuth token for GitHub. Unreviewed code was tagged as a release and auto-deployed. Workflows on the unreviewed branch could reach repository-level secrets. Rolled back 24 minutes after going live. 1Password reports no evidence vault data was accessed. This page describes a very recent event, so treat the write-up as a vendor's own account and re-check for updates before relying on it.
4. **Support articles on end-to-end encryption and confidential computing** (e.g. https://support.1password.com/end-to-end-encryption/, https://support.1password.com/confidential-computing-security/). Surfaced in search and not read. Per the search summary, neither the account password nor the Secret Key is transmitted to 1Password servers.

**Licensing**
- White paper: "License: Content © AgileBits d.b.a. 1Password Inc." (document-information page of the PDF). The source is said to be on GitHub, but I did not locate a repo or license file, so reuse beyond quoting is not granted by anything I found.
- Terms of Service: copying is allowed "only for non-commercial personal use. Any other use is strictly prohibited" (paraphrased by the fetch; I did not get the verbatim sentence) and "You further agree not to use, change or delete any proprietary notices from materials downloaded from the Service" (https://1password.com/legal/terms-of-service/).

**Currency:** The best of the five. The white paper is dated October 2026 and the incident write-up is from December 2026.

## Datadog

**Best sources**
1. **Recommended Secure Configuration.** https://docs.datadoghq.com/account_management/guide/secure-configuration/. Limit the Admin role to a few trusted users, use custom roles, turn on Audit Trail, review access regularly, separate duties. SSO, MFA, password policy and SAML cannot be managed through the API. No date on the page.
2. **API and Application Keys, Credential Management, Service Accounts.** https://docs.datadoghq.com/account_management/api-app-keys/, https://docs.datadoghq.com/getting_started/access_for_enterprises/credential_management/, https://docs.datadoghq.com/account_management/org_settings/service_accounts/. Per a search summary (UNVERIFIED in detail): keys are long-lived with no built-in expiry, store them in a secrets manager, prefer PATs/SATs, scope application keys, use service-account keys for automation. I read only the search summary of these pages.
3. **Data security overview.** https://docs.datadoghq.com/data_security/. Covers TLS and encryption, least-privilege cloud integrations (AWS role delegation, Azure reader, GCP viewer roles), and customer-side data minimization (Sensitive Data Scanner, log obfuscation). It says nothing on API keys, audit trail or SSO, and contains no formal shared-responsibility statement.
4. **Datadog Security Labs.** https://securitylabs.datadoghq.com/. Primary research on cloud attacks. It has quarterly threat roundups and an "Atlas" section, and the newest article I saw was dated 2026-12-18. Useful as attacker-behavior evidence for AWS and others rather than for Datadog's own hardening.
5. **Stratus Red Team** (cross-cutting table).
- Datadog as a target: no consolidated "threat model of a Datadog org" exists in what I found. The threats (leaked API/app keys, over-broad Admin roles, agent/integration credentials) have to be assembled from the pages above.

**Licensing**
- Docs repo: the LICENSE file begins "Copyright (c) 2017-present, Datadog … All rights reserved. Redistribution and use in source and binary forms, with or without modification, are permitted provided that …" and is a BSD-3-Clause-style text. GitHub's API reports `NOASSERTION` for it, and I did not confirm whether that grant covers the prose docs (https://raw.githubusercontent.com/DataDog/documentation/master/LICENSE; https://github.com/DataDog/documentation). Treat as UNVERIFIED for reuse of doc prose.
- Security Labs: footer "© Datadog 2026" with links to Terms, Privacy, Cookies. No reuse license is stated, and I did not read the Terms page (https://securitylabs.datadoghq.com/). UNVERIFIED.
- Stratus Red Team code and docs: Apache-2.0 (https://github.com/DataDog/stratus-red-team).

**Currency:** The docs repo was pushed to on 2026-12-18 and Security Labs publishes continuously. Individual hardening pages are undated.

## Summary matrix

| Platform | Strongest hardening source | Strongest threat / attack source | Most permissive license among top sources |
|---|---|---|---|
| AWS | Well-Architected Security Pillar, CIS AWS Foundations | ATT&CK IaaS, Stratus Red Team | CC-BY-SA-4.0 for docs (UNVERIFIED verbatim), Apache-2.0 for Stratus |
| GitHub | GitHub Actions hardening guide, CIS GitHub Benchmark | OWASP CI/CD Top 10, tj-actions incident | CC BY 4.0 (docs) |
| Okta | Okta Security "Protecting Administrative Sessions" | Okta Oct 2023 root-cause write-up, ATT&CK IdP/SaaS | None confirmed |
| 1Password | Security Design White Paper | Own incident write-ups (Oct 2023, Nov 2026) | None confirmed (copyright 1Password) |
| Datadog | Secure Configuration + key/credential docs | Security Labs, Stratus Red Team | Apache-2.0 for Stratus; docs prose UNVERIFIED |

## Recommendation: reference links vs adapted summaries

Use a hybrid that defaults to reference links plus original, short, own-words summaries, and reserves verbatim adaptation for permissively licensed sources.

1. **Default to links with a one-line "what it covers" and a retrieval date.** Four of the five platforms have no confirmed license for reusing their prose (Okta, 1Password, Datadog docs/Security Labs, and the CIS free-PDF terms, which are non-commercial).
2. **Write the skill's own threat and hardening checklists** (trust boundaries, abuse patterns, controls) in original wording, derived from facts and cited to the source. Facts and short attributed paraphrase are lower risk than copying text. This is a judgment, not legal advice.
3. **Adapt text only from clearly open sources:** GitHub Docs (CC BY 4.0, attribution required), ATT&CK (keep the MITRE copyright notice and license text), Stratus Red Team (Apache-2.0). Treat AWS docs (CC-BY-SA-4.0, share-alike) and OWASP (CC-BY-SA-4.0 in repo vs "all rights reserved" on the page) as link-only unless the repo owner accepts share-alike.
4. **Use ATT&CK technique IDs as the backbone** of each pack. They are the one shared vocabulary across IaaS, IdP and SaaS, and the license is explicit.
5. **Record per-source metadata in each pack:** URL, license as quoted, fetch date, "last verified" and version (ATT&CK v20.1, CIS GitHub 1.2.1, 1Password white paper 0.5.3).
6. **Schedule refreshes.** ATT&CK and CIS version, Okta defaults and GitHub features change, and the two recent 1Password and Datadog items are weeks old.
7. **Do not bundle CIS Benchmark text** (non-commercial free-PDF terms). Link and reference control IDs only.
8. **Engineer-supplied documentation** (as the requester wants) should be treated as the primary input. Reference packs only fill gaps and provide vocabulary.
9. **Open items before shipping:** read the AWS Site Terms verbatim, get the Okta and Datadog Terms text, open the CIS BY-NC-SA license, and confirm OWASP's license with the project. These were all UNVERIFIED here.
10. **Caveat on this file:** several statements come from search-result summaries that I did not confirm on the primary page. They are labeled "search summary" or "UNVERIFIED" above. Re-verify those before they enter a reference pack.
