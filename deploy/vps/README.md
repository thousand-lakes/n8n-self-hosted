# n8n on a small server

n8n with SQLite behind Caddy, which obtains HTTPS certificates by itself. Tuned for a weak machine: 2 GB of swap, a 1 GB memory limit for n8n, at most 5 workflows at a time, and automatic clean-up of old executions.

## Before you start

- A server with Debian 12 or Ubuntu 22.04+ and a user with `sudo`
- A DNS record that points your domain to the server
- SSH on port 22. The script turns on a firewall that allows only ports 22, 80 and 443, so **change `bootstrap.sh` first if your SSH uses another port**

## Install

```bash
git clone https://github.com/thousand-lakes/n8n-self-hosted.git
cd n8n-self-hosted/deploy/vps
DOMAIN=n8n.example.com TIMEZONE=Europe/Helsinki bash bootstrap.sh
```

[`bootstrap.sh`](bootstrap.sh) prepares the server and starts everything:

1. Installs system packages
2. Adds 2 GB of swap
3. Configures the firewall
4. Installs Docker
5. Creates `.env`, schedules weekly maintenance and starts the containers

It is safe to run again: existing settings and data are kept. Open your domain afterwards and create the owner account.

## Settings

Everything is in `.env`. Apply changes with:

```bash
docker compose up -d --build
```

To update n8n, set a new `N8N_VERSION` and run the same command. Back up first.

## Turn on custom nodes

Uncomment this line in `.env`, then apply the changes:

```
COMPOSE_FILE=docker-compose.yml:docker-compose.custom-nodes.yml
```

Docker builds an image with the nodes from [`/custom-nodes`](../../custom-nodes/). Comment the line out to return to the official image.

## Back up and move

All data, including the encryption key, is in the Docker volume `n8n_data`. To save it:

```bash
docker compose stop n8n
docker run --rm -v n8n_data:/data -v "$PWD":/backup alpine tar czf /backup/n8n_data.tar.gz -C /data .
docker compose start n8n
```

Keep the archive private: it holds both the credentials and the key that decrypts them.

If you move only the database, also copy the key from `/home/node/.n8n/config` into `N8N_ENCRYPTION_KEY` in the new `.env`. Without it the saved credentials cannot be decrypted.

## Maintenance

[`maintenance.sh`](maintenance.sh) runs every Sunday at 03:30 server time. It stops n8n briefly, compacts the database and removes unused Docker images.
