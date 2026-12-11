/**
 * @ClassName   : PRM_DuplicateMatchServiceTest
 * @Description : Tests for PRM_DuplicateMatchService, PRM_DuplicateSubmitGuard and PRM_DuplicateCandidateSelector.
 *                One Tax ID pool covers Confirmed, Probable, Terminated, Different, Source System ID,
 *                no-current-TIN and Administrative collision cases.
 */
@IsTest
private class PRM_DuplicateMatchServiceTest {

    private static final String TAX_ID = '111111111';
    private static final String NPI = '2222222222';
    private static final String OTHER_NPI = '9999999999';

    @TestSetup
    static void setupData() {
        IndividualApplication caseManager = PRM_TestDataFactory.createCaseManager('Re-Credentialing');
        insert caseManager;

        Account abcLlc = buildVendor('ABC Health LLC', caseManager.Id);
        Account abcInc = buildVendor('ABC Health Inc', caseManager.Id);
        Account terminated = buildVendor('ABC Healthy LLC', caseManager.Id);
        terminated.IsActive = false;
        terminated.PRM_EffectiveTo__c = Date.today().addDays(-1);
        Account zeta = buildVendor('Zeta Orthopedics', caseManager.Id);
        Account renamed = buildVendor('Renamed Group', caseManager.Id);
        renamed.HealthCloudGA__SourceSystemId__c = TAX_ID + '-Original Name LLC';
        Account gamma = buildVendor('Gamma Care LLC', caseManager.Id);
        Account admin = buildVendor('Admin Group', caseManager.Id);
        admin.PRM_ParticipationStatus__c = PRM_GlobalConstant.Administrative;
        admin.HealthCloudGA__SourceSystemId__c = TAX_ID + '-Admin Group';
        List<Account> vendors = new List<Account>{ abcLlc, abcInc, terminated, zeta, renamed, gamma, admin };
        insert vendors;

        List<Identifier> identifiers = new List<Identifier>();
        for (Account vendor : vendors) {
            Identifier ein = new Identifier(IdValue = TAX_ID, ParentRecordId = vendor.Id, PRM_Type__c = PRM_GlobalConstant.EIN, PRM_Active__c = true, PRM_EffectiveFrom__c = Date.today().addDays(-30), PRM_CaseManager__c = caseManager.Id, PRM_IsErrorRecord__c = false);
            if (vendor.Id == gamma.Id) {
                ein.PRM_Active__c = false;
                ein.PRM_EffectiveFrom__c = Date.today().addDays(-60);
                ein.PRM_EffectiveTo__c = Date.today().addDays(-1);
            }
            identifiers.add(ein);
        }
        insert identifiers;

        HealthcareProviderNpi npiRecord = PRM_TestDataFactory.createHealthcareProviderNpi(zeta.Id, caseManager.Id, NPI, 'Organization');
        Schema.Location location = PRM_TestDataFactory.createLocation(true);
        Id facilityRecordTypeId = Schema.SObjectType.HealthcareFacility.getRecordTypeInfosByDeveloperName().get('PRM_PracticeLocation').getRecordTypeId();
        insert new List<HealthcareFacility>{
            new HealthcareFacility(Name = 'ABC Facility', AccountId = abcLlc.Id, LocationId = location.Id, PRM_NpiId__c = npiRecord.Id, PRM_IsErrorRecord__c = false, RecordTypeId = facilityRecordTypeId, PRM_Active__c = true, PRM_PNC__c = false, PRM_CaseManager__c = caseManager.Id),
            new HealthcareFacility(Name = 'Zeta Facility', AccountId = zeta.Id, LocationId = location.Id, PRM_NpiId__c = npiRecord.Id, PRM_IsErrorRecord__c = false, RecordTypeId = facilityRecordTypeId, PRM_Active__c = true, PRM_PNC__c = false, PRM_CaseManager__c = caseManager.Id)
        };
    }

    private static Account buildVendor(String name, Id caseManagerId) {
        return new Account(Name = name, RecordTypeId = PRM_GlobalConstant.RECTYPEID_VENDOR, PRM_CaseManager__c = caseManagerId, IsActive = true, PRM_ParticipationStatus__c = PRM_GlobalConstant.PC_PARTICIPATING, PRM_PNC__c = false, PRM_EffectiveFrom__c = Date.today().addDays(-30), PRM_IsErrorRecord__c = false, PRM_Pending__c = false);
    }

    private static PRM_DuplicateMatchService.MatchRequest buildRequest(String name, Boolean isPnc) {
        PRM_DuplicateMatchService.MatchRequest request = new PRM_DuplicateMatchService.MatchRequest();
        request.taxId = TAX_ID;
        request.npi = NPI;
        request.name = name;
        request.isPnc = isPnc;
        request.rowNumber = 1;
        request.sourceFlow = 'PAR';
        return request;
    }

    private static Map<String, Object> buildGroupRow(String name, String npi) {
        return new Map<String, Object>{
            'GroupTaxId' => TAX_ID,
            'GroupNPI' => npi,
            'GroupTypeAhead-Block' => new Map<String, Object>{ 'GroupTypeAhead' => name }
        };
    }

    private static Map<String, Object> runGuard(Object groupInformation) {
        Map<String, Object> args = new Map<String, Object>{
            'input' => new Map<String, Object>{ 'PractionerGroup' => new Map<String, Object>{ 'GroupInformation' => groupInformation } },
            'output' => new Map<String, Object>(),
            'options' => new Map<String, Object>()
        };
        return (Map<String, Object>) new PRM_DuplicateMatchService().call(PRM_DuplicateMatchService.ACTION_CHECK_DUPLICATE_GROUPS, args);
    }

    private static Map<String, Object> buildReview(String reason, String comment) {
        return new Map<String, Object>{ 'decision' => PRM_DuplicateSubmitGuard.DECISION_NOT_DUPLICATE, 'reason' => reason, 'comment' => comment };
    }

    private static Map<String, Object> buildReviewedRow(String reason, String comment) {
        PRM_DuplicateMatchService.MatchResponse screen = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health PLLC', false));
        Map<String, Object> groupRow = buildGroupRow('ABC Health PLLC', NPI);
        groupRow.put('SimilarGroups', new Map<String, Object>{
            'requestFingerprint' => screen.requestFingerprint,
            'probableFingerprint' => screen.probableFingerprint,
            'review' => buildReview(reason, comment)
        });
        return groupRow;
    }

    private static Id accountIdByName(String name) {
        return [SELECT Id FROM Account WHERE Name = :name LIMIT 1].Id;
    }

    @IsTest
    static void findSimilarReturnsConfirmedForSameNormalizedName() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('abc health, llc', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CONFIRMED, response.status, 'Same normalized name should be Confirmed');
        Assert.areEqual(1, response.confirmed.size(), 'Exactly one Confirmed group expected');
        PRM_DuplicateMatchService.Candidate confirmed = response.confirmed[0];
        Assert.areEqual('ABC Health LLC', confirmed.name, 'Confirmed group should be ABC Health LLC');
        Assert.isTrue(confirmed.sameNpi, 'ABC Health LLC is linked to the entered NPI');
        Assert.isTrue(confirmed.canUseExisting, 'An active group with a current EIN should be reusable');
        Assert.areEqual(PRM_DuplicateMatchService.REUSE_STANDARD, confirmed.reuseType, 'Reusable group should be Standard');
        Assert.areEqual(confirmed.recordId, confirmed.selectionPayload.get('ExistingGroupId'), 'Payload should carry the group Id');
        Assert.isNotNull(confirmed.selectionPayload.get('TINID'), 'Payload should carry the current EIN Identifier');
        Assert.areEqual(true, confirmed.selectionPayload.get('ExistingGroupIsActive'), 'Non-PNC payload should carry ExistingGroupIsActive');
        Assert.areEqual(1, response.differentCount, 'Zeta Orthopedics shares the NPI with a different name');
        Assert.isNotNull(response.requestFingerprint, 'Request fingerprint should be returned');
    }

    @IsTest
    static void findSimilarReturnsProbableForSuffixAndFuzzyMatches() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health PLLC', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_PROBABLE, response.status, 'Suffix-only difference should be Probable');
        Assert.areEqual(0, response.confirmed.size(), 'No exact match expected');
        Assert.areEqual(3, response.probableTotalCount, 'ABC Health LLC, ABC Health Inc and ABC Healthy LLC are Probable');
        Assert.areEqual('ABC Health LLC', response.probable[0].name, 'Same-NPI candidate should rank first');
        Assert.areEqual(100, response.probable[1].similarityPercent, 'Equal cores should score 100');
        Assert.isTrue(String.isNotBlank(response.probableFingerprint), 'Probable fingerprint should be returned');
    }

    @IsTest
    static void findSimilarShowsTerminatedGroupAsNotReusable() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Healthy LLC', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CONFIRMED, response.status, 'A terminated exact match is still Confirmed');
        PRM_DuplicateMatchService.Candidate terminated = response.confirmed[0];
        Assert.isTrue(terminated.isTerminated, 'Inactive, not pending and not error is terminated');
        Assert.isFalse(terminated.canUseExisting, 'Terminated groups cannot be reused');
        Assert.areEqual(PRM_DuplicateMatchService.REASON_TERMINATED, terminated.notReusableReason, 'Terminated label expected');
        Assert.isNull(terminated.selectionPayload, 'No payload for a non-reusable group');
        Assert.areEqual('Terminated', terminated.display.get('status'), 'Status label should be Terminated');
    }

    @IsTest
    static void findSimilarMatchesOriginalRegisteredName() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('Original Name, LLC', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CONFIRMED, response.status, 'Source System ID name part should confirm');
        Assert.areEqual('Renamed Group', response.confirmed[0].name, 'Renamed group should be found');
        Assert.isTrue(response.confirmed[0].reasons.contains('Same name as originally registered'), 'Reason should explain the original-name match');
    }

    @IsTest
    static void findSimilarFlagsGroupWithoutCurrentTaxIdRecord() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('Gamma Care LLC', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CONFIRMED, response.status, 'Expired EIN still places the group in the pool');
        Assert.isFalse(response.confirmed[0].canUseExisting, 'No current EIN means no reuse');
        Assert.areEqual(PRM_DuplicateMatchService.REASON_NO_TIN, response.confirmed[0].notReusableReason, 'No current Tax ID reason expected');
    }

    @IsTest
    static void findSimilarExcludesAdministrativeGroups() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('Admin Group', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CLEAR, response.status, 'Administrative groups are excluded like the type-ahead');
    }

    @IsTest
    static void findSimilarBlocksReuseInPncFlowWithoutPncFacility() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health LLC', true));
        Test.stopTest();

        Assert.isFalse(response.confirmed[0].canUseExisting, 'PNC flow requires a PNC facility');
        Assert.areEqual(PRM_DuplicateMatchService.REASON_NOT_PNC, response.confirmed[0].notReusableReason, 'PNC reason expected');
    }

    @IsTest
    static void findSimilarBuildsPncPayloadWhenFacilityIsPnc() {
        HealthcareFacility facility = [SELECT Id FROM HealthcareFacility WHERE Name = 'ABC Facility' LIMIT 1];
        facility.PRM_PNC__c = true;
        update facility;

        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health LLC', true));
        Test.stopTest();

        PRM_DuplicateMatchService.Candidate confirmed = response.confirmed[0];
        Assert.isTrue(confirmed.canUseExisting, 'PNC facility makes the group reusable in the PNC flow');
        Assert.areEqual(true, confirmed.selectionPayload.get('PNC'), 'PNC payload should carry facility-derived PNC');
        Assert.isFalse(confirmed.selectionPayload.containsKey('ExistingGroupIsActive'), 'PNC payload matches the PNC type-ahead shape');
    }

    @IsTest
    static void findSimilarReturnsClearWithDifferentCount() {
        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('Totally Unrelated Clinic', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_CLEAR, response.status, 'No similar names expected');
        Assert.areEqual(2, response.differentCount, 'ABC Health LLC and Zeta share the NPI');
        Assert.areEqual('', response.probableFingerprint, 'No Probable candidates gives an empty fingerprint');
    }

    @IsTest
    static void findSimilarRejectsInvalidInput() {
        PRM_DuplicateMatchService.MatchRequest request = buildRequest('ABC Health LLC', false);
        request.npi = '123';

        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(request);
        PRM_DuplicateMatchService.MatchResponse nullResponse = PRM_DuplicateMatchService.findSimilar(null);
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_ERROR, response.status, 'Short NPI should be rejected');
        Assert.areEqual(PRM_DuplicateMatchService.STATUS_ERROR, nullResponse.status, 'Null request should be rejected');
    }

    @IsTest
    static void findSimilarReturnsErrorWhenQueryFails() {
        PRM_DuplicateMatchService.selector = new FailingSelector();

        Test.startTest();
        PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health LLC', false));
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_ERROR, response.status, 'Failure should return error status');
        Assert.isTrue(response.confirmed.isEmpty(), 'No partial results on failure');
    }

    @IsTest
    static void viewDifferentAccountsPagesByKeyset() {
        PRM_DuplicateMatchService.RelatedRequest request = new PRM_DuplicateMatchService.RelatedRequest();
        request.taxId = TAX_ID;
        request.npi = NPI;
        request.name = 'Totally Unrelated Clinic';
        request.isPnc = false;
        request.pageSize = 1;

        Test.startTest();
        PRM_DuplicateMatchService.RelatedPage firstPage = PRM_DuplicateMatchService.viewDifferentAccounts(request);
        request.afterName = firstPage.nextAfterName;
        request.afterId = firstPage.nextAfterId;
        request.afterSimilarity = firstPage.nextAfterSimilarity;
        PRM_DuplicateMatchService.RelatedPage secondPage = PRM_DuplicateMatchService.viewDifferentAccounts(request);
        Test.stopTest();

        Assert.areEqual(1, firstPage.records.size(), 'First page should hold one row');
        Assert.isTrue(firstPage.hasMore, 'A second page should exist');
        Assert.areEqual('Zeta Orthopedics', firstPage.records[0].name, 'Higher name score comes first');
        Assert.areEqual(17, firstPage.records[0].similarityPercent, 'Zeta scores 17 against the entered name');
        Assert.areEqual(PRM_DuplicateMatchService.CLASS_DIFFERENT, firstPage.records[0].classification, 'Rows are Different');
        Assert.areEqual('ABC Health LLC', secondPage.records[0].name, 'Second page continues after the score cursor');
        Assert.areEqual(6, secondPage.records[0].similarityPercent, 'ABC Health scores 6 against the entered name');
        Assert.isFalse(secondPage.hasMore, 'No third page');
    }

    @IsTest
    static void viewDifferentAccountsRejectsInvalidInput() {
        Test.startTest();
        PRM_DuplicateMatchService.RelatedPage page = PRM_DuplicateMatchService.viewDifferentAccounts(new PRM_DuplicateMatchService.RelatedRequest());
        Test.stopTest();

        Assert.areEqual(PRM_DuplicateMatchService.STATUS_ERROR, page.status, 'Blank request should be rejected');
    }

    @IsTest
    static void guardAllowsNewUniqueGroup() {
        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ buildGroupRow('Brand New Pediatrics', NPI) });
        Test.stopTest();

        Assert.areEqual(true, result.get('success'), 'A unique group should pass');
        Assert.areEqual(false, result.get('blocked'), 'Nothing to block');
    }

    @IsTest
    static void guardBlocksConfirmedDuplicate() {
        Test.startTest();
        Map<String, Object> result = runGuard(buildGroupRow('ABC HEALTH LLC', OTHER_NPI));
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'Confirmed duplicate should block, even with a different NPI');
        Assert.isTrue(((String) result.get('errorMessage')).contains('already exists'), 'Message should explain the duplicate');
        Assert.isTrue(((Map<String, Object>) result.get('blockedRows')).containsKey('1'), 'Row 1 should be blocked');
    }

    @IsTest
    static void guardBlocksTerminatedExactMatch() {
        Test.startTest();
        Map<String, Object> result = runGuard(buildGroupRow('ABC Healthy LLC', NPI));
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'A terminated exact match still blocks');
    }

    @IsTest
    static void guardBlocksUnreviewedProbable() {
        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ buildGroupRow('ABC Health PLLC', NPI) });
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'Unreviewed Probable should block');
        Assert.isTrue(((String) result.get('errorMessage')).contains('review the Similar groups'), 'Message should send the specialist back to review');
    }

    @IsTest
    static void guardAllowsCurrentNotDuplicateReview() {
        PRM_DuplicateMatchService.MatchResponse screen = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health PLLC', false));
        Map<String, Object> groupRow = buildGroupRow('ABC Health PLLC', NPI);
        groupRow.put('SimilarGroups', new Map<String, Object>{
            'requestFingerprint' => screen.requestFingerprint,
            'probableFingerprint' => screen.probableFingerprint,
            'review' => buildReview('Different legal entity under the same Tax ID', '')
        });

        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ groupRow });
        Test.stopTest();

        Assert.areEqual(true, result.get('success'), 'A current review should pass');
    }

    @IsTest
    static void guardBlocksStaleReview() {
        PRM_DuplicateMatchService.MatchResponse screen = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health PLLC', false));
        Map<String, Object> groupRow = buildGroupRow('ABC Health PLLC', NPI);
        groupRow.put('SimilarGroups', new Map<String, Object>{
            'requestFingerprint' => screen.requestFingerprint,
            'probableFingerprint' => 'stale',
            'review' => buildReview('Different legal entity under the same Tax ID', '')
        });

        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ groupRow });
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'A stale Probable fingerprint should block');
    }

    @IsTest
    static void guardBlocksReviewWithUnknownReason() {
        PRM_DuplicateMatchService.MatchResponse screen = PRM_DuplicateMatchService.findSimilar(buildRequest('ABC Health PLLC', false));
        Map<String, Object> groupRow = buildGroupRow('ABC Health PLLC', NPI);
        groupRow.put('SimilarGroups', new Map<String, Object>{
            'requestFingerprint' => screen.requestFingerprint,
            'probableFingerprint' => screen.probableFingerprint,
            'review' => buildReview('Because', '')
        });

        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ groupRow });
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'Only allowed reasons are accepted');
    }

    @IsTest
    static void guardRequiresCommentWhenReasonIsOther() {
        Map<String, Object> withoutComment = buildReviewedRow(PRM_DuplicateSubmitGuard.REASON_OTHER, ' ');
        Map<String, Object> withComment = buildReviewedRow(PRM_DuplicateSubmitGuard.REASON_OTHER, 'Separate clinic under a shared parent');

        Test.startTest();
        Map<String, Object> blockedResult = runGuard(new List<Object>{ withoutComment });
        Map<String, Object> allowedResult = runGuard(new List<Object>{ withComment });
        Test.stopTest();

        Assert.areEqual(true, blockedResult.get('blocked'), 'Other without a comment should block');
        Assert.areEqual(true, allowedResult.get('success'), 'Other with a comment should pass');
    }

    @IsTest
    static void guardBlocksDuplicateRowsInSameSubmission() {
        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ buildGroupRow('Brand New Pediatrics', NPI), buildGroupRow('brand new pediatrics.', OTHER_NPI) });
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'Two rows with the same Tax ID and name should block');
        Assert.isTrue(((String) result.get('errorMessage')).contains('Groups 1 and 2'), 'Message should name both rows');
    }

    @IsTest
    static void guardBlocksSourceSystemIdCollisionOutsidePool() {
        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ buildGroupRow('Admin Group', NPI) });
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'An Administrative group holding the same key should block');
        Assert.isTrue(((String) result.get('errorMessage')).contains('Contact your administrator'), 'Collision message expected');
    }

    @IsTest
    static void guardBlocksInvalidRowAndSkipsExistingGroupRows() {
        Map<String, Object> reuseRow = buildGroupRow('ABC Health LLC', NPI);
        ((Map<String, Object>) reuseRow.get('GroupTypeAhead-Block')).put('ExistingGroupId', accountIdByName('ABC Health LLC'));
        Map<String, Object> invalidRow = buildGroupRow('Brand New Pediatrics', '12');
        Map<String, Object> flatRow = new Map<String, Object>{ 'GroupTaxId' => TAX_ID, 'GroupNPI' => NPI, 'GroupTypeAhead' => 'ABC Health LLC' };

        Test.startTest();
        Map<String, Object> result = runGuard(new List<Object>{ reuseRow, invalidRow, flatRow });
        Test.stopTest();

        Map<String, Object> blockedRows = (Map<String, Object>) result.get('blockedRows');
        Assert.isFalse(blockedRows.containsKey('1'), 'A row reusing an existing group is skipped');
        Assert.isTrue(blockedRows.containsKey('2'), 'A row without a valid NPI is blocked');
        Assert.isTrue(((String) blockedRows.get('3')).contains('already exists'), 'A row-level name is still read as a fallback');
    }

    @IsTest
    static void guardHandlesTwoHundredRowsWithBoundedQueries() {
        List<Object> rows = new List<Object>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(buildGroupRow('Bulk Clinic Number ' + i, NPI));
        }

        Test.startTest();
        Map<String, Object> result = runGuard(rows);
        Integer queriesUsed = Limits.getQueries();
        Test.stopTest();

        Assert.areEqual(true, result.get('success'), 'Unique rows should pass');
        Assert.isTrue(queriesUsed <= 6, 'Guard should use a fixed number of queries, used ' + queriesUsed);
    }

    @IsTest
    static void guardBlocksOnTechnicalFailure() {
        PRM_DuplicateMatchService.selector = new FailingSelector();

        Test.startTest();
        Map<String, Object> result = runGuard(buildGroupRow('Brand New Pediatrics', NPI));
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'A failed check must block, never allow');
        Assert.areEqual(true, result.get('technicalFailure'), 'Failure should be flagged as technical');
    }

    @IsTest
    static void callBlocksUnknownAction() {
        Test.startTest();
        Map<String, Object> result = (Map<String, Object>) new PRM_DuplicateMatchService().call('somethingElse', new Map<String, Object>());
        Test.stopTest();

        Assert.areEqual(true, result.get('blocked'), 'Unknown actions should fail closed');
    }

    private class FailingSelector extends PRM_DuplicateCandidateSelector {
        public override List<Identifier> findEinIdentifiersByTaxIds(Set<String> taxIds, System.AccessLevel accessLevel) {
            throw new SimulatedFailureException('Simulated query failure');
        }

        public override Map<String, Id> findAccountIdsBySourceSystemIds(Set<String> sourceSystemIds) {
            throw new SimulatedFailureException('Simulated query failure');
        }
    }

    private class SimulatedFailureException extends Exception {}
}
