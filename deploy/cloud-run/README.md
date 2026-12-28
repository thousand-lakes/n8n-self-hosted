# n8n on Cloud Run

One script, two database options:

| | Cloud SQL | Supabase |
|---|---|---|
| Settings file | [`cloud-sql.env.example`](cloud-sql.env.example) | [`supabase.env.example`](supabase.env.example) |
| Connection | Unix socket provided by Cloud Run | Session pooler over TLS |
| Idle cost | The instance is billed all the time | A free plan is available |
| Watch out for | Cost | Free projects are paused after a period of inactivity |

## 1. Prepare Google Cloud

You need the [gcloud CLI](https://cloud.google.com/sdk/docs/install) and a project with billing enabled.

```bash
export GCP_PROJECT=my-gcp-project
gcloud services enable run.googleapis.com secretmanager.googleapis.com --project="$GCP_PROJECT"

# Only for Cloud SQL
gcloud services enable sqladmin.googleapis.com --project="$GCP_PROJECT"

# Only for custom nodes
gcloud services enable cloudbuild.googleapis.com artifactregistry.googleapis.com --project="$GCP_PROJECT"
```

## 2. Prepare the database

**Supabase:** create a project, open *Connect* and copy the *Session pooler* host and user.

**Cloud SQL:** create an instance, a database and a user:

```bash
gcloud sql instances create n8n-db --project="$GCP_PROJECT" --region=europe-north1 \
  --database-version=POSTGRES_17 --edition=enterprise --tier=db-f1-micro
gcloud sql databases create n8n --instance=n8n-db --project="$GCP_PROJECT"
gcloud sql users create n8n --instance=n8n-db --project="$GCP_PROJECT" --prompt-for-password
```

## 3. Store the secrets

The script passes only the names of secrets. The values stay in Secret Manager.

```bash
openssl rand -hex 32 | tr -d '\n' | \
  gcloud secrets create n8n-encryption-key --data-file=- --project="$GCP_PROJECT"

read -rs DB_PASSWORD
printf '%s' "$DB_PASSWORD" | \
  gcloud secrets create n8n-db-password --data-file=- --project="$GCP_PROJECT"
```

**Never change the encryption key later**, or the saved credentials become unreadable. If you are moving an existing n8n, store its current key instead of a new one.

Let the Cloud Run service account read them. Unless you choose another account, this is the Compute Engine default one:

```bash
NUMBER=$(gcloud projects describe "$GCP_PROJECT" --format='value(projectNumber)')
SA="$NUMBER-compute@developer.gserviceaccount.com"

for SECRET in n8n-encryption-key n8n-db-password; do
  gcloud secrets add-iam-policy-binding "$SECRET" --project="$GCP_PROJECT" \
    --member="serviceAccount:$SA" --role=roles/secretmanager.secretAccessor
done

# Only for Cloud SQL
gcloud projects add-iam-policy-binding "$GCP_PROJECT" \
  --member="serviceAccount:$SA" --role=roles/cloudsql.client
```

## 4. Deploy

```bash
cp supabase.env.example supabase.env     # or cloud-sql.env.example
# fill in the file
./deploy.sh supabase.env --dry-run       # print the commands
./deploy.sh supabase.env
```

Run the same command to update n8n or change settings.

The service is public, because webhooks must reach it. **Open it right after the first deployment and create the owner account**, before anyone else does.

## 5. Connect the domain

```bash
gcloud beta run domain-mappings create --service=n8n --domain=n8n.example.com \
  --region=europe-north1 --project="$GCP_PROJECT"
```

Add the DNS records that the command prints. Domain mappings are not available in every region; a load balancer is the alternative.

## Running modes

`RUN_MODE` balances cost against speed:

| Mode | Instances | CPU | Schedules | Use it when |
|---|---|---|---|---|
| `sleep` | 0–1 | Only during requests | Unreliable | You rarely need n8n; the first request can take minutes |
| `on-demand` | 0–1 | Always, while an instance is up | Unreliable | You work in the editor from time to time |
| `always-on` | 1 | Always | Reliable | Workflows must run by themselves |

There is never more than one instance: without a Redis queue, a second one could run the same schedule or webhook twice.

## Turn on custom nodes

Set `CUSTOM_NODES=true` and deploy again. The script builds an image with the nodes from [`/custom-nodes`](../../custom-nodes/) in Cloud Build, stores it in Artifact Registry and deploys it. Set it back to `false` to return to the official image.

## Import existing workflows

Do this once, not on every deployment: an import overwrites workflows with the same ID, including changes made in the editor. In the old instance:

```bash
n8n export:workflow --all --output=workflows.json
```

Then use *Import from file* in the new editor, or run `n8n import:workflow --input=workflows.json` against the new database. Never commit exports: they can contain private data.

## Good to know

- Files that n8n writes to disk disappear when the instance stops. Keep important files in external storage.
- One request can last up to 30 minutes, and workflows have the same limit.
- The health check is at `/health`: Cloud Run reserves the usual `/healthz`.
