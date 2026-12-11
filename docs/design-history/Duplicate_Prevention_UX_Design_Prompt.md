# Duplicate Account and Practice Location Prevention — UX Design Prompt (v2)

**Date:** 2026-10-21
**Status:** v2 — revised after audit (v1 scored 8/10)
**Evidence:** [`requirements/SOQL/2026-10-21_DuplicateAccountAndPracticeLocation.md`](../SOQL/2026-10-21_DuplicateAccountAndPracticeLocation.md) (QA org `[org-alias]`)
**Prototype:** [`Duplicate_Prevention_UX_Prototype.html`](./Duplicate_Prevention_UX_Prototype.html)

## What changed from v1

| Audit finding | v2 change |
|---|---|
| Tax ID or NPI alone could block | Blocking needs an authoritative identifier or a Product Owner–approved combination. NPI and Tax ID alone never block. |
| Duplicate vs similar conflated | Every candidate pair is classified into one of five classes. The MLH pair is explicitly *not* presumed duplicate. |
| UI-only control | Server-side recheck before DML plus a database-level unique key for the definite rule, covering OmniStudio, Apex, API, MuleSoft, bulk load, and concurrent saves. |
| "Use Existing" ambiguous for inactive records | Status-aware actions: Associate, Reactivate, Correct, Create Successor, Create New Distinct. |
| Assumed native Duplicate Rules fit | Assess Matching/Duplicate Rule support per object and channel; custom matching only where native falls short. |
| Opaque weighting | Every signal shows its point contribution, including negative signals; thresholds have rationale and test cases. |
| No temporal reasoning | Effective dates and status decide predecessor/successor vs duplicate. |
| Alert fatigue | "Reviewed — not a duplicate" pair suppression with audit and re-evaluation on identifying-data change. |
| Normalization too aggressive | Suite/unit never discarded; legal-suffix stripping only feeds *similarity*, never *exact* match. |
| Entry points unspecified | Designer must map each real creation entry point (grounded list below). |
| Tax ID backing field assumed | Displayed Tax ID `[tax-id]` is not in `HealthCloudGA__TaxId__c` (null on both). Confirm the backing field before implementation. |

---

## Prompt (copy-ready)

```text
Act as a senior Salesforce Health Cloud / Provider Network Management UX architect.

Design a UI and enforcement recommendation that stops Provider Data Management (PDM) Specialists,
Credentialing Specialists, and Provider Data Admin (PDA) Specialists from creating duplicate Account
(group / vendor), Practice Location (HealthcareFacility), and Location Address (Location) records —
while preserving a controlled path for legitimate new records.

────────────────────────────────────────
1. BUSINESS PROBLEM
────────────────────────────────────────
Duplicate provider records are the largest current production data-quality problem. Specialists
can create a new record without seeing that a matching or near-matching record already exists.
Duplicates arise from insignificant differences: extra/missing spaces, punctuation, letter case,
street/suite abbreviations, minor practice-name variations, records under a related parent Account,
inactive/historical records hidden at creation time, and identifiers typed with inconsistent
formatting.

────────────────────────────────────────
2. QA EVIDENCE (org: QA / [org-alias])
────────────────────────────────────────
EXAMPLE 1 — CONFIRMED DUPLICATE ACCOUNT
- [sf-id]  [individual-provider] LLC
  Source System ID "[tax-id]-[individual-provider] LLC", Vendor Number [vendor/location-no],
  Effective From 2017-01-01, created by MuleSoft Integration User 2025-05-28.
- [sf-id]  [individual-provider] LLC
  Source System ID "[tax-id]- [individual-provider] LLC" (one extra space after the hyphen),
  Vendor Number [vendor/location-no], Effective From 2025-10-08, created manually 2025-10-21.
Both: Medical Service Vendor, Participating, NPI [npi] shown on the page.
The UI displays Tax ID [tax-id-A], but HealthCloudGA__TaxId__c is null on both — confirm the
backing field before using Tax ID as a signal.

Grounded root cause (source metadata): DataRaptor PRMCreateGroupRecords sets
Source System ID = CONCAT(GroupTaxId, "-", <group typeahead text>) whenever ExistingGroupId is
blank — i.e. whenever the specialist types a group name instead of selecting the existing group.
The typed text is not trimmed and Source System ID is not an upsert key, so a leading space
produces a second Account. The group typeahead block appears in Practitioner Participation,
Provider Change, Off-Cycle Credentialing, Ancillary Provider, Add Additional Groups, and
Practitioner Creation OmniScripts. The Apex path (PRM_AddNewLocationUtilityHelper) builds a
different key format (TaxId-NPI), so the two channels cannot recognise each other's records.
The org's active Standard Account Duplicate Rule is Alert-only/Allow and uses the standard
name/address matching rule — it does not compare Source System ID.

EXAMPLE 2 — SIMILAR PRACTICE LOCATIONS (NOT PRESUMED DUPLICATE)
- [sf-id]  MLH Conshohocken — 1100 E Hector St Ste 105, Conshohocken PA 19428
  Account Main Line Healthcare, NPI 1922077643, PL# [vendor/location-no],
  2006-01-01 → 2025-09-01, inactive, created by MuleSoft. Cross-Reference To points at a newer location.
- [sf-id]  MLH Conshohocken — 1100 E Hector St Ste 105A
  Account MLH Conshohocken, NPI 1922077643, PL# [vendor/location-no], from 2025-12-31, active, primary,
  created manually 2025-06-30.
- [sf-id]  MLH Conshohocken — 1100 E Hector St Ste 105
  Account [individual-provider group], NPI 1992975197, PL# [vendor/location-no], from 2025-09-01, active,
  created manually 2026-09-07.
Constraint: NPI [npi] is shared by 616 Practice Locations in QA, and several distinct
practices legitimately occupy Ste 105 and Ste 105A at this address (Lankenau Heart Group,
Main Line Endocrinology, Lawrence Park OB/GYN, and others). NPI is supporting evidence only.

Do NOT assume records presented as similar are duplicates. Classify every candidate pair as:
  1. Confirmed duplicate
  2. Probable duplicate
  3. Legitimate related record (same building / same TIN, different entity)
  4. Historical predecessor / successor
  5. Insufficient evidence

────────────────────────────────────────
3. DESIGN OBJECTIVES
────────────────────────────────────────
1. Search for similar records before creation, inside the existing workflow (not after Save).
2. Show ranked candidates while the specialist types, with the reason for each match.
3. Make reusing the correct existing record easier than creating a new one.
4. Block only confirmed duplicates; require review for probable ones; inform for possible ones.
5. Never block Suite 105 vs Suite 105A automatically — ask the specialist to resolve it.
6. Offer status-aware actions on inactive/historical records.
7. Capture a reason whenever a probable-duplicate warning is overridden.
8. Support OmniScript guided flows and single-record Lightning entry.

────────────────────────────────────────
4. ENTRY POINTS TO DESIGN FOR
────────────────────────────────────────
Map the experience onto each real creation path and state when enough data exists to match:
- OmniScript Group Information step (group typeahead → PRMCreateGroupRecords) in the forms above.
- Standalone "Add Location" LWC (prmAddLocationAction → PRM_AddNewLocationUtility) — already
  calls PRM_PreciselyAddressService.standardizeAddresses; reuse its standardized address for matching.
- Practice Location / Location Address creation in the OmniScript address steps.
- Standard Lightning "New" on Account / Practice Location, if exposed to these personas.
- Non-UI: MuleSoft upserts, high-volume async batches (HVP_* / PRM_* batch services), data loads.

────────────────────────────────────────
5. MATCHING AND NORMALIZATION
────────────────────────────────────────
Normalize before comparing: trim, collapse internal whitespace, remove whitespace around
separators, case-fold, unify punctuation, street/directional abbreviations (Street→St,
East→E), suite syntax (Suite/#/Unit→Ste), ZIP+4→ZIP5, phone digits only.
Boundaries:
- Suite/unit is a meaningful distinguishing token — never discard it.
- Legal-suffix stripping (LLC, Inc, PC, PLLC) may contribute to *name similarity* only, never
  to an *exact* match.
- Do not silently merge or auto-update records.

Use transparent weighted scoring. For each signal show its point contribution; include
NEGATIVE signals (e.g. different non-blank Tax IDs, suite differs, different parent Account).
Account signals: normalized Source System ID, Tax ID (confirmed field), Vendor Number, NPI,
normalized legal name, record type, ZIP.
Practice Location signals: normalized street + ZIP, suite, normalized practice name,
parent Account, NPI (low weight), phone, effective dates, active/pending/terminated status.
State the threshold rationale and give at least one test case per threshold.

Blocking rules:
- Confirmed: exact normalized authoritative identifier (e.g. Source System ID), or a
  Product Owner–approved combination such as record type + Tax ID + normalized legal name, or an
  active Practice Location with identical normalized address INCLUDING suite + same practice name
  + same parent Account. Block and route to the existing record.
- Probable: strong multi-signal combination. Require review and an override reason.
- Possible: partial similarity. Non-blocking recommendation.
- Never block on NPI alone or Tax ID alone.

Temporal reasoning: an ended location followed by a new location at the same address is a
predecessor/successor candidate — offer Reactivate or Create Successor (set Cross-Reference
From/To), not a duplicate warning.

────────────────────────────────────────
6. REQUIRED UX STAGES
────────────────────────────────────────
A. Find-or-Create: collect minimum identifying data first (Accounts: Tax ID, group name,
   NPI, ZIP; Locations: practice name, parent Account, street, suite, city, state, ZIP, NPI, phone).
B. Similar-records panel: top 5 candidates, live-updating, class badge + score + reasons +
   highlighted differences; collapsible "Other practices at this address".
C. Side-by-side comparison: name, record type, status, parent Account, Tax ID, NPI, Source
   System ID, Vendor / PL number, full address incl. suite, effective dates, created date and
   source, related practitioner / relationship counts, link to open the record.
D. Status-aware actions: Associate with Existing · Reactivate Existing · Correct Existing ·
   Create Successor · Create New Distinct — each gated by status and permission.
E. Override dialog (probable only): reason picklist + comment; confirmed duplicates cannot be
   overridden except by an authorized data steward.
F. Pair suppression: "Reviewed — not a duplicate" with audit, expiry, and automatic re-evaluation
   when identifying fields change.

For suite-level differences show:
"This location matches an existing practice except for Suite 105 versus Suite 105A. Confirm
whether this is a separate physical location, an address correction, or an existing record that
should be updated."

────────────────────────────────────────
7. ENFORCEMENT (UI ALONE IS INSUFFICIENT)
────────────────────────────────────────
- Repeat the duplicate check server-side immediately before DML in the IP / Apex save path.
- For the confirmed-duplicate rule, propose a database-level guarantee (e.g. a normalized,
  unique key field populated in a before-save trigger) so concurrent saves and integrations
  cannot race past the check; include the clean-up of existing duplicates this requires.
- Align the Apex and DataRaptor Source System ID formats, or match on a format-independent key.
- MuleSoft and batch loads upsert on the normalized key rather than inserting blindly.
- Assess feasibility and limits of Salesforce Matching Rules / Duplicate Rules for Account,
  HealthcareFacility, and Location (object support, OmniStudio/API behaviour); recommend custom
  matching only where native capability does not reach.
- Never expose candidates the specialist cannot access (sharing-aware search).

────────────────────────────────────────
8. OUTPUT REQUESTED
────────────────────────────────────────
1. Executive recommendation
2. Root-cause assessment (use the grounded root cause above)
3. End-to-end journey per entry point
4. Low-fidelity wireframes: Find-or-Create, Similar Accounts, Similar Practice Locations,
   Side-by-side comparison, Confirmed-duplicate block, Probable-duplicate override, Suppression
5. Candidate-card fields and actions
6. Signal weights (positive and negative) with threshold rationale and test cases
7. Treatment and classification of both QA examples
8. Salesforce component per UI element, labelled OOTB / Config / Flow / OmniScript / LWC / Apex
9. Server-side and integration enforcement design, including concurrency
10. Accessibility (keyboard, screen reader, focus management, colour-independent badges)
11. False-positive safeguards and suppression model
12. Audit and reporting (warnings shown, decisions, overrides, suppressions)
13. Phased delivery: quick win · minimum viable · strategic
14. Success metrics: duplicate creation rate, existing-record reuse rate, override rate,
    false-positive rate, time to complete entry
15. Open decisions for the Product Owner

For every blocking recommendation, name the authoritative business rule and explain how false
positives are prevented. Keep screens simple for daily use: the correct existing record should be
obvious before a duplicate is created.
```

---

## Open decisions for the Product Owner

| # | Decision | Why it matters |
|---|---|---|
| 1 | Is Source System ID authoritative for group/vendor Accounts across all channels? | It is the proposed blocking key; Apex and DataRaptor currently build it differently. |
| 2 | Which field backs the displayed Tax ID? | `HealthCloudGA__TaxId__c` is null on both QA examples. |
| 3 | Should record type + Tax ID + normalized legal name block, or only warn? | Same-TIN distinct entities exist. |
| 4 | Who may override a confirmed duplicate (data steward permission)? | Controls the escape hatch. |
| 5 | Is a different suite letter (105 vs 105A) ever a correction rather than a new location? | Drives the default suggested action. |
| 6 | Suppression expiry period for "Reviewed — not a duplicate". | Balances alert fatigue vs drift. |
| 7 | Clean-up plan for existing duplicates before a unique key can be enforced. | A unique constraint cannot be added while duplicates exist. |
