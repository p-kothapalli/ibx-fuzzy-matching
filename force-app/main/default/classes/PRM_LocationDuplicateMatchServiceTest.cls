/**
 * @ClassName   : PRM_LocationDuplicateMatchServiceTest
 * @Description : Confirmed, Probable and house-gate coverage for the practice-location duplicate check.
 */
@IsTest
private class PRM_LocationDuplicateMatchServiceTest {

    private static final String NPI = '1578511010';

    @TestSetup
    static void setupData() {
        IndividualApplication caseManager = PRM_TestDataFactory.createCaseManager('Re-Credentialing');
        insert caseManager;
        Account groupAccount = new Account(
            Name = 'Meridian Surgical Associates',
            RecordTypeId = PRM_GlobalConstant.RECTYPEID_VENDOR,
            PRM_CaseManager__c = caseManager.Id,
            IsActive = true,
            PRM_ParticipationStatus__c = PRM_GlobalConstant.PC_PARTICIPATING,
            PRM_PNC__c = false,
            PRM_EffectiveFrom__c = Date.today().addDays(-30),
            PRM_IsErrorRecord__c = false,
            PRM_Pending__c = false
        );
        insert groupAccount;
        HealthcareProviderNpi npi = PRM_TestDataFactory.createHealthcareProviderNpi(groupAccount.Id, caseManager.Id, NPI, 'Organization');
        Id recordTypeId = Schema.SObjectType.HealthcareFacility.getRecordTypeInfosByDeveloperName().get('PRM_PracticeLocation').getRecordTypeId();
        List<HealthcareFacility> facilities = new List<HealthcareFacility>();
        List<Schema.Address> addresses = new List<Schema.Address>();
        List<String> lines = new List<String>{ '1945 Corlies Ave', '1945 Corlies Ave', '500 W Lancaster Ave' };
        List<String> line2s = new List<String>{ null, 'Ste 453', null };
        List<String> cities = new List<String>{ 'Neptune', 'Neptune', 'Wayne' };
        List<String> states = new List<String>{ 'NJ', 'NJ', 'PA' };
        List<String> zips = new List<String>{ '07753', '07753', '19087' };
        for (Integer i = 0; i < lines.size(); i++) {
            Schema.Location location = new Schema.Location(
                Name = 'Loc Dup ' + i,
                LocationType = 'Store',
                PRM_EffectiveFrom__c = Date.today()
            );
            insert location;
            Schema.Address addr = new Schema.Address(
                ParentId = location.Id,
                LocationType = 'Plant',
                PRM_AddressType__c = i == 0 ? 'Primary;Mailing' : 'Primary',
                PRM_Active__c = true,
                PRM_IsErrorRecord__c = false,
                PRM_EffectiveFrom__c = Date.today().addDays(-1),
                PRM_AddressLine1__c = lines[i],
                PRM_AddressLine2__c = line2s[i],
                PRM_City__c = cities[i],
                PRM_State__c = states[i],
                PRM_StateCounty__c = states[i] == 'NJ' ? 'New Jersey' : 'Pennsylvania',
                PRM_Zip__c = zips[i],
                PRM_CaseManager__c = caseManager.Id
            );
            insert addr;
            addresses.add(addr);
            facilities.add(new HealthcareFacility(
                Name = 'Location ' + i,
                AccountId = groupAccount.Id,
                LocationId = location.Id,
                PRM_NpiId__c = npi.Id,
                PRM_MainAddress__c = addr.Id,
                PRM_IsErrorRecord__c = false,
                PRM_IsDelegated__c = false,
                RecordTypeId = recordTypeId,
                PRM_Active__c = true,
                PRM_Pending__c = false,
                PRM_Primary__c = i == 0,
                PRM_CaseManager__c = caseManager.Id
            ));
        }
        insert facilities;
    }

    @IsTest
    static void avenueMatchesTheStoredAbbreviationAndBlocks() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        Integer dmlBefore = Limits.getDmlStatements();

        PRM_LocationDuplicateMatchService.LocationMatchResponse response = PRM_LocationDuplicateMatchService.findSimilarLocations(
            request(groupAccount.Id, '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753')
        );

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_CONFIRMED, response.status);
        System.assertEquals(true, response.blocksNext);
        System.assertEquals(1, response.confirmed.size());
        System.assertEquals(100, response.confirmed[0].matchPercent);
        System.assertEquals(true, response.confirmed[0].canUseExisting);
        System.assertEquals(1, response.probable.size());
        System.assertEquals(false, response.probable[0].canUseExisting);
        System.assertEquals(dmlBefore, Limits.getDmlStatements());
    }

    @IsTest
    static void differentHouseNumberDoesNotConfirm() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];

        PRM_LocationDuplicateMatchService.LocationMatchResponse response = PRM_LocationDuplicateMatchService.findSimilarLocations(
            request(groupAccount.Id, '600 W Lancaster Avenue', null, 'Wayne', 'Pennsylvania', '19087')
        );

        System.assertEquals(0, response.confirmed.size());
        System.assertEquals(false, response.blocksNext);
    }

    @IsTest
    static void poBoxAndIncompleteDoNotQuery() {
        PRM_LocationDuplicateMatchService.LocationMatchResponse poBox = PRM_LocationDuplicateMatchService.findSimilarLocations(
            request(null, 'P.O. Box 10', null, 'Neptune', 'New Jersey', '07753')
        );
        PRM_LocationDuplicateMatchService.LocationMatchResponse incomplete = PRM_LocationDuplicateMatchService.findSimilarLocations(
            request(null, 'Corlies Ave', null, 'Neptune', 'New Jersey', '07753')
        );

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_PO_BOX, poBox.status);
        System.assertEquals(false, poBox.blocksNext);
        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_INCOMPLETE, incomplete.status);
    }

    @IsTest
    static void useLocationReturnsTheExistingAddress() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        HealthcareFacility facility = [
            SELECT Id
            FROM HealthcareFacility
            WHERE PRM_MainAddress__r.PRM_AddressLine1__c = '1945 Corlies Ave'
            AND PRM_MainAddress__r.PRM_AddressLine2__c = null
            LIMIT 1
        ];
        PRM_LocationDuplicateMatchService.LocationMatchRequest selection = request(
            groupAccount.Id, '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753'
        );
        selection.rowType = 'ADDITIONAL';
        selection.facilityId = facility.Id;

        PRM_LocationDuplicateMatchService.LocationSelectionResponse response =
            PRM_LocationDuplicateMatchService.buildLocationSelection(selection);

        System.assertEquals(null, response.error);
        System.assertEquals(facility.Id, (Id) response.addressRowValues.get('FacilityId'));
        System.assertEquals(true, response.addressRowValues.get('IsAdditionalAddressSelected'));
        System.assertEquals('1945 Corlies Ave', response.addressRowValues.get('AdditionalAddressLine1'));
    }

    @IsTest
    static void primarySelectionCopiesTheOfficeAddress() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        HealthcareFacility facility = [
            SELECT Id
            FROM HealthcareFacility
            WHERE PRM_MainAddress__r.PRM_AddressLine1__c = '1945 Corlies Ave'
            AND PRM_MainAddress__r.PRM_AddressLine2__c = null
            LIMIT 1
        ];
        PRM_LocationDuplicateMatchService.LocationMatchRequest selection = request(
            groupAccount.Id, '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753'
        );
        selection.rowType = 'PRIMARY';
        selection.facilityId = facility.Id;

        PRM_LocationDuplicateMatchService.LocationSelectionResponse response =
            PRM_LocationDuplicateMatchService.buildLocationSelection(selection);

        System.assertEquals(null, response.error);
        System.assertEquals('1945 Corlies Ave', response.addressRowValues.get('PrimaryOfficeAddressLine1'));
        System.assertEquals(true, response.groupBlockValues.get('ExistingGroupSelected'));
        System.assertEquals(true, response.groupInformationValues.get('IsPrimaryPracticeSelected'));
    }

    @IsTest
    static void viewAllPagesLocationsOnTheSameNpi() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = request(
            groupAccount.Id, '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753'
        );
        row.pageSize = 1;

        PRM_LocationDuplicateMatchService.LocationPageResponse firstPage = PRM_LocationDuplicateMatchService.viewAllLocations(row);

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_CLEAR, firstPage.status);
        System.assertEquals(1, firstPage.records.size());
        System.assert(firstPage.nextCursor.startsWith('O:'));

        row.cursor = firstPage.nextCursor;
        PRM_LocationDuplicateMatchService.LocationPageResponse secondPage = PRM_LocationDuplicateMatchService.viewAllLocations(row);
        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_CLEAR, secondPage.status);

        row.cursor = 'S:not-a-number';
        PRM_LocationDuplicateMatchService.LocationPageResponse failedPage = PRM_LocationDuplicateMatchService.viewAllLocations(row);
        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_ERROR, failedPage.status);
    }

    @IsTest
    static void sameAddressOnAnotherRowIsCalledOut() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = request(
            groupAccount.Id, '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753'
        );
        PRM_LocationDuplicateMatchService.OtherRow other = new PRM_LocationDuplicateMatchService.OtherRow();
        other.label = 'Additional address 2';
        other.npi = NPI;
        other.line1 = '1945 Corlies Avenue';
        other.city = 'Neptune';
        other.state = 'New Jersey';
        other.zip = '07753';
        row.otherRows = new List<PRM_LocationDuplicateMatchService.OtherRow>{ other };

        PRM_LocationDuplicateMatchService.LocationMatchResponse response = PRM_LocationDuplicateMatchService.findSimilarLocations(row);

        System.assertEquals('Additional address 2', response.inSubmissionDuplicateOf);
    }

    @IsTest
    static void unknownNpiAndMissingFacilityDoNotBlock() {
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = request(
            null, '100 Market Street', null, 'Philadelphia', 'Pennsylvania', '19103'
        );
        row.npi = '0000000000';
        row.groupNpi = '0000000000';

        PRM_LocationDuplicateMatchService.LocationMatchResponse response = PRM_LocationDuplicateMatchService.findSimilarLocations(row);
        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_CLEAR, response.status);
        System.assertEquals(false, response.blocksNext);

        PRM_LocationDuplicateMatchService.LocationSelectionResponse selection =
            PRM_LocationDuplicateMatchService.buildLocationSelection(new PRM_LocationDuplicateMatchService.LocationMatchRequest());
        System.assertEquals('This location can no longer be used. The results were refreshed.', selection.error);
    }

    @IsTest
    static void emptyQueryListsEveryGroupLocationPrimaryFirst() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        Integer dmlBefore = Limits.getDmlStatements();

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(groupAccount.Id, ''));

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_CLEAR, response.status);
        System.assertEquals(3, response.totalCount);
        System.assertEquals(3, response.options.size());
        System.assertEquals(true, response.options[0].isPrimary);
        System.assertEquals('1945 Corlies Ave', response.options[0].line1);
        System.assertEquals(null, response.options[0].matchPercent);
        System.assertEquals(true, response.options[0].selectable);
        System.assertEquals('Active', response.options[0].statusLabel);
        System.assertEquals(false, response.poolTruncated);
        System.assertEquals(1, response.clientSequence);
        System.assertEquals(dmlBefore, Limits.getDmlStatements());
    }

    @IsTest
    static void partialStreetRanksCorliesFirst() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        Integer dmlBefore = Limits.getDmlStatements();

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(groupAccount.Id, '1945 Corl'));

        System.assertEquals(2, response.matchCount);
        System.assertEquals(2, response.options.size());
        System.assertEquals('1945 Corlies Ave', response.options[0].line1);
        System.assertEquals('1945 Corlies Ave', response.options[1].line1);
        System.assertEquals(true, response.options[0].isPrimary);
        System.assertEquals(100, response.options[0].matchPercent);
        System.assert(response.options[0].fullAddress.contains('Neptune'), response.options[0].fullAddress);
        System.assertEquals(dmlBefore, Limits.getDmlStatements());
    }

    @IsTest
    static void differentHouseNumberIsCapped() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(groupAccount.Id, '1946 Corlies Ave'));

        System.assert(!response.options.isEmpty(), 'Capped Corlies locations still clear the 40 floor');
        for (PRM_LocationDuplicateMatchService.LocationCandidate option : response.options) {
            System.assert(option.matchPercent <= PRM_LocationDuplicateMatchService.HOUSE_MISMATCH_CAP, option.matchPercent);
        }
    }

    @IsTest
    static void locationUsedOnAnotherRowIsNotSelectable() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        HealthcareFacility used = [SELECT Id FROM HealthcareFacility WHERE PRM_Primary__c = true AND AccountId = :groupAccount.Id LIMIT 1];
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = search(groupAccount.Id, '1945 Corl');
        PRM_LocationDuplicateMatchService.OtherRow other = new PRM_LocationDuplicateMatchService.OtherRow();
        other.facilityId = used.Id;
        row.otherRows = new List<PRM_LocationDuplicateMatchService.OtherRow>{ other };

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(row);

        Boolean found = false;
        for (PRM_LocationDuplicateMatchService.LocationCandidate option : response.options) {
            if (option.facilityId == used.Id) {
                found = true;
                System.assertEquals(false, option.selectable);
                System.assertEquals('Already on this request', option.notReusableReason);
            }
        }
        System.assert(found, 'The used location is still listed, greyed out');
    }

    @IsTest
    static void noSelectedGroupStaysIdle() {
        Integer queriesBefore = Limits.getQueries();

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(null, '1945 Corl'));
        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse nullRequest =
            PRM_LocationDuplicateMatchService.searchGroupLocations(null);

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_NO_GROUP, response.status);
        System.assert(response.options.isEmpty());
        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_NO_GROUP, nullRequest.status);
        System.assertEquals(queriesBefore, Limits.getQueries());
    }

    @IsTest
    static void poolOverTwoThousandIsTruncated() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        PRM_LocationDuplicateMatchService.selector = new OversizedPoolSelector(groupAccount.Id);

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(groupAccount.Id, ''));

        System.assertEquals(true, response.poolTruncated);
        System.assertEquals(PRM_LocationCandidateSelector.GROUP_POOL_LIMIT - 1, response.totalCount);
        System.assertEquals(PRM_LocationDuplicateMatchService.MAX_BROWSE_OPTIONS, response.options.size());
        System.assertEquals(false, response.options[0].selectable);
    }

    @IsTest
    static void selectorFailureFailsOpen() {
        Account groupAccount = [SELECT Id FROM Account WHERE Name = 'Meridian Surgical Associates' LIMIT 1];
        PRM_LocationDuplicateMatchService.selector = new FailingSelector();

        PRM_LocationDuplicateMatchService.GroupLocationSearchResponse response =
            PRM_LocationDuplicateMatchService.searchGroupLocations(search(groupAccount.Id, '1945'));

        System.assertEquals(PRM_LocationDuplicateMatchService.STATUS_ERROR, response.status);
        System.assertEquals('Couldn\'t load existing locations', response.message);
        System.assertEquals(1, response.clientSequence);
    }

    private class OversizedPoolSelector extends PRM_LocationCandidateSelector {
        private final Id groupId;

        OversizedPoolSelector(Id groupId) {
            this.groupId = groupId;
        }

        public override List<HealthcareFacility> selectGroupLocations(Id accountId, Id npiId) {
            String prefix = HealthcareFacility.SObjectType.getDescribe().getKeyPrefix();
            List<HealthcareFacility> pool = new List<HealthcareFacility>();
            for (Integer i = 1; i <= GROUP_POOL_LIMIT; i++) {
                pool.add(new HealthcareFacility(
                    Id = Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')),
                    Name = 'Location ' + i,
                    AccountId = groupId,
                    PRM_Active__c = true
                ));
            }
            return pool;
        }
    }

    private class FailingSelector extends PRM_LocationCandidateSelector {
        public override List<HealthcareFacility> selectGroupLocations(Id accountId, Id npiId) {
            throw new QueryException('simulated');
        }
    }

    private static PRM_LocationDuplicateMatchService.LocationMatchRequest search(Id groupId, String query) {
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = request(groupId, null, null, null, null, null);
        row.query = query;
        return row;
    }

    private static PRM_LocationDuplicateMatchService.LocationMatchRequest request(
        Id groupId, String line1, String line2, String city, String state, String zip
    ) {
        PRM_LocationDuplicateMatchService.LocationMatchRequest row = new PRM_LocationDuplicateMatchService.LocationMatchRequest();
        row.rowType = 'ADDITIONAL';
        row.groupIndex = 1;
        row.additionalIndex = 1;
        row.npi = NPI;
        row.groupNpi = NPI;
        row.selectedGroupId = groupId;
        row.line1 = line1;
        row.line2 = line2;
        row.city = city;
        row.state = state;
        row.zip = zip;
        row.clientSequence = 1;
        return row;
    }
}
