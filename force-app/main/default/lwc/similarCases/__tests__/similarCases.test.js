import { createElement } from 'lwc';
import SimilarCases from 'c/similarCases';
import getSimilarCases from '@salesforce/apex/SimilarCasesController.getSimilarCases';
import draftReply from '@salesforce/apex/SimilarCasesController.draftReply';

jest.mock('@salesforce/apex/SimilarCasesController.getSimilarCases', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SimilarCasesController.draftReply', () => ({ default: jest.fn() }), { virtual: true });

const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function render() {
    const element = createElement('c-similar-cases', { is: SimilarCases });
    element.recordId = '500000000000001';
    document.body.appendChild(element);
    return element;
}

describe('c-similar-cases', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('lists similar cases with a match percentage', async () => {
        getSimilarCases.mockResolvedValue([
            { caseId: '500000000000002', caseNumber: '00001001', subject: 'Login fails', status: 'Closed', score: 0.912 }
        ]);
        const element = render();

        element.shadowRoot.querySelector('lightning-button.find').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(getSimilarCases).toHaveBeenCalledWith({ caseId: '500000000000001' });
        const items = element.shadowRoot.querySelectorAll('ul.matches li');
        expect(items.length).toBe(1);
        expect(items[0].textContent).toContain('00001001');
        expect(items[0].textContent).toContain('91% match');
    });

    it('shows a message when nothing similar is found', async () => {
        getSimilarCases.mockResolvedValue([]);
        const element = render();

        element.shadowRoot.querySelector('lightning-button.find').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(element.shadowRoot.querySelector('p.empty')).not.toBeNull();
    });

    it('shows the drafted reply', async () => {
        draftReply.mockResolvedValue('Please reset your password.');
        const element = render();

        element.shadowRoot.querySelector('lightning-button.draft-button').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(element.shadowRoot.querySelector('lightning-textarea.draft').value).toBe('Please reset your password.');
    });

    it('shows the server error message', async () => {
        getSimilarCases.mockRejectedValue({ body: { message: 'Voyage API returned 429' } });
        const element = render();

        element.shadowRoot.querySelector('lightning-button.find').dispatchEvent(new CustomEvent('click'));
        await flushPromises();

        expect(element.shadowRoot.querySelector('p.error').textContent).toBe('Voyage API returned 429');
    });
});
