#!/usr/bin/env bash
#
# Ein-Klick-Installer fuer das n8n Auto-Post Setup auf einem Raspberry Pi 4 (oder anderem Linux).
# Ausfuehren DIREKT AUF DEM PI (per SSH / Terminal):
#
#   bash install-on-pi.sh
#
# Das Skript ist idempotent - mehrfaches Ausfuehren ist unbedenklich.

set -euo pipefail

REPO_URL="https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git"
BRANCH="main"
REPO_DIR="ResPiDockerN8NautoPoster"

log() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m!! %s\033[0m\n' "$*"; }

# 1) Docker sicherstellen -----------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  log "Docker wird installiert ..."
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker "$USER" || true
  warn "Docker installiert. Ggf. einmal aus- und wieder einloggen, damit die Gruppe greift."
else
  log "Docker ist bereits installiert: $(docker --version)"
fi

# Compose-Plugin pruefen
if ! docker compose version >/dev/null 2>&1; then
  warn "Docker-Compose-Plugin fehlt. Bitte 'docker-compose-plugin' installieren."
fi

# 2) Projektdateien holen/aktualisieren --------------------------------------
# Falls das Skript bereits im Projekt-Root liegt, diesen nutzen; sonst klonen.
if [ -f "docker-compose.yml" ] && [ -d "workflows" ]; then
  PROJECT_DIR="$(pwd)"
  log "Projektdateien im aktuellen Verzeichnis gefunden: $PROJECT_DIR"
else
  if [ ! -d "$REPO_DIR" ]; then
    log "Repository wird geklont ..."
    git clone "$REPO_URL"
  fi
  cd "$REPO_DIR"
  git fetch origin "$BRANCH"
  git checkout "$BRANCH"
  git pull origin "$BRANCH" || true
  PROJECT_DIR="$(pwd)"
fi

# 3) .env anlegen (falls nicht vorhanden) ------------------------------------
if [ ! -f ".env" ]; then
  log ".env wird aus .env.example erstellt ..."
  cp .env.example .env

  # LAN-IP automatisch ermitteln und eintragen
  PI_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
  if [ -n "${PI_IP:-}" ]; then
    sed -i "s#^N8N_HOST=.*#N8N_HOST=${PI_IP}#" .env
    sed -i "s#^WEBHOOK_URL=.*#WEBHOOK_URL=http://${PI_IP}:5678/#" .env
    log "LAN-IP erkannt und eingetragen: ${PI_IP}"
  fi

  # Sicheren Encryption-Key erzeugen (nur wenn openssl vorhanden)
  if command -v openssl >/dev/null 2>&1; then
    KEY="$(openssl rand -hex 24)"
    sed -i "s#^N8N_ENCRYPTION_KEY=.*#N8N_ENCRYPTION_KEY=${KEY}#" .env
    log "Sicherer N8N_ENCRYPTION_KEY generiert."
  fi

  warn "Bitte .env pruefen und Passwoerter setzen (N8N_BASIC_AUTH_PASSWORD, CODE_SERVER_PASSWORD, SOCIAL_WEBHOOK_URL, GOOGLE_POSTS_URL): nano ${PROJECT_DIR}/.env"
else
  log ".env existiert bereits - wird nicht ueberschrieben."
fi

# 4) Container starten -------------------------------------------------------
log "n8n und Portainer werden gestartet ..."
docker compose up -d

PI_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
PI_IP="${PI_IP:-<PI-IP>}"

cat <<EOF

============================================================
 Fertig! Dienste laufen:

   n8n        ->  http://${PI_IP}:5678
   Portainer  ->  https://${PI_IP}:9443   (bzw. http://${PI_IP}:9000)

 Optionaler Editor im Browser (nur bei Bedarf):
   docker compose --profile editor up -d
   code-server ->  http://${PI_IP}:8443

 Workflows importieren: siehe README.md
============================================================
EOF
