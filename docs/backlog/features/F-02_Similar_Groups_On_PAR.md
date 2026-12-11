# F-02 — Similar groups on the live PAR form

| | |
|---|---|
| **Feature ID** | F-02 |
| **Epic** | [EPIC-01 Duplicate Prevention Screen Guard](../epics/EPIC-01_Duplicate_Prevention_Screen_Guard.md) |
| **Priority** | P0 |
| **Stories** | [US-02](../stories/US-02_Similar_Groups_Panel_PAR.md) |
| **Size** | 13 points · 4.0 remaining developer-days (AI-estimated) |
| **Status** | Component built and deployed to QA on the proof-of-concept copy; not on the live PAR form |

## 1. Goal

Show a Credentialing Specialist, as they type a new group on the PAR Group step, the existing groups that look the same, and stop a clear duplicate before it is created.

## 2. Business value

- Exact duplicates (same Tax ID and name) are blocked at entry.
- Close matches (80% or more) are reviewed, with the score shown, instead of ignored.
- "Use this group" reuses the existing group so no duplicate is created.
- Proves the panel and the Gate 3 payload pattern that every other form reuses.

## 3. Personas

Credentialing Specialist.

## 4. Scope

**In scope**

- The group panel on the live PAR Group step, built as a new production form version.
- Confirmed blocks Next; Probable must be reviewed ("Use this group" or "Not a duplicate" with a reason) before Next.
- Terminated groups shown but not reusable.
- Per-row gating, fail-open on timeout or error with the old warning removed.
- Gate 3 parity: "Use this group" gives the same downstream result as picking the group by hand.
- Correct the panel and Apex wording that promises a submit re-check.

**Out of scope:** submit-time check; decision log; other forms (F-04).

## 5. Stories

| Story | Title | Priority | Points | Days | Depends on |
|---|---|---|---|---|---|
| [US-02](../stories/US-02_Similar_Groups_Panel_PAR.md) | Similar groups panel on the live PAR form | P0 | 13 | 4.0 | US-01 |

## 6. Feature-level acceptance outcomes

1. Typing a group name shows similar existing groups for the entered Tax ID.
2. An exact match blocks Next and says why.
3. A close match shows its score and cannot be skipped without a decision.
4. "Use this group" leaves the form in the same state as a manual pick.
5. A terminated match is shown with its status and cannot be reused.
6. If the check times out or errors, the specialist can continue and the old exact-match warning is no longer shown.
7. No text promises a re-check at submit.

## 7. As-built status (checked 11 Dec 2026)

| Item | State |
|---|---|
| `prmSimilarRecordsPanel` | Built, 27 Jest tests |
| Group service and tests | Built |
| Live PAR version hosting the panel | **Not done** (QA PAR v118 does not host it) |
| Gate 3 parity evidence | Not recorded |
| "Checked again at submit" wording | **Still present** in the panel and Apex messages |

## 8. Components

`prmSimilarRecordsPanel`, `PRM_DuplicateGroupCheckService`, PAR OmniScript (new version built in the designer).

## 9. Dependencies and sequencing

- Needs F-01 (US-01).
- Merge into the same PAR version as the Denied/Terminated reuse and solo-practitioner stories (epic sequencing rule 2).
- Blocks the group rollouts in F-04.

## 10. Risks

| Risk | Mitigation |
|---|---|
| "Use this group" payload differs from the manual pick | Gate 3 parity diff; contingency +1.5 days |
| PAR redesign replaces the step | Host the panel inside the redesigned step |

## 11. Success measures

Gate 3 parity evidence is clean, and the walkthrough shows each outcome in §6.
