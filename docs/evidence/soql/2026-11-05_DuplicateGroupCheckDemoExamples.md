# Duplicate group check — demo examples

**Date:** 2026-11-05
**Context:** Real QA Tax ID, NPI and name combinations for the Similar groups panel demo. Each combination was run through `PRM_DuplicateMatchService.findSimilar` in QA on 2026-11-05. Leave PNC as No on every row.

## Demo script

| # | What the room should see | Tax ID | NPI | Type this name |
|---|---|---|---|---|
| 1 | One exact match, and Use this group works | [tax-id] | [npi] | `union general surgery.` |
| 2 | A period does not make a new group | [tax-id] | [npi] | `Biometrics, Inc.` |
| 3 | Possible match, not an exact one | [tax-id] | [npi] | `East Bay Pediatric Adolescent Medicine Associates` |
| 4 | Nothing similar, plus View all | same as 3 | same as 3 | `Harbor Light Pediatrics LLC` |
| 5 | Just under the line, so no warning | [tax-id] | [npi] | `A&M Health Services LLC` |
| 6 | Exact match that cannot be reused | [tax-id] | [npi] | `Incrementum Counseling` |
| 7 | View all is not capped at 5. The modal lists 25, then Load more shows the last 3 | [tax-id] | [npi] | `Northstar Family Medicine LLC` |

Row 7 was checked in QA on 2026-11-05. The panel stays clear (no Confirmed, no Probable) and **View all 28 groups** opens the modal. The first page is 25 Penn State Health groups, including Penn State Health Community Medical Group and Penn State Health Medical Group Blue Ridge. Load more returns PSHCMG Internal Medicine Mechanicsburg, PSHCMG Pediatrics Carlisle, and PSHCMG Pediatrics Enola.

---

## Query 1 — EIN on the demo groups

**Object:** `Identifier`
**Use case:** Confirms the 9-digit Tax ID to type for a demo Account.

```sql
SELECT ParentRecord.Name, IdValue, PRM_Active__c
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND PRM_IsErrorRecord__c = false
  AND ParentRecordId IN (
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]'
  )
```

**Sample result / row count (if known):** QA 2026-11-05. Union General Surgery has active EIN `[tax-id]` (and an inactive `[tax-id]` — type the active one). Biometrics `[tax-id]`. East Bay `[tax-id]`. AM HEALTH SERVICES `[tax-id]`. Incrementum Counseling `[tax-id]` (EIN inactive; the panel still finds the group).
**Notes / gotchas:** Pool membership uses every non-error EIN, including inactive ones. "Use this group" needs a current Tax ID record, which is a separate check.

---

## Query 2 — NPI linked to the demo groups

**Object:** `HealthcareFacility`
**Use case:** The 10-digit NPI to type so the card says Same NPI.

```sql
SELECT Account.Name, PRM_NpiId__r.Npi, PRM_Active__c, PRM_EffectiveTo__c
FROM HealthcareFacility
WHERE AccountId IN (
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]',
    '[sf-id]'
  )
  AND RecordType.DeveloperName = 'PRM_PracticeLocation'
  AND PRM_IsErrorRecord__c = false
  AND PRM_NpiId__c != null
```

**Sample result / row count (if known):** QA 2026-11-05. Union General Surgery `[npi]` (active). Biometrics, Inc `[npi]`. Biometrics, Inc. `[npi]`. Both East Bay groups `[npi]`. AM HEALTH SERVICES `[npi]`. Incrementum Counseling `[npi]`, location ended 2026-11-01.
**Notes / gotchas:** A location counts as the group's NPI only when it is active, or inactive with no end date. Incrementum's ended location does not, so that card says NPI differs even when you type `[npi]`.

---

## Query 3 — Status of the demo groups

**Object:** `Account`
**Use case:** Which demo groups are active, and which one is terminated.

```sql
SELECT Name, IsActive, PRM_Pending__c, PRM_IsErrorRecord__c, PRM_ParticipationStatus__c
FROM Account
WHERE Id IN (
  '[sf-id]',
  '[sf-id]',
  '[sf-id]',
  '[sf-id]',
  '[sf-id]',
  '[sf-id]',
  '[sf-id]',
  '[sf-id]'
)
```

**Sample result / row count (if known):** QA 2026-11-05. Union General Surgery is Active and Participating. Both Biometrics and both East Bay groups are Active. AM HEALTH SERVICES LLC is Active and Participating. A&M Health Services LLC (`[sf-id]`) is an error record, so the panel never sees it. Incrementum Counseling is terminated (not active, not pending, participation Terminated).
**Notes / gotchas:** Error records and Administrative groups are excluded from the candidate pool.

---

## Query 4 — Why the "Groups with this Tax ID and NPI" modal is short (NovaCare, Tax ID [tax-id] / NPI [npi])

**Object:** `Identifier`, `HealthcareFacility`
**Use case:** Shows how many vendor groups share a Tax ID versus how many also hold the entered NPI. The modal lists only the second set.

```sql
-- Step 1: pool = groups carrying the Tax ID as a non-error EIN
SELECT ParentRecordId
FROM Identifier
WHERE PRM_Type__c = 'EIN'
  AND IdValue = '[tax-id]'
  AND ParentRecordId != null
  AND PRM_IsErrorRecord__c = false

-- Step 2: for the pool, which NPIs does each group hold on qualifying facilities
SELECT AccountId, PRM_NpiId__r.Npi, PRM_Active__c, PRM_EffectiveTo__c, RecordType.DeveloperName
FROM HealthcareFacility
WHERE AccountId IN :poolIds
  AND PRM_NpiId__c != null
  AND RecordType.DeveloperName != 'PRM_NCPDP'
  AND PRM_IsErrorRecord__c = false
  AND (PRM_Active__c = true OR PRM_EffectiveTo__c = null)
```

**Sample result / row count (if known):** QA 2026-11-05. 68 vendor groups share the Tax ID. Only 5 also hold NPI 1497754360. The other 63 each hold different NPIs only (for example, Keystone Rehab Sys Inc holds 17 NPIs, none of them [npi]). `findSimilar` returned `differentCount = 5`, `probableTotal = 0`. `viewDifferentAccounts` returned 5 rows with `hasMore = false`.
**Notes / gotchas:** Run as anonymous Apex (Step 2 needs the pool Id set). The modal is correct per the design rule (Different = same Tax ID AND same NPI). The type-ahead lists matches by Tax ID or NPI, so it shows more.

---

## Query 5 — Why the Group Name dropdown lists every NovaCare location (Tax ID [tax-id])

**Object:** `Identifier`, `Account`
**Use case:** The Group Name dropdown on a non-PNC form loads every vendor group that carries the Tax ID. The NPI is not used. This query is that list.

```sql
SELECT Id, Name
FROM Account
WHERE Id IN (
  SELECT ParentRecordId
  FROM Identifier
  WHERE PRM_Type__c = 'EIN'
    AND IdValue = '[tax-id]'
    AND ParentRecordId != null
    AND PRM_IsErrorRecord__c = false
)
AND RecordType.DeveloperName = 'PRM_Vendor'
```

**Sample result / row count (if known):** QA 2026-11-05. The live type-ahead method `PRM_OmniUtils.getGroupDataForTaxId` returned 68 vendor groups for this Tax ID. 48 of the names contain "NovaCare", including `PA dba NovaCare Rehab Philadelphia Wissahickon Ave 21055`, `PA dba NovaCare Rehabilitation Richboro`, and `PA dba NovaCare Rehabilitation Royersford 21287`. The same Tax ID plus NPI `[npi]` matches only 5 groups, which is the modal list.
**Notes / gotchas:** A semi-join on `Identifier.ParentRecordId` can fail because that field is polymorphic. If it does, run the Identifier query first and pass the Ids into the Account query. Active IP `PRM_IPExtractGroupNameBasedOnTINNPI` v4, non-PNC step `RAGetUniqueGroupsForTaxIdNPI`, calls `PRM_OmniUtils.getGroupDataForTaxId`. That method accepts NPI and does not query it. The dropdown then keeps the rows whose name contains what was typed. The PNC step calls `PRM_RecordQueryServiceUtils.getGroupDataForTaxIdNPI`, which does use the NPI.

---

## Query 6 — Demo row 7: a Tax ID and NPI with more than 5 groups in the modal

**Object:** `HealthcareFacility`, `Identifier`
**Use case:** Finds NPIs shared by more than 5 groups, then the Tax ID those groups have in common. Demo row 7 is the pair that fills more than one modal page.

```sql
SELECT PRM_NpiId__r.Npi, COUNT_DISTINCT(AccountId) acctCount
FROM HealthcareFacility
WHERE RecordType.DeveloperName != 'PRM_NCPDP'
  AND PRM_IsErrorRecord__c = false
  AND PRM_NpiId__c != null
  AND ((PRM_Active__c = false AND PRM_EffectiveTo__c = null) OR PRM_Active__c = true)
GROUP BY PRM_NpiId__r.Npi
HAVING COUNT_DISTINCT(AccountId) > 5
ORDER BY COUNT_DISTINCT(AccountId) DESC
LIMIT 25
```

**Sample result / row count (if known):** QA 2026-11-05. NPI `[npi]` is on 28 vendor groups, and all 28 carry EIN `[tax-id]`. `findSimilar` for name `Northstar Family Medicine LLC` with PNC = No returned status clear, confirmed 0, probable 0, differentCount 28. `viewDifferentAccounts` returned 25 rows with `hasMore = true`, then 3 more rows with `hasMore = false`.
**Notes / gotchas:** The aggregate counts every account on the NPI, before the vendor and Tax ID filters. Confirm the shared EIN in Apex before using a pair on stage. Other pairs from the same search: Tax ID `[tax-id]` / NPI `[npi]` (18 NovaCare groups, one page) and Tax ID `[tax-id]` / NPI `[npi]` (17 True North groups, one page).
