# Public sources for a design-review checklist

Research date: 2026-12-18. Method: web fetches of primary pages (OWASP, NIST, AWS, Microsoft, CIS, CISA). Anything marked **[UNVERIFIED]** was not confirmed on a primary page. Note: the fetch tool summarizes pages with a small model, so quotes are as returned by that tool, not byte-checked. Re-read each license page before copying text.

## Short answer

Seed from **OWASP ASVS 5.0 + OWASP Cheat Sheet Series**, **NIST SSDF**, **AWS Well-Architected Security pillar** and the **Threat Modeling Manifesto + OWASP Threat Modeling Cheat Sheet**. Write original checklist items and cite sources by ID/URL. Do not copy CIS Controls or Microsoft Learn text.

## Per-source findings

### 1. OWASP ASVS 5.0
- **Covers:** requirements "for designing, developing, and testing modern web applications and web services" (https://asvs.owasp.org/). IDs look like `<chapter>.<section>.<requirement>` (https://github.com/OWASP/ASVS).
- **Granularity:** fine. Third-party sources say 17 chapters and ~345-350 requirements, and three cumulative levels L1-L3 (https://www.appknox.com/cyber-security-jargons/owasp-asvs, https://zer0-kr.github.io/security-framework/OWASP/ASVS/). **[UNVERIFIED against the primary doc: exact counts and level definitions]**. The OWASP Cheat Sheet index confirms V1-V17 chapters (https://cheatsheetseries.owasp.org/IndexASVS.html).
- **Design-level fit:** medium. Mostly verifiable control requirements (many code/config level), but chapters such as authentication, session, OAuth/OIDC, crypto, config and API are usable as architecture prompts. ASVS 4.0 had a dedicated "V1 Architecture" chapter (https://github.com/OWASP/ASVS/blob/master/4.0/en/0x10-V1-Architecture.md); whether 5.0 keeps an equivalent is **[UNVERIFIED]**.
- **License:** "This work is licensed under a Creative Commons Attribution-ShareAlike 4.0 International License." (https://github.com/OWASP/ASVS). CC BY-SA means copied text must stay under BY-SA, which conflicts with relicensing as MIT.
- **Currency:** 5.0.0, released 30 May 2025 (https://asvs.owasp.org/); next planned release is 5.0.1 (https://github.com/OWASP/ASVS). Predecessors: 4.0 (2019), 4.0.3 (2021).

### 2. OWASP Cheat Sheet Series
- **Covers:** topic-focused practitioner guidance; has a page mapping ASVS 5.0.x chapters (17 chapters, ~80 subsections) to cheat sheets, a few marked "None" (https://cheatsheetseries.owasp.org/IndexASVS.html).
- **Design-level items:** the Threat Modeling Cheat Sheet is design-oriented: "ideally performed early in the SDLC, such as during the design phase", uses data flow diagrams, trust boundaries and STRIDE (for illustration), and notes alternatives (LINDDUN, PASTA, attack trees, etc.) (https://cheatsheetseries.owasp.org/cheatsheets/Threat_Modeling_Cheat_Sheet.html). Page shows no date/version. Whether dedicated "Secure Product Design" or "Microservices Security" sheets exist: **[UNVERIFIED]** (the repo landing page did not list them).
- **License:** CC BY-SA 4.0 (https://github.com/OWASP/CheatSheetSeries, links to the "CC-BY-SA-4.0 license"). Same share-alike caveat.
- **Currency:** actively developed repo (2,904 commits shown); per-sheet dates not verified.

### 3. AWS Well-Architected Security pillar
- **Covers:** four areas: governance and operations, identity and access management, data protection, infrastructure and application protection; capabilities include securely operating the workload, detection, incident response, identity, permissions, data classification/at-rest/in-transit, networks, compute, application security (https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html).
- **Granularity:** pillar -> area -> capability -> best practices (sec01-sec11 pages).
- **Design-level fit:** good for cloud architecture reviews (trust boundaries, defense in depth, shared responsibility). Cloud/AWS-specific in many best practices; generalize the questions.
- **License:** AWS Site Terms: site content "may not be reproduced, duplicated, copied, sold, resold ... for any commercial purpose"; but documentation on docs.aws.amazon.com "is licensed under CC-BY-SA-4.0" and code under MIT-0 (https://aws.amazon.com/terms/, summarized by fetch tool; **verify exact wording and that it covers Well-Architected pages**). I could not load the awsdocs Well-Architected GitHub repo (404) to confirm.
- **Currency:** the fetched pillar text is the current restructured version (four areas); no explicit version/date was visible **[UNVERIFIED]**.

### 4. NIST SSDF (SP 800-218)
- **Covers:** "a core set of high-level secure software development practices" integrable in any SDLC; gives suppliers and acquirers common vocabulary (https://csrc.nist.gov/pubs/sp/800/218/final).
- **Granularity:** coarse (practices/tasks, with example references). I believe the PW.1 "design software to meet security requirements and mitigate risks" practice, including threat modeling, is the relevant design hook **[UNVERIFIED: not read in this session]**.
- **Design-level fit:** low-medium. Process/governance rather than architecture checklist, but good for "was design reviewed/threat-modeled/risks recorded" items.
- **License:** "Works authored by NIST employees are not subject to Copyright protection within the United States"; outside the US "the public is granted the non-exclusive, perpetual, paid-up, royalty-free, worldwide right to reprint works in all formats ... and derivative works" with citation "Republished courtesy of the National Institute of Standards and Technology." Some works may have third-party copyright (https://www.nist.gov/open/copyright-fair-use-and-licensing-statements-srd-data-software-and-technical-series-publications). Most permissive option here, compatible with MIT.
- **Currency:** v1.1, February 2022 (https://csrc.nist.gov/pubs/sp/800/218/final). Rev. 1 / SSDF v1.2 initial public draft published 2025-12-17, comment period closed 2026-01-30; no final version found on the draft page (https://csrc.nist.gov/pubs/sp/800/218/r1/ipd). Check for a final before pinning.

### 5. CIS Critical Security Controls v8.1
- **Covers:** prioritized enterprise security controls; 18 controls, 153 safeguards per secondary sources (https://www.cisecurity.org/controls/v8-1 says only "iterative update to v8"; counts **[UNVERIFIED on primary page]**).
- **Design-level fit:** low. Operational/enterprise-hygiene controls (asset inventory, patching, logging), not application architecture.
- **License:** CIS terms of use: "Creative Commons Attribution-NonCommercial-No Derivatives 4.0 International Public License"; "if you remix, transform, or build upon the CIS Controls, you may not distribute the modified materials"; "Commercial use of the CIS Controls is subject to the prior approval of the Center for Internet Security" (https://cas.docs.cisecurity.org/en/latest/source/terms-of-use/). Not compatible with an MIT repo that others may use commercially. Reference only.
- **Currency:** v8.1 published 24 June 2024 (https://www.cisecurity.org/insights/white-papers/cis-critical-security-controls-v8-1).

### 6. Microsoft guidance (Azure Well-Architected security design principles)
- **Covers:** Zero Trust (verify explicitly, least privilege, assume breach), confidentiality/integrity/availability design approaches, "Perform threat modeling", SDL conformance reviews (https://learn.microsoft.com/en-us/azure/well-architected/security/principles; page updated 2025-10-30).
- **Design-level fit:** good as principles; Azure-flavored.
- **License:** Learn Terms of Use: "You may not modify, copy, distribute ... or create derivative works from ... any information ... obtained from the Services (except for your own, personal, non-commercial use) without prior written consent", though "certain documentation may be subject to explicit license terms separate" (https://learn.microsoft.com/en-us/legal/termsofuse). I could not load the MicrosoftDocs repo (404) to check for a CC BY 4.0 grant **[UNVERIFIED]**. Treat as reference only.

### 7. Additional sources found
- **Threat Modeling Manifesto:** four questions (What are we working on? What can go wrong? What are we going to do about it? Did we do a good enough job?), values and anti-patterns; licensed **CC BY 4.0**; no date on page (https://www.threatmodelingmanifesto.org/). Design-level and attribution-only license, so safe to adapt.
- **OWASP SAMM v2.0:** Design function with practices Threat Assessment, Security Requirements, Secure Architecture; CC BY-SA 4.0 (https://owaspsamm.org/model/). Maturity model rather than checklist; good for structuring/naming.
- **CISA Secure by Design:** three principles (take ownership of customer security outcomes; radical transparency and accountability; lead from the top); published April 2023, revised 25 Oct 2023 (https://www.cisa.gov/resources-tools/resources/secure-by-design). Page states no reuse terms; vendor-oriented, weak as a design checklist.

## Comparison

| Source | Design-level fit | License | Copy into MIT repo? |
|---|---|---|---|
| ASVS 5.0 | Medium | CC BY-SA 4.0 | No: cite IDs |
| OWASP Cheat Sheets | Medium-high (threat modeling) | CC BY-SA 4.0 | No: link |
| AWS WA Security | Good (cloud) | Docs CC-BY-SA-4.0 per site terms (verify) | No: link, paraphrase |
| NIST SSDF 800-218 | Low-medium | US gov, not copyrighted (attribution requested) | Yes, with attribution |
| CIS Controls v8.1 | Low | CC BY-NC-ND 4.0 | No |
| Azure WAF / Microsoft | Good (principles) | Restrictive ToU (repo license unverified) | No |
| Threat Modeling Manifesto | Good (method) | CC BY 4.0 | Yes, with attribution |
| OWASP SAMM | Medium | CC BY-SA 4.0 | No: link |

## Recommendation

1. **Seed from four sources:** OWASP ASVS 5.0 (control coverage), NIST SSDF (process gates; most permissive), AWS Well-Architected Security pillar (architecture/cloud questions), and Threat Modeling Manifesto plus OWASP Threat Modeling Cheat Sheet (the review method; STRIDE is already the stated preference).
2. **Reference, don't copy:** write original, short checklist questions in the repo's own words; attach each to an identifier and URL (e.g. "ASVS 5.0.0 V6", "AWS SEC03", "SSDF PW.1"). Facts and ideas are not copyrightable, but verbatim or closely paraphrased requirement text from CC BY-SA sources could pull share-alike obligations into an MIT repo. This is a licensing judgment, not legal advice.
3. **Safe to copy with attribution:** NIST SSDF text and the Threat Modeling Manifesto's four questions.
4. **Exclude:** CIS Controls (NC-ND) and Microsoft Learn text; mention them by name/link only if useful.
5. **Pin versions** in the checklist (ASVS 5.0.0, SSDF 1.1 with note on the Rev. 1 draft, CIS excluded) and add a "last reviewed" date so users can tell when sources drift.
6. **Follow-ups before building:** read ASVS 5.0 chapter list and level definitions from the primary repo; read SSDF PW.1 text; confirm the AWS docs license on the Well-Architected pages; check whether SSDF 1.2 went final.
