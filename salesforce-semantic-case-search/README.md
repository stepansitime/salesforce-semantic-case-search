# Semantic Case Search for Salesforce (Voyage AI + Claude)

Find past Cases that mean the same thing, even when they use different words, and let Claude draft a reply based on how they were solved.

> New Case: **"Cannot sign in: I can't sign in to my account since this morning."**
>
> Similar solved cases: **00001001 · Login fails after update · 94% match**
>
> Draft reply: *"Sorry for the trouble! Please reset your password from the login page…"*

Keyword search would miss this match: "sign in" and "login" share no words. Embeddings compare **meaning**.

## How it works

```
                 ┌─────────── CaseEmbeddingBatch (scheduled) ───────────┐
Closed Cases ──► │ Subject + Description → Voyage AI → 256 numbers       │ ──► Case.Embedding__c
                 └──────────────────────────────────────────────────────┘

New Case ──► Voyage AI (query) ──► cosine similarity vs. recent embedded Cases ──► top matches
                                                                                  │
                                          last comment of the top 3 (resolution) ─┴─► Claude ──► draft reply
```

| Component | Role |
|---|---|
| `VoyageClient` | Embeddings from Voyage AI, the provider Anthropic recommends (Claude itself has no embeddings endpoint). Uses `input_type` `document` / `query` and `output_dimension` 256. |
| `CaseEmbeddingBatch` | Batch + Schedulable: embeds Cases that have none yet, one API request per chunk. |
| `VectorMath` | Cosine similarity, plus a compact text format for storing vectors in a Long Text Area. |
| `SimilarCaseService` | `findSimilar(caseId, n)` and `draftReply(caseId)`. |
| `similarCases` (LWC) | Case page component: *Find similar cases* and *Draft reply*. |

### Design decisions

- **256 dimensions.** Each vector is about 2.5 KB, so 500 Cases can be compared in one Apex transaction within heap and CPU limits. Raise `CANDIDATE_LIMIT` carefully.
- **Different input types.** Stored Cases are embedded as `document` and the new Case as `query`, which is how Voyage recommends doing retrieval.
- **Grounded replies.** Claude only sees the new Case and the resolution notes of the matched Cases, and is told not to mention other customers.
- **Permissions.** Searches use `WITH USER_MODE`, so users only get matches from Cases they can see.

## Setup

### 1. Deploy

```bash
sf org login web --alias my-org
sf project deploy start --target-org my-org
sf org assign permset --name Semantic_Case_Search --target-org my-org
```

### 2. Named Credentials

**Voyage AI** (get a key at voyageai.com):
1. External Credential `VoyageAI`: protocol **Custom**, principal `ApiKeyPrincipal` with parameter `ApiKey`, custom header `Authorization` = `{!'Bearer ' & $Credential.VoyageAI.ApiKey}`.
2. Named Credential `VoyageAI`: URL `https://api.voyageai.com`, Generate Authorization Header unchecked, Allow Formulas in HTTP Header checked.

**Claude:**
1. External Credential `Anthropic`: protocol **Custom**, principal `ApiKeyPrincipal` with parameter `ApiKey`, custom header `x-api-key` = `{!$Credential.Anthropic.ApiKey}`.
2. Named Credential `Anthropic`: URL `https://api.anthropic.com`, same options as above.

Add **External Credential Principal Access** for both principals to the `Semantic_Case_Search` permission set.

### 3. Embed existing Cases

```apex
Database.executeBatch(new CaseEmbeddingBatch(), 100);                          // once, for history
System.schedule('Embed new cases', '0 0 * * * ?', new CaseEmbeddingBatch());   // hourly, for new Cases
```

### 4. Add the component

Open a Case → **Edit Page** → drag **Similar Solved Cases** onto the page → Save and activate.

## Run the tests

```bash
sf apex run test --class-names SemanticCaseSearchTest --result-format human --target-org my-org
npm install
npm test        # Jest tests for the Lightning Web Component
```

The Apex tests use topic-based fake embeddings, so "can't sign in" really ranks closest to "login fails" and unrelated Cases are filtered out, just as with real embeddings.

## Extend it

- **Knowledge articles:** embed `Knowledge__kav` summaries the same way and search them alongside Cases.
- **Better resolution text:** add a Resolution field to Case and use it instead of the last comment.
- **Larger volumes:** move the vectors to a vector database or Data Cloud vector search, and keep the same `VoyageClient`.

## Data notice

Case subjects, descriptions and resolution notes are sent to Voyage AI and Anthropic. Make sure this fits your company's data policies.

## License

MIT. See [LICENSE](LICENSE).

---

Built by **[Secret Agent 24](https://secretagent24.com)**: Salesforce consulting, Agentforce and AI integrations.

*Salesforce is a trademark of Salesforce, Inc. Claude is a trademark of Anthropic. Voyage AI is a trademark of its owner. This project is independent and not affiliated with any of these companies.*
