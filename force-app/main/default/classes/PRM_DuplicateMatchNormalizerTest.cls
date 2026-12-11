/**
 * @ClassName   : PRM_DuplicateMatchNormalizerTest
 * @Description : Unit tests for PRM_DuplicateMatchNormalizer (pure logic, no data).
 */
@IsTest
private class PRM_DuplicateMatchNormalizerTest {

    @IsTest
    static void normalizeExactNameIgnoresCasePunctuationAndSpacing() {
        Assert.areEqual('abc health llc', PRM_DuplicateMatchNormalizer.normalizeExactName('  ABC   Health, L.L.C. '), 'Case, commas, periods and extra spaces should be ignored');
        Assert.areEqual(
            PRM_DuplicateMatchNormalizer.normalizeExactName('ABC Health LLC'),
            PRM_DuplicateMatchNormalizer.normalizeExactName('abc health, llc'),
            'Names differing only by case and punctuation should normalize equally'
        );
    }

    @IsTest
    static void normalizeExactNameTreatsAmpersandAsAnd() {
        Assert.areEqual('a and b medical', PRM_DuplicateMatchNormalizer.normalizeExactName('A&B Medical'), 'Ampersand should become the word and');
        Assert.areEqual(
            PRM_DuplicateMatchNormalizer.normalizeExactName('A and B Medical'),
            PRM_DuplicateMatchNormalizer.normalizeExactName('A & B Medical'),
            'Ampersand and the word and should normalize equally'
        );
    }

    @IsTest
    static void normalizeExactNameRemovesApostrophesAndSplitsSeparators() {
        String curlyApostrophe = String.fromCharArray(new List<Integer>{ 8217 });
        Assert.areEqual('st marys clinic', PRM_DuplicateMatchNormalizer.normalizeExactName('St. Mary' + curlyApostrophe + 's Clinic'), 'Curly apostrophe should be removed');
        Assert.areEqual('st marys clinic', PRM_DuplicateMatchNormalizer.normalizeExactName('St Mary\'s Clinic'), 'Straight apostrophe should be removed');
        Assert.areEqual('north east pediatrics', PRM_DuplicateMatchNormalizer.normalizeExactName('North-East/Pediatrics'), 'Hyphens and slashes should become spaces');
    }

    @IsTest
    static void normalizeExactNameHandlesNonBreakingSpaceAndLineBreaks() {
        String nonBreakingSpace = String.fromCharArray(new List<Integer>{ 160 });
        Assert.areEqual('abc health', PRM_DuplicateMatchNormalizer.normalizeExactName('ABC' + nonBreakingSpace + 'Health'), 'Non-breaking space should act as a space');
        Assert.areEqual('abc health', PRM_DuplicateMatchNormalizer.normalizeExactName('ABC\r\n\tHealth'), 'Line breaks and tabs should act as spaces');
    }

    @IsTest
    static void normalizeExactNameKeepsAccentedLetters() {
        Assert.areEqual('clínica josé', PRM_DuplicateMatchNormalizer.normalizeExactName('Clínica José'), 'Accented letters should be kept');
        Assert.areNotEqual(
            PRM_DuplicateMatchNormalizer.normalizeExactName('Clínica José'),
            PRM_DuplicateMatchNormalizer.normalizeExactName('Clinica Jose'),
            'Accents are not folded, so these are not exact matches'
        );
    }

    @IsTest
    static void normalizeExactNameReturnsEmptyForNull() {
        Assert.areEqual('', PRM_DuplicateMatchNormalizer.normalizeExactName(null), 'Null should normalize to empty');
    }

    @IsTest
    static void normalizeExactNameKeepsLegalSuffix() {
        Assert.areNotEqual(
            PRM_DuplicateMatchNormalizer.normalizeExactName('ABC Health LLC'),
            PRM_DuplicateMatchNormalizer.normalizeExactName('ABC Health Inc'),
            'Different legal suffixes are not exact matches'
        );
    }

    @IsTest
    static void normalizeCoreNameRemovesTrailingSuffixes() {
        Assert.areEqual('abc health', PRM_DuplicateMatchNormalizer.normalizeCoreName('ABC Health, LLC'), 'Trailing LLC should be removed');
        Assert.areEqual('abc health', PRM_DuplicateMatchNormalizer.normalizeCoreName('ABC Health Co. Inc.'), 'Stacked trailing suffixes should all be removed');
        Assert.areEqual('pa family care', PRM_DuplicateMatchNormalizer.normalizeCoreName('PA Family Care'), 'A suffix word that is not trailing should be kept');
    }

    @IsTest
    static void normalizeCoreNameKeepsLastTokenForSuffixOnlyNames() {
        Assert.areEqual('llc', PRM_DuplicateMatchNormalizer.normalizeCoreName('LLC'), 'A suffix-only name should keep its single token');
        Assert.areEqual('inc', PRM_DuplicateMatchNormalizer.normalizeCoreName('Inc LLC'), 'Stripping should stop at the last remaining token');
        Assert.areEqual('', PRM_DuplicateMatchNormalizer.normalizeCoreName('  '), 'Blank should produce an empty core');
    }

    @IsTest
    static void getSourceSystemNamePartReturnsNameAfterTaxId() {
        Assert.areEqual('ABC Health LLC', PRM_DuplicateMatchNormalizer.getSourceSystemNamePart('123456789-ABC Health LLC', '123456789'), 'Name part should follow the Tax ID and hyphen');
        Assert.areEqual('North-East Care', PRM_DuplicateMatchNormalizer.getSourceSystemNamePart('123456789-North-East Care', '123456789'), 'Hyphens inside the name should be kept');
    }

    @IsTest
    static void getSourceSystemNamePartReturnsNullWhenPrefixDoesNotMatch() {
        Assert.isNull(PRM_DuplicateMatchNormalizer.getSourceSystemNamePart('987654321-ABC Health', '123456789'), 'A different Tax ID prefix should not match');
        Assert.isNull(PRM_DuplicateMatchNormalizer.getSourceSystemNamePart('LEGACY-000123', '123456789'), 'A legacy key should not match');
        Assert.isNull(PRM_DuplicateMatchNormalizer.getSourceSystemNamePart('12345-ABC', '12345'), 'A short Tax ID should not match');
        Assert.isNull(PRM_DuplicateMatchNormalizer.getSourceSystemNamePart(null, '123456789'), 'Null Source System ID should not match');
    }

    @IsTest
    static void scoreIfSimilarReturnsHundredForEqualCores() {
        Assert.areEqual(100, PRM_DuplicateMatchNormalizer.scoreIfSimilar('abc health', 'abc health'), 'Equal cores should score 100');
        Assert.areEqual(100, PRM_DuplicateMatchNormalizer.scoreIfSimilar('abc health', 'abchealth'), 'Whitespace should be ignored when scoring');
    }

    @IsTest
    static void scoreIfSimilarAcceptsFlooredEighty() {
        Assert.areEqual(80, PRM_DuplicateMatchNormalizer.scoreIfSimilar('abc', 'abcd'), '400/5 = 80 should pass');
        Assert.areEqual(84, PRM_DuplicateMatchNormalizer.scoreIfSimilar('abcdefghijklmn', 'abcdefgxijklmn'), '84 meets the 80 threshold');
    }

    @IsTest
    static void scoreIfSimilarRejectsFlooredSeventyNine() {
        Assert.isNull(
            PRM_DuplicateMatchNormalizer.scoreIfSimilar('abcdefghijklmnopqrstuv', 'abcdefghijklmnopqr12345'),
            '3400/43 = 79 should floor to 79 and fail'
        );
        Assert.areEqual(79, PRM_DuplicateMatchNormalizer.calculateSimilarity('abcdefghijklmnopqrstuv', 'abcdefghijklmnopqr12345'), 'Unthresholded score should be 79');
    }

    @IsTest
    static void scoreIfSimilarSkipsPairsFailingLengthPreFilter() {
        Assert.isNull(PRM_DuplicateMatchNormalizer.scoreIfSimilar('ab', 'abcdefghijklmnop'), 'Very different lengths cannot reach the threshold');
    }

    @IsTest
    static void scoreIfSimilarReturnsNullForBlankOrSingleCharacterInput() {
        Assert.isNull(PRM_DuplicateMatchNormalizer.scoreIfSimilar('', 'abc'), 'Blank input should not score');
        Assert.isNull(PRM_DuplicateMatchNormalizer.scoreIfSimilar('a', 'b'), 'Single characters have no bigrams');
    }

    @IsTest
    static void calculateSimilarityCountsRepeatedBigramsOnce() {
        Assert.areEqual(50, PRM_DuplicateMatchNormalizer.calculateSimilarity('aaaa', 'aa'), 'Multiset counting: one shared bigram over four total');
        Assert.areEqual(0, PRM_DuplicateMatchNormalizer.calculateSimilarity(null, 'abc'), 'Null input should score 0');
    }

    @IsTest
    static void toDigitsStripsNonDigits() {
        Assert.areEqual('123456789', PRM_DuplicateMatchNormalizer.toDigits('12-3456789'), 'Hyphen should be removed');
        Assert.areEqual('', PRM_DuplicateMatchNormalizer.toDigits(null), 'Null should become empty');
    }

    @IsTest
    static void buildRequestFingerprintChangesWithInput() {
        String original = PRM_DuplicateMatchNormalizer.buildRequestFingerprint('123456789', '1234567890', 'abc health');
        Assert.areEqual(original, PRM_DuplicateMatchNormalizer.buildRequestFingerprint('123456789', '1234567890', 'abc health'), 'Same input should give the same fingerprint');
        Assert.areNotEqual(original, PRM_DuplicateMatchNormalizer.buildRequestFingerprint('123456789', '1234567891', 'abc health'), 'Changed NPI should change the fingerprint');
        Assert.areEqual(64, original.length(), 'SHA-256 hex should be 64 characters');
    }

    @IsTest
    static void buildProbableFingerprintIsOrderIndependentAndScoreSensitive() {
        Id firstId = '001000000000001';
        Id secondId = '001000000000002';
        String forward = PRM_DuplicateMatchNormalizer.buildProbableFingerprint(new Map<Id, Integer>{ firstId => 90, secondId => 86 });
        String reverse = PRM_DuplicateMatchNormalizer.buildProbableFingerprint(new Map<Id, Integer>{ secondId => 86, firstId => 90 });
        String rescored = PRM_DuplicateMatchNormalizer.buildProbableFingerprint(new Map<Id, Integer>{ firstId => 91, secondId => 86 });
        Assert.areEqual(forward, reverse, 'Insertion order should not affect the fingerprint');
        Assert.areNotEqual(forward, rescored, 'A changed similarity should change the fingerprint');
        Assert.areEqual('', PRM_DuplicateMatchNormalizer.buildProbableFingerprint(new Map<Id, Integer>()), 'No candidates should give an empty fingerprint');
    }
}
