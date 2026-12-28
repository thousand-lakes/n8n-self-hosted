#!/usr/bin/env bash
# Deploys n8n to Cloud Run with Cloud SQL or Supabase as the database.
# Usage: ./deploy.sh <env-file> [--dry-run]
#   --dry-run  print the gcloud commands without running them
set -euo pipefail

ENV_FILE="${1:-}"
DRY_RUN=false
[ "${2:-}" = "--dry-run" ] && DRY_RUN=true

if [ ! -f "${ENV_FILE}" ]; then
    echo "Usage: $0 <env-file> [--dry-run]" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CUSTOM_NODES_DIR="${SCRIPT_DIR}/../../custom-nodes"

# shellcheck disable=SC1090
. "$(realpath "${ENV_FILE}")"

run() {
    if [ "${DRY_RUN}" = true ]; then
        printf '%q ' "$@"; echo
    else
        "$@"
    fi
}

require() {
    local name
    for name in "$@"; do
        if [ -z "${!name:-}" ]; then
            echo "${name} is not set in ${ENV_FILE}" >&2
            exit 1
        fi
    done
}

require GCP_PROJECT GCP_REGION SERVICE_NAME N8N_VERSION DOMAIN_NAME TIMEZONE \
    DATA_AGE_HOURS RUN_MODE DB_TARGET DB_NAME DB_USER \
    ENCRYPTION_KEY_SECRET DB_PASSWORD_SECRET

# --- Running mode -------------------------------------------------------------
case "${RUN_MODE}" in
    sleep)     CPU_FLAG=--cpu-throttling;    MIN_INSTANCES=0; POOL_SIZE=2 ;;
    on-demand) CPU_FLAG=--no-cpu-throttling; MIN_INSTANCES=0; POOL_SIZE=5 ;;
    always-on) CPU_FLAG=--no-cpu-throttling; MIN_INSTANCES=1; POOL_SIZE=5 ;;
    *) echo "RUN_MODE must be sleep, on-demand or always-on" >&2; exit 1 ;;
esac

# --- n8n settings -------------------------------------------------------------
ENV_VARS=(
    "N8N_WEBHOOK_URL=https://${DOMAIN_NAME}/"
    "N8N_EDITOR_BASE_URL=https://${DOMAIN_NAME}/"
    "N8N_HOST=${DOMAIN_NAME}"
    "N8N_PORT=5678"
    "N8N_PROTOCOL=https"
    "N8N_PROXY_HOPS=1"
    # Cloud Run reserves the default path /healthz
    "N8N_ENDPOINT_HEALTH=health"
    "GENERIC_TIMEZONE=${TIMEZONE}"
    # Matches the 30-minute Cloud Run request timeout below
    "EXECUTIONS_TIMEOUT=1800"
    # Upper limit for workflows that set their own timeout
    "EXECUTIONS_TIMEOUT_MAX=18000"
    # Without websocket the editor drops into offline mode
    "N8N_PUSH_BACKEND=websocket"
    "N8N_CONCURRENCY_PRODUCTION_LIMIT=5"
    "EXECUTIONS_DATA_PRUNE=true"
    "EXECUTIONS_DATA_MAX_AGE=${DATA_AGE_HOURS}"
    "EXECUTIONS_DATA_SAVE_ON_SUCCESS=all"
    "DB_TYPE=postgresdb"
    "DB_POSTGRESDB_DATABASE=${DB_NAME}"
    "DB_POSTGRESDB_USER=${DB_USER}"
    "DB_POSTGRESDB_POOL_SIZE=${POOL_SIZE}"
    "DB_POSTGRESDB_CONNECTION_TIMEOUT=60000"
)

# --- Database -----------------------------------------------------------------
DB_FLAGS=()
case "${DB_TARGET}" in
    cloud-sql)
        require CLOUD_SQL_INSTANCE
        # Cloud Run mounts the instance as a Unix socket
        ENV_VARS+=("DB_POSTGRESDB_HOST=/cloudsql/${CLOUD_SQL_INSTANCE}" "DB_POSTGRESDB_PORT=5432")
        DB_FLAGS+=("--set-cloudsql-instances=${CLOUD_SQL_INSTANCE}")
        ;;
    supabase)
        require DB_HOST DB_PORT
        # Encrypted, but the server certificate is not verified. To verify it,
        # pass the Supabase CA in DB_POSTGRESDB_SSL_CA and drop the last line.
        ENV_VARS+=(
            "DB_POSTGRESDB_HOST=${DB_HOST}"
            "DB_POSTGRESDB_PORT=${DB_PORT}"
            "DB_POSTGRESDB_SSL_ENABLED=true"
            "DB_POSTGRESDB_SSL_REJECT_UNAUTHORIZED=false"
        )
        ;;
    *) echo "DB_TARGET must be cloud-sql or supabase" >&2; exit 1 ;;
esac

# --- Image --------------------------------------------------------------------
IMAGE="docker.io/n8nio/n8n:${N8N_VERSION}"
if [ "${CUSTOM_NODES:-false}" = true ]; then
    require ARTIFACT_REPO
    IMAGE="${GCP_REGION}-docker.pkg.dev/${GCP_PROJECT}/${ARTIFACT_REPO}/n8n-custom:${N8N_VERSION}-$(date +%Y%m%d%H%M%S)"

    if [ "${DRY_RUN}" = true ] || ! gcloud artifacts repositories describe "${ARTIFACT_REPO}" \
        --project="${GCP_PROJECT}" --location="${GCP_REGION}" >/dev/null 2>&1; then
        run gcloud artifacts repositories create "${ARTIFACT_REPO}" \
            --project="${GCP_PROJECT}" --location="${GCP_REGION}" --repository-format=docker
    fi
    run gcloud builds submit "${CUSTOM_NODES_DIR}" \
        --project="${GCP_PROJECT}" \
        --config="${CUSTOM_NODES_DIR}/cloudbuild.yaml" \
        --substitutions="_IMAGE=${IMAGE},_N8N_VERSION=${N8N_VERSION}"
fi

# --- Deploy -------------------------------------------------------------------
# --max-instances=1: without Redis queue mode n8n must not scale out, or
# schedules and webhooks could run twice.
# "^|^" makes "|" the separator, so values may contain commas.
run gcloud run deploy "${SERVICE_NAME}" \
    --project="${GCP_PROJECT}" \
    --region="${GCP_REGION}" \
    --image="${IMAGE}" \
    --port=5678 \
    --cpu=1 \
    --memory=2Gi \
    "${CPU_FLAG}" \
    --min-instances="${MIN_INSTANCES}" \
    --max-instances=1 \
    --timeout=1800s \
    --session-affinity \
    --allow-unauthenticated \
    "${DB_FLAGS[@]}" \
    --set-env-vars="^|^$(IFS='|'; echo "${ENV_VARS[*]}")" \
    --set-secrets="N8N_ENCRYPTION_KEY=${ENCRYPTION_KEY_SECRET}:latest,DB_POSTGRESDB_PASSWORD=${DB_PASSWORD_SECRET}:latest"
