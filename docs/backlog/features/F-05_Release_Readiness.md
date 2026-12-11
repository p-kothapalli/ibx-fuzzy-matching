# F-05 — Release readiness

| | |
|---|---|
| **Feature ID** | F-05 |
| **Epic** | [EPIC-01 Duplicate Prevention Screen Guard](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) |
| **Priority** | P0 |
| **Stories** | [US-10](../stories/US-10_Release_Readiness.md) |
| **Size** | 24 points · 7.5 remaining developer-days (AI-estimated) |
| **Status** | Not started |

## 1. Goal

Make it safe to switch the guard on in production for five forms: usable by keyboard and screen reader, correct for restricted users, proven on the saved real cases, built the allowed way, reversible, free of the proof-of-concept hazards, and visible when it fails open.

## 2. Business value

- A false block stops credentialing work; a silent failure lets duplicates through unseen. This feature removes both risks.
- The proof-of-concept evidence is not recorded today (location Gates 0–8 have none), the copies were built in a way that is not allowed in production, and a copy that still writes records is active in QA.

## 3. Personas

Credentialing Specialist; Ancillary Cred Specialist; restricted users (roles without full access).

## 4. Scope

**In scope**

- Keyboard-only and screen-reader walkthrough of the three panels.
- Restricted-user behaviour and permission-set access for every host role.
- Replay of the saved real-case set across hosts with recorded results.
- Production form versions built in the designer or via DataPack, never by writing compiled data.
- Rollback procedure (deactivate to the previous version) tested.
- Deactivate the active proof-of-concept v1 and remove the proof-of-concept copies (CQ-21).
- Log every fail-open timeout and error to the exception log, with a way to count them.

**Out of scope:** submit-time check; decision log.

## 5. Stories

| Story | Title | Priority | Points | Days | Depends on |
|---|---|---|---|---|---|
| [US-10](../stories/US-10_Release_Readiness.md) | Release readiness | P0 | 24 | 7.5 | US-01 to US-09 |

## 6. Feature-level acceptance outcomes

1. A keyboard-only and a screen-reader user can complete every guard interaction on every host.
2. A restricted user either sees the guard working or a clear, non-blocking explanation; never a raw error.
3. The replay set returns the expected class for every case on every host, with evidence kept.
4. Production versions exist as properly built, activated versions; rollback restores the previous behaviour.
5. No proof-of-concept copy that can write records remains active.
6. Each fail-open event is recorded and can be counted by form and by cause.

## 7. As-built status (checked 11 Dec 2026)

Nothing in this feature is built. Confirmed: none of the three LWCs logs a fail-open timeout; the 8-second timeout only changes the panel state.

## 8. Components

All three LWCs, both check services, `PRM_ExceptionLogger`, host OmniScripts, permission sets.

## 9. Dependencies and sequencing

Last in the epic. Needs F-01 to F-04 (and US-05 if triggered). Releases are gated on this feature.

## 10. Risks

| Risk | Mitigation |
|---|---|
| The active POC copy writes real records | Deactivate v1 now, ahead of this feature |
| Logging adds load on the exception log | Log once per event; reuse the existing logger |
| Rollback not rehearsed | Tested in the story before release |

## 11. Success measures

All walkthroughs and replays signed off; zero active proof-of-concept copies; fail-open counts visible after release.
