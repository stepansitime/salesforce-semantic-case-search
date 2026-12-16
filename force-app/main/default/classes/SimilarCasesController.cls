/**
 * SimilarCasesController
 *
 * Apex methods for the similarCases Lightning Web Component.
 * Not cacheable: both methods make callouts.
 */
public with sharing class SimilarCasesController {

    @AuraEnabled
    public static List<SimilarCaseService.Match> getSimilarCases(Id caseId) {
        try {
            return SimilarCaseService.findSimilar(caseId, 5);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static String draftReply(Id caseId) {
        try {
            return SimilarCaseService.draftReply(caseId);
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }
}
