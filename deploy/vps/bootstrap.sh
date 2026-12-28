#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Prepares a clean server and starts n8n + Caddy + SQLite. Safe to run again.
# Target OS: Debian 12 / Ubuntu 22.04+
# Usage: DOMAIN=n8n.example.com TIMEZONE=Europe/Helsinki bash bootstrap.sh
# DOMAIN and TIMEZONE are used only on the first run, to create .env.
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

DOMAIN="${DOMAIN:-}"
TIMEZONE="${TIMEZONE:-Europe/Helsinki}"
TARGET_USER="${SUDO_USER:-$(id -un)}"

if [ ! -f .env ] && [ -z "${DOMAIN}" ]; then
    echo "First run: set the domain, e.g. DOMAIN=n8n.example.com bash bootstrap.sh" >&2
    exit 1
fi

echo "=== [1/5] Updating system packages and installing prerequisites ==="
export DEBIAN_FRONTEND=noninteractive
sudo apt-get update -qq
sudo apt-get install -y -qq curl ca-certificates gnupg ufw cron

echo "=== [2/5] Configuring 2GB Swap (OOM protection for low-RAM VPS) ==="
if ! sudo swapon --show | grep -q '/swapfile'; then
    if [ ! -f /swapfile ]; then
        sudo fallocate -l 2G /swapfile || sudo dd if=/dev/zero of=/swapfile bs=1M count=2048
        sudo chmod 600 /swapfile
        sudo mkswap /swapfile >/dev/null
    fi
    sudo swapon /swapfile
    grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab >/dev/null
    echo "-> 2GB Swap activated."
else
    echo "-> Swap already active, skipping."
fi

echo "=== [3/5] Configuring UFW firewall (SSH, HTTP, HTTPS) ==="
sudo ufw allow 22/tcp >/dev/null
sudo ufw allow 80/tcp >/dev/null
sudo ufw allow 443/tcp >/dev/null
sudo ufw --force enable >/dev/null

echo "=== [4/5] Installing Docker Engine and Docker Compose plugin ==="
if ! command -v docker &> /dev/null; then
    sudo install -m 0755 -d /etc/apt/keyrings
    . /etc/os-release
    curl -fsSL "https://download.docker.com/linux/${ID}/gpg" | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${ID} ${VERSION_CODENAME} stable" | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
    sudo apt-get update -qq
    sudo apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-compose-plugin
    sudo systemctl enable --now docker
    echo "-> Docker installed."
else
    echo "-> Docker already installed ($(docker --version)), skipping."
fi

# Ensure SSH user can run docker commands without sudo (takes effect at the next login)
if [ "${TARGET_USER}" != "root" ]; then
    sudo usermod -aG docker "${TARGET_USER}"
fi

echo "=== [5/5] Preparing environment, checking SQLite DB, and starting stack ==="
if VOLUME_PATH=$(sudo docker volume inspect n8n_data --format '{{ .Mountpoint }}' 2>/dev/null) \
    && sudo test -f "${VOLUME_PATH}/database.sqlite"; then
    DB_SIZE=$(sudo du -h "${VOLUME_PATH}/database.sqlite" | cut -f1)
    echo "-> Existing SQLite database found (${DB_SIZE}). It will be kept."
else
    echo "-> No SQLite database found. n8n will create one on startup."
fi

# Create .env from .env.example if missing
if [ ! -f .env ]; then
    cp .env.example .env
    sed -i "s|^DOMAIN_NAME=.*|DOMAIN_NAME=${DOMAIN}|" .env
    sed -i "s|^TIMEZONE=.*|TIMEZONE=${TIMEZONE}|" .env
    echo "-> Created .env from .env.example"
fi

chmod +x "${SCRIPT_DIR}/maintenance.sh"
CRON_JOB="30 3 * * 0 ${SCRIPT_DIR}/maintenance.sh >> ${SCRIPT_DIR}/maintenance.log 2>&1"
# "|| true": an empty crontab is not an error
OTHER_JOBS="$(crontab -l 2>/dev/null | grep -vF "${SCRIPT_DIR}/maintenance.sh" || true)"
printf '%s\n' "${OTHER_JOBS}" "${CRON_JOB}" | sed '/^$/d' | crontab -

# --ignore-buildable and --build matter only when custom nodes are enabled in .env
sudo docker compose pull -q --ignore-buildable
sudo docker compose up -d --build --remove-orphans

echo "=== Deployment complete! Access n8n at https://$(grep "^DOMAIN_NAME=" .env | cut -d= -f2) ==="