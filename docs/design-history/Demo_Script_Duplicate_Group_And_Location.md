# Demo Script — Duplicate Group and Practice Location Checks (30 minutes)

**Date written:** 2026-11-10, for the demo on 2026-11-11
**Org:** QA (`[qa-org]`, alias `[org-alias]`)
**Form:** `PRM/PractitionerParticipationFormPOC/English` **v2**, opened in **Preview**
**Audience:** Credentialing leads, product owner, PRM delivery team
**Companion docs:** `Duplicate_Group_Check_Solution_Design.md`,
`Practice_Location_Duplicate_Check_Solution_Design.md`, SOQL archive
`requirements/SOQL/2026-11-10_DuplicateCheckDemoScript.md`

Every example below was re-run against QA on **2026-11-10 at about 7 PM CT** through the same Apex the panels call.
The "What the room sees" column is the actual result, not the design intent.

---

## 0. Before the demo (15 minutes, do this the morning of)

| # | Check | How | Expected |
| --- | --- | --- | --- |
| 1 | The right form is active | SOQL archive Query 1 | FormPOC **v2 active**, v1 inactive; LocPOC v1 active |
| 2 | The examples still behave | Run `scripts/apex/demo-verify.apex` (see SOQL archive Query 5) | Same statuses as the tables below |
| 3 | The typeahead renders | Preview v2 → Meridian (§4.1) → click the additional row's Address Line 1 | The list of 4 locations opens. Wired on 2026-11-10 ~8 PM CT (SOQL archive Query 4). If Line 1 is a plain box, use the **fallback** in §4.4 |
| 4 | Warm the org | Open v2 in Preview once and go to the address screen | First load can take 10–15 s; don't let it happen live |
| 5 | Browser | One Chrome window, zoom 110%, close DevTools, mute notifications | — |
| 6 | Backup | Keep `Practice_Location_Duplicate_Check_Explainer.html` and `screenshots/` open in a second tab | Use if Preview misbehaves |

> **Never press Submit.** v2 has the record-writing actions removed, but end every run on the address screen or the
> review screen and close the Preview tab. Never use v1: it still creates records.

---

## 1. Run of show

| Time | Segment | Goal |
| --- | --- | --- |
| 0:00 – 3:00 | Why we are doing this | The room agrees duplicates are a real cost |
| 3:00 – 13:00 | Duplicate **group** check (6 examples) | Exact match blocks, near match warns, nothing else gets in the way |
| 13:00 – 25:00 | Duplicate **practice location** check + **Address Line 1 typeahead** (7 examples) | Same idea one level down, plus "pick, don't retype" |
| 25:00 – 30:00 | What's built, what's next, decisions we need | Leave with owners for the open questions |

If you are running long, drop group example 5 and location example L5 first.

---

## 2. Opening (0:00 – 3:00)

**Say:**

- "Today a Credentialing Specialist can create a second copy of a group or a practice location just by typing the
  name or the address slightly differently — a period, `Avenue` instead of `Ave`, a missing suite."
- "Those copies split a provider's history across records, and someone in data stewardship has to find and merge them
  later."
- "The current check is a yes/no flag that only fires when the address, phone and NPI are identical, so it misses
  most real duplicates."
- "What you'll see is a panel that checks as you type, shows you the record that already exists, and lets you use it
  with one click. Exact duplicates stop you; near ones just warn you."
- "This is a UI proof of concept in a copy of the PAR form in QA. No Integration Procedures or Data Mappers were
  changed, and the production form isn't touched."

---

## 3. Duplicate group check (3:00 – 13:00)

**Set-up:** Preview v2 → go to the Group step → add a **new** group row (do not pick from the type-ahead). Leave
"Is this a PNC group" = **No** on every row. After you type, wait about half a second for the panel.

| # | Time | What to show | Tax ID | NPI | Type this name | What the room sees (verified) | Say |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G1 | 2 min | Exact match blocks, then **Use this group** | `[tax-id]` | `[npi]` | `union general surgery.` | **Confirmed 100%** — Union General Surgery, Use available. Press **Next** → blocked. Press **Use this group** → the row becomes the existing group; Next is allowed | "Lower case and a trailing period — still the same group. We stop you, and one click gives you the right record." |
| G2 | 1 min | Punctuation doesn't create a new group | `[tax-id]` | `[npi]` | `Biometrics, Inc.` | **Confirmed 100%** — **two** groups: `Biometrics, Inc` and `Biometrics, Inc.` | "QA already has this exact duplicate, created before the check existed. That's the problem we're fixing." |
| G3 | 2 min | A near match warns but doesn't block | `[tax-id]` | `[npi]` | `East Bay Pediatric Adolescent Medicine Associates` | **Probable** — `…Associates Inc` (100%) and `East Bay Pediatric & Adolescent Medicine Associates Inc` (96%). Open **Compare** on one | "Close but not identical — the specialist decides. This doesn't stop the form." |
| G4 | 1 min | Same Tax ID, different name: no noise | same as G3 | same as G3 | `Harbor Light Pediatrics LLC` | **Clear**, with **View all 2 groups** for that Tax ID and NPI | "Nothing similar, so nothing in your way — but you can still see the 2 groups under this Tax ID." |
| G5 | 1 min *(optional)* | Just over the line | `[tax-id]` | `[npi]` | `A&M Health Services LLC` | **Probable 84%** — `AM HEALTH SERVICES LLC` | "The `&` is dropped, so the names are 84% alike — above our 80% line, so it's worth a look." |
| G6 | 1.5 min | Exact match that can't be reused | `[tax-id]` | `[npi]` | `PCN Medical Group LLC` | **Confirmed**, **no Use button**, reason "Terminated – not available for new requests"; Next stays blocked | "We never let you create a second copy of a terminated group. Reinstating it is a separate process." |
| G7 | 1.5 min | View all isn't capped at 5 | `[tax-id]` | `[npi]` | `Northstar Family Medicine LLC` | **Clear**, **View all 28 groups** → modal lists 25 Penn State Health groups → **Load more** shows the last 3 (PSHCMG Internal Medicine Mechanicsburg, PSHCMG Pediatrics Carlisle, PSHCMG Pediatrics Enola) | "Large health systems have dozens of groups under one Tax ID. You can see every one without leaving the form." |

> G6 changed on 2026-11-10. The Nov 5 example (Incrementum Counseling) was reactivated in QA on Nov 6 and is now
> reusable, so it no longer shows the "can't reuse" case. Use PCN Medical Group LLC.

**Transition (say):** "That's the group. The same thing happens one level down, on the addresses."

---

## 4. Practice location check and the Address Line 1 typeahead (13:00 – 25:00)

### 4.1 Set-up (1 minute, in the same Preview)

1. In the Group step, enter Tax ID **`[tax-id]`** and NPI **`[npi]`**, and pick **Meridian Surgical
   Associates** from the type-ahead. (The group panel may show it as Confirmed; that's expected.)
2. When the location picker opens, **close it without selecting** — this is the "new location" path.
3. Continue to the address screen. Click **Add** under Additional Addresses to get an additional row.

Meridian has 4 locations on NPI `[npi]`:

| Location # | Address | Primary |
| --- | --- | --- |
| [vendor/location-no] | 1945 Corlies Ave, Neptune, NJ 07753 | **Yes** |
| [vendor/location-no] | 1944 Corlies Ave Ste 203, Neptune, NJ 07753 | No |
| [vendor/location-no] | 1945 Corlies Ave Ste 453, Neptune, NJ 07753 | No |
| [vendor/location-no] | 2101 State Route 34, Wall Township, NJ 07719 | No |

### 4.2 Typeahead — "pick, don't retype" (5 minutes)

Use the **additional row's Address Line 1**. (If §0 check 3 failed, skip to §4.4.)

| # | Do | What the room sees (verified in the service) | Say |
| --- | --- | --- | --- |
| T1 | Click into Address Line 1, don't type | All **4** Meridian locations, **Primary first** (1945 Corlies Ave), then by location number; "**None of these — add a new location**" pinned last | "Before you type anything, you see every location this group already has for this NPI." |
| T2 | Type `1945 Corl` | The two **1945 Corlies Ave** locations at the top (100%), the Primary first; 1944 Corlies Ave Ste 203 below at 50%; 2101 State Route 34 drops off | "It's sorted by how well it matches what you typed, and a different house number is always pushed down." |
| T3 | Change to `1947 Corl` | Every option at **50% or less** — nothing presented as a strong match | "1947 is a different building, so nothing looks like a match." |
| T4 | Clear it, type `1945 Corlies Avenue`, select **1945 Corlies Ave (Primary)** | The row fills with the existing location and locks; the Similar locations panel goes quiet. Then **Clear selection** → your typed text is back | "One click and the row *is* the existing location — the same thing as picking it on the Group step. Changed your mind? Clear it." |
| T5 | Select **2101 State Route 34** in this row, add a second row, type `2101` | 2101 State Route 34 shown **dimmed**, "Already on this request", not selectable | "You can't add the same location twice in one request." |
| T6 | Type `77 New Test Rd`, choose **None of these — add a new location** | Your text stays; the row is treated as a new location; the panel says Clear | "If it's genuinely new, one click says so and you carry on." |

### 4.3 Similar locations panel — the safety net (5 minutes)

Same additional row, **typing** the address instead of picking it (City `Neptune`, State `New Jersey`, ZIP `07753`
unless stated). The panel checks about half a second after the address is complete.

| # | Group / NPI | Enter | What the room sees (verified) | Say |
| --- | --- | --- | --- | --- |
| L1 | Meridian / `[npi]` | `1945 Corlies Avenue` | **Confirmed 100%** — Location [vendor/location-no], 1945 Corlies Ave. **Next is blocked** with "This location already exists for this NPI and group. Use the existing location or change the address." Also **Probable 99%**: 1945 Corlies Ave Ste 453 ("Suite missing on the entered address") | "`Avenue` versus `Ave` — the old check misses this. We catch it and stop you." |
| L2 | same | press **Use this location** on [vendor/location-no] | Block released; the row becomes the existing location, read-only; nothing is created | "Same hand-off as the picker." |
| L3 | same | change the address to `1947 Corlies Ave` | Rechecks → **Clear**, block released | "Change one digit and it's a different building; you're free to continue." |
| L4 | Meridian | `1944 Corlies Ave`, no suite | **Probable 99%** — 1944 Corlies Ave Ste 203, "Suite missing on the entered address"; **not blocked**. Then add Line 2 `Suite 203` → **Confirmed 100%**, blocked | "Without the suite we only warn; with the same suite it's the same location." |
| L5 *(optional)* | Go back, group **HMHMG Complex Care PC**, Tax ID `[tax-id]`, NPI `[npi]`; city `Edison`, ZIP `08820` | `102 James St Ste 404` | **Probable 99%** ×3 — Ste 303, Ste 102, and `102 James Street, Suite 102`; "suite differs"; not blocked | "Same building, different suites — so we warn, not block. And notice two of these are the same suite written two ways: an existing duplicate in QA." |
| L6 | Go back, group **MAA MEDICAL ASSOCIATES LLC**, Tax ID `[tax-id]`, NPI `[npi]`; city `Paramus`, ZIP `07652` | `459 Oregon St` | **Confirmed 100%, can't be used** — "Denied location — reapply from the Group step"; **not blocked** | "We show you the match and why you can't reuse it. Denied locations go back through the Group step." |

**If you only have time for three location examples:** L1 → L2 → L3.

### 4.4 Fallback if the typeahead isn't wired by demo time

Skip §4.2. Say: "The Address Line 1 finder is built and deployed — the search behind it is returning these exact
results in QA — and it's being placed on the form now." Then show the verified search results from SOQL archive
Query 5 (or the table in §4.2) on screen, and run §4.3 as written.

---

## 5. Wrap-up (25:00 – 30:00)

**What's built (say):**

- Group panel: exact match blocks, near match warns, one-click reuse, View all with paging. Verified on real QA data.
- Location panel: the same at the address level, per row, for primary and additional addresses.
- Address Line 1 finder: every location for the group and NPI, ranked by how well it matches what you type.
- Read-only: no records are created by the checks, and no Integration Procedures or Data Mappers were changed.

**Decisions we need from the room (ask for an owner on each):**

| # | Question | Why it matters |
| --- | --- | --- |
| 1 | Is 80% the right "near match" line for groups and locations? | Lower = more warnings; higher = more missed duplicates |
| 2 | Should a near match ever block, or always just warn? | Today only exact matches block |
| 3 | For very large groups (AVR LAB SERVICES has 5,641 locations on one NPI), is "type to search, first 2,000" acceptable, or should we ask for the ZIP first? | Usability for the biggest groups (location CQ-23) |
| 4 | Which POC form version stays active in QA (v2 now; v1 still writes records)? | Safety of anyone else testing in QA (location CQ-21) |
| 5 | Production path: who owns the OmniScript change and the activation window? | The POC copies are throwaway; production goes through the designer or a DataPack |

**Next steps (say):** finish the POC gates (hand-off parity and Next-blocking on every row), then write the stories
for production.

---

## 6. If something goes wrong

| Symptom | Do |
| --- | --- |
| Panel shows nothing after typing | The address isn't complete yet — it needs a house number, state and 5-digit ZIP. Tab out of the ZIP field |
| Panel says "Checking…" for a long time | It times out after 8 s and lets you continue. Say "it fails open — a slow check never blocks the specialist" and move on |
| Group panel didn't appear | Make sure the row is a **new** group (not picked from the type-ahead) and the Tax ID is 9 digits, NPI 10 |
| Address screen shows the old form (no panels) | Close the Preview tab and reopen v2. If it persists, switch to the explainer HTML and screenshots |
| Someone asks to submit | "This copy has the submit actions removed on purpose — the checks are read-only." Don't press Submit |

---

## 7. Known gaps to be honest about (if asked)

- Addresses that Precisely later changes (the standardized address) are not rechecked on the comparison screen yet
  (Gate 3).
- Hand-off parity with the Group-step picker (Gate 4) hasn't been diffed field by field yet. Additional-row picks are
  the safer thing to demo; a primary-row pick works but is less tested.
- Fixed on 2026-11-10: a primary-row pick wrote county to a key no field reads (`PrimaryOfficeAddressCounty`
  instead of the form's `PrimaryOfficeAddressCountry`), and the typeahead's "already used" wording now matches
  ("Already on this request"). Deploy `[sf-id]`.
- Found and fixed on 2026-11-10: locations whose address type holds more than one value (for example
  `Primary;Mailing`) were being skipped, which is why `1945 Corlies Ave` wasn't matching. Deployed in
  `[sf-id]`; 15/15 tests pass.
