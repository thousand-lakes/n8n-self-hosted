#!/usr/bin/env bash
# Weekly SQLite maintenance. bootstrap.sh adds it to cron.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

# Start n8n again even if the database step fails
trap 'docker compose start n8n' EXIT

# Stop only n8n, so that VACUUM does not meet a locked database (Caddy stays up)
docker compose stop n8n

# Compact and re-index the database in a throwaway container
docker run --rm -v n8n_data:/data alpine/sqlite /data/database.sqlite \
    "PRAGMA wal_checkpoint(TRUNCATE); VACUUM; ANALYZE;"

docker image prune -f >/dev/null 2>&1
