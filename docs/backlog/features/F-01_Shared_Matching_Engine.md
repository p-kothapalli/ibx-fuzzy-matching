# F-01 — Shared matching engine hardening

| | |
|---|---|
| **Feature ID** | F-01 |
| **Epic** | [EPIC-01 Duplicate Prevention Screen Guard](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) |
| **Priority** | P0 — every other feature depends on it |
| **Stories** | [US-01](../stories/US-01_Shared_Matching_Hardening.md) |
| **Size** | 16 points · 4.5 remaining developer-days (AI-estimated) |
| **Status** | Partly built (see §7) |

## 1. Goal

Make the read-only matching Apex fit for production before any live form depends on it: a tunable "Probable" line, a rule for the same address under a different practice name, bounded queries on very large groups, and proven speed on the largest real data.

## 2. Business value

- The business can move the 80% line without waiting for a release.
- Specialists get a sensible warning (not a hard block) when a different practice name sits at an existing address.
- No form can hang or fail on a group with tens of thousands of facilities.
- One engine serves all five forms, so the later rollouts add screens, not matching rules.

## 3. Personas

Credentialing Specialist; Ancillary Cred Specialist (through the shared group check).

## 4. Scope

**In scope**

- Hold the Probable line (80) in Custom Metadata with a safe fallback to 80 and a warning when the value is missing or invalid.
- CQ-3: same group + same NPI + same address with a different practice name is **Probable**, not Confirmed; recheck when the practice name changes.
- Limit the group check's candidate pool and its NPI lookup so a very large group cannot reach a query row limit.
- Large-pool timing evidence against the 8-second fail-open target.
- Production release and regression check of the county-key fix and the existing-account no-match fix that are already in QA.
- Raise coverage to at least 85% on the touched classes.

**Out of scope:** any screen change; submit-time enforcement; address equivalences (`SAINT/ST`).

## 5. Stories

| Story | Title | Priority | Points | Days | Depends on |
|---|---|---|---|---|---|
| [US-01](../stories/US-01_Shared_Matching_Hardening.md) | Shared matching hardening | P0 | 16 | 4.5 | — |

## 6. Feature-level acceptance outcomes

1. Changing the Probable line in configuration changes what the panels show, with no deployment.
2. A missing or invalid line falls back to 80 and a warning is recorded.
3. A same-address location under a different practice name is shown as a close match that can be reviewed, not as a block.
4. The group check on the largest real group returns within the fail-open limit, with the timing recorded.
5. The check never changes data.
6. No change to the warnings specialists already see on the live forms.

## 7. As-built status (checked 11 Dec 2026)

| Item | State |
|---|---|
| Group and location services, normalizers, selectors, tests | Built |
| Location caps (1,000 slice / 2,000 others / 2,000 group pool) | Built |
| Probable line in `PRM_Constant__mdt` | **Not built** — hard-coded constant in `PRM_DuplicateMatchNormalizer` |
| CQ-3 | **Not built** — location request has no practice name; same address with a different practice name is still Confirmed |
| Group pool / NPI row limits | **Not built** |
| Large-pool timing evidence | Not recorded |
| County key fix | Correct in this repository's source |
| Existing-account no-match fix | In a class outside this repository; cannot be verified here |

## 8. Components

`PRM_DuplicateGroupCheckService`, `PRM_DuplicateLocationCheckService`, `PRM_DuplicateMatchNormalizer`, group and location selectors, `PRM_Constant__mdt`.

## 9. Dependencies and sequencing

- Blocks F-02, F-03, F-04, F-05.
- Start first. The CQ-3 change alters the location request shape, so settle it before US-03 builds the panel's hand-off.

## 10. Risks

| Risk | Mitigation |
|---|---|
| Timing misses the 8-second target on the largest group | Contingency +2 days; tighten caps or move to "ZIP first" (CQ-23) |
| A configurable line is set badly in production | Fallback to 80 plus warning; document the supported range |
| CQ-3 lets a renamed duplicate through | Accepted risk, recorded in the epic decisions |

## 11. Success measures

Replay of the saved real-case set gives the expected class for every case, and the largest-group timing is recorded and within target.
