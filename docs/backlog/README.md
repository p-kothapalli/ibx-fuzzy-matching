# Backlog — Fuzzy Matching (Duplicate Prevention)

Epic, features and user stories for the group and practice-location duplicate checks. Everything is a refined draft: AI-generated estimates, to be validated with the delivery team.

**Hierarchy:** Epic → Feature → Story. Every story file starts with a status block (priority, points, remaining days, dependencies, and what is actually built in this repository as of 11 Dec 2026).

## Epic

| ID | Epic | Features | Stories | Points | Remaining days |
|---|---|---|---|---|---|
| [EPIC-01](epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) | Duplicate Prevention Screen Guard | 5 | 10 | 166 (154 if US-5 is not triggered) | 51.0 (47.0) |

## Features

| ID | Feature | Priority | Stories | Points | Days | Status |
|---|---|---|---|---|---|---|
| [F-01](features/F-01_Shared_Matching_Engine.md) | Shared matching engine hardening | P0 | US-01 | 16 | 4.5 | Partly built |
| [F-02](features/F-02_Similar_Groups_On_PAR.md) | Similar groups on the live PAR form | P0 | US-02 | 13 | 4.0 | Component built, not live |
| [F-03](features/F-03_Similar_Locations_On_PAR_Address.md) | Similar locations and address typeahead on PAR | P1 | US-03, US-04, US-05 | 44 (32) | 16.0 (12.0) | Components built, not live |
| [F-04](features/F-04_Rollout_To_Other_Forms.md) | Rollout to the other four forms | P0/P1 | US-06 to US-09 | 69 | 19.0 | Not started |
| [F-05](features/F-05_Release_Readiness.md) | Release readiness | P0 | US-10 | 24 | 7.5 | Not started |

## Stories

| Story | Title | Feature | Priority | Points | Days | Depends on | Built today |
|---|---|---|---|---|---|---|---|
| [US-01](stories/US-01_Shared_Matching_Hardening.md) | Shared matching hardening | F-01 | P0 | 16 | 4.5 | — | Partly |
| [US-02](stories/US-02_Similar_Groups_Panel_PAR.md) | Similar groups panel on PAR | F-02 | P0 | 13 | 4.0 | US-01 | Component only |
| [US-03](stories/US-03_Similar_Locations_Panel_PAR_Address.md) | Similar locations panel on PAR address form | F-03 | P1 | 18 | 7.0 | US-01 | Component only |
| [US-04](stories/US-04_Address_Line1_Typeahead_PAR.md) | Address Line 1 typeahead | F-03 | P1 | 12 | 4.0 | US-03 | Component only |
| [US-05](stories/US-05_Recheck_After_Address_Standardization.md) | Recheck after address standardization (conditional) | F-03 | P2 | 14 (2) | 5.0 (1.0) | US-03 | No |
| [US-06](stories/US-06_Add_Additional_Groups_Rollout.md) | Add Additional Groups rollout | F-04 | P0 | 13 | 3.5 | US-02, US-03, US-04 | No |
| [US-07](stories/US-07_Off_Cycle_Rollout.md) | Off-Cycle Credentialing rollout | F-04 | P1 | 17 | 4.5 | US-02, US-03, US-04 | No |
| [US-08](stories/US-08_Delegated_Rollout.md) | Delegated Practitioner Creation rollout | F-04 | P1 | 24 | 6.5 | US-02, US-03, US-04 | No |
| [US-09](stories/US-09_Ancillary_Rollout_Similar_Providers.md) | Ancillary rollout, "Similar providers" | F-04 | P0 | 15 | 4.5 | US-02 | No |
| [US-10](stories/US-10_Release_Readiness.md) | Release readiness | F-05 | P0 | 24 | 7.5 | US-01 to US-09 | No |

## Conventions

- **Priority:** P0 must ship with the epic; P1 should; P2 is conditional.
- **Points:** S=1, M=2, L=3, XL=5, XXL=8+. **Days:** remaining developer-days, crediting what the proof of concept built.
- **Personas:** Credentialing Specialist; Ancillary Cred Specialist on the Ancillary form.
- **Acceptance criteria** are in business language (Given/When/Then). Implementation detail sits under "Technical Implementation" in each story.
- **Masking:** real Tax IDs, NPIs, vendor numbers, record Ids, names and org hosts are replaced by placeholders such as `[tax-id]`, `[npi]`, `[sf-id]`, `[qa-org]`.
- Story numbers are written US-1 in prose and US-01 in file names.

## Delivery order

1. F-01 (US-01)
2. F-02 (US-02) in parallel with F-03 (US-03, then US-04)
3. F-04 (US-06 to US-09) in parallel; US-05 only if Gate 3 triggers it
4. F-05 (US-10), then release

## Related

- As-built design with requirement IDs: [`../solution-design/Fuzzy_Matching_Solution_Design.md`](../solution-design/Fuzzy_Matching_Solution_Design.md) (§14 drift table, §16 story seeds)
- Original combined epic and authoring notes: [`../design-history/`](../design-history/) (`Duplicate_Prevention_Screen_Guard_Epic.md`, `stories/BRIEF.md`, `stories/EPIC_HEADER.md`)
