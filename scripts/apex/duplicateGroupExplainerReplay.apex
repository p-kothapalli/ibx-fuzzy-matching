// Replays the seven QA examples used by the Group Name Fuzzy Match explainer.
// SANITIZED: the Tax ID and NPI values were masked before this file was published to this repository.
// Replace each [tax-id] and [npi] with real QA values from your own secure source before running.
// Prints outcomes only; identifiers are passed in but never printed.
List<List<String>> cases = new List<List<String>>{
    new List<String>{ 'Reusable exact', '[tax-id]', '[npi]', 'union general surgery.' },
    new List<String>{ 'Punctuation exact', '[tax-id]', '[npi]', 'Biometrics, Inc.' },
    new List<String>{ 'Fuzzy', '[tax-id]', '[npi]', 'East Bay Pediatric Adolescent Medicine Associates' },
    new List<String>{ 'View all', '[tax-id]', '[npi]', 'Harbor Light Pediatrics LLC' },
    new List<String>{ 'Excluded twin', '[tax-id]', '[npi]', 'A&M Health Services LLC' },
    new List<String>{ 'Unavailable exact', '[tax-id]', '[npi]', 'Incrementum Counseling' },
    new List<String>{ 'View-all scale', '[tax-id]', '[npi]', 'Northstar Family Medicine LLC' }
};

for (List<String> c : cases) {
    PRM_DuplicateMatchService.MatchRequest request = new PRM_DuplicateMatchService.MatchRequest();
    request.taxId = c[1];
    request.npi = c[2];
    request.name = c[3];
    request.isPnc = false;
    request.rowNumber = 1;
    request.sourceFlow = 'Explainer replay';
    PRM_DuplicateMatchService.MatchResponse response = PRM_DuplicateMatchService.findSimilar(request);

    String line = 'CASE|' + c[0] + '|typed=' + c[3]
        + '|exact=' + PRM_DuplicateMatchNormalizer.normalizeExactName(c[3])
        + '|core=' + PRM_DuplicateMatchNormalizer.normalizeCoreName(c[3])
        + '|status=' + response.status
        + '|confirmed=' + response.confirmed.size()
        + '|probableTotal=' + response.probableTotalCount
        + '|different=' + response.differentCount;
    System.debug(LoggingLevel.ERROR, line);

    List<PRM_DuplicateMatchService.Candidate> shown = new List<PRM_DuplicateMatchService.Candidate>(response.confirmed);
    shown.addAll(response.probable);
    for (PRM_DuplicateMatchService.Candidate candidate : shown) {
        System.debug(LoggingLevel.ERROR, 'CAND|' + c[0] + '|' + candidate.classification
            + '|name=' + candidate.name
            + '|candExact=' + PRM_DuplicateMatchNormalizer.normalizeExactName(candidate.name)
            + '|candCore=' + PRM_DuplicateMatchNormalizer.normalizeCoreName(candidate.name)
            + '|score=' + candidate.similarityPercent
            + '|reasons=' + String.join(candidate.reasons, ' / ')
            + '|canUse=' + candidate.canUseExisting
            + '|terminated=' + candidate.isTerminated
            + '|notReusable=' + candidate.notReusableReason);
    }

    if (response.differentCount > 0) {
        PRM_DuplicateMatchService.RelatedRequest related = new PRM_DuplicateMatchService.RelatedRequest();
        related.taxId = c[1];
        related.npi = c[2];
        related.name = c[3];
        related.isPnc = false;
        related.pageSize = 25;
        Integer pageNumber = 0;
        Integer total = 0;
        Boolean more = true;
        while (more && pageNumber < 5) {
            PRM_DuplicateMatchService.RelatedPage page = PRM_DuplicateMatchService.viewDifferentAccounts(related);
            pageNumber++;
            total += page.records.size();
            String top = page.records.isEmpty() ? '' : page.records[0].name + ' ' + page.records[0].similarityPercent + '%';
            System.debug(LoggingLevel.ERROR, 'PAGE|' + c[0] + '|page=' + pageNumber + '|rows=' + page.records.size()
                + '|hasMore=' + page.hasMore + '|top=' + top);
            more = page.hasMore == true;
            related.afterName = page.nextAfterName;
            related.afterId = page.nextAfterId;
            related.afterSimilarity = page.nextAfterSimilarity;
        }
        System.debug(LoggingLevel.ERROR, 'VIEWALL|' + c[0] + '|total=' + total + '|pages=' + pageNumber);
    }
}

String amTyped = PRM_DuplicateMatchNormalizer.normalizeCoreName('A&M Health Services LLC');
String amTwin = PRM_DuplicateMatchNormalizer.normalizeCoreName('AM HEALTH SERVICES LLC');
System.debug(LoggingLevel.ERROR, 'TWIN|typedCore=' + amTyped + '|twinCore=' + amTwin
    + '|score=' + PRM_DuplicateMatchNormalizer.calculateSimilarity(amTyped, amTwin)
    + '|passes=' + (PRM_DuplicateMatchNormalizer.scoreIfSimilar(amTyped, amTwin) != null));
