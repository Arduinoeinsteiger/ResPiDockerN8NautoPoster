#!/usr/bin/env bash
#
# Ein-Klick-Installer fuer FeTroc Autoposter (n8n Social) auf dem NUC.
# Zugriff ausschliesslich ueber Cloudflare Tunnel — keine Portfreigabe am Router.
# Ausfuehren DIREKT AUF DEM NUC (per SSH / Terminal):
#
#   bash install-on-nuc.sh
#
# Nicht-interaktiv (z. B. fuer Agenten):
#   CLOUDFLARE_TUNNEL_TOKEN=eyJ... N8N_PUBLIC_HOST=n8n.vgnc.org bash install-on-nuc.sh
#
# Uebernahme vom alten Server: zusaetzlich den alten Schluessel mitgeben,
# sonst sind migrierte Credentials unlesbar:
#   N8N_ENCRYPTION_KEY=<alter-key> bash install-on-nuc.sh
#
# Das Skript ist idempotent - mehrfaches Ausfuehren ist unbedenklich.

set -euo pipefail

REPO_URL="https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git"
BRANCH="main"
REPO_DIR="ResPiDockerN8NautoPoster"

log() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33m!! %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mXX %s\033[0m\n' "$*" >&2; exit 1; }

# Setzt KEY=VALUE in .env — egal ob die Zeile fehlt, gesetzt oder auskommentiert ist.
# Alte Zeilen werden entfernt und der Wert ans Dateiende geschrieben; so muss der
# Wert selbst nicht fuer sed maskiert werden (Tunnel-Token enthalten Sonderzeichen).
set_env() {
  local key="$1" value="$2"
  sed -i "/^#\?${key}=/d" .env
  printf '%s=%s\n' "$key" "$value" >>.env
}

# 1) Docker sicherstellen -----------------------------------------------------
if ! command -v docker >/dev/null 2>&1; then
  log "Docker wird installiert ..."
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker "$USER" || true
  warn "Docker installiert. Ggf. einmal aus- und wieder einloggen, damit die Gruppe greift."
else
  log "Docker ist bereits installiert: $(docker --version)"
fi

if ! docker compose version >/dev/null 2>&1; then
  die "Docker-Compose-Plugin fehlt. Bitte 'docker-compose-plugin' installieren."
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

# 3) Tunnel-Angaben einsammeln ------------------------------------------------
# Variante A: Token aus dem Zero-Trust-Dashboard (Standard).
# Variante B: bestehender Tunnel — ./cloudflared/config.yml + Credentials-JSON.
TUNNEL_MODE="token"
if [ -f "cloudflared/config.yml" ] && [ -z "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]; then
  TUNNEL_MODE="config"
  log "cloudflared/config.yml gefunden - bestehender Tunnel wird uebernommen."
fi

if [ "$TUNNEL_MODE" = "token" ] && [ -z "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]; then
  echo
  echo "Cloudflare Zero Trust > Networks > Tunnels > Tunnel anlegen."
  echo "Aus dem angezeigten Connector-Befehl nur den Token (eyJ...) kopieren."
  read -rsp "CLOUDFLARE_TUNNEL_TOKEN: " CLOUDFLARE_TUNNEL_TOKEN
  echo
fi
[ "$TUNNEL_MODE" = "config" ] || [ -n "${CLOUDFLARE_TUNNEL_TOKEN:-}" ] \
  || die "Kein Tunnel-Token angegeben - Abbruch (ohne Tunnel waere n8n nicht erreichbar)."

if [ -z "${N8N_PUBLIC_HOST:-}" ]; then
  read -rp "Oeffentlicher Hostname fuer n8n (z. B. n8n.vgnc.org): " N8N_PUBLIC_HOST
fi
[ -n "${N8N_PUBLIC_HOST:-}" ] || die "Kein Hostname angegeben - Abbruch."

# 4) .env anlegen / auf Tunnel-Betrieb stellen -------------------------------
if [ ! -f ".env" ]; then
  log ".env wird aus .env.example erstellt ..."
  cp .env.example .env
else
  log ".env existiert bereits - Tokens bleiben erhalten, Tunnel-Werte werden gesetzt."
fi

# Verschluesselungsschluessel: vom alten Server uebernehmen oder neu erzeugen.
if [ -n "${N8N_ENCRYPTION_KEY:-}" ]; then
  set_env N8N_ENCRYPTION_KEY "$N8N_ENCRYPTION_KEY"
  log "N8N_ENCRYPTION_KEY vom alten Server uebernommen."
elif grep -qE '^N8N_ENCRYPTION_KEY=please-change-this-key$' .env || ! grep -qE '^N8N_ENCRYPTION_KEY=.+' .env; then
  set_env N8N_ENCRYPTION_KEY "$(openssl rand -hex 24)"
  log "Neuer N8N_ENCRYPTION_KEY generiert."
else
  log "Bestehender N8N_ENCRYPTION_KEY bleibt unveraendert."
fi

# Kein Port nach aussen: n8n/Portainer hoeren nur auf 127.0.0.1,
# erreichbar wird der Stack allein ueber den Tunnel.
set_env BIND_ADDR "127.0.0.1"
set_env N8N_HOST "$N8N_PUBLIC_HOST"
set_env N8N_PROTOCOL "https"
set_env WEBHOOK_URL "https://${N8N_PUBLIC_HOST}/"
set_env N8N_SECURE_COOKIE "true"
set_env N8N_PROXY_HOPS "1"

if [ "$TUNNEL_MODE" = "config" ]; then
  set_env COMPOSE_PROFILES "tunnel-config"
else
  set_env COMPOSE_PROFILES "tunnel"
  set_env CLOUDFLARE_TUNNEL_TOKEN "$CLOUDFLARE_TUNNEL_TOKEN"
fi

chmod 600 .env

# 5) Container starten -------------------------------------------------------
log "n8n, Portainer und der Cloudflare-Tunnel werden gestartet ..."
docker compose up -d

# 6) Autorestart-Sequenzen (systemd: Boot-Compose + Watchdog alle 2 Min) ------
if [ -f "${PROJECT_DIR}/scripts/install-autorestart.sh" ]; then
  log "Autorestart-Sequenzen werden eingerichtet ..."
  bash "${PROJECT_DIR}/scripts/install-autorestart.sh" || warn "Autorestart-Setup fehlgeschlagen (spaeter: bash scripts/install-autorestart.sh)"
else
  warn "scripts/install-autorestart.sh fehlt - Watchdog nicht installiert."
fi

# 7) Kontrolle ---------------------------------------------------------------
log "Status:"
docker compose ps
echo
echo "Letzte Tunnel-Meldungen:"
docker logs --tail 15 cloudflared 2>&1 || warn "cloudflared-Logs nicht lesbar."

cat <<EOF

============================================================
 Fertig! FeTroc Autoposter laeuft auf dem NUC.

   n8n  ->  https://${N8N_PUBLIC_HOST}

 Kein Port am Router geoeffnet: n8n und Portainer hoeren nur
 auf 127.0.0.1, nach aussen geht es allein ueber den Tunnel.

 Noch im Cloudflare-Dashboard eintragen (Public Hostname):
   ${N8N_PUBLIC_HOST}   ->  http://n8n:5678
   portainer.<domain>   ->  http://portainer:9000   (optional)

 Erster Aufruf von https://${N8N_PUBLIC_HOST}: n8n-Owner-Konto anlegen.
 Vorher am besten eine Cloudflare-Access-Policy davorschalten.

 Workflows importieren (nach .env-Tokens):
   docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
   docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
   docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json
   docker exec n8n n8n import:workflow --input=/workflows/google-maps-to-social.json

   docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
   docker exec n8n n8n update:workflow --id discordautopost1 --active=true

 Details: DEPLOY-ON-NUC.md
============================================================
EOF
