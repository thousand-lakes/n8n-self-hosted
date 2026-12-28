import {
    IExecuteFunctions,
    INodeExecutionData,
    INodeType,
    INodeTypeDescription,
} from 'n8n-workflow';

export class HubspotNotes implements INodeType {
    description: INodeTypeDescription = {
        displayName: 'HubSpot - Create Note',
        name: 'hubspotNotes',
        icon: 'file:logo.svg',
        group: ['transform'],
        version: 1,
        subtitle: 'Create Note',
        description: 'Create notes associated with HubSpot deals, contacts, or companies',
        defaults: { name: 'HubSpot Create Note' },
        inputs: ['main'],
        outputs: ['main'],
        credentials: [
            {
                name: 'hubspotAppToken',
                required: true,
            },
        ],
        properties: [
            {
                displayName: 'Note Body',
                name: 'noteBody',
                type: 'string',
                typeOptions: { rows: 5 },
                default: '',
                required: true,
                description: 'Note body text (supports HTML / Markdown)',
            },
            {
                displayName: 'Deal ID',
                name: 'dealId',
                type: 'string',
                default: '',
                description: 'Deal ID to associate the note with',
            },
            {
                displayName: 'Contact ID',
                name: 'contactId',
                type: 'string',
                default: '',
                description: 'Contact ID to associate the note with',
            },
            {
                displayName: 'Company ID',
                name: 'companyId',
                type: 'string',
                default: '',
                description: 'Company ID to associate the note with',
            },
        ],
    };

    async execute(this: IExecuteFunctions): Promise<INodeExecutionData[][]> {
        const items = this.getInputData();
        const returnData: INodeExecutionData[] = [];

        for (let i = 0; i < items.length; i++) {
            try {
                const noteBody = this.getNodeParameter('noteBody', i, '') as string;
                const dealId = this.getNodeParameter('dealId', i, '') as string;
                const contactId = this.getNodeParameter('contactId', i, '') as string;
                const companyId = this.getNodeParameter('companyId', i, '') as string;

                const body: any = {
                    properties: {
                        hs_timestamp: new Date().toISOString(),
                        hs_note_body: noteBody,
                    },
                };

                const associations: any[] = [];
                if (dealId) associations.push({ to: { id: dealId }, types: [{ associationCategory: 'HUBSPOT_DEFINED', associationTypeId: 214 }] });
                if (contactId) associations.push({ to: { id: contactId }, types: [{ associationCategory: 'HUBSPOT_DEFINED', associationTypeId: 202 }] });
                if (companyId) associations.push({ to: { id: companyId }, types: [{ associationCategory: 'HUBSPOT_DEFINED', associationTypeId: 190 }] });

                if (associations.length > 0) body.associations = associations;

                const response = await this.helpers.requestWithAuthentication.call(
                    this,
                    'hubspotAppToken',
                    {
                        method: 'POST',
                        url: 'https://api.hubapi.com/crm/v3/objects/notes',
                        body,
                        json: true,
                    },
                );

                returnData.push({ json: response, pairedItem: { item: i } });
            } catch (error) {
                if (this.continueOnFail()) {
                    const errorMessage = error instanceof Error ? error.message : String(error);
                    returnData.push({ json: { error: errorMessage }, pairedItem: { item: i } });
                    continue;
                }
                throw error;
            }
        }

        return [returnData];
    }
}