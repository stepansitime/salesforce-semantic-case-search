/**
 * SimilarCaseService
 *
 * Semantic search over past Cases: finds closed Cases that mean the same thing,
 * even when they use different words ("can't sign in" ≈ "login fails"),
 * and drafts a reply with Claude based on how those Cases were solved.
 */
public with sharing class SimilarCaseService {

    /** How many recent closed Cases are compared. Keeps heap and CPU within limits. */
    public static final Integer CANDIDATE_LIMIT = 500;

    /** Matches below this similarity are not shown. */
    public static final Double MIN_SCORE = 0.3;

    public class Match implements Comparable {
        @AuraEnabled public Id caseId;
        @AuraEnabled public String caseNumber;
        @AuraEnabled public String subject;
        @AuraEnabled public String status;
        @AuraEnabled public Decimal score;

        public Integer compareTo(Object other) {
            Decimal otherScore = ((Match) other).score;
            return score > otherScore ? -1 : (score < otherScore ? 1 : 0);
        }
    }

    /**
     * Returns up to maxResults closed Cases most similar to the given Case, best first.
     */
    public static List<Match> findSimilar(Id caseId, Integer maxResults) {
        Case source = [SELECT Id, Subject, Description FROM Case WHERE Id = :caseId WITH USER_MODE];
        List<Double> queryVector = VoyageClient.embed(
            new List<String>{ CaseEmbeddingBatch.textFor(source) }, VoyageClient.QUERY)[0];

        List<Match> matches = new List<Match>();
        for (Case candidate : [
            SELECT Id, CaseNumber, Subject, Status, Embedding__c
              FROM Case
             WHERE Embedded_At__c != null AND IsClosed = true AND Id != :caseId
              WITH USER_MODE
             ORDER BY ClosedDate DESC
             LIMIT :CANDIDATE_LIMIT
        ]) {
            Double score = VectorMath.cosine(queryVector, VectorMath.decode(candidate.Embedding__c));
            if (score >= MIN_SCORE) {
                Match match = new Match();
                match.caseId = candidate.Id;
                match.caseNumber = candidate.CaseNumber;
                match.subject = candidate.Subject;
                match.status = candidate.Status;
                match.score = Decimal.valueOf(score).setScale(3);
                matches.add(match);
            }
        }

        matches.sort();
        List<Match> top = new List<Match>();
        for (Integer i = 0; i < Math.min(maxResults, matches.size()); i++) {
            top.add(matches[i]);
        }
        return top;
    }

    /**
     * Drafts a reply for the Case, using the 3 most similar solved Cases and their last comments.
     */
    public static String draftReply(Id caseId) {
        Case source = [SELECT Id, Subject, Description FROM Case WHERE Id = :caseId WITH USER_MODE];
        List<Match> similar = findSimilar(caseId, 3);
        if (similar.isEmpty()) {
            return 'No similar solved cases were found, so no draft was created.';
        }

        Set<Id> similarIds = new Set<Id>();
        for (Match match : similar) {
            similarIds.add(match.caseId);
        }
        Map<Id, Case> solved = new Map<Id, Case>([
            SELECT Id, CaseNumber, Subject, Description,
                (SELECT CommentBody FROM CaseComments ORDER BY CreatedDate DESC LIMIT 1)
              FROM Case
             WHERE Id IN :similarIds
              WITH USER_MODE
        ]);

        List<String> examples = new List<String>();
        for (Match match : similar) {
            Case past = solved.get(match.caseId);
            String resolution = past.CaseComments.isEmpty() ? '(no resolution notes)' : past.CaseComments[0].CommentBody;
            examples.add('Case ' + past.CaseNumber + ': ' + past.Subject + '\nResolution notes: ' + resolution);
        }

        Map<String, Object> response = ClaudeClient.send(new Map<String, Object>{
            'system' => 'You are a support agent. Draft a short, friendly reply to the customer for the new case. ' +
                'Base the solution only on the resolved similar cases provided. If they do not fit, say what ' +
                'information you need from the customer instead. Do not mention other customers or case numbers.',
            'messages' => new List<Object>{
                new Map<String, Object>{
                    'role' => 'user',
                    'content' => 'New case:\n' + CaseEmbeddingBatch.textFor(source) +
                        '\n\nResolved similar cases:\n' + String.join(examples, '\n\n')
                }
            }
        });
        return ClaudeClient.text(response);
    }
}
