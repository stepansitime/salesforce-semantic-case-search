/**
 * VoyageClient
 *
 * Text embeddings from Voyage AI (the embeddings provider Anthropic recommends),
 * authenticated by the Named Credential "VoyageAI".
 *
 *   List<List<Double>> vectors = VoyageClient.embed(new List<String>{ 'text' }, VoyageClient.DOCUMENT);
 */
public with sharing class VoyageClient {

    public class VoyageException extends Exception {}

    public static final String DOCUMENT = 'document';
    public static final String QUERY = 'query';

    /** Check https://docs.voyageai.com for current model names. */
    public static final String MODEL = 'voyage-4';

    /**
     * 256 dimensions keep each stored vector around 2.5 KB, so hundreds of
     * Cases can be compared within Apex heap and CPU limits.
     */
    public static final Integer DIMENSIONS = 256;

    /** Voyage accepts up to 1,000 texts per request. */
    public static final Integer MAX_BATCH = 1000;

    public static List<List<Double>> embed(List<String> texts, String inputType) {
        if (texts == null || texts.isEmpty()) {
            return new List<List<Double>>();
        }
        if (texts.size() > MAX_BATCH) {
            throw new VoyageException('At most ' + MAX_BATCH + ' texts per request.');
        }

        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:VoyageAI/v1/embeddings');
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/json');
        request.setTimeout(60000);
        request.setBody(JSON.serialize(new Map<String, Object>{
            'input' => texts,
            'model' => MODEL,
            'input_type' => inputType,
            'output_dimension' => DIMENSIONS
        }));

        HttpResponse response = new Http().send(request);
        if (response.getStatusCode() != 200) {
            throw new VoyageException(
                'Voyage API returned ' + response.getStatusCode() + ': ' + response.getBody().left(500));
        }

        // Response: { "data": [ { "embedding": [...], "index": 0 }, ... ] }
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        List<Object> data = (List<Object>) parsed.get('data');
        List<List<Double>> vectors = new List<List<Double>>();
        for (Integer i = 0; i < texts.size(); i++) {
            vectors.add(null);
        }
        for (Object item : data) {
            Map<String, Object> entry = (Map<String, Object>) item;
            List<Double> vector = new List<Double>();
            for (Object value : (List<Object>) entry.get('embedding')) {
                // JSON numbers arrive as Decimal or Integer; convert both safely.
                vector.add(Double.valueOf(String.valueOf(value)));
            }
            vectors.set((Integer) entry.get('index'), vector);
        }
        return vectors;
    }
}
