#!/usr/bin/env bash
#
# Ein-Klick-Installer fuer ResPi Autoposter (n8n Social) auf Raspberry Pi 4.
# Nur Pi / Docker / n8n — kein ESP, keine Firmware.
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

  PI_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
  if [ -n "${PI_IP:-}" ]; then
    sed -i "s#^N8N_HOST=.*#N8N_HOST=${PI_IP}#" .env
    sed -i "s#^WEBHOOK_URL=.*#WEBHOOK_URL=http://${PI_IP}:5678/#" .env
    log "LAN-IP erkannt und eingetragen: ${PI_IP}"
  fi

  if command -v openssl >/dev/null 2>&1; then
    KEY="$(openssl rand -hex 24)"
    sed -i "s#^N8N_ENCRYPTION_KEY=.*#N8N_ENCRYPTION_KEY=${KEY}#" .env
    log "Sicherer N8N_ENCRYPTION_KEY generiert."
  fi

  warn "Bitte .env pruefen (Passwoerter, TELEGRAM_*, DISCORD_*, Meta/Google/LinkedIn): nano ${PROJECT_DIR}/.env"
else
  log ".env existiert bereits - wird nicht ueberschrieben."
fi

# 4) Container starten -------------------------------------------------------
log "n8n und Portainer werden gestartet ..."
docker compose up -d

# 5) Autorestart-Sequenzen (systemd: Boot-Compose + Watchdog alle 2 Min) ------
if [ -f "${PROJECT_DIR}/scripts/install-autorestart.sh" ]; then
  log "Autorestart-Sequenzen werden eingerichtet ..."
  bash "${PROJECT_DIR}/scripts/install-autorestart.sh" || warn "Autorestart-Setup fehlgeschlagen (spaeter: bash scripts/install-autorestart.sh)"
else
  warn "scripts/install-autorestart.sh fehlt — Watchdog nicht installiert."
fi

PI_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
PI_IP="${PI_IP:-<PI-IP>}"

cat <<EOF

============================================================
 Fertig! ResPi Autoposter laeuft:

   n8n        ->  http://${PI_IP}:5678
   Portainer  ->  https://${PI_IP}:9443   (bzw. http://${PI_IP}:9000)

 Autorestart:
   - nach Boot: docker compose up -d (systemd)
   - alle 2 Min: Watchdog (UI/health → Restart → Workflow heilen)
   - Log: ${PROJECT_DIR}/logs/watchdog.log

 Optionaler Editor im Browser:
   docker compose --profile editor up -d
   code-server ->  http://${PI_IP}:8443

 Workflows importieren (nach .env-Tokens):
   docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
   docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
   docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json
   docker exec n8n n8n import:workflow --input=/workflows/google-maps-to-social.json

   # Telegram-Credential in der UI am Trigger zuweisen, dann Active:
   docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
   docker exec n8n n8n update:workflow --id discordautopost1 --active=true

 Telegram: Text senden → optional /media <url> → /publish
 Details: README.md und DEPLOY-ON-PI.md
============================================================
EOF
