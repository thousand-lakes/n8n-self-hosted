# Official n8n image plus the custom nodes from this folder.
ARG N8N_VERSION=3.7.6

FROM node:24-slim AS builder
WORKDIR /build
COPY package.json package-lock.json tsconfig.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund
COPY nodes ./nodes
RUN npm run build

FROM n8nio/n8n:${N8N_VERSION}
# Not under /home/node/.n8n: a data volume mounted there would hide the nodes.
COPY --from=builder /build/dist/nodes /opt/n8n-custom-nodes
ENV N8N_CUSTOM_EXTENSIONS=/opt/n8n-custom-nodes
