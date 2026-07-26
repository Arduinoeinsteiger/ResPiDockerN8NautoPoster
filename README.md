# ResPi Autoposter — n8n Social auf Raspberry Pi (Docker)

**Nur** Raspberry Pi + Docker + [n8n](https://n8n.io/) fuer Social-Autoposting.
**Kein ESP**, keine PlatformIO-Firmware, keine Hardware-Kopplung — dieses Repo ist
ausschliesslich der Pi-/n8n-Stack.

Importierbare Workflows posten zeitgesteuert oder per **Telegram-Bot** (Entwurf
bearbeiten → `/publish`) parallel nach:

| Plattform | Mechanismus |
|-----------|-------------|
| Discord | Incoming Webhook |
| Facebook | Meta Graph API (`/{page-id}/feed`) |
| Instagram | Meta Graph API (Media-Container + `media_publish`; braucht Bild-URL) |
| Google Business / Maps | Business Profile `localPosts` |
| LinkedIn | UGC Posts API (`/v2/ugcPosts`) |

## Inhalt

| Datei | Zweck |
|-------|--------|
| `docker-compose.yml` | n8n + Portainer (+ optional code-server) |
| `.env.example` | Alle Platzhalter (Telegram, Meta, Google, LinkedIn, Discord) |
| `workflows/telegram-editor-publish.json` | **Hauptweg:** Telegram-Editor + Publish auf alle APIs |
| `workflows/auto-post-social.json` | Zeitgesteuerter Multi-Platform-Post |
| `workflows/discord-autopost.json` | Nur Discord (einfacher Einstieg) |
| `workflows/google-maps-to-social.json` | Google-Posts lesen → an Webhook/Social weiterleiten |
| `DEPLOY-ON-PI.md` | Zone-Denkdurchgang (SSH vor Docker) |
| `install-on-pi.sh` | Ein-Klick-Installer auf dem Pi |

## Voraussetzungen

- **Raspberry Pi OS Lite 64-bit** (ARM64), SSH erreichbar
- Details: [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md) (Zone 1–3 vor Zone 4)
- Docker + Compose: kommt mit `install-on-pi.sh`, sonst `curl -fsSL https://get.docker.com | sh`

## Schnellstart

```bash
git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
cd ResPiDockerN8NautoPoster
bash install-on-pi.sh
```

Danach `.env` ergaenzen (Tokens, Webhooks), `docker compose up -d`, Workflows importieren.

## Manuell

```bash
cd ResPiDockerN8NautoPoster
cp .env.example .env
nano .env          # siehe Abschnitte unten
docker compose up -d
# UI: http://<PI-IP>:5678
```

Wichtige `.env`-Felder: `N8N_BASIC_AUTH_*`, `N8N_HOST` / `WEBHOOK_URL`, `N8N_ENCRYPTION_KEY`
(`openssl rand -hex 24`, danach nie aendern), Plattform-Tokens aus `.env.example`.

## Workflows — Ueberblick

```
telegram-editor-publish   ← interaktiv: Text/Media in Telegram, /publish → alle APIs
auto-post-social          ← Schedule 09:00 → Fan-out Discord/FB/IG/Google/LinkedIn
discord-autopost          ← Schedule → nur Discord (ohne OAuth)
google-maps-to-social     ← Google localPosts lesen → SOCIAL_WEBHOOK_URL
```

### Workflow 1 (empfohlen): Telegram Editor + Publish

Datei: `workflows/telegram-editor-publish.json`  
Name in n8n: **Telegram Editor + Multi-Platform Publish** · ID: `telegrameditorpub1`

**Einrichten**

1. Bot bei [@BotFather](https://t.me/BotFather) anlegen → Token in `.env` als
   `TELEGRAM_BOT_TOKEN`.
2. Eigene Chat-ID ermitteln (z. B. [@userinfobot](https://t.me/userinfobot)) →
   `TELEGRAM_ALLOWED_CHAT_ID`.
3. `docker compose up -d` (damit Env im Container ankommt).
4. In n8n: **Credentials → Telegram API** mit demselben Bot-Token anlegen.
5. Workflow importieren und am Node **Telegram Trigger** das Credential zuweisen.
6. Workflow **Active** schalten.
7. Plattform-Tokens in `.env` setzen (siehe unten). Ohne Token schlagen die
   jeweiligen HTTP-Nodes fehl (mit `neverError` — Ergebnis kommt als Telegram-Status).

**Bedienung im Chat mit dem Bot**

Nach dem Entwurf antwortet der Bot mit **Emoji-Inline-Buttons** (Callback Queries),
z. B. 📢 Veröffentlichen · 👀 Vorschau · ❌ Abbrechen · 📡 Plattformen · 🔗 Verbinden:

| Button / Befehl | Wirkung |
|-----------------|--------|
| Text senden | Entwurf speichern + Hauptmenü |
| **Veröffentlichen** → **Jetzt posten** | Fan-out nur auf gewählte Plattformen |
| **Vorschau** / `/show` | Titel, Text, Media, Plattformen, Timing |
| **Optionen** | Titel, Media-URL, Text/Body, Sofort vs. Zeit planen |
| **Plattformen** | Discord / FB / IG / Google / LinkedIn einzeln umschalten |
| **Verbinden** / `/connect` | Einmaliges Credential-Setup |
| **Abbrechen** / `/cancel` | Entwurf verwerfen |
| `/media`, `/title`, `/webhook` | Direkt setzen |

**Verbinden (einmalig)**

- **Discord:** Button → Webhook-URL als nächste Nachricht (oder `/webhook <url>`). Wird in Workflow-Static-Data gespeichert; für Dauerhaftigkeit auch `DISCORD_WEBHOOK_URL` in `.env`.
- **Facebook / Instagram / Google / LinkedIn:** kein OAuth in Telegram — Bot verweist auf n8n Credentials unter `http://192.168.1.232:5678` bzw. Tokens in `.env` (siehe unten).

**Publish-Optionen:** Timing *jetzt* oder Datum `YYYY-MM-DD HH:MM` (wird vom Poller ~10s ausgeführt). Content = optionaler Titel + Text; Instagram braucht Media-URL.

Fan-out nur für aktivierte Plattformen (deaktivierte = „übersprungen“). Antwort mit Kurzstatus im Chat.

**Import (CLI)**

```bash
docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
```

### Workflow 2: Auto-Post Multi-Platform (Schedule)

Datei: `workflows/auto-post-social.json`  
Zeitplan taeglich 09:00, gleicher API-Fan-out wie Telegram (ohne Editor).
Text im Set-Node anpassen; fuer Instagram `media_url` setzen.

```bash
docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json
```

### Workflow 3: Discord only

Datei: `workflows/discord-autopost.json` — nur `DISCORD_WEBHOOK_URL` noetig.
Anzeigename: `DISCORD_BOT_USERNAME` (Default: `ResPi Autoposter`).

```bash
docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
docker exec n8n n8n update:workflow --id discordautopost1 --active=true
```

### Workflow 4: Google Maps / Business → Social

Datei: `workflows/google-maps-to-social.json`  
Liest eigene `localPosts` von `GOOGLE_POSTS_URL` und postet an `SOCIAL_WEBHOOK_URL`.
OAuth am HTTP-Node empfohlen (Scope `business.manage`).

## Plattform-Credentials (`.env`)

Vollstaendige Platzhalter: [`.env.example`](.env.example). Kurz:

| Variable | Plattform |
|----------|-----------|
| `TELEGRAM_BOT_TOKEN`, `TELEGRAM_ALLOWED_CHAT_ID` | Telegram-Bot |
| `DISCORD_WEBHOOK_URL`, `DISCORD_BOT_USERNAME` | Discord |
| `META_PAGE_ID`, `META_PAGE_ACCESS_TOKEN` | Facebook Page |
| `INSTAGRAM_BUSINESS_ACCOUNT_ID` (+ gleicher Page-Token) | Instagram |
| `GOOGLE_BUSINESS_POST_URL`, `GOOGLE_ACCESS_TOKEN` | Google Local Post (Schreiben) |
| `GOOGLE_POSTS_URL` | Google Local Posts (Lesen, Workflow 4) |
| `LINKEDIN_ACCESS_TOKEN`, `LINKEDIN_AUTHOR_URN` | LinkedIn |

**Hinweise**

- **Instagram:** Feed-Posts brauchen eine **oeffentliche** Bild-URL — reiner Text geht nicht.
- **Google:** Access-Token sind kurzlebig; in Produktion n8n **Google OAuth2**-Credential
  am HTTP-Node statt `GOOGLE_ACCESS_TOKEN`.
- **LinkedIn / Meta:** Oft besser als n8n-Credential (OAuth) hinterlegen und Node-Auth
  umstellen; die JSON-Workflows nutzen Env-Tokens als importierbare Stubs.
- `$env`-URLs zeigen im Editor oft `[ERROR: not accessible via UI]` — zur Laufzeit ok
  (`N8N_BLOCK_ENV_ACCESS_IN_NODE=false`).

### Google Business Profile (Quelle/Ziel)

1. Google Cloud Projekt, Business Profile APIs, OAuth-Client.
2. Redirect: `http://<PI-IP>:5678/rest/oauth2-credential/callback`
3. Scope: `https://www.googleapis.com/auth/business.manage`
4. URL-Form: `https://mybusiness.googleapis.com/v4/accounts/<ACC>/locations/<LOC>/localPosts`

### Meta (Facebook / Instagram)

1. [Meta for Developers](https://developers.facebook.com/) App + Page Token (langlevig).
2. Instagram Business/Creator an die Page koppeln → `INSTAGRAM_BUSINESS_ACCOUNT_ID`.

### LinkedIn

1. [LinkedIn Developers](https://www.linkedin.com/developers/) App, OAuth-Token.
2. `LINKEDIN_AUTHOR_URN`: `urn:li:organization:…` oder `urn:li:person:…`.

## Portainer & code-server

- Portainer: `https://<PI-IP>:9443` (beim ersten Start Admin anlegen)
- Optional Editor: `CODE_SERVER_PASSWORD=… docker compose --profile editor up -d` → `:8443`

## Nuetzliche Befehle

```bash
docker compose logs -f n8n
docker compose restart n8n
docker compose down
docker compose pull && docker compose up -d
```

Daten liegen im Volume `n8n_data`.
