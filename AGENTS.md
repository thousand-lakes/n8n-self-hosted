# Notes for AI agents

A demonstration repository: three ways to self-host n8n and a collection of custom nodes. No live system is connected to it.

## Where things are

| Task | Files |
|---|---|
| Run n8n on a server | `deploy/vps/` |
| Run n8n on Cloud Run | `deploy/cloud-run/deploy.sh` and one `*.env.example` per database |
| Add or change a node | `custom-nodes/nodes/<Group>/` |
| Set up CI | `docs/github-actions.md` (examples only, nothing is active) |

## Help the user choose

- Has a server, or wants the simplest setup: `deploy/vps`.
- Wants everything inside Google Cloud: Cloud Run with `cloud-sql.env.example`.
- Wants the lowest idle cost: Cloud Run with `supabase.env.example`.
- Relies on schedules on Cloud Run: `RUN_MODE=always-on`. Other modes scale to zero, and schedules do not run then.

## Custom nodes

- Off by default. Server: uncomment `COMPOSE_FILE` in `.env`. Cloud Run: `CUSTOM_NODES=true`.
- The image keeps them in `/opt/n8n-custom-nodes`. Do not move them under `/home/node/.n8n`: the data volume hides that path.
- To add one, create `custom-nodes/nodes/<Group>/<Name>.node.ts`. The class name must match the file name. Icons are `.svg` files in the same folder. Then add the node to `custom-nodes/README.md`.
- Do not change the `name` of an existing node: saved workflows refer to it.

## Check changes locally

```bash
bash -n deploy/vps/*.sh deploy/cloud-run/deploy.sh

# Server: valid with and without custom nodes
cd deploy/vps
docker compose --env-file .env.example config -q
docker compose --env-file .env.example -f docker-compose.yml -f docker-compose.custom-nodes.yml config -q

# Cloud Run: prints commands, calls nothing
cd ../cloud-run
./deploy.sh supabase.env.example --dry-run
./deploy.sh cloud-sql.env.example --dry-run

# Custom nodes
cd ../../custom-nodes
npm ci && npm run build
docker build -t n8n-with-custom-nodes:test .
```

## Rules

- Never commit secrets, `.env` files, or exported workflows and credentials. Use `example.com` and placeholders.
- Never change or regenerate `N8N_ENCRYPTION_KEY` of an existing instance: saved credentials become unreadable.
- Do not deploy, run `bootstrap.sh`, or create cloud resources unless the user asks for it.
- Keep `--max-instances=1` on Cloud Run. This setup has no Redis queue, so n8n cannot scale out.
- `N8N_VERSION` is pinned in several files. When you change it, find them all with `grep -rn "3\.7\.6" .` and check that the environment variables are still supported.
