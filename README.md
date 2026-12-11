# ibx-fuzzy-matching

Fuzzy duplicate matching for the IBX PAR (Practitioner Participation) forms: a **group-name check** and a **practice-location check**, built as Apex services and Lightning Web Components for OmniStudio screens.

**Backlog:** [`docs/backlog/`](docs/backlog/README.md) — Epic 1, five features and ten user stories with priorities, points and as-built status.

**Start here:** [`docs/solution-design/Fuzzy_Matching_Solution_Design.md`](docs/solution-design/Fuzzy_Matching_Solution_Design.md) — the detailed as-built solution design, with requirement IDs and a story-seed backlog (§16) for writing user stories.

> **Private repository. Extract, not a deployable package.** The code depends on classes, objects and fields that live in the host Salesforce org (see §17.2 of the design). It is here for design, review and story-writing. Do not expect `sf project deploy` to succeed against a clean org.

## What is in here

| Path | Contents |
|---|---|
| `force-app/main/default/classes/` | 7 production Apex classes and 4 test classes (group check, submit guard, location check, normalizers, selectors) |
| `force-app/main/default/lwc/` | `prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` (with Jest tests) |
| `docs/solution-design/` | **The as-built solution design** |
| `docs/backlog/` | **Epic, features and user stories** (index in its README) |
| `docs/design-history/` | Earlier design documents, POC specs, demo script, UX prompt and prototype, the combined epic draft, story brief and epic header |
| `docs/evidence/soql/` | SOQL archive behind the design numbers (identifiers masked) |
| `docs/explainers/` | Rendered and source explainer pages for the group fuzzy match and the location check |
| `scripts/apex/` | QA replay script (inputs masked) |

## Components at a glance

| Check | Apex | LWC |
|---|---|---|
| Similar groups | `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateCandidateSelector`, `PRM_DuplicateMatchService`, `PRM_DuplicateSubmitGuard` | `prmSimilarRecordsPanel` |
| Similar locations | `PRM_AddressMatchNormalizer`, `PRM_LocationCandidateSelector`, `PRM_LocationDuplicateMatchService` | `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils` |

## Run the LWC tests

```bash
npm install
npm test        # 46 tests, standalone (OmniStudio modules and Apex are mocked)
```

## Apex tests

The Apex tests need the host org's data model (`PRM_TestDataFactory`, `PRM_GlobalConstant`, the `PRM_*` fields). Run them in the source org after deploying:

```bash
sf apex run test -n PRM_DuplicateMatchServiceTest -n PRM_DuplicateMatchNormalizerTest \
  -n PRM_AddressMatchNormalizerTest -n PRM_LocationDuplicateMatchServiceTest -r human -c -w 20
```

## Data handling

Code and tests are copied verbatim. Everything else was sanitised before publishing:

- Tax IDs, NPIs, vendor/location numbers and Salesforce record Ids are replaced with `[tax-id]`, `[npi]`, `[vendor/location-no]` and `[sf-id]`.
- Employee and individual-provider names are replaced with placeholders.
- Screenshots and images of the QA UI are **not** included.
- Group and practice names from the QA sandbox (business entities) still appear in examples and evidence. Review before sharing this repository outside the team.
- `scripts/apex/duplicateGroupExplainerReplay.apex` needs real QA identifiers filled in before it can run; keep those out of source control.

## Status of the feature

Built and deployed to QA, **not yet wired** into the live PAR form (v118) or its submit Integration Procedure (v31) as of the 10 Nov 2026 activation check. See design §13.
