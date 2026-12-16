import { LightningElement, api } from 'lwc';
import getSimilarCases from '@salesforce/apex/SimilarCasesController.getSimilarCases';
import draftReply from '@salesforce/apex/SimilarCasesController.draftReply';

/**
 * Shows solved Cases that are similar in meaning to the current Case,
 * and drafts a reply based on how they were solved.
 */
export default class SimilarCases extends LightningElement {
    @api recordId;

    matches;
    draft;
    error;
    isLoading = false;

    get hasMatches() {
        return Array.isArray(this.matches) && this.matches.length > 0;
    }

    get showEmpty() {
        return Array.isArray(this.matches) && this.matches.length === 0;
    }

    get rows() {
        return (this.matches || []).map((match) => ({
            ...match,
            url: '/' + match.caseId,
            scoreLabel: Math.round(match.score * 100) + '% match'
        }));
    }

    async handleFind() {
        await this.run(async () => {
            this.matches = await getSimilarCases({ caseId: this.recordId });
        });
    }

    async handleDraft() {
        await this.run(async () => {
            this.draft = await draftReply({ caseId: this.recordId });
        });
    }

    async run(action) {
        this.isLoading = true;
        this.error = undefined;
        try {
            await action();
        } catch (e) {
            this.error = (e && e.body && e.body.message) || (e && e.message) || 'Something went wrong.';
        } finally {
            this.isLoading = false;
        }
    }
}
