# EPIC-01 — Duplicate Prevention Screen Guard

**Stop duplicate groups and practice locations at entry, on the five credentialing forms.**

| | |
|---|---|
| **Epic ID** | EPIC-01 |
| **Vertical** | Provider Network Management (PNM) |
| **Priority** | P0 (the group check) / P1 (the location check) |
| **Personas** | Credentialing Specialist; Ancillary Cred Specialist (Ancillary form only) |
| **Size** | 10 stories, **166 points** (154 if US-5 is not triggered) |
| **Remaining effort** | **51.0 developer-days** (47.0 if US-5 is not triggered). Worst case about 55.5 with the contingencies below |
| **Estimate basis** | AI-estimated. Credits what the proof of concept already built. Validate with the delivery team |
| **2027 mapping** | CF-14 Ongoing Maintenance / Improvements (draws from the unnamed reserve) |
| **Status** | Refined draft. Components built and deployed to QA on a proof-of-concept copy; **not live on any production form** |
| **Source drafts** | [`../../design-history/Duplicate_Prevention_Screen_Guard_Epic.md`](../../design-history/Duplicate_Prevention_Screen_Guard_Epic.md) (combined original), [`../../design-history/stories/EPIC_HEADER.md`](../../design-history/stories/EPIC_HEADER.md) |
| **Design** | [`../../solution-design/Fuzzy_Matching_Solution_Design.md`](../../solution-design/Fuzzy_Matching_Solution_Design.md) |

---

## 1. Problem

Credentialing Specialists create a new group or a new practice location by typing it in. When the same group or location already exists under a slightly different spelling, nothing stops the specialist, and a duplicate is created. The only protection today is an exact-name check on one form. Duplicates then cause wrong network assignments, repeat credentialing work and manual clean-up by Provider Data Management.

The business saw a working demo on a proof-of-concept copy of the PAR form in QA:

- **Similar groups** on the Group step. An exact match (same Tax ID, same name) blocks Next. A close match (80% or more) shows its score and must be reviewed. "Use this group" reuses the existing group.
- **Similar locations** on every address row, plus an **Address Line 1 typeahead** that lists the chosen group's existing locations.

## 2. Goal

Turn that demo into production behaviour on the forms where a specialist enters a group or a location, as a **screen-level guard only**: screen components plus read-only Apex. It adds no submit-time check, no decision log and writes no records.

> **Stated limitation.** A duplicate can still be created when the check fails open (timeout or error), through another channel (data loads, MuleSoft, the standalone Add Location action), or when two specialists submit at the same moment. Submit-time enforcement is a follow-on epic.

## 3. Business value and success measures

| Measure | Target | Where measured |
|---|---|---|
| Duplicate groups created through the five forms | Fewer than today's exact-name-only baseline; every Confirmed match blocked at entry | Replay of the saved real-case set (Gate 3 / Gate 4 evidence), then post-release data review |
| Close matches reviewed instead of ignored | 100% of Probable group matches reviewed before Next | Panel behaviour test, walkthrough evidence |
| False blocks on legitimate new groups | None in the replay set; any block is explainable by the shown reason | Replay evidence |
| Check speed | Result visible well inside the 8-second fail-open limit on the largest groups | US-1 large-pool timing evidence |
| Fail-open visibility | Every timeout or error leaves a trace in the exception log | US-10 |
| Accessibility | Keyboard-only and screen-reader walkthrough passes on all three panels | US-10 |

## 4. Scope

### In scope

- The shared matching engine hardening (read-only Apex).
- The group panel and the location panel plus the Address Line 1 typeahead, wired into the live forms.
- Hosts: **PAR**, **Add Additional Groups**, **Off-Cycle Credentialing**, **Delegated Practitioner Creation** (group and location checks); **Ancillary** (group check only, worded "Similar providers").
- Release readiness: accessibility, restricted users, replay, production build, rollback, proof-of-concept clean-up, fail-open logging.

### Out of scope (follow-up epics)

- Submit-time re-check (`PRM_DuplicateSubmitGuard` exists but is not wired) and concurrency protection.
- Duplicate decision log object.
- Database unique key on a normalized group key, and clean-up of the existing duplicate group clusters.
- Non-OmniScript creation paths (Add Location LWC, MuleSoft upserts, data loads).
- The Ancillary location check (follow-on story to be written).
- Address equivalences (`SAINT/ST`, ordinals, routes) and "ZIP first" for very large groups (CQ-23).

## 5. Decisions captured for this epic

| Topic | Decision |
|---|---|
| Scope | Screen guard only: components plus read-only Apex, hardened and wired into the live forms |
| Hosts | PAR, Add Additional Groups, Off-Cycle, Delegated Practitioner Creation (group and location checks); Ancillary (group check only; its location check is a follow-on) |
| Probable line | 80%, to be held in `PRM_Constant__mdt` so it can be tuned without a deploy |
| Probable group match | Must be reviewed before Next ("Use this group" or "Not a duplicate" with a reason), as built in the proof of concept |
| Probable location match | Advisory; never blocks |
| Same group + NPI + address, different practice name (CQ-3) | **Probable**, not Confirmed. On PAR rows the Group Name is the comparison value because rows have no practice-name field. Accepted risk: a different typed name avoids the block |
| Confirmed override | None |
| "Not a duplicate" | Remembered only in that form's data; no audit object |
| Delegated host, Confirmed non-delegated location | Shown with the reason; warns only, never blocks |
| Estimation | Story points (S=1, M=2, L=3, XL=5, XXL=8+) plus remaining developer-days |

## 6. Features

| ID | Feature | Stories | Priority | Points | Remaining days | Status |
|---|---|---|---|---|---|---|
| [F-01](../features/F-01_Shared_Matching_Engine.md) | Shared matching engine hardening | US-1 | P0 | 16 | 4.5 | Partly built |
| [F-02](../features/F-02_Similar_Groups_On_PAR.md) | Similar groups on the live PAR form | US-2 | P0 | 13 | 4.0 | Component built, not live |
| [F-03](../features/F-03_Similar_Locations_On_PAR_Address.md) | Similar locations and address typeahead on the PAR address form | US-3, US-4, US-5 | P1 (US-5 P2) | 44 (32 if US-5 is not triggered) | 16.0 (12.0) | Components built, not live; US-5 not built |
| [F-04](../features/F-04_Rollout_To_Other_Forms.md) | Rollout to the other four forms | US-6, US-7, US-8, US-9 | P0 / P1 | 69 | 19.0 | Not started |
| [F-05](../features/F-05_Release_Readiness.md) | Release readiness | US-10 | P0 | 24 | 7.5 | Not started |
| | **Total** | **10 stories** | | **166** (154) | **51.0** (47.0) | |

Contingencies, not in the total: +2 days if US-1's large-pool timing misses its target; +1.5 days if US-2's Gate 3 finds a payload mismatch; +1 day if US-3 needs the Gate 2 or Gate 4 fallback.

## 7. Dependency order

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

Suggested delivery waves:

1. **Wave 1:** US-1 (unblocks everything).
2. **Wave 2 (parallel):** US-2 (groups on PAR) and US-3 then US-4 (locations on PAR).
3. **Wave 3 (parallel, after wave 2):** US-6, US-7, US-8, US-9; US-5 only if Gate 3 triggers it.
4. **Wave 4:** US-10, then the production release.

## 8. Release sequencing rules

1. **US-3 and US-4 ship as one address-form version, with one activation.** PAR's address form is also embedded by Add Additional Groups and by the proof-of-concept copy, so activating it changes all three at once. Smoke-test Add Additional Groups before that activation.
2. **Cut every new form version from the version that is active at build time,** and merge with other stories already planning the same version (PAR: the Denied/Terminated reuse and solo-practitioner stories; Add Additional Groups: the per-submission group cap and the solo-practitioner restriction; Off-Cycle: other Off-Cycle version stories; Delegated: the async intake cutover).
3. Build production versions in the OmniStudio designer (Create Version, then Activate) or deploy them as a DataPack. **Never** write `OmniProcessCompilation` directly; that is how the proof-of-concept copies were made.

## 9. As-built position (verified against this repository, 11 Dec 2026)

| Area | State |
|---|---|
| Group and location match services, normalizers, selectors | Built, with Apex tests |
| Three LWCs (group panel, location panel, typeahead) | Built, 46 Jest tests passing (27 + 7 + 12) |
| Deployed to QA | Yes, on the proof-of-concept copy; **not** wired into the live PAR version or the live submit procedure |
| 80% line in Custom Metadata | **Not built** — constant in `PRM_DuplicateMatchNormalizer` |
| CQ-3 rule (different practice name is Probable) | **Not built** — the location request carries no practice name |
| Pool and NPI row limits on the group check | **Not built** (only the paged account search has a keyset limit) |
| Location caps | Built: 1,000-row slice, 2,000 other-location count, 2,000 group pool |
| Delegated mode in the location service | **Not built** — delegated facilities are refused |
| "Similar providers" wording / step without a block | **Not built** |
| Fail-open logging | **Not built** — the 8-second timeout is client-only, unlogged |
| `prmAcceptedLocationsRecheck` (US-5 Part B) | **Not built** |
| Panel and Apex text promising a submit re-check | **Wrong for this epic** — must be changed (US-2) |

## 10. Findings from story grounding that shaped the stories

| Finding | Handled in |
|---|---|
| The shared location helper reads PAR's `PractionerGroup` spelling; Off-Cycle uses `PractitionerGroup`, so the panels would find no group there | US-7 |
| Delegated locations are the inverse of PAR: the Delegated picker offers only locations with an active Delegated info code; the service needs a Delegated mode using the live info code because the stored flag and the info code disagree on 130 QA locations | US-8 |
| The Delegated type-ahead returns different keys, so "Use this group" needs a Delegated payload | US-8 |
| Ancillary does not embed the PAR address form and its save process would not read the location hand-off | US-9 (follow-on logged) |
| The group panel cannot be configured for a step without a block, and "group" is hard-coded in its wording | US-9 |
| The panel's error text promises a submit re-check that does not exist | US-2 |
| None of the three components logs a fail-open timeout | US-10 |
| The Ancillary specialist permission set does not grant the duplicate-check classes | US-9, US-10 |
| The group check has no pool limit, and its NPI lookup has no row limit (a synthetic 47,890-facility NPI is close to the 50,000-row limit) | US-1 |
| The county key fix (CQ-26) and the existing-account no-match fix are already in QA; production release and regression only | US-1 |

## 11. Risks

| # | Risk | Mitigation |
|---|---|---|
| E-R1 | A false block stops credentialing work | Confirmed only on exact Tax ID + name or location gates; Probable never blocks locations; no override is a decision to revisit if the replay shows false blocks |
| E-R2 | Silent fail-open lets duplicates through unnoticed | US-10 logs every timeout and error to the exception log |
| E-R3 | Large groups exceed the 8-second limit | US-1 timing evidence; caps already built; contingency +2 days |
| E-R4 | Activating the shared address form changes three forms at once | Sequencing rule 1; smoke-test Add Additional Groups |
| E-R5 | Proof-of-concept copy v1 can still write records (CQ-21) | Safety flag below; US-10 clean-up |
| E-R6 | Same-name-different-typed-name avoids the CQ-3 block | Accepted risk, recorded in the decisions table |
| E-R7 | Overlap with other stories changing the same form versions | Sequencing rule 2 |

### Safety flag

On 11 Nov 2026, QA showed `PRM/PractitionerParticipationFormPOC/English` **v1 active**. v1 still contains three record-writing actions (CQ-21), so anyone testing that copy can create real records. US-10 recommends deactivating v1 now and removing the proof-of-concept copies before production.

## 12. Overlap with existing requirements

| Document | Overlap | Handling |
|---|---|---|
| `Duplicate_Group_Prevention_User_Stories.md` (2026-10-28, pre-POC) | Same problem, earlier design | Superseded in part. Its decision log and submit re-check move to the follow-on enforcement epic |
| `PAR_DeniedTerminated_RecordReuse_User_Stories.md` | Changes the same PAR Group step | Merge into one PAR version (sequencing rule 2). Terminated exact matches block with "contact PDM" until those stories land |
| `PARFormRedesign/` | Redesigned Group and Address manager | If the redesign replaces these steps, host the panels inside it |
| Async Practitioner Creation intake epics | Delegated host cutover | US-8: the cutover must carry the Delegated hand-off keys |

> These overlapping documents belong to the originating org workspace and are not in this repository.

## 13. Stories

| Story | Title | Feature | Priority | Points | Days |
|---|---|---|---|---|---|
| [US-01](../stories/US-01_Shared_Matching_Hardening.md) | Shared matching hardening (read-only Apex) | F-01 | P0 | 16 | 4.5 |
| [US-02](../stories/US-02_Similar_Groups_Panel_PAR.md) | Similar groups panel on the live PAR form | F-02 | P0 | 13 | 4.0 |
| [US-03](../stories/US-03_Similar_Locations_Panel_PAR_Address.md) | Similar locations panel on the PAR address form | F-03 | P1 | 18 | 7.0 |
| [US-04](../stories/US-04_Address_Line1_Typeahead_PAR.md) | Address Line 1 typeahead on the PAR address form | F-03 | P1 | 12 | 4.0 |
| [US-05](../stories/US-05_Recheck_After_Address_Standardization.md) | Recheck locations after address standardization (conditional) | F-03 | P2 | 14 (2) | 5.0 (1.0) |
| [US-06](../stories/US-06_Add_Additional_Groups_Rollout.md) | Add Additional Groups rollout | F-04 | P0 | 13 | 3.5 |
| [US-07](../stories/US-07_Off_Cycle_Rollout.md) | Off-Cycle Credentialing rollout | F-04 | P1 | 17 | 4.5 |
| [US-08](../stories/US-08_Delegated_Rollout.md) | Delegated Practitioner Creation rollout | F-04 | P1 | 24 | 6.5 |
| [US-09](../stories/US-09_Ancillary_Rollout_Similar_Providers.md) | Ancillary rollout, "Similar providers" (group check only) | F-04 | P0 | 15 | 4.5 |
| [US-10](../stories/US-10_Release_Readiness.md) | Release readiness | F-05 | P0 | 24 | 7.5 |
