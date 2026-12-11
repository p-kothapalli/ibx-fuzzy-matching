/**
 * @ClassName   : PRM_AddressMatchNormalizerTest
 * @Description : Canonical address parsing used by the practice-location duplicate check.
 */
@IsTest
private class PRM_AddressMatchNormalizerTest {

    @IsTest
    static void avenueAndPunctuationShareOneStreet() {
        PRM_AddressMatchNormalizer.ParsedAddress avenue = PRM_AddressMatchNormalizer.parse(
            '1945 Corlies Avenue', null, 'Neptune', 'New Jersey', '07753', null
        );
        PRM_AddressMatchNormalizer.ParsedAddress abbreviated = PRM_AddressMatchNormalizer.parse(
            '1945  corlies ave.', null, 'Neptune', 'NJ', '07753-1234', null
        );

        System.assertEquals(avenue.canonicalKey('1578511010'), abbreviated.canonicalKey('1578511010'));
        System.assertEquals('1945', avenue.house);
        System.assertEquals('CORLIESAVE', avenue.streetCompact);
        System.assertEquals('NJ', avenue.state);
        System.assertEquals('07753', abbreviated.zip5);
    }

    @IsTest
    static void houseSuiteAndPoBoxStayDistinct() {
        PRM_AddressMatchNormalizer.ParsedAddress letter = PRM_AddressMatchNormalizer.parse('12A Main St', null, 'A', 'DE', '19701', null);
        PRM_AddressMatchNormalizer.ParsedAddress plain = PRM_AddressMatchNormalizer.parse('12 Main St', null, 'A', 'DE', '19701', null);
        PRM_AddressMatchNormalizer.ParsedAddress range = PRM_AddressMatchNormalizer.parse('100-102 Main St', null, 'A', 'DE', '19701', null);
        PRM_AddressMatchNormalizer.ParsedAddress suite = PRM_AddressMatchNormalizer.parse('1944 Corlies Ave', 'Suite 203', 'A', 'PA', '19087', null);
        PRM_AddressMatchNormalizer.ParsedAddress hash = PRM_AddressMatchNormalizer.parse('1944 Corlies Ave', '#203', 'A', 'PA', '19087', null);
        PRM_AddressMatchNormalizer.ParsedAddress poBox = PRM_AddressMatchNormalizer.parse('P.O. Box 10', null, 'A', 'PA', '19087', null);

        System.assertEquals('12A', letter.house);
        System.assertNotEquals(letter.house, plain.house);
        System.assertEquals('100-102', range.house);
        System.assertEquals(suite.unitKey, hash.unitKey);
        System.assertEquals(true, poBox.isPoBox);
        System.assertEquals(false, poBox.hasHouse);
    }

    @IsTest
    static void differentHouseNumbersDoNotShareAStreetKey() {
        String left = PRM_AddressMatchNormalizer.parse('500 W Lancaster Ave', null, 'Wayne', 'Pennsylvania', '19087', null).streetCompact;
        String right = PRM_AddressMatchNormalizer.parse('600 W Lancaster Avenue', null, 'Wayne', 'PA', '19087', null).streetCompact;

        System.assertEquals(left, right);
        System.assertEquals(100, PRM_DuplicateMatchNormalizer.calculateSimilarity(left, right));
        System.assertNotEquals(
            PRM_AddressMatchNormalizer.parse('500 W Lancaster Ave', null, 'Wayne', 'PA', '19087', null).house,
            PRM_AddressMatchNormalizer.parse('600 W Lancaster Ave', null, 'Wayne', 'PA', '19087', null).house
        );
    }
}
