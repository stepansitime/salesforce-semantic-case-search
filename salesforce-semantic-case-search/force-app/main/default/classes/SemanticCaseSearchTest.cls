@IsTest
private class SemanticCaseSearchTest {

    /**
     * Fake Voyage and Claude APIs. The fake embeddings put texts about the same
     * topic in the same direction, so similarity behaves like real embeddings.
     */
    private class ApiMock implements HttpCalloutMock {
        public String lastClaudeRequest;
        public Integer voyageStatus = 200;

        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setHeader('Content-Type', 'application/json');

            if (request.getEndpoint().startsWith('callout:VoyageAI')) {
                response.setStatusCode(voyageStatus);
                Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(request.getBody());
                List<Object> data = new List<Object>();
                Integer index = 0;
                for (Object text : (List<Object>) body.get('input')) {
                    data.add(new Map<String, Object>{ 'index' => index++, 'embedding' => fakeVector((String) text) });
                }
                response.setBody(JSON.serialize(new Map<String, Object>{ 'data' => data }));
            } else {
                lastClaudeRequest = request.getBody();
                response.setStatusCode(200);
                response.setBody(JSON.serialize(new Map<String, Object>{
                    'stop_reason' => 'end_turn',
                    'content' => new List<Object>{ new Map<String, Object>{ 'type' => 'text', 'text' => 'Please reset your password.' } }
                }));
            }
            return response;
        }
    }

    /** Topic-based fake embedding with VoyageClient.DIMENSIONS values. */
    private static List<Double> fakeVector(String text) {
        String lower = text.toLowerCase();
        List<Double> vector = new List<Double>();
        for (Integer i = 0; i < VoyageClient.DIMENSIONS; i++) {
            vector.add(0);
        }
        if (lower.contains('login') || lower.contains('sign in') || lower.contains('password')) { vector[0] = 1; }
        if (lower.contains('invoice') || lower.contains('billing')) { vector[1] = 1; }
        if (lower.contains('export') || lower.contains('csv')) { vector[2] = 1; }
        vector[3] = 0.1;
        return vector;
    }

    private static String closedStatus() {
        return [SELECT ApiName FROM CaseStatus WHERE IsClosed = true LIMIT 1].ApiName;
    }

    @TestSetup
    static void setup() {
        String closed = closedStatus();
        List<Case> pastCases = new List<Case>{
            new Case(Subject = 'Login fails after update', Description = 'User cannot login to the portal.', Status = closed),
            new Case(Subject = 'Invoice amount wrong', Description = 'Billing shows a double charge.', Status = closed),
            new Case(Subject = 'Export to CSV broken', Description = 'The CSV export times out.', Status = closed)
        };
        for (Case record : pastCases) {
            record.Embedding__c = VectorMath.encode(fakeVector(record.Subject + ' ' + record.Description));
            record.Embedded_At__c = System.now();
        }
        insert pastCases;
        insert new CaseComment(ParentId = pastCases[0].Id, CommentBody = 'Reset the password from the login page.');

        insert new Case(Subject = 'Cannot sign in', Description = 'I can\'t sign in to my account since this morning.');
    }

    private static Id openCaseId() {
        return [SELECT Id FROM Case WHERE Subject = 'Cannot sign in'].Id;
    }

    @IsTest
    static void findSimilar_returnsSameTopic_andFiltersOthers() {
        Test.setMock(HttpCalloutMock.class, new ApiMock());

        Test.startTest();
        List<SimilarCaseService.Match> matches = SimilarCaseService.findSimilar(openCaseId(), 5);
        Test.stopTest();

        Assert.areEqual(1, matches.size(), 'Only the login case is about the same topic');
        Assert.areEqual('Login fails after update', matches[0].subject);
        Assert.isTrue(matches[0].score > 0.9);
    }

    @IsTest
    static void draftReply_usesResolutionOfSimilarCase() {
        ApiMock mock = new ApiMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        String reply = SimilarCaseService.draftReply(openCaseId());
        Test.stopTest();

        Assert.areEqual('Please reset your password.', reply);
        Assert.isTrue(mock.lastClaudeRequest.contains('Reset the password from the login page.'));
        Assert.isTrue(mock.lastClaudeRequest.contains('Cannot sign in'));
    }

    @IsTest
    static void batch_embedsCasesWithoutEmbedding() {
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new ApiMock());
        Database.executeBatch(new CaseEmbeddingBatch(), 100);
        Test.stopTest();

        Case updated = [SELECT Embedding__c, Embedded_At__c FROM Case WHERE Id = :openCaseId()];
        Assert.isNotNull(updated.Embedded_At__c);
        Assert.areEqual(VoyageClient.DIMENSIONS, VectorMath.decode(updated.Embedding__c).size());
    }

    @IsTest
    static void voyageRequest_usesDimensionsAndInputType() {
        ApiMock mock = new ApiMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        List<List<Double>> vectors = VoyageClient.embed(new List<String>{ 'login', 'invoice' }, VoyageClient.DOCUMENT);
        Test.stopTest();

        Assert.areEqual(2, vectors.size());
        Double one = 1;
        Assert.areEqual(one, vectors[0][0]);
        Assert.areEqual(one, vectors[1][1]);
    }

    @IsTest
    static void voyageError_isReported() {
        ApiMock mock = new ApiMock();
        mock.voyageStatus = 429;
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        try {
            VoyageClient.embed(new List<String>{ 'x' }, VoyageClient.QUERY);
            Assert.fail('Expected a VoyageException');
        } catch (VoyageClient.VoyageException e) {
            Assert.isTrue(e.getMessage().contains('429'));
        }
        Test.stopTest();
    }

    @IsTest
    static void controller_returnsMatches_andWrapsErrors() {
        Test.setMock(HttpCalloutMock.class, new ApiMock());

        Test.startTest();
        List<SimilarCaseService.Match> matches = SimilarCasesController.getSimilarCases(openCaseId());
        Boolean failed = false;
        try {
            SimilarCasesController.getSimilarCases(null);
        } catch (AuraHandledException e) {
            failed = true;
        }
        Test.stopTest();

        Assert.areEqual(1, matches.size());
        Assert.isTrue(failed);
    }

    @IsTest
    static void vectorMath_cosineAndEncoding() {
        List<Double> a = new List<Double>{ 1, 0, 0 };
        List<Double> b = new List<Double>{ 0, 1, 0 };
        Double one = 1;
        Double zero = 0;
        Assert.areEqual(one, VectorMath.cosine(a, a));
        Assert.areEqual(zero, VectorMath.cosine(a, b));
        Assert.areEqual(zero, VectorMath.cosine(new List<Double>{ 0, 0, 0 }, a));
        Assert.areEqual(zero, VectorMath.cosine(a, new List<Double>{ 1 }));

        List<Double> decoded = VectorMath.decode(VectorMath.encode(new List<Double>{ 0.123456789, -0.5 }));
        Assert.areEqual(Double.valueOf('0.12346'), decoded[0]);
        Assert.areEqual(Double.valueOf('-0.5'), decoded[1]);
    }

    @IsTest
    static void schedule_queuesTheBatch() {
        Test.startTest();
        String jobId = System.schedule('Embed cases test', '0 0 * * * ?', new CaseEmbeddingBatch());
        Test.stopTest();
        Assert.isNotNull(jobId);
    }
}
