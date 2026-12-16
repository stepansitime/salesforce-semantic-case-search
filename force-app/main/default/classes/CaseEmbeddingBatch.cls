/**
 * CaseEmbeddingBatch
 *
 * Creates embeddings for Cases that do not have one yet (Embedded_At__c is empty).
 * One Voyage request per chunk, then one update.
 *
 *   Database.executeBatch(new CaseEmbeddingBatch(), 100);
 *   System.schedule('Embed new cases', '0 0 * * * ?', new CaseEmbeddingBatch());
 *
 * To re-embed a Case after its Subject or Description changes, clear Embedded_At__c
 * (for example with a record-triggered flow); the next run picks it up.
 */
public with sharing class CaseEmbeddingBatch
        implements Database.Batchable<SObject>, Database.AllowsCallouts, Schedulable {

    public void execute(SchedulableContext context) {
        Database.executeBatch(new CaseEmbeddingBatch(), 100);
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        return Database.getQueryLocator([
            SELECT Id, Subject, Description
              FROM Case
             WHERE Embedded_At__c = null
        ]);
    }

    public void execute(Database.BatchableContext context, List<Case> scope) {
        List<String> texts = new List<String>();
        for (Case record : scope) {
            texts.add(textFor(record));
        }

        List<List<Double>> vectors = VoyageClient.embed(texts, VoyageClient.DOCUMENT);

        List<Case> updates = new List<Case>();
        for (Integer i = 0; i < scope.size(); i++) {
            if (vectors[i] != null) {
                updates.add(new Case(
                    Id = scope[i].Id,
                    Embedding__c = VectorMath.encode(vectors[i]),
                    Embedded_At__c = System.now()
                ));
            }
        }
        Database.update(updates, false);
    }

    public void finish(Database.BatchableContext context) {
        System.debug(LoggingLevel.INFO, 'CaseEmbeddingBatch finished.');
    }

    /** The text that represents a Case: subject and description. */
    public static String textFor(Case record) {
        return ((record.Subject == null ? '' : record.Subject) + '\n' +
            (record.Description == null ? '' : record.Description)).trim().left(8000);
    }
}
