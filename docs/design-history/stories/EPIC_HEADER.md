# Duplicate Prevention Screen Guard — Stop duplicate groups and practice locations at entry (Epic, 10 stories)

**Date:** 2026-11-11
**Vertical:** Provider Network Management (PNM)
**Status:** Draft for refinement — AI-generated, validate with the team
**Persona:** Credentialing Specialist (Ancillary Cred Specialist on the Ancillary form)
**2027 mapping:** CF-14 Ongoing Maintenance/Improvements (draws from the unnamed reserve)
**Supersedes in part:** [`Duplicate_Group_Prevention_User_Stories.md`](./Duplicate_Group_Prevention_User_Stories.md) (2026-10-28, pre-POC). Its US-1 bug analysis and host table are reused here; its decision log (US-3) and submit re-check (US-5) are **not** in this epic.
**Design sources:** [`Duplicate_Group_Check_Solution_Design.md`](./Duplicate_Group_Check_Solution_Design.md) · [`Practice_Location_Duplicate_Check_Solution_Design.md`](./Practice_Location_Duplicate_Check_Solution_Design.md) · [`Demo_Script_Duplicate_Group_And_Location.md`](./Demo_Script_Duplicate_Group_And_Location.md)
**SOQL evidence:** [`../SOQL/2026-11-11_DuplicatePreventionScreenGuardEpic.md`](../SOQL/2026-11-11_DuplicatePreventionScreenGuardEpic.md)

---

## Epic summary

The business saw a working demo of two checks on the PAR form's POC copy in QA:

- **Similar groups** on the Group step. An exact match (same Tax ID and same name) blocks Next. A close match (80% or more) shows its score and must be reviewed. "Use this group" reuses the existing group.
- **Similar locations** on every address row, plus an **Address Line 1 typeahead** that lists the chosen group's existing locations.

This epic turns that demo into production behaviour on the forms where a specialist enters a group or a location. It is a **screen-level guard only**:

- It consists of the screen components plus their read-only Apex.
- It adds no submit-time re-check and no decision log.
- It writes no records.

> **Limitation, stated plainly.** A duplicate can still be created when the check fails open (timeout or error), through another channel (data loads, MuleSoft, the standalone Add Location action), or when two specialists submit at once. Submit-time enforcement is a follow-on epic.

### Decisions captured for this epic (2026-11-11)

| Topic | Decision |
|---|---|
| Scope | Screen guard only: LWCs + read-only Apex, hardened and wired into the live forms |
| Hosts | PAR, Add Additional Groups, Off-Cycle, Delegated Practitioner Creation (group + location checks); Ancillary (**group check only**; its location check is a follow-on) |
| Probable line | 80%, held in `PRM_Constant__mdt` so it can be tuned without a deploy |
| Probable group match | **Must be reviewed before Next** ("Use this group" or "Not a duplicate" with a reason), as built in the POC |
| Probable location match | Advisory; never blocks |
| Same group + NPI + address, different practice name (CQ-3) | **Probable**, not Confirmed. On PAR rows the Group Name is the comparison value because rows have no practice-name field. Accepted risk: a different typed name avoids the block, and replay R25 changes from Confirmed to Probable |
| Confirmed override | None |
| "Not a duplicate" | Remembered only in that form's data; no audit object |
| Delegated host, Confirmed non-delegated location | Shown with the reason, warns only, never blocks |
| Estimation | Story points (S=1, M=2, L=3, XL=5, XXL=8+) plus remaining developer-days, crediting what the POC built |

### Stories and dependency order

| # | Story | Depends on | Size | Points | Remaining dev days |
|---|---|---|---|---|---|
| US-1 | Shared matching hardening (read-only Apex) | — | XXL | 16 | 4.5 |
| US-2 | Similar groups panel on the live PAR form | US-1 | XXL | 13 | 4.0 |
| US-3 | Similar locations panel on the PAR address form | US-1 | XXL | 18 | 7.0 |
| US-4 | Address Line 1 typeahead on the PAR address form | US-3 | XL | 12 | 4.0 |
| US-5 | Recheck locations after address standardization (conditional on Gate 3) | US-3 | XXL (M if not triggered) | 14 (2) | 5.0 (1.0) |
| US-6 | Add Additional Groups rollout | US-2, US-3, US-4 | XXL | 13 | 3.5 |
| US-7 | Off-Cycle Credentialing rollout | US-2, US-3, US-4 | XXL | 17 | 4.5 |
| US-8 | Delegated Practitioner Creation rollout | US-2, US-3, US-4 | XXL | 24 | 6.5 |
| US-9 | Ancillary rollout — "Similar providers" (group check only) | US-2 | XXL | 15 | 4.5 |
| US-10 | Release readiness (accessibility, restricted users, replay, production build, rollback, POC clean-up, fail-open logging) | all | XXL | 24 | 7.5 |
| | **Total** | | | **166** (154 if US-5 is not triggered) | **51.0** (47.0) |

Contingencies, not in the total: +2 days if US-1's large-pool timing misses its target; +1.5 days if US-2's Gate 3 finds a payload mismatch; +1 day if US-3 needs the Gate 2 or Gate 4 fallback. Worst case is about **55.5 developer-days**.

```mermaid
flowchart LR
  US1[US-1 Matching hardening] --> US2[US-2 Groups panel - PAR]
  US1 --> US3[US-3 Locations panel - PAR]
  US3 --> US4[US-4 Line 1 typeahead - PAR]
  US3 --> US5[US-5 Recheck after standardization - conditional]
  US2 --> US6[US-6 Add Additional Groups]
  US3 --> US6
  US4 --> US6
  US2 --> US7[US-7 Off-Cycle]
  US4 --> US7
  US2 --> US8[US-8 Delegated]
  US4 --> US8
  US2 --> US9[US-9 Ancillary - groups only]
  US6 --> US10[US-10 Release readiness]
  US7 --> US10
  US8 --> US10
  US9 --> US10
  US5 --> US10
```

### Release sequencing rules

1. **US-3 and US-4 ship as one address-form version, with one activation.** PAR's address form is also embedded by Add Additional Groups and by the POC copy, so activating it changes all three at once. Smoke-test Add Additional Groups before that activation.
2. **Cut every new form version from the version that is active at build time,** and merge with other stories already planning the same version:
   - PAR: the Denied/Terminated reuse and solo-practitioner stories.
   - Add Additional Groups v8: the per-submission group cap and the solo-practitioner restriction.
   - Off-Cycle: other Off-Cycle version stories.
   - Delegated: the async intake cutover.
3. Build production versions in the OmniStudio designer (Create Version → Activate) or deploy them as a DataPack. **Never** write `OmniProcessCompilation` directly; that is how the POC copies were made.

### Findings from story grounding that change the earlier design

| Finding | Where handled |
|---|---|
| The shared location helper `prmLocationRowUtils` hard-codes PAR's `PractionerGroup` spelling; Off-Cycle uses `PractitionerGroup`, so the panels would find no group there | US-7 |
| Delegated locations are the inverse of PAR: the Delegated picker offers only locations with an active Delegated info code. The service needs a Delegated mode, using the live info code because the stored flag and the info code disagree on 130 QA locations | US-8 |
| The Delegated type-ahead returns different keys, so "Use this group" needs a Delegated payload | US-8 |
| Ancillary doesn't embed the PAR address form, and its save process wouldn't read the location hand-off | US-9 (follow-on logged) |
| `prmSimilarRecordsPanel` can't be configured for a step without a block, and "group" is hard-coded in its wording | US-9 |
| The panel's error text promises a submit re-check that doesn't exist | US-2 |
| None of the three components logs a fail-open timeout | US-10 |
| `PRM_AncillaryCredSpecialist` doesn't grant the duplicate-check classes | US-9, US-10 |
| The group check has no pool limit, and its NPI lookup has no row limit (a synthetic 47,890-facility NPI is close to the 50,000-row limit) | US-1 |
| The CQ-26 county key fix and the `PRM_ExistingAccountService` no-match fix are already in QA (0 "no rows" errors since the fix; 21,330 before) | US-1 (production release + regression only) |
| The typeahead Apex and LWC are already deployed to QA, with 19 Jest tests passing | US-4 (gaps only) |

### Safety flag (not changed by this epic's authoring)

On 2026-11-11, QA showed `PRM/PractitionerParticipationFormPOC/English` **v1 active**. v1 still contains the three record-writing actions (CQ-21), so anyone testing that copy can create real records. US-10 recommends deactivating v1 now and removing the POC copies before production.

### Out of scope (follow-up epics)

- Submit-time re-check (`PRM_DuplicateSubmitGuard` exists but is not wired) and concurrency protection.
- Duplicate decision log object.
- Database unique key on a normalized group key, and clean-up of the existing 1,585 duplicate group clusters.
- Non-OmniScript creation paths (Add Location LWC, MuleSoft upserts, data loads).
- **Ancillary location check** (follow-on story to be written).
- Address equivalences (`SAINT/ST`, ordinals, routes) and "ZIP first" for very large groups (CQ-23).

### Overlap with existing requirements

| Document | Overlap | Handling |
|---|---|---|
| `Duplicate_Group_Prevention_User_Stories.md` | Same problem, pre-POC design | Superseded in part (banner added). Its US-3 decision log and US-5 submit re-check move to the follow-on enforcement epic |
| `../PAR_DeniedTerminated_RecordReuse_User_Stories.md` | Changes the same PAR Group step | Merge into one PAR version (sequencing rule 2). Terminated exact matches block with "contact PDM" until those stories land |
| `../PARFormRedesign/` | Redesigned Group/Address manager | If the redesign replaces these steps, host the panels inside it |
| `../Epic_*` async Practitioner Creation intake (CLAUDE.md) | Delegated host cutover | US-8: the cutover must carry the Delegated hand-off keys |

---
---

