#!/usr/bin/env bash
# Hinweis-Skript nach SSH (Zone 3 in DEPLOY-ON-PI.md). Installiert nichts selbst.
# ResPi Autoposter — nur Pi/Docker/n8n (kein ESP).
# Auf dem Pi:
#   bash /pfad/zu/ResPiDockerN8NautoPoster/prepare-and-deploy.sh
# Vom Laptop (LAN-IP bevorzugen):
#   scp -r ResPiDockerN8NautoPoster/ USER@192.168.1.8:~/
#   ssh USER@192.168.1.8 'bash ~/ResPiDockerN8NautoPoster/install-on-pi.sh'

set -euo pipefail
cd "$(dirname "$0")"

echo "Pi-IP (LAN-Beispiel): 192.168.1.8  |  WLAN/mDNS oft: raspberrypi.local"
echo "Ordner: $(pwd)"
echo
echo "Naechster Schritt auf dem Pi:"
echo "  bash install-on-pi.sh"
echo
echo "Danach in .env setzen:"
echo "  DISCORD_WEBHOOK_URL=https://discord.com/api/webhooks/..."
echo "  TELEGRAM_BOT_TOKEN=..."
echo "  TELEGRAM_ALLOWED_CHAT_ID=..."
echo "  optional: META_*, GOOGLE_*, LINKEDIN_*"
echo "  N8N_BASIC_AUTH_PASSWORD=..."
echo "  N8N_HOST=<LAN-IP>  WEBHOOK_URL=http://<LAN-IP>:5678/"
echo "  docker compose up -d"
echo
echo "Workflows:"
echo "  docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json"
echo "  docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json"
echo "  docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json"
echo "  docker exec n8n n8n import:workflow --input=/workflows/google-maps-to-social.json"
echo "  # Telegram-Credential in UI zuweisen, dann:"
echo "  docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true"
echo "  docker exec n8n n8n update:workflow --id discordautopost1 --active=true"
echo
echo "Telegram: Text → /media <url> (optional) → /publish"
echo "Details: README.md und DEPLOY-ON-PI.md"
