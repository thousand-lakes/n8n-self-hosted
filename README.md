# n8n self-hosted

Three ways to run your own [n8n](https://n8n.io), plus a small collection of custom nodes that can be built into any of them.

| Setup | Database | Good for | Trade-off |
|---|---|---|---|
| [Small server](deploy/vps/) | SQLite | A cheap VPS with little memory | You look after the server |
| [Cloud Run + Cloud SQL](deploy/cloud-run/) | Cloud SQL for PostgreSQL | Staying entirely inside Google Cloud | The database costs money even when n8n is idle |
| [Cloud Run + Supabase](deploy/cloud-run/) | Supabase PostgreSQL | Lowest idle cost | Slow first request in sleep mode |

## Quick start

**Small server** (Debian 12 or Ubuntu 22.04+). One script prepares a clean machine and starts n8n with HTTPS:

```bash
git clone https://github.com/thousand-lakes/n8n-self-hosted.git
cd n8n-self-hosted/deploy/vps
DOMAIN=n8n.example.com TIMEZONE=Europe/Helsinki bash bootstrap.sh
```

**Cloud Run.** Choose a database, fill in one file and deploy:

```bash
cd deploy/cloud-run
cp supabase.env.example supabase.env     # or cloud-sql.env.example
./deploy.sh supabase.env --dry-run       # print the commands first
./deploy.sh supabase.env
```

The secrets must exist before the first deployment. See the [Cloud Run guide](deploy/cloud-run/README.md).

## Custom nodes

[`custom-nodes/`](custom-nodes/) holds the collection, currently two HubSpot nodes. They are **off by default**, and every setup then runs the official n8n image. One setting builds them into the same container:

| Setup | Setting |
|---|---|
| Small server | Uncomment `COMPOSE_FILE` in `.env` |
| Cloud Run | `CUSTOM_NODES=true` in the env file |

## Repository map

```
deploy/vps/         Docker Compose, Caddy, server preparation, weekly maintenance
deploy/cloud-run/   one deploy script, one settings example per database
custom-nodes/       node sources and the Dockerfile that adds them to n8n
docs/               how to set up GitHub Actions
AGENTS.md           notes for AI coding agents
```

There are no active GitHub Actions here. [docs/github-actions.md](docs/github-actions.md) has examples to copy.

## Status

This is a demonstration project, based on setups that ran on a real server and on Cloud Run. For this repository they were cleaned up, updated to n8n 3.7.6 and checked locally. The Cloud Run deployment originally ran through GitHub Actions; `deploy.sh` is a rewrite of it, checked in dry-run mode.

## License

[MIT](LICENSE) for the contents of this repository. n8n has [its own license](https://github.com/n8n-io/n8n/blob/master/LICENSE.md). HubSpot is a trademark of HubSpot, Inc.; this project is not affiliated with it.
