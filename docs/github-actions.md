# Set up GitHub Actions

This repository has no active workflows. To automate deployment in your own copy, save an example below as a file in `.github/workflows/`. The examples are starting points: run them by hand once before you rely on them.

Use a **private** repository for a real instance. Add secrets under *Settings → Secrets and variables → Actions → New repository secret*, or with `gh secret set NAME`.

## Deploy to a server

First install n8n on the server with [`bootstrap.sh`](../deploy/vps/README.md), cloned into `~/n8n-self-hosted`.

| Secret | Value |
|---|---|
| `SERVER_HOST` | Server address |
| `SERVER_USER` | SSH user that can run Docker |
| `SSH_PRIVATE_KEY` | Private key made for this purpose; its public half goes to `~/.ssh/authorized_keys` on the server |
| `SSH_KNOWN_HOSTS` | Output of `ssh-keyscan <server>`, checked against the real server key |

`.github/workflows/deploy-vps.yml`:

```yaml
name: Deploy to server

on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - name: Update and restart
        env:
          SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
          SSH_KNOWN_HOSTS: ${{ secrets.SSH_KNOWN_HOSTS }}
          TARGET: ${{ secrets.SERVER_USER }}@${{ secrets.SERVER_HOST }}
        run: |
          install -m 700 -d ~/.ssh
          printf '%s\n' "$SSH_KNOWN_HOSTS" > ~/.ssh/known_hosts
          (umask 077; printf '%s\n' "$SSH_PRIVATE_KEY" > ~/.ssh/id_deploy)
          ssh -i ~/.ssh/id_deploy "$TARGET" '
            set -e
            cd ~/n8n-self-hosted
            git pull --ff-only
            cd deploy/vps
            docker compose pull -q --ignore-buildable
            docker compose up -d --build --remove-orphans
          '
```

The server needs read access to your repository, for example through a deploy key. `.env` stays on the server and is never in git.

## Deploy to Cloud Run

First complete steps 1–3 of the [Cloud Run guide](../deploy/cloud-run/README.md).

| Secret | Value |
|---|---|
| `GCP_SA_KEY` | JSON key of a service account that may deploy to Cloud Run |
| `DEPLOY_ENV` | The full text of your filled-in `supabase.env` or `cloud-sql.env` |

The service account needs the roles *Cloud Run Admin* and *Service Account User*. Custom nodes also need *Cloud Build Editor*, *Artifact Registry Administrator* and *Storage Admin*. [Workload Identity Federation](https://github.com/google-github-actions/auth#preferred-direct-workload-identity-federation) is a safer replacement for the JSON key.

`.github/workflows/deploy-cloud-run.yml`:

```yaml
name: Deploy to Cloud Run

on:
  workflow_dispatch:

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}
      - uses: google-github-actions/setup-gcloud@v2
      - name: Deploy
        env:
          DEPLOY_ENV: ${{ secrets.DEPLOY_ENV }}
        run: |
          printf '%s\n' "$DEPLOY_ENV" > "$RUNNER_TEMP/deploy.env"
          ./deploy/cloud-run/deploy.sh "$RUNNER_TEMP/deploy.env"
```

## Back up Supabase every day

Saves a database dump to Cloud Storage. Create a private bucket first, and give the service account the role *Storage Object Creator* on it.

| Secret | Value |
|---|---|
| `GCP_SA_KEY` | As above |
| `DB_HOST`, `DB_USER`, `DB_PASSWORD` | Supabase session pooler connection |
| `BACKUP_BUCKET` | Bucket name, without `gs://` |

`.github/workflows/backup.yml`:

```yaml
name: Daily database backup

on:
  schedule:
    - cron: '0 3 * * *'   # 03:00 UTC
  workflow_dispatch:

jobs:
  backup:
    runs-on: ubuntu-latest
    steps:
      - uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}
      - uses: google-github-actions/setup-gcloud@v2
      - name: Dump and upload
        shell: bash   # turns on pipefail, so a failed dump fails the job
        env:
          PGHOST: ${{ secrets.DB_HOST }}
          PGUSER: ${{ secrets.DB_USER }}
          PGPASSWORD: ${{ secrets.DB_PASSWORD }}
          BUCKET: ${{ secrets.BACKUP_BUCKET }}
        run: |
          FILE="n8n_$(date +%Y%m%d_%H%M%S).sql.gz"
          # The postgres version must not be older than the server
          docker run --rm -e PGHOST -e PGUSER -e PGPASSWORD postgres:17 \
            pg_dump -p 5432 -d postgres --no-owner --no-acl | gzip > "$FILE"
          gcloud storage cp "$FILE" "gs://$BUCKET/"
```

Saved credentials are encrypted in the dump. To restore them you also need the encryption key, so keep a copy of it somewhere else.
