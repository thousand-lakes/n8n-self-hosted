import {
    IDataObject,
    IExecuteFunctions,
    INodeExecutionData,
    INodeType,
    INodeTypeDescription,
} from 'n8n-workflow';

export class HubspotCustomApi implements INodeType {
    description: INodeTypeDescription = {
        displayName: 'HubSpot - Custom API',
        name: 'hubspotCustomApi',
        icon: 'file:logo.svg',
        group: ['transform'],
        version: 1,
        subtitle: '={{$parameter["method"] + ": " + $parameter["path"]}}',
        description: 'Execute custom HTTP requests to HubSpot API using pre-configured authentication',
        defaults: { name: 'HubSpot Custom API' },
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
                displayName: 'HTTP Method',
                name: 'method',
                type: 'options',
                options: [
                    { name: 'GET', value: 'GET' },
                    { name: 'POST', value: 'POST' },
                    { name: 'PUT', value: 'PUT' },
                    { name: 'PATCH', value: 'PATCH' },
                    { name: 'DELETE', value: 'DELETE' },
                ],
                default: 'GET',
                description: 'The HTTP method to use for the request',
            },
            {
                displayName: 'URL Path',
                name: 'path',
                type: 'string',
                default: '',
                required: true,
                placeholder: '/crm/v3/objects/contacts',
                description: 'Endpoint path relative to https://api.hubapi.com (e.g., /crm/v3/objects/contacts)',
            },
            {
                displayName: 'Headers (JSON)',
                name: 'headersJson',
                type: 'string',
                typeOptions: { rows: 3 },
                default: '{\n  "Content-Type": "application/json"\n}',
                description: 'Custom HTTP headers formatted as a JSON object',
            },
            {
                displayName: 'Body (JSON)',
                name: 'bodyJson',
                type: 'string',
                typeOptions: { rows: 8 },
                displayOptions: {
                    show: {
                        method: ['POST', 'PUT', 'PATCH', 'DELETE'],
                    },
                },
                default: '{}',
                description: 'Request payload formatted as JSON. Supports expressions.',
            },
        ],
    };

    async execute(this: IExecuteFunctions): Promise<INodeExecutionData[][]> {
        const items = this.getInputData();
        const returnData: INodeExecutionData[] = [];

        for (let i = 0; i < items.length; i++) {
            try {
                const method = this.getNodeParameter('method', i) as string;
                let path = this.getNodeParameter('path', i) as string;
                const headersJsonStr = this.getNodeParameter('headersJson', i, '{}') as string;

                if (!path.startsWith('/')) {
                    path = `/${path}`;
                }

                const url = `https://api.hubapi.com${path}`;

                let headers: IDataObject = {};
                if (headersJsonStr.trim()) {
                    try {
                        headers = JSON.parse(headersJsonStr) as IDataObject;
                    } catch (err) {
                        const message = err instanceof Error ? err.message : String(err);
                        throw new Error(`Invalid JSON in Headers parameter: ${message}`);
                    }
                }

                const requestOptions: any = {
                    method,
                    url,
                    headers,
                    json: true,
                };

                if (['POST', 'PUT', 'PATCH', 'DELETE'].includes(method)) {
                    const bodyJsonStr = this.getNodeParameter('bodyJson', i, '') as string;
                    if (bodyJsonStr.trim()) {
                        try {
                            requestOptions.body = JSON.parse(bodyJsonStr);
                        } catch (err) {
                            const message = err instanceof Error ? err.message : String(err);
                            throw new Error(`Invalid JSON in Body parameter: ${message}`);
                        }
                    }
                }

                const response = await this.helpers.requestWithAuthentication.call(
                    this,
                    'hubspotAppToken',
                    requestOptions,
                );

                returnData.push({ json: response || { success: true }, pairedItem: { item: i } });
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