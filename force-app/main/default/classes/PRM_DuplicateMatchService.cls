/**
 * @ClassName     : PRM_DuplicateMatchService
 * @TestClassName : PRM_DuplicateMatchServiceTest
 * @Description   : PAR duplicate group check. Classifies existing groups under the entered Tax ID as
 *                  Confirmed (exact normalized name), Probable (legal-suffix core or Dice >= 80) or
 *                  Different (same Tax ID and NPI). Serves the Similar groups panel and the
 *                  submit-time guard (Remote Action checkDuplicateGroups). Performs no DML other
 *                  than exception logging.
 */
public with sharing class PRM_DuplicateMatchService implements Callable {

    public static final String CLASS_CONFIRMED = 'Confirmed';
    public static final String CLASS_PROBABLE = 'Probable';
    public static final String CLASS_DIFFERENT = 'Different';
    public static final String STATUS_CONFIRMED = 'confirmed';
    public static final String STATUS_PROBABLE = 'probable';
    public static final String STATUS_CLEAR = 'clear';
    public static final String STATUS_ERROR = 'error';
    public static final String REUSE_STANDARD = 'Standard';
    public static final String REUSE_UNAVAILABLE = 'Unavailable';
    public static final String REASON_TERMINATED = 'Terminated – not available for new requests';
    public static final String REASON_NOT_SELECTABLE = 'Not available for selection';
    public static final String REASON_NO_TIN = 'No current Tax ID record';
    public static final String REASON_NOT_PNC = 'Not available for PNC requests';
    public static final Integer MAX_PROBABLE_RESULTS = 5;
    public static final Integer DEFAULT_PAGE_SIZE = 25;
    public static final Integer MAX_PAGE_SIZE = 50;
    public static final String ACTION_CHECK_DUPLICATE_GROUPS = 'checkDuplicateGroups';

    private static final String SCREEN_ERROR_MESSAGE =
        'We couldn\'t check for similar groups. Your entries are kept and the group will be checked again at submit.';
    private static final String INVALID_INPUT_MESSAGE = 'Enter a 9-digit Tax ID, a 10-digit NPI and a group name.';
    private static final Integer MIN_NAME_LENGTH = 3;

    @TestVisible
    private static PRM_DuplicateCandidateSelector selector = new PRM_DuplicateCandidateSelector();

    /**
     * @return The candidate selector shared with PRM_DuplicateSubmitGuard
     */
    public static PRM_DuplicateCandidateSelector getSelector() {
        return selector;
    }

    public class MatchRequest {
        @AuraEnabled public String taxId { get; set; }
        @AuraEnabled public String npi { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public Boolean isPnc { get; set; }
        @AuraEnabled public Integer rowNumber { get; set; }
        @AuraEnabled public String sourceFlow { get; set; }
    }

    public class MatchResponse {
        @AuraEnabled public String status;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public List<Candidate> confirmed = new List<Candidate>();
        @AuraEnabled public List<Candidate> probable = new List<Candidate>();
        @AuraEnabled public Integer probableTotalCount = 0;
        @AuraEnabled public Integer differentCount = 0;
        @AuraEnabled public String requestFingerprint;
        @AuraEnabled public String probableFingerprint;
    }

    public class Candidate {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String classification;
        @AuraEnabled public Integer similarityPercent;
        @AuraEnabled public Boolean sameNpi;
        @AuraEnabled public List<String> reasons = new List<String>();
        @AuraEnabled public Map<String, Object> display = new Map<String, Object>();
        @AuraEnabled public Boolean canUseExisting = false;
        @AuraEnabled public String reuseType = REUSE_UNAVAILABLE;
        @AuraEnabled public Boolean isTerminated = false;
        @AuraEnabled public String notReusableReason;
        @AuraEnabled public Map<String, Object> selectionPayload;
    }

    public class RelatedRequest {
        @AuraEnabled public String taxId { get; set; }
        @AuraEnabled public String npi { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public Boolean isPnc { get; set; }
        @AuraEnabled public Integer pageSize { get; set; }
        @AuraEnabled public String afterName { get; set; }
        @AuraEnabled public Id afterId { get; set; }
        @AuraEnabled public Integer afterSimilarity { get; set; }
    }

    public class RelatedPage {
        @AuraEnabled public String status;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public List<Candidate> records = new List<Candidate>();
        @AuraEnabled public Boolean hasMore = false;
        @AuraEnabled public String nextAfterName;
        @AuraEnabled public Id nextAfterId;
        @AuraEnabled public Integer nextAfterSimilarity;
    }

    /** One group row prepared for classification. */
    public class RowInput {
        public Integer rowNumber;
        public String taxId;
        public String npi;
        public String rawName;
        public String exactName;
        public String coreName;
        public Boolean isPnc = false;

        public RowInput(Integer rowNumber, String taxId, String npi, String name, Boolean isPnc) {
            this.rowNumber = rowNumber;
            this.taxId = PRM_DuplicateMatchNormalizer.toDigits(taxId);
            this.npi = PRM_DuplicateMatchNormalizer.toDigits(npi);
            this.rawName = name;
            this.exactName = PRM_DuplicateMatchNormalizer.normalizeExactName(name);
            this.coreName = PRM_DuplicateMatchNormalizer.normalizeCoreName(name);
            this.isPnc = isPnc == true;
        }

        public Boolean isValid() {
            return taxId.length() == 9 && npi.length() == 10 && exactName.length() >= MIN_NAME_LENGTH;
        }
    }

    /** Classification of one row against its Tax-ID pool. */
    public class ClassificationResult {
        public RowInput row;
        public List<RankedCandidate> confirmed = new List<RankedCandidate>();
        public List<RankedCandidate> probable = new List<RankedCandidate>();
        public Set<Id> differentIds = new Set<Id>();
        public Map<Id, Integer> differentSimilarityById = new Map<Id, Integer>();
        public Map<Id, List<Identifier>> identifiersByAccountId = new Map<Id, List<Identifier>>();

        public Map<Id, Integer> getProbableSimilarity() {
            Map<Id, Integer> similarityById = new Map<Id, Integer>();
            for (RankedCandidate ranked : probable) {
                similarityById.put(ranked.account.Id, ranked.similarity);
            }
            return similarityById;
        }

        public String getRequestFingerprint() {
            return PRM_DuplicateMatchNormalizer.buildRequestFingerprint(row.taxId, row.npi, row.exactName);
        }
    }

    /** Candidate ordering per spec 2.6: same NPI, similarity, Active/Pending/Terminated, effective from, Id. */
    public class RankedCandidate implements Comparable {
        public Account account;
        public Integer similarity;
        public Boolean sameNpi;
        public Boolean matchedSourceSystemName = false;
        public Boolean matchedCore = false;

        public RankedCandidate(Account account, Integer similarity, Boolean sameNpi) {
            this.account = account;
            this.similarity = similarity;
            this.sameNpi = sameNpi;
        }

        public Integer compareTo(Object other) {
            RankedCandidate that = (RankedCandidate) other;
            if (sameNpi != that.sameNpi) {
                return sameNpi ? -1 : 1;
            }
            if (similarity != that.similarity) {
                return similarity > that.similarity ? -1 : 1;
            }
            Integer statusDifference = getStatusRank(account) - getStatusRank(that.account);
            if (statusDifference != 0) {
                return statusDifference;
            }
            Date thisFrom = account.PRM_EffectiveFrom__c;
            Date thatFrom = that.account.PRM_EffectiveFrom__c;
            if (thisFrom != thatFrom) {
                if (thisFrom == null || thatFrom == null) {
                    return thisFrom == null ? 1 : -1;
                }
                return thisFrom < thatFrom ? -1 : 1;
            }
            String thisId = String.valueOf(account.Id);
            String thatId = String.valueOf(that.account.Id);
            return thisId == thatId ? 0 : (thisId < thatId ? -1 : 1);
        }
    }

    /**
     * Screen-time match for one group row, in user mode.
     * @param request Row values entered by the Credentialing Specialist
     * @return Confirmed and Probable candidates, the different-name count and fingerprints; status 'error' on failure
     */
    @AuraEnabled
    public static MatchResponse findSimilar(MatchRequest request) {
        MatchResponse response = new MatchResponse();
        RowInput row = request == null ? null : new RowInput(request.rowNumber, request.taxId, request.npi, request.name, request.isPnc);
        if (row == null || !row.isValid()) {
            response.status = STATUS_ERROR;
            response.errorMessage = INVALID_INPUT_MESSAGE;
            return response;
        }
        try {
            ClassificationResult result = classifyRows(new List<RowInput>{ row }, AccessLevel.USER_MODE)[0];
            List<RankedCandidate> shownProbable = new List<RankedCandidate>();
            for (Integer i = 0; i < result.probable.size() && i < MAX_PROBABLE_RESULTS; i++) {
                shownProbable.add(result.probable[i]);
            }
            List<RankedCandidate> shown = new List<RankedCandidate>(result.confirmed);
            shown.addAll(shownProbable);
            Map<Id, Candidate> candidatesById = buildCandidates(shown, result, null, AccessLevel.USER_MODE);
            response.confirmed = collectCandidates(result.confirmed, candidatesById);
            response.probable = collectCandidates(shownProbable, candidatesById);
            response.probableTotalCount = result.probable.size();
            response.differentCount = result.differentIds.size();
            response.requestFingerprint = result.getRequestFingerprint();
            response.probableFingerprint = PRM_DuplicateMatchNormalizer.buildProbableFingerprint(result.getProbableSimilarity());
            response.status = !result.confirmed.isEmpty() ? STATUS_CONFIRMED : (!result.probable.isEmpty() ? STATUS_PROBABLE : STATUS_CLEAR);
        } catch (Exception ex) {
            logError('PRM_DuplicateMatchService.findSimilar', ex, request.rowNumber, request.sourceFlow);
            response = new MatchResponse();
            response.status = STATUS_ERROR;
            response.errorMessage = SCREEN_ERROR_MESSAGE;
        }
        return response;
    }

    /**
     * Page of different-name groups sharing the entered Tax ID and NPI, highest name score first.
     * Confirmed and Probable candidates are recomputed and removed server-side.
     * A positive score is returned on each row so the modal can show how close the name is.
     * @param request Row values plus the page cursor
     * @return One page of candidates and the next cursor; status 'error' on failure
     */
    @AuraEnabled
    public static RelatedPage viewDifferentAccounts(RelatedRequest request) {
        RelatedPage page = new RelatedPage();
        RowInput row = request == null ? null : new RowInput(null, request.taxId, request.npi, request.name, request.isPnc);
        if (row == null || !row.isValid()) {
            page.status = STATUS_ERROR;
            page.errorMessage = INVALID_INPUT_MESSAGE;
            return page;
        }
        try {
            Integer pageSize = request.pageSize == null || request.pageSize < 1 ? DEFAULT_PAGE_SIZE : Math.min(request.pageSize, MAX_PAGE_SIZE);
            ClassificationResult result = classifyRows(new List<RowInput>{ row }, AccessLevel.USER_MODE)[0];
            List<ScoredAccount> scored = scoreDifferentAccounts(result, AccessLevel.USER_MODE);
            List<ScoredAccount> pageAccounts = new List<ScoredAccount>();
            for (ScoredAccount scoredAccount : scored) {
                if (!isAfterScoreCursor(scoredAccount, request.afterSimilarity, request.afterName, request.afterId)) {
                    continue;
                }
                pageAccounts.add(scoredAccount);
                if (pageAccounts.size() > pageSize) {
                    break;
                }
            }
            page.hasMore = pageAccounts.size() > pageSize;
            List<RankedCandidate> ranked = new List<RankedCandidate>();
            Map<Id, Account> displayById = new Map<Id, Account>();
            for (Integer i = 0; i < pageAccounts.size() && i < pageSize; i++) {
                ScoredAccount scoredAccount = pageAccounts[i];
                ranked.add(new RankedCandidate(scoredAccount.account, scoredAccount.similarity, true));
                displayById.put(scoredAccount.account.Id, scoredAccount.account);
            }
            Map<Id, Candidate> candidatesById = buildCandidates(ranked, result, displayById, AccessLevel.USER_MODE);
            page.records = collectCandidates(ranked, candidatesById);
            if (page.hasMore && !ranked.isEmpty()) {
                RankedCandidate last = ranked[ranked.size() - 1];
                page.nextAfterName = last.account.Name;
                page.nextAfterId = last.account.Id;
                page.nextAfterSimilarity = last.similarity;
            }
            page.status = STATUS_CLEAR;
        } catch (Exception ex) {
            logError('PRM_DuplicateMatchService.viewDifferentAccounts', ex, null, null);
            page = new RelatedPage();
            page.status = STATUS_ERROR;
            page.errorMessage = SCREEN_ERROR_MESSAGE;
        }
        return page;
    }

    /**
     * OmniStudio Remote Action entry point.
     * @param action Must be checkDuplicateGroups
     * @param args OmniStudio input/output/options maps
     * @return Output map with success, blocked, errorMessage and blockedRows
     */
    public Object call(String action, Map<String, Object> args) {
        Map<String, Object> input = (Map<String, Object>) args?.get('input');
        Map<String, Object> output = (Map<String, Object>) args?.get('output');
        if (output == null) {
            output = new Map<String, Object>();
        }
        if (action == ACTION_CHECK_DUPLICATE_GROUPS) {
            output.putAll(new PRM_DuplicateSubmitGuard().checkDuplicateGroups(input));
        } else {
            output.put('success', false);
            output.put('blocked', true);
            output.put('errorMessage', 'Unknown duplicate-check action.');
        }
        return output;
    }

    /**
     * Bulk classification shared by the screen and the submit guard. One query per object type.
     * @param rows Valid rows to classify
     * @param accessLevel USER_MODE for screen calls, SYSTEM_MODE for the submit guard
     * @return One result per row, in input order
     */
    public static List<ClassificationResult> classifyRows(List<RowInput> rows, System.AccessLevel accessLevel) {
        Set<String> taxIds = new Set<String>();
        Set<String> npis = new Set<String>();
        for (RowInput row : rows) {
            taxIds.add(row.taxId);
            npis.add(row.npi);
        }
        Map<String, Set<Id>> accountIdsByTaxId = new Map<String, Set<Id>>();
        Map<Id, List<Identifier>> identifiersByAccountId = new Map<Id, List<Identifier>>();
        for (Identifier identifier : selector.findEinIdentifiersByTaxIds(taxIds, accessLevel)) {
            if (!accountIdsByTaxId.containsKey(identifier.IdValue)) {
                accountIdsByTaxId.put(identifier.IdValue, new Set<Id>());
            }
            accountIdsByTaxId.get(identifier.IdValue).add(identifier.ParentRecordId);
            if (!identifiersByAccountId.containsKey(identifier.ParentRecordId)) {
                identifiersByAccountId.put(identifier.ParentRecordId, new List<Identifier>());
            }
            identifiersByAccountId.get(identifier.ParentRecordId).add(identifier);
        }
        Set<Id> poolIds = new Set<Id>();
        for (Set<Id> ids : accountIdsByTaxId.values()) {
            poolIds.addAll(ids);
        }
        Map<Id, Account> accountsById = new Map<Id, Account>(selector.findAccountsForClassification(poolIds, accessLevel));
        Map<String, Set<Id>> accountIdsByNpi = selector.findAccountIdsByNpis(npis, accessLevel);

        Map<Id, String> exactNameById = new Map<Id, String>();
        Map<Id, String> coreNameById = new Map<Id, String>();
        for (Account candidate : accountsById.values()) {
            exactNameById.put(candidate.Id, PRM_DuplicateMatchNormalizer.normalizeExactName(candidate.Name));
            coreNameById.put(candidate.Id, PRM_DuplicateMatchNormalizer.normalizeCoreName(candidate.Name));
        }

        List<ClassificationResult> results = new List<ClassificationResult>();
        for (RowInput row : rows) {
            ClassificationResult result = new ClassificationResult();
            result.row = row;
            result.identifiersByAccountId = identifiersByAccountId;
            Set<Id> sameNpiIds = accountIdsByNpi.get(row.npi) ?? new Set<Id>();
            for (Id accountId : accountIdsByTaxId.get(row.taxId) ?? new Set<Id>()) {
                Account candidate = accountsById.get(accountId);
                if (candidate != null) {
                    classifyCandidate(result, candidate, exactNameById.get(accountId), coreNameById.get(accountId), sameNpiIds.contains(accountId));
                }
            }
            result.confirmed.sort();
            result.probable.sort();
            results.add(result);
        }
        return results;
    }

    private static void classifyCandidate(ClassificationResult result, Account candidate, String candidateExact, String candidateCore, Boolean sameNpi) {
        RowInput row = result.row;
        String sourceSystemName = PRM_DuplicateMatchNormalizer.getSourceSystemNamePart(candidate.HealthCloudGA__SourceSystemId__c, row.taxId);
        Boolean sourceSystemMatch = sourceSystemName != null && PRM_DuplicateMatchNormalizer.normalizeExactName(sourceSystemName) == row.exactName;
        if (row.exactName == candidateExact || sourceSystemMatch) {
            RankedCandidate ranked = new RankedCandidate(candidate, 100, sameNpi);
            ranked.matchedSourceSystemName = row.exactName != candidateExact;
            result.confirmed.add(ranked);
            return;
        }
        Integer similarity = PRM_DuplicateMatchNormalizer.scoreIfSimilar(row.coreName, candidateCore);
        if (similarity != null) {
            RankedCandidate ranked = new RankedCandidate(candidate, similarity, sameNpi);
            ranked.matchedCore = row.coreName == candidateCore;
            result.probable.add(ranked);
            return;
        }
        if (sameNpi) {
            result.differentIds.add(candidate.Id);
            result.differentSimilarityById.put(candidate.Id, PRM_DuplicateMatchNormalizer.calculateSimilarity(row.coreName, candidateCore));
        }
    }

    private static List<ScoredAccount> scoreDifferentAccounts(ClassificationResult result, System.AccessLevel accessLevel) {
        List<ScoredAccount> scored = new List<ScoredAccount>();
        for (Account account : selector.findVendorAccountsByIds(result.differentIds, accessLevel)) {
            Integer similarity = result.differentSimilarityById.get(account.Id);
            scored.add(new ScoredAccount(account, similarity == null ? 0 : similarity));
        }
        scored.sort();
        return scored;
    }

    private static Boolean isAfterScoreCursor(ScoredAccount scoredAccount, Integer afterSimilarity, String afterName, Id afterId) {
        if (afterId == null) {
            return true;
        }
        Integer cursorScore = afterSimilarity == null ? 0 : afterSimilarity;
        if (scoredAccount.similarity != cursorScore) {
            return scoredAccount.similarity < cursorScore;
        }
        String name = scoredAccount.account.Name == null ? '' : scoredAccount.account.Name;
        String cursorName = afterName == null ? '' : afterName;
        if (name != cursorName) {
            return name > cursorName;
        }
        return scoredAccount.account.Id > afterId;
    }

    /** Modal order: higher name score first, then name, then Id. */
    private class ScoredAccount implements Comparable {
        public Account account;
        public Integer similarity;

        public ScoredAccount(Account account, Integer similarity) {
            this.account = account;
            this.similarity = similarity;
        }

        public Integer compareTo(Object other) {
            ScoredAccount that = (ScoredAccount) other;
            if (similarity != that.similarity) {
                return similarity > that.similarity ? -1 : 1;
            }
            String thisName = account.Name == null ? '' : account.Name;
            String thatName = that.account.Name == null ? '' : that.account.Name;
            if (thisName != thatName) {
                return thisName < thatName ? -1 : 1;
            }
            String thisId = String.valueOf(account.Id);
            String thatId = String.valueOf(that.account.Id);
            return thisId == thatId ? 0 : (thisId < thatId ? -1 : 1);
        }
    }

    private static Map<Id, Candidate> buildCandidates(List<RankedCandidate> ranked, ClassificationResult result, Map<Id, Account> displayById, System.AccessLevel accessLevel) {
        Map<Id, Candidate> candidatesById = new Map<Id, Candidate>();
        if (ranked.isEmpty()) {
            return candidatesById;
        }
        Set<Id> accountIds = new Set<Id>();
        for (RankedCandidate entry : ranked) {
            accountIds.add(entry.account.Id);
        }
        if (displayById == null) {
            displayById = new Map<Id, Account>(selector.findVendorAccountsByIds(accountIds, accessLevel));
        }
        Map<Id, Boolean> facilityPncById = result.row.isPnc ? new PRM_RecordQueryServiceUtils().getAccountPncFromFacilities(accountIds) : new Map<Id, Boolean>();
        for (RankedCandidate entry : ranked) {
            Account display = displayById.get(entry.account.Id);
            if (display != null) {
                candidatesById.put(display.Id, buildCandidate(entry, display, result, facilityPncById.get(display.Id) == true));
            }
        }
        return candidatesById;
    }

    private static Candidate buildCandidate(RankedCandidate entry, Account display, ClassificationResult result, Boolean facilityPnc) {
        Candidate candidate = new Candidate();
        candidate.recordId = display.Id;
        candidate.name = display.Name;
        candidate.sameNpi = entry.sameNpi;
        candidate.similarityPercent = entry.similarity;
        candidate.classification = resolveClassification(entry, result);
        candidate.reasons = buildReasons(entry, candidate.classification);
        candidate.isTerminated = isTerminated(display);
        candidate.display = new Map<String, Object>{
            'vendorNumber' => display.PRM_IdentifierVendor__r?.Name,
            'taxId' => result.row.taxId,
            'status' => getStatusLabel(display),
            'participationStatus' => display.PRM_ParticipationStatus__c,
            'effectiveFrom' => display.PRM_EffectiveFrom__c,
            'createdByName' => display.CreatedBy?.Name,
            'createdDate' => display.CreatedDate,
            'sourceSystemId' => display.HealthCloudGA__SourceSystemId__c,
            'doingBusinessAs' => display.PRM_DoingBusinessAsName__c
        };
        Id tinId = selectTinId(result.identifiersByAccountId.get(display.Id), result.row.isPnc);
        candidate.notReusableReason = resolveNotReusableReason(display, tinId, result.row.isPnc, facilityPnc);
        candidate.canUseExisting = candidate.notReusableReason == null;
        candidate.reuseType = candidate.canUseExisting ? REUSE_STANDARD : REUSE_UNAVAILABLE;
        if (candidate.canUseExisting) {
            candidate.selectionPayload = buildSelectionPayload(display, tinId, result.row.isPnc, facilityPnc);
        }
        return candidate;
    }

    private static String resolveClassification(RankedCandidate entry, ClassificationResult result) {
        for (RankedCandidate confirmed : result.confirmed) {
            if (confirmed === entry) {
                return CLASS_CONFIRMED;
            }
        }
        for (RankedCandidate probable : result.probable) {
            if (probable === entry) {
                return CLASS_PROBABLE;
            }
        }
        return CLASS_DIFFERENT;
    }

    private static List<String> buildReasons(RankedCandidate entry, String classification) {
        List<String> reasons = new List<String>{ 'Same Tax ID' };
        if (classification == CLASS_CONFIRMED) {
            reasons.add(entry.matchedSourceSystemName ? 'Same name as originally registered' : 'Same legal name after normalization');
        } else if (classification == CLASS_PROBABLE) {
            reasons.add(entry.matchedCore ? 'Names match without the legal suffix' : 'Name is ' + entry.similarity + '% similar');
        }
        reasons.add(entry.sameNpi ? 'Same NPI' : 'NPI differs');
        return reasons;
    }

    private static String resolveNotReusableReason(Account display, Id tinId, Boolean isPnc, Boolean facilityPnc) {
        if (isTerminated(display)) {
            return REASON_TERMINATED;
        }
        if (!display.IsActive && display.PRM_EffectiveTo__c != null) {
            return REASON_NOT_SELECTABLE;
        }
        if (tinId == null) {
            return REASON_NO_TIN;
        }
        if (isPnc && !facilityPnc) {
            return REASON_NOT_PNC;
        }
        return null;
    }

    /**
     * Mirrors the type-ahead TINID rule for the current flow: PRM_OmniUtils.getIdentifierMap (non-PNC)
     * or PRM_RecordQueryServiceUtils.getAccountForIdentifier (PNC). Prefers active, then latest effective from.
     */
    private static Id selectTinId(List<Identifier> identifiers, Boolean isPnc) {
        Identifier best;
        for (Identifier identifier : identifiers ?? new List<Identifier>()) {
            Boolean qualifies = isPnc
                ? (identifier.PRM_Active__c && identifier.PRM_EffectiveFrom__c != null)
                    || (!identifier.PRM_Active__c && (identifier.PRM_EffectiveTo__c == null || identifier.PRM_EffectiveTo__c < Date.today()))
                : (identifier.PRM_Active__c && identifier.PRM_EffectiveFrom__c != null)
                    || (!identifier.PRM_Active__c && identifier.PRM_EffectiveTo__c == null);
            if (qualifies && (best == null || isPreferredIdentifier(identifier, best))) {
                best = identifier;
            }
        }
        return best?.Id;
    }

    private static Boolean isPreferredIdentifier(Identifier candidate, Identifier current) {
        if (candidate.PRM_Active__c != current.PRM_Active__c) {
            return candidate.PRM_Active__c;
        }
        Date candidateFrom = candidate.PRM_EffectiveFrom__c;
        Date currentFrom = current.PRM_EffectiveFrom__c;
        return candidateFrom != null && (currentFrom == null || candidateFrom > currentFrom);
    }

    private static Map<String, Object> buildSelectionPayload(Account display, Id tinId, Boolean isPnc, Boolean facilityPnc) {
        Map<String, Object> payload = new Map<String, Object>{
            'GroupTypeAhead' => display.Name,
            'AccountName' => display.Name,
            'ExistingGroupId' => display.Id,
            'TINID' => tinId,
            'CaseManagerId' => display.PRM_CaseManager__c,
            'CaseManagerNumber' => display.PRM_CaseManager__r?.Name,
            'PNC' => isPnc ? facilityPnc : display.PRM_PNC__c,
            'Pending' => display.PRM_Pending__c,
            'IsActive' => display.IsActive
        };
        if (!isPnc) {
            payload.put('ExistingGroupIsActive', display.IsActive);
            payload.put('ExistingGroupEffFrom', display.PRM_EffectiveFrom__c);
        }
        return payload;
    }

    private static List<Candidate> collectCandidates(List<RankedCandidate> ranked, Map<Id, Candidate> candidatesById) {
        List<Candidate> candidates = new List<Candidate>();
        for (RankedCandidate entry : ranked) {
            Candidate candidate = candidatesById.get(entry.account.Id);
            if (candidate != null) {
                candidates.add(candidate);
            }
        }
        return candidates;
    }

    /**
     * @param account Vendor Account
     * @return True when not Active, not Pending and not an error record (same rule as PRM_ExistingAccountService)
     */
    public static Boolean isTerminated(Account account) {
        return !account.IsActive && !account.PRM_Pending__c && !account.PRM_IsErrorRecord__c;
    }

    private static Integer getStatusRank(Account account) {
        return account.IsActive ? 0 : (account.PRM_Pending__c ? 1 : 2);
    }

    private static String getStatusLabel(Account account) {
        if (account.IsActive) {
            return 'Active';
        }
        if (account.PRM_Pending__c) {
            return 'Pending';
        }
        return isTerminated(account) ? 'Terminated' : 'Inactive';
    }

    /**
     * Logs through PRM_ExceptionLogger without the OmniScript payload.
     */
    public static void logError(String processName, Exception ex, Integer rowNumber, String sourceFlow) {
        PRM_ExceptionLogger.logException(
            processName, '', 'Error', ex.getStackTraceString(), ex.getMessage(), ex.getTypeName(),
            ex.getLineNumber(), '', ex.getMessage(), 'Salesforce', '',
            JSON.serialize(new Map<String, Object>{ 'rowNumber' => rowNumber, 'sourceFlow' => sourceFlow })
        );
    }
}
