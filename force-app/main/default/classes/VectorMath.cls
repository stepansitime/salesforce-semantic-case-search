/**
 * VectorMath
 *
 * Cosine similarity and a compact text format for storing vectors in a
 * Long Text Area field ("0.01234,-0.05678,...").
 */
public with sharing class VectorMath {

    private static final Integer DECIMALS = 5;

    /** Cosine similarity between -1 and 1. Returns 0 for empty or zero vectors. */
    public static Double cosine(List<Double> a, List<Double> b) {
        if (a == null || b == null || a.isEmpty() || a.size() != b.size()) {
            return 0;
        }
        Double dot = 0;
        Double normA = 0;
        Double normB = 0;
        for (Integer i = 0; i < a.size(); i++) {
            dot += a[i] * b[i];
            normA += a[i] * a[i];
            normB += b[i] * b[i];
        }
        if (normA == 0 || normB == 0) {
            return 0;
        }
        return dot / (Math.sqrt(normA) * Math.sqrt(normB));
    }

    public static String encode(List<Double> vector) {
        List<String> parts = new List<String>();
        for (Double value : vector) {
            parts.add(String.valueOf(Decimal.valueOf(value).setScale(DECIMALS)));
        }
        return String.join(parts, ',');
    }

    public static List<Double> decode(String text) {
        List<Double> vector = new List<Double>();
        if (String.isBlank(text)) {
            return vector;
        }
        for (String part : text.split(',')) {
            vector.add(Double.valueOf(part));
        }
        return vector;
    }
}
