# Prompt — Explain the built group-name fuzzy match

**Version:** 1.0
**Date:** 2026-11-10
**Site:** http://localhost:3000/ (repo `/Users/pkothapalli/Documents/IBXQA/IBX-Explainers`)
**Code:** `/Users/pkothapalli/Documents/IBXQA/IBXQA`
**Deliverable:** one published explainer draft of the fuzzy match that is already in Apex, grounded in replayed QA examples and led by explanatory graphics. Do not change the match, the panel, or the design docs.

> **How to use:** Paste everything below this note into a fresh Cursor session. The site and the Apex live in two repos. Write the page in IBX-Explainers. Read the classes in IBXQA. This prompt is the approved outline: build the draft, and do not stop to ask for outline approval. Do not commit, push, or deploy.

---

## ROLE

You are explaining a matching algorithm to a Credentialing Specialist and to the engineer who will extend it. The reader should see, in one pass, how a real QA group name becomes Confirmed, Probable, View all, or nothing.

Follow `.cursor/skills/unified-explainer/SKILL.md` in the IBX-Explainers repo, mode `published`. Match the density and register of `explainers/content/pages-src/practice-location-duplicate-check.src.html`. That page is the sibling. Its 80% is street similarity after an NPI and house-number gate. This page's 80% is Sørensen–Dice on group-name cores. Do not reuse that page's decision tree.

## WHAT THIS PAGE IS

One visual walkthrough of the **group-name fuzzy match that is in the source today**.

The page teaches the mechanism with real QA examples:

1. Why an exact Account name and an exact Source System ID miss real duplicates.
2. How a typed name is cleaned into an exact name, then into a core.
3. How character-pair similarity is scored, and why 80 is the cut.
4. Which rule wins, and what the card tells the specialist.

It is not a second solution design. Do not walk the submit Integration Procedure, the type-ahead hand-off, or the OmniScript layout except for the one sentence each class needs so the score has a consequence. Show the one eligibility exception the reader needs: a Confirmed group can be unavailable for reuse and still block.

## SOURCE OF TRUTH

Read these, in this order, and cite the file you actually used.

| Order | File | Use it for |
| --- | --- | --- |
| 1 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/force-app/main/default/classes/PRM_DuplicateMatchNormalizer.cls` | The algorithm |
| 2 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/force-app/main/default/classes/PRM_DuplicateMatchNormalizerTest.cls` | Worked inputs and expected scores |
| 3 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/force-app/main/default/classes/PRM_DuplicateMatchService.cls` | Class rules, reasons, sort, caps |
| 4 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/force-app/main/default/classes/PRM_DuplicateMatchServiceTest.cls` | Class examples |
| 5 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/force-app/main/default/lwc/prmSimilarRecordsPanel/` | Only the words the specialist sees |
| 6 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/requirements/SOQL/2026-11-05_DuplicateGroupCheckDemoExamples.md` | Real QA replay inputs and observed outcomes |
| 7 | `/Users/pkothapalli/Documents/IBXQA/IBXQA/requirements/SOQL/2026-11-04_DuplicateGroupCheckDesign.md` | QA population counts and the historical duplicate example |

`/Users/pkothapalli/Documents/IBXQA/IBXQA/requirements/DuplicatePrevention/Duplicate_Group_Check_Solution_Design.md` and `Duplicate_Group_Check_POC_Developer_Spec.md` are **background**. The developer spec supersedes conflicting POC guidance in the solution design; the built classes supersede both for current behavior. Do not silently blend the three layers.

Known disagreements to reconfirm, then show:

| Topic | Original solution design | Developer POC spec | Built class, as last read on 2026-11-10 |
| --- | --- | --- | --- |
| Similarity cut | 85% | hard-coded 85% | `NAME_SIMILARITY_THRESHOLD = 80` |
| Classes | Confirmed, Probable, Related, Insufficient | Confirmed, Probable, Different, not returned | `Confirmed`, `Probable`, `Different`, or dropped |
| Weights | `PRM_DuplicateMatchWeight__mdt` proposed | explicitly excluded | no weight metadata; rules classify |
| Audit object | `PRM_DuplicateDecision__c` proposed | explicitly excluded; review stays in OmniScript JSON | not part of this match |
| Below the cut | Related for any same Tax ID | Different only for same Tax ID + NPI | `Different` only when the NPI also matches; otherwise dropped |

If a re-read shows the class has moved, draw the class and correct the table. Do not keep this prompt's numbers once the file disagrees.

## LOCKED PAGE DECISIONS

| Topic | Decision |
| --- | --- |
| Reader | Credentialing Specialist first; an engineer can follow the same pictures |
| Mode | `published` visual-explainer page |
| Classification | `internal`, `draft: true` |
| Illustrative | `true`. The page must contain the word "illustrative". Algorithm-only examples may use unit-test names. Outcome graphics must use the real QA names listed below and label them “QA replay.” Never show Salesforce record Ids, creator names, vendor numbers, full Source System IDs, Tax IDs, or NPIs on the page |
| Group | `PRM credentialing POCs` |
| Eyebrow | `POC · Duplicate prevention` |
| Order | 19, directly after Practice Location Duplicate Check (order 18) |
| Slug | `group-name-fuzzy-match` |
| Level | 201 |
| Engine | `visual-explainer` |
| Register | `blueprint` |

Suggested title and summary, rewrite only if the re-read changes the claim:

- **Title:** Group Name Fuzzy Match
- **Summary:** How real QA group names become Confirmed through exact cleaning or Probable through an 80% character-pair score — and why the design's 85% cut is not what the code does.
- **H1 claim:** Real QA names show where exact cleaning ends and 80% similarity begins
- **Lead:** The check never searches the whole database by likeness. For candidate vendor groups under the typed Tax ID, it cleans both names and scores character pairs only after that. **An exact cleaned name holds the row. An 80% core asks the specialist to choose. Anything weaker is silent unless the NPI also matches.**

## OUTLINE — ALREADY APPROVED

Five to eight sections. Use these eight unless a re-read forces a merge. Each section opens with a figure. One claim per figure. Headings state the takeaway.

| Step id | Heading direction | Figure |
| --- | --- | --- |
| `why` | QA contains duplicates that differ only in formatting | A measured evidence graphic: 1,585 duplicate groups, 1,821 extra Accounts, and the 768 person-created cases split into 62 whitespace-only versus 706 punctuation/`&`/mixed variants. Label the source date and sandbox |
| `clean` | Cleaning is a fixed pipeline, and the legal suffix stays | Stepper, one token per stage, on `ABC Health, L.L.C.` and on `A&B Medical`. Show `&` becoming the word `and`, separators becoming spaces, apostrophes deleted, case folded, whitespace collapsed |
| `core` | The suffix comes off only at the end, so "PA" inside a name survives | Small multiples: `ABC Health, LLC` and `ABC Health Co. Inc.` both core to `abc health`; `PA Family Care` stays `pa family care`; a suffix-only name keeps its last token |
| `score` | Similarity is shared character pairs, and 80 is a hard floor | One bigram diagram for a pair the test accepts at 80 (`abc` / `abcd`) and one the test rejects at 79. Show spaces removed before pairs are built. Show the length pre-filter as a skip, not as a score |
| `class` | The first matching rule wins, and a different NPI is not a third class | Decision tree for fuzzy classification. The candidate pool starts with the same Tax ID. Exact cleaned name, or the cleaned Source System ID name part, is Confirmed at 100. Equal cores or Dice at or above 80 is Probable. Same NPI and below 80 is Different (View all). Different NPI and below 80 is not a candidate |
| `cases` | Real QA names exercise every screen outcome | Seven small multiples using the QA replay set below: reusable Confirmed, punctuation Confirmed, Probable, below-threshold/View all, excluded error twin, unavailable Confirmed, and 28-row View all pagination. Show visible names and outcomes, but mask identifiers |
| `card` | The card says why, and a Confirmed match may still be unavailable | Draw one reusable Confirmed card, one Probable card with an actual reconfirmed score, and the Incrementum unavailable card. Show the service's three reasons, the five-card Probable cap, and 25 + 3 View-all pagination |
| `drift` | The design doc still says 85%, weights, and a Related class | One comparison figure. Three rows: cut, classes, what happens below the cut. Label the design as not shipped |

## MECHANISM THE FIGURES MUST GET RIGHT

Reconfirm each line in the class before drawing it.

**Exact name.** Null becomes empty. Non-breaking space, tab, and line breaks become spaces. Lower case. `&` becomes ` and ` with spaces, so it does not glue to the next letter. Periods, commas, straight apostrophes, and curly apostrophes are deleted. Every other run of characters that are not letters or digits becomes one space. Whitespace collapses. Trim. Accented letters stay, so `Clínica José` is not `Clinica Jose`. The legal suffix is still in this string, so `ABC Health LLC` is not `ABC Health Inc`.

**Core.** Start from the exact name. Remove trailing tokens that are in the suffix set, repeatedly, and stop when one token would remain. The set is `llc, inc, incorporated, pc, pllc, corp, corporation, co, company, ltd, lp, llp, pa`. A suffix that is not trailing stays. `PA Family Care` keeps `pa`.

**Source System ID name.** Only a value that starts with the same 9-digit Tax ID and a hyphen has a name part. The hyphen inside the name stays. A legacy key, a short Tax ID, or a different Tax ID prefix has no name part. That name part is then exact-cleaned and compared. A hit is Confirmed even when `Account.Name` differs, and the card says "Same name as originally registered".

**Score.** Compare cores with spaces removed. Equal compact cores score 100. Otherwise build character pairs (bigrams) and use Sørensen–Dice as an integer percent: `(200 * shared pairs) / (pairs in A + pairs in B)`, with Apex integer division, so the result is floored. A repeated pair counts once per copy. A single character has no pairs and does not score. `scoreIfSimilar` returns null below 80, including a floored 79. It also returns null, without building pairs, when the lengths cannot reach 80: `200 * min(pairs) < 80 * (pairs A + pairs B)`.

**Class, first match wins.**

1. For fuzzy classification, same Tax ID is required. Tax ID compared here is the candidate pool the service already loaded. Do not redraw candidate SQL. The submit guard's separate raw Source System ID collision check is outside this figure.
2. Exact name equals the candidate's exact name, or equals the exact-cleaned Source System ID name part → Confirmed, similarity 100.
3. Else `scoreIfSimilar` on the two cores is not null → Probable. Equal cores (the suffix case) are Probable at 100, not Confirmed.
4. Else same NPI → Different. The panel counts these and offers View all. They are not name cards.
5. Else drop.

NPI never changes Confirmed or Probable. It is a reason, and it is the first sort key.

**What the specialist is asked to do**, one line each, taken from the service and the panel, not from the design doc:

- A reusable Confirmed match blocks the row until the existing group is used. There is no duplicate override.
- An unavailable Confirmed match also blocks, shows why it cannot be reused, and requires the specialist to follow the existing support path; do not draw a Use button for it.
- Probable asks for "Use this group" or "Not a duplicate".
- Different is the View all list, and only for the same NPI.
- A technical error on the screen does not block. Say that in one sentence if the panel still does this. Do not design a new failure policy.

**Do not draw** weights, a decision object, SOSL, a cross-Tax-ID name probe, or an Insufficient "check the Tax ID" card. Those are in the design doc and are not this algorithm.

## REAL QA EXAMPLES — REQUIRED

Re-run or reconfirm these against QA before authoring. The evidence file says each was run through `PRM_DuplicateMatchService.findSimilar` in QA on 2026-11-05. If an outcome has changed, use the current outcome and record the checked date. If QA is unavailable, retain the archived result, label it “QA replay recorded 5 Nov 2026,” and do not present it as a current live check.

| QA replay | Input name | Archived outcome | Required graphic |
| --- | --- | --- | --- |
| Reusable exact | `union general surgery.` | Confirmed; Use this group is available | Before/after normalization ribbon ending in one reusable Confirmed card |
| Punctuation exact | `Biometrics, Inc.` | Confirmed; a period does not create a new group | Two names converging on the same exact-normalized string |
| Fuzzy | `East Bay Pediatric Adolescent Medicine Associates` | Probable, not exact | Bigram overlap graphic with the **actual score returned by the rerun**; do not invent a percentage |
| View all | `Harbor Light Pediatrics LLC` | No Confirmed/Probable; View all under the same Tax ID + NPI | Decision path that falls below 80 and lands in View all |
| Excluded twin | `A&M Health Services LLC` | Just under the line; its apparent twin is an error record and excluded | Split graphic: candidate filter removes the error row, remaining name stays below 80 |
| Unavailable exact | `Incrementum Counseling` | Confirmed, terminated, no reuse action | Confirmed card with a blocked path and “Terminated – not available for new requests” |
| View-all scale | `Northstar Family Medicine LLC` | Clear; View all 28; first page 25 and Load more 3 | Pagination graphic showing `25 + 3 = 28`, not 28 individual cards |

Use the Tax IDs and NPIs from `2026-11-05_DuplicateGroupCheckDemoExamples.md` only to replay the service. Do not print those identifiers on the explainer. Do not print Salesforce record Ids from the evidence file.

The sandbox counts are also required in `why`: **1,585 duplicate groups**, **1,821 extra Accounts**, and **768 person-created duplicates**, split into **62 whitespace-only** and **706 punctuation, `&`, or mixed variants**. Label them “QA sandbox analysis · 4 Nov 2026,” not production counts. Use a proportional bar or waffle for 62 versus 706; do not leave the values as a text-only KPI strip.

## GRAPHICS CONTRACT

The explainer is figure-led. Do not turn the QA examples into a prose table on the page.

1. First viewport: one overview flow from typed QA names → exact normalization → suffix core → Dice score → Confirmed / Probable / View all / dropped.
2. Population evidence: one proportional chart for the real QA counts, with the 62/706 split drawn to scale.
3. Normalization: animated or stepped token transformation; changed characters must be visibly marked.
4. Dice: draw the actual bigrams and shared-pair count. Include the formula and integer flooring on the graphic.
5. Classification: one branching decision tree with verbs on every edge and the first-match rule visibly numbered.
6. QA replay: seven small multiples in identical coordinates so the outcome is the only visual change.
7. Screen consequence: three simplified panel cards—reusable Confirmed, Probable, and unavailable Confirmed—plus the 25 + 3 modal pagination.
8. Drift: side-by-side design/spec/source comparison. Do not imply the 85% design threshold shipped.

Every figure needs an `aria-label` that states its claim and a one-sentence `figcaption`. Encode status with shape or line style plus words, never color alone. Use hand-drawn SVG and kit primitives; do not use screenshots of QA, because screenshots can expose identifiers and unrelated provider data.

## BUILD

Work in `/Users/pkothapalli/Documents/IBXQA/IBX-Explainers/explainers`.

```bash
npm run new:page -- "Group Name Fuzzy Match" --slug group-name-fuzzy-match
```

Never edit the rendered page in `content/pages/` directly. Edit `content/pages-src/group-name-fuzzy-match.src.html` and `content/page-metadata/group-name-fuzzy-match.json`. Render with `npm run render:page -- group-name-fuzzy-match`. Fix every ✗ the renderer reports with a small edit, then render again. Read `.cursor/skills/visual-explainer/references/style-guide.md`, `references/kit.md`, and `references/diagrams.md` before the SVG. Do not read the kit CSS or JS.

Set metadata:

- `group`: `PRM credentialing POCs`
- `eyebrow`: `POC · Duplicate prevention`
- `order`: 19
- `level`: 201
- `draft`: true
- `classification`: internal
- `mode`: published
- `engine`: visual-explainer
- `illustrative`: true
- `steps`: the section ids, in page order
- `sources`: the Apex class, normalizer test, service test, panel, QA demo evidence, QA design evidence, developer spec, and original design, each with a checked date of the day you read it

The metadata schema rejects absolute paths and `..`. For metadata only, use repository-qualified display paths such as `IBXQA/force-app/main/default/classes/PRM_DuplicateMatchNormalizer.cls` and `IBXQA/requirements/SOQL/2026-11-05_DuplicateGroupCheckDemoExamples.md`. These identify the sibling repository source; they are not local links inside IBX-Explainers. Use the absolute paths above when reading.

Page anatomy from `references/page-anatomy.md`:

- back link to `../`
- section nav
- eyebrow, answer-first `h1` with one `.num`, lead with the claim in `<b>`
- overview figure and a short KPI strip: threshold 80, blocking class is exact only, probable cards capped at 5, suffix removed only when trailing; the QA population values must also have the proportional graphic required above
- sources section
- relative link to `practice-location-duplicate-check.html` from the drift or the header meta, with a clause that its 80% is a different gate
- spaces between SVG path commands, so the confidentiality scanner does not read a path as a Salesforce Id
- no inline event handlers

Library update: in `prm-poc-explainer-library.src.html`, under **New · PAR form data entry**, add this page next to Practice Location Duplicate Check. Use the chip `Built · QA components present` unless the end-to-end activation check below proves more. Update every count-bearing or status-bearing place affected by the new entry: header, lead, overview figure and aria-label, KPI strip, journey list, maturity table, timeline, presenter-path note, sources text, and `content/page-metadata/prm-poc-explainer-library.json`. Preserve the original seven-item narrative as “seven original ideas, plus two duplicate-prevention explainers” if that is the clearest accurate wording. Re-render the library. Do not rewrite unrelated sections.

The org dependency index already resolves `PRM_DuplicateMatchNormalizer`, `PRM_DuplicateMatchService`, and `prmSimilarRecordsPanel`, which proves those components exist in the org. It does **not** prove that the end-to-end POC is active. Do not call the POC deployed or live unless you also verify that the active PAR OmniScript contains the panel and that its submit path calls `checkDuplicateGroups`. Component presence alone is insufficient.

## CHECK

```bash
cd /Users/pkothapalli/Documents/IBXQA/IBX-Explainers/explainers
npm run render:page -- group-name-fuzzy-match
npm run render:page -- prm-poc-explainer-library
npm run validate
npm test
npm run check -- --quick
```

Open http://localhost:3000/ and confirm the card sits in **PRM credentialing POCs**, after Practice Location Duplicate Check. Open the page and read every figure against the test assertions. If Chromium cannot run, say the browser check is unverified.

Then perform an evidence pass:

- every displayed QA name appears in the archived demo evidence or a fresh QA result;
- every displayed score comes from the actual service response or a unit-test assertion;
- identifiers are absent from visible page text and SVG accessibility labels;
- the 62/706 graphic is proportional;
- the East Bay, A&M, Incrementum, and 28-row outcomes agree with the latest replay;
- no figure says the whole POC is deployed merely because its Apex and LWC exist.

## DONE

Report the URL path, the files changed, the sources and the date you read them, any place the class disagreed with this prompt, and the validation result. Then stop. Leave `draft: true`. Do not commit, push, or deploy.
