# syntax=docker/dockerfile:1

# ---------- Stage 1: build the static site ----------
FROM node:22-alpine AS build
WORKDIR /app

# Install dependencies first so this layer is cached when only source changes
COPY package.json package-lock.json ./
RUN npm ci

COPY . .

# Callsign shown on the telemetry HUD (the site falls back to this when not on github.io)
ARG VITE_CALLSIGN=devops-fikri
ENV VITE_CALLSIGN=${VITE_CALLSIGN}

# Pre-flight gate: fails the build if ship.config.json is invalid
RUN npm test && npm run build

# ---------- Stage 2: serve with nginx ----------
FROM nginx:1.27-alpine AS runtime

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
