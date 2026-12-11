# F-04 — Rollout to the other four forms

| | |
|---|---|
| **Feature ID** | F-04 |
| **Epic** | [EPIC-01 Duplicate Prevention Screen Guard](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) |
| **Priority** | P0 (US-06, US-09) / P1 (US-07, US-08) |
| **Stories** | [US-06](../stories/US-06_Add_Additional_Groups_Rollout.md), [US-07](../stories/US-07_Off_Cycle_Rollout.md), [US-08](../stories/US-08_Delegated_Rollout.md), [US-09](../stories/US-09_Ancillary_Rollout_Similar_Providers.md) |
| **Size** | 69 points · 19.0 remaining developer-days (AI-estimated) |
| **Status** | Not started |

## 1. Goal

Carry the proven group and location guards from PAR onto Add Additional Groups, Off-Cycle Credentialing, Delegated Practitioner Creation, and the Ancillary form, so a duplicate cannot be entered through the other doors once PAR is guarded.

## 2. Business value

- Without this, duplicate creation simply moves to the unguarded forms.
- Each form keeps its own wording and rules (Ancillary says "Similar providers"; Delegated warns instead of blocking on a non-delegated match).

## 3. Personas

Credentialing Specialist; Ancillary Cred Specialist (US-09).

## 4. Scope

| Host | Group check | Location check | Notes |
|---|---|---|---|
| Add Additional Groups | Yes | Yes (inherits the PAR address form) | Smoke-test when the shared address form is activated |
| Off-Cycle Credentialing | Yes (replaces old exact-name Tax ID check) | Yes | Group data uses a different spelling than PAR; helper must become configurable |
| Delegated Practitioner Creation | Yes (needs a Delegated hand-off payload) | Yes (needs a Delegated mode) | Confirmed non-delegated location warns only |
| Ancillary | Yes, worded "Similar providers" | No (follow-on) | Step without a block; permission set must grant the classes |

**Out of scope:** the Ancillary location check; submit-time check.

## 5. Stories

| Story | Title | Priority | Points | Days | Depends on |
|---|---|---|---|---|---|
| [US-06](../stories/US-06_Add_Additional_Groups_Rollout.md) | Add Additional Groups rollout | P0 | 13 | 3.5 | US-02, US-03, US-04 |
| [US-07](../stories/US-07_Off_Cycle_Rollout.md) | Off-Cycle Credentialing rollout | P1 | 17 | 4.5 | US-02, US-03, US-04 |
| [US-08](../stories/US-08_Delegated_Rollout.md) | Delegated Practitioner Creation rollout | P1 | 24 | 6.5 | US-02, US-03, US-04 |
| [US-09](../stories/US-09_Ancillary_Rollout_Similar_Providers.md) | Ancillary rollout, "Similar providers" | P0 | 15 | 4.5 | US-02 |

## 6. Feature-level acceptance outcomes

1. Every host in §4 shows the guard for the checks listed, with the same matching rules as PAR.
2. Each hand-off ("Use this group", "Use this location", "Use this provider") leaves the host form in the same state as the manual pick on that form.
3. Existing warnings on each form are replaced, not duplicated.
4. A check failure never blocks work on any host.
5. Ancillary wording says "provider" throughout.
6. Each host form's pre-existing behaviour is unchanged where the guard does not apply.

## 7. As-built status (checked 11 Dec 2026)

Nothing here is built on the hosts. Confirmed gaps in the shared components: `prmLocationRowUtils` reads PAR's `PractionerGroup` spelling only; the location service refuses delegated facilities and has no Delegated mode; the group panel needs a step-without-block option and configurable wording.

## 8. Components

`prmSimilarRecordsPanel`, `prmSimilarLocationsPanel`, `prmLocationAddressTypeahead`, `prmLocationRowUtils`, both check services, each host OmniScript (new versions), `PRM_AncillaryCredSpecialist` permission set.

## 9. Dependencies and sequencing

- All need F-02 (and US-03/US-04 except Ancillary).
- Rollouts are independent of each other and can run in parallel.
- Merge each host's new version with other stories planned for that host (epic sequencing rule 2).

## 10. Risks

| Risk | Mitigation |
|---|---|
| Delegated async-intake cutover changes the hand-off keys | Coordinate; US-08 carries the Delegated payload |
| A host's data shape differs from PAR | Per-host replay and parity check |
| Missing class access for a role | Permission-set change in US-09 and US-10 restricted-user test |

## 11. Success measures

Per-host walkthrough passes and per-host replay shows the expected class for each case.
