# F-03 — Similar locations and address typeahead on the PAR address form

| | |
|---|---|
| **Feature ID** | F-03 |
| **Epic** | [EPIC-01 Duplicate Prevention Screen Guard](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) |
| **Priority** | P1 (US-05 is P2 and conditional) |
| **Stories** | [US-03](../stories/US-03_Similar_Locations_Panel_PAR_Address.md), [US-04](../stories/US-04_Address_Line1_Typeahead_PAR.md), [US-05](../stories/US-05_Recheck_After_Address_Standardization.md) |
| **Size** | 44 points (32 if US-5 Part B is not built) · 16.0 remaining developer-days (12.0) (AI-estimated) |
| **Status** | US-03 and US-04 components built and deployed to QA on the proof-of-concept copy; not live. US-05 not built |

## 1. Goal

While a Credentialing Specialist enters practice locations on the PAR address form, show existing locations that match, help them pick an existing location instead of typing a new one, and re-check after the address is standardized if the evidence shows it matters.

## 2. Business value

- Duplicate practice locations are caught at the moment of entry.
- The typeahead lets the specialist choose the group's existing location rather than retype it.
- Close matches never block, so legitimate new locations are not delayed.
- The same address form is reused by Add Additional Groups, so the benefit carries over (F-04).

## 3. Personas

Credentialing Specialist.

## 4. Scope

**In scope**

- Location panel on the primary row and every additional row in every group: Confirmed blocks Next for that row only when the match is reusable; Probable is advisory (including the CQ-3 different-practice-name case).
- "Use this location" hand-off (including the primary-row mirror into the Group step), "View all", "Compare".
- Fail-open at 8 seconds; accessibility.
- Address Line 1 typeahead listing the chosen group's existing locations, with browse order, house-number mismatch cap, and the 2,000-location cap.
- Recheck after address standardization (US-05), **only if** Gate 3 shows standardization changes the result in more than 2 of 7 replay cases.

**Out of scope:** Ancillary location check; address equivalences (`SAINT/ST`, ordinals); "ZIP first" for very large groups.

## 5. Stories

| Story | Title | Priority | Points | Days | Depends on |
|---|---|---|---|---|---|
| [US-03](../stories/US-03_Similar_Locations_Panel_PAR_Address.md) | Similar locations panel on the PAR address form | P1 | 18 | 7.0 | US-01 |
| [US-04](../stories/US-04_Address_Line1_Typeahead_PAR.md) | Address Line 1 typeahead | P1 | 12 | 4.0 | US-03 |
| [US-05](../stories/US-05_Recheck_After_Address_Standardization.md) | Recheck after address standardization (conditional) | P2 | 14 (2) | 5.0 (1.0) | US-03 |

## 6. Feature-level acceptance outcomes

1. Each address row shows existing locations at the same or a near address, with the reason for each.
2. A reusable Confirmed match blocks Next for that row only; other rows are unaffected.
3. A Probable match is advisory and never blocks.
4. "Use this location" fills the row exactly as a manual pick does.
5. The typeahead lists the chosen group's existing locations and handles groups with more than 2,000 locations without freezing.
6. A timeout or error lets the specialist continue.
7. Keyboard and screen-reader use works for the panel and the typeahead.
8. US-03 and US-04 are released together as one address-form version.

## 7. As-built status (checked 11 Dec 2026)

| Item | State |
|---|---|
| `prmSimilarLocationsPanel` | Built, 7 Jest tests |
| `prmLocationAddressTypeahead` | Built, 12 Jest tests |
| Location service (`findSimilarLocations`, `viewAllLocations`, `buildLocationSelection`, `searchGroupLocations`) | Built, 16 Apex tests on the check service |
| Caps (slice 1,000; others 2,000; group pool 2,000; typed results 20; browse 50) | Built |
| CQ-3 | **Not built** (F-01) |
| Production address-form version | **Not done** |
| Gates 1, 2, 4, 5, 6, 7, 8 evidence | Not recorded |
| `prmAcceptedLocationsRecheck` | **Not built** (US-05 Part B) |

## 8. Components

`prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils`, `PRM_DuplicateLocationCheckService`, PAR address-form OmniScript (new version).

## 9. Dependencies and sequencing

- US-03 needs F-01. US-04 and US-05 need US-03.
- US-03 and US-04 ship as one activation; smoke-test Add Additional Groups first (epic sequencing rule 1).
- Blocks the location rollouts in F-04.

## 10. Risks

| Risk | Mitigation |
|---|---|
| Activating the shared address form changes three forms at once | Smoke test; single activation |
| Gate 2 or Gate 4 fails | Fallbacks in the story; contingency +1 day |
| Typeahead and panel disagree on the same location | Shared normalizer and the same gating rules |

## 11. Success measures

Gates 1, 2, 4, 5, 6, 7, 8 evidence recorded; Gate 3 decides whether US-05 Part B is built.
