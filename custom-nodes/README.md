# Custom nodes

A small collection of n8n nodes that can be built into any setup in this repository. It may grow over time.

## Nodes

| Node | What it does |
|---|---|
| **HubSpot - Create Note** | Creates a note and links it to a deal, a contact, a company, or several of them at once |
| **HubSpot - Custom API** | Sends any request to the HubSpot API: choose a method and a path, add free-form JSON |

The second one is deliberately simple. It does what an HTTP Request node could do, but with the HubSpot address and authentication already in place, and it is easy to recognize on the canvas.

Both use n8n's built-in **HubSpot App Token** credential.

## Add them to a setup

They are off by default.

- **Small server:** uncomment `COMPOSE_FILE` in `deploy/vps/.env`, then run `docker compose up -d --build`
- **Cloud Run:** set `CUSTOM_NODES=true` in your env file, then run `./deploy.sh <env-file>`
- **Any other Docker setup:** build the image and use it instead of `n8nio/n8n`:

  ```bash
  docker build --build-arg N8N_VERSION=3.7.6 -t n8n-with-custom-nodes .
  ```

In the editor, search for "HubSpot -" in the node panel.

If you turn the nodes off again, workflows that use them stop working until you turn them back on.

## How it works

The [Dockerfile](Dockerfile) compiles the TypeScript sources and copies the result into the official n8n image, at `/opt/n8n-custom-nodes`. The variable `N8N_CUSTOM_EXTENSIONS` tells n8n to load nodes from there. The folder is outside `/home/node/.n8n` on purpose: a data volume mounted at that path would hide them.

## Add your own node

1. Create `nodes/<Group>/<Name>.node.ts`. The class name must match the file name: `MyNode` in `MyNode.node.ts`.
2. Put its `.svg` icon in the same folder and refer to it as `file:<icon>.svg`.
3. Check that it compiles: `npm ci && npm run build`.
4. Rebuild the image. New files are picked up automatically.
5. Add the node to the table above.

Do not rename the `name` field of a node that is already in use: saved workflows refer to it.

See the [n8n documentation](https://docs.n8n.io/integrations/creating-nodes/overview/) for the node format.
