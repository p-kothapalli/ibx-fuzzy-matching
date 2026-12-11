# Shared brief — Duplicate Prevention Screen Guard epic (production)

Date: 2026-11-11. Org: QA, alias `[org-alias]` (read-only queries allowed; NO deploys, NO data changes, NO OmniScript edits).

## What you are writing

One or two user stories for the epic **"Stop duplicate groups and practice locations at entry (screen guard, all five forms)"**.
Write to the user-story-architect contract: read `.cursor/skills/user-story-architect/SKILL.md` and its
`references/output-template.md`, `references/ac-pattern-library.md`, `references/story-examples.md` first.
Vertical: Provider Network Management (PNM). Skip the interview — the decisions below are the answers.

Each story MUST have, in this order: title line `# USER STORY N: <title>`, Persona/Priority/OmniScript/IP/LWC header,
`## Story` (As a / I want / So that + Why it matters), `## Scope`, `## Current State (from codebase)` (grounded, with
active versions), `## Acceptance Criteria` (Pattern A Given/When/Then in business language — no Apex/field API
names/IP step numbers inside ACs; number them AC-1…), `## Technical Implementation (high-level)` (table: Component |
Type | Change | AC ref), `## Definition of done` (checkboxes), `## Clarification Questions (Before Implementation)`
(table: # | Question | Recommendation | Default | Owner | Blocking?), `## Impact Analysis`, `## Estimated Effort`
(table: Component | Change Type | Size S/M/L/XL/XXL | Points | Notes; scale S=1, M=2, L=3, XL=5, XXL=8+; then
`**Total Estimated Effort:** N points — <size> (AI-estimated — validate with team)`; also give a `Remaining dev days`
line = realistic developer-days of work LEFT, crediting what the POC already built).

No record-creating outcomes exist in this epic (screen guard, zero DML), so Pattern E field specs are not needed —
say so once in Technical Implementation.

## Grounding rules

- Never invent component names. Verify Apex/LWC under `force-app/main/default/` (Glob/Read). For org deps run
  `python3 scripts/dependency-graph/sf_deps.py callers <Name>` (code-review-graph cannot parse Apex/XML).
- OmniScript versions: query `OmniProcess`/`OmniProcessElement` in `[org-alias]` (`sf data query -o [org-alias] ...`)
  if you need element names. Ground on the ACTIVE version.
- If you produce SOQL the user could reuse, append it to `requirements/SOQL/2026-11-11_DuplicatePreventionScreenGuardEpic.md`
  (create with the archive format: title, Date, Context, then `## Query N — purpose`, Object, Use case, sql block, Notes).
  Coordinate by appending only; never rewrite others' blocks.

## Sources (read what your stories need)

- `requirements/DuplicatePrevention/Duplicate_Group_Check_Solution_Design.md` (group design; §3, §7.1, §7.2, §12 gates, §17 open decisions, §19 effort)
- `requirements/DuplicatePrevention/Duplicate_Group_Check_POC_Developer_Spec.md`, `..._POC_Designer_Steps.md`
- `requirements/DuplicatePrevention/Practice_Location_Duplicate_Check_Solution_Design.md` (location design; BR-1…BR-26 in §7, §11.9 hand-off, §11.11 perf, §11.14 typeahead, §11.15 gotchas, §15 gates 0–8, §21 CQs, §23 effort)
- `requirements/DuplicatePrevention/Practice_Location_Duplicate_Check_POC_Designer_Steps.md`
- `requirements/DuplicatePrevention/Demo_Script_Duplicate_Group_And_Location.md` (what the business saw)
- `requirements/DuplicatePrevention/Duplicate_Group_Prevention_User_Stories.md` (OLD pre-POC epic — reuse its grounded
  host table in US-6 and its US-1 bug analysis; it is being superseded in part, do not copy its decision-log / submit re-check scope)

## As-built POC (QA) — credit this in "Remaining dev days"

Group:
- Built + deployed: LWC `prmSimilarRecordsPanel` (Text Block override on the POC copy), Apex `PRM_DuplicateMatchService`,
  `PRM_DuplicateMatchNormalizer` (`NAME_SIMILARITY_THRESHOLD = 80` constant), `PRM_DuplicateCandidateSelector`, tests.
  Screen: Confirmed (100%) blocks Next; Probable ≥ 80% advisory with score shown; "Use this group", Compare,
  "Not a duplicate" (session-only in JSON), View all paged 25 + Load more; terminated groups shown but not reusable.
- Exists but NOT wired: `PRM_DuplicateSubmitGuard` (out of scope for this epic).
- In source, not proven in prod path: `PRM_ExistingAccountService` no-match fix (old epic US-1).
- Not built: `PRM_DuplicateMatchWeight__mdt`, `PRM_DuplicateDecision__c` (out of scope), submit re-check (out of scope).
- Not proven: Gate 3 (Use this group = same Group Selection modal + same JSON as a type-ahead pick), Gate 4 (large Tax
  ID timing — one Tax ID has 6,284 groups; 20-group false-Confirmed sample), live PAR wiring, retiring `DuplicateAccountError`.
Location:
- Built + deployed 2026-11-10: `PRM_LocationDuplicateMatchService`, `PRM_LocationCandidateSelector`,
  `PRM_AddressMatchNormalizer` + tests (11 pass, service coverage 83% < 85%), LWC `prmSimilarLocationsPanel`,
  class access on `PRM_CredentialingUser`. Placed only in the copy `PRM/PractitionerParticipationAddressFormLocPOC/English` v1.
- Being built: Address Line 1 typeahead LWC `prmLocationAddressTypeahead`, methods `searchGroupLocations` /
  `selectGroupLocations` (check source for actual state).
- Gates 0–8 have no recorded evidence. Gate 3 (address after Precisely standardization not rechecked) and Gate 4
  (hand-off parity with the existing picker not diffed) are the known gaps. CQ-26 county key bug
  (`PrimaryOfficeAddressCounty` vs element `PrimaryOfficeAddressCountry`).
- POC copies were created by API; production versions MUST be built via the OmniStudio designer (Create Version →
  Activate) or a DataPack — never by writing `OmniProcessCompilation`.
- SAFETY: on 2026-11-11 QA shows `PRM/PractitionerParticipationFormPOC/English` **v1 active** — v1 still has the three
  record-writing actions (CQ-21). Flag only; do not change QA.

## Decisions (ratified by the user 2026-11-11)

| Topic | Decision |
|---|---|
| Persona | Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form) |
| Scope | Screen-level guard only: the LWCs + their read-only Apex, hardened and wired into the live forms. **No** submit-time re-check, **no** decision log object, no DB unique key, no clean-up of existing duplicates, no non-OmniScript paths. State the limitation plainly: a fail-open error, another channel or two specialists at once can still create a duplicate. |
| Hosts | All five forms (see host table) |
| Probable line | 80% as demoed, moved into Custom Metadata so it can be tuned without a deploy |
| CQ-3 | Same group + same NPI + same address but a **different practice name** → **Probable (advisory)**, not Confirmed |
| Confirmed override | None (no steward override) |
| "Not a duplicate" | Session-only (stored in the form's JSON for that form), no audit object |
| Estimation | Story points + S/M/L/XL/XXL, plus a "Remaining dev days" line |

## Host table (QA active versions, verified 2026-11-11)

| Form | OmniScript (active) | Group step | Address surface |
|---|---|---|---|
| PAR | `PRM/PractitionerParticipationForm/English` v118 | `PractionerGroup` / `GroupInformation` repeat | embeds `PRM/PractitionerParticipationAddressForm/English` v61 (edited 2026-11-10 by another developer — re-verify) |
| Add Additional Groups | `PRM/AddAdditionalGroups/English` v7 | `PractionerGroup` / `GroupInformation` repeat (limit 4) | embeds the SAME address form v61 → location panel + typeahead come with it |
| Off-Cycle | `PRM/OffCycleCredentialing/English` v64 | `PractitionerGroup` / `GroupInformation` (no repeat), picker LWC `prmGroupSelectionOffCycle`, "New Group?" answer | inline step `PractitionerAddress` with `GroupAddressBlock`, `PrimaryOfficeAddressLine1`, `AdditionalAddress`, `AdditionalAddressLine1`, plus `AddressValidation` step |
| Delegated Practitioner Creation | `PRM/PractitionerCreation/English` v27 (Delegated branch) | `PractionerGroup` / `GroupInformation`, picker `prmTextElementOverrideForDelegatedCred` | embeds `PRM/DelegatedPractitionerAddressForm/English` v12 |
| Ancillary | `PRM/AncillaryProviderForm/English` v44 | `Provider` step (no block), picker `prmGroupSelectionAncillaryProvider` → panel titled "Similar providers" | own address elements (e.g. `AddAddressZip`, `ReviewAddresses`) — verify |

## Story map (approved)

| # | Story | Depends on |
|---|---|---|
| US-1 | Shared matching hardening (read-only Apex): 80% → Custom Metadata; CQ-3 → Probable; ≥ 85% coverage; large-pool timing (6,284-group Tax ID; AVR LAB SERVICES 5,641 locations); CQ-26 county fix; ship the existing-account no-match fix | — |
| US-2 | Similar groups panel on the live PAR form (new PAR version from v118; retire `DuplicateAccountError`; prove Use this group = Group Selection modal parity — Gate 3) | US-1 |
| US-3 | Similar locations panel on the PAR address form (new version from v61; per-row Next block; Gates 1, 2, 4, 5, 6, 7) | US-1 |
| US-4 | Address Line 1 typeahead on PAR (finish build; Gate 8; 2,000-location cap + truncation note) | US-3 |
| US-5 | Recheck after address standardization (Gate 3) — read-only recheck on the accepted address; build only if Gate 3 shows the class changes (conditional) | US-3 |
| US-6 | Add Additional Groups rollout (group panel on its Group step; location panel + typeahead inherited via address form v61) | US-2, US-3, US-4 |
| US-7 | Off-Cycle rollout (single group; own picker; inline address step) | US-2, US-3, US-4 |
| US-8 | Delegated rollout (`DelegatedPractitionerAddressForm` v12; decide whether delegated-only groups are candidates — P-3) | US-2, US-3, US-4 |
| US-9 | Ancillary rollout ("Similar providers"; Ancillary Cred Specialist) | US-2, US-3 |
| US-10 | Release readiness: accessibility + restricted-user checks, replay matrices (group R1–R9, location R1–R38), PO walkthrough, production versions via designer/DataPack, remove POC copies + resolve CQ-21 | all |

## Output

Write ONLY your assigned stories to `requirements/DuplicatePrevention/_stories/US-<NN>.md` (one file per story, e.g. `US-01.md`).
Do not edit any other requirement file. Return to the parent: file paths, story title, total points, size,
remaining dev days, any component you could NOT verify, and any conflict you found with the decisions above.
