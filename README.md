# n8n Auto-Post fuer Soziale Medien (Raspberry Pi 4, Docker)

Automatisiertes Posten in soziale Medien mit [n8n](https://n8n.io/), betrieben in Docker
auf einem Raspberry Pi 4. Enthaelt ein fertiges Docker-Compose-Setup und einen
importierbaren Beispiel-Workflow, der zeitgesteuert einen Beitrag an einen konfigurierbaren
Webhook (Discord / Telegram / X / eigener Endpoint) sendet.

## Inhalt

- `docker-compose.yml` — n8n + Portainer (Container-Verwaltung) + optional code-server (Editor im Browser); multi-arch Images (laufen auf ARM64/Pi 4 und x86)
- `.env.example` — Vorlage fuer Zugangsdaten/Konfiguration (nach `.env` kopieren)
- `workflows/auto-post-social.json` — Workflow 1: zeitgesteuerter Auto-Post
- `workflows/google-maps-to-social.json` — Workflow 2: Google-Maps/Business-Posts holen und per API weiterposten
- `workflows/discord-autopost.json` — Workflow 3: fertig verdrahtetes Autoposting an einen Discord-Channel

## Voraussetzungen (auf dem Raspberry Pi 4)

- **Raspberry Pi OS Lite 64-bit** (ARM64). Desktop ist unnoetig, wenn SSH steht.
- SSH erreichbar (LAN bevorzugen). OS inkl. SSH/WLAN **selbst im Raspberry Pi Imager** einrichten —
  siehe Pflicht-Denkdurchgang: [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md) (Zone 1–3).
- Docker + Compose kommen bei Bedarf ueber `install-on-pi.sh`, sonst:
  ```bash
  curl -fsSL https://get.docker.com | sh
  sudo usermod -aG docker $USER   # danach neu einloggen
  ```

## Schnellstart (empfohlen): Ein-Klick-Installer

**Erst** SSH-Beweis (Zone 3 in `DEPLOY-ON-PI.md`), **dann** auf dem Pi:

```bash
git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
cd ResPiDockerN8NautoPoster
bash install-on-pi.sh
```

Das Skript `install-on-pi.sh` installiert bei Bedarf Docker, erstellt eine `.env`
(mit automatisch erkannter LAN-IP und sicherem Encryption-Key) und startet n8n + Portainer.
Danach nur noch Passwoerter/Ziel-URLs in der `.env` setzen und `docker compose up -d` erneut
ausfuehren.

## Manueller Start

```bash
# 1. In den geklonten Projektordner wechseln
cd ResPiDockerN8NautoPoster

# 2. Konfiguration anlegen
cp .env.example .env
nano .env
```

In der `.env` setzen:

- `N8N_BASIC_AUTH_USER` / `N8N_BASIC_AUTH_PASSWORD` — Login fuer die n8n-Oberflaeche
- `N8N_HOST` und `WEBHOOK_URL` — die LAN-IP des Pi, z. B. `192.168.178.50` bzw.
  `http://192.168.178.50:5678/`
- `GENERIC_TIMEZONE` — z. B. `Europe/Berlin` (wichtig fuer den Zeitplan-Trigger)
- `N8N_ENCRYPTION_KEY` — einmalig einen sicheren Schluessel setzen
  (`openssl rand -hex 24`) und danach **nie mehr aendern**
- `SOCIAL_WEBHOOK_URL` — die Ziel-URL, an die gepostet wird (siehe unten)

```bash
# 3. n8n starten
docker compose up -d

# 4. Oberflaeche oeffnen
#    http://<PI-IP>:5678
```

## Workflow importieren

1. n8n-Oberflaeche oeffnen (`http://<PI-IP>:5678`), beim ersten Start ein Owner-Konto anlegen.
2. Oben rechts **... > Import from File** waehlen und `workflows/auto-post-social.json` laden.
   (Alternativ per CLI: `docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json`
   — der Ordner `workflows/` ist im Container unter `/workflows` gemountet.)
3. Workflow oeffnen und oben rechts auf **Active** schalten, damit der Zeitplan laeuft.

Der Beispiel-Workflow besteht aus drei Schritten:

1. **Zeitplan (taeglich 09:00)** — Schedule-Trigger, feuert taeglich um 09:00.
2. **Beitrag zusammenstellen** — baut den Post-Text (mit aktuellem Datum/Uhrzeit).
3. **An Social-Media senden** — HTTP-POST an `{{ $env.SOCIAL_WEBHOOK_URL }}` mit dem Body
   `{ "content": "...", "text": "..." }`.

> Hinweis: Im Editor zeigt das URL-Feld `[ERROR: not accessible via UI]` an, weil
> `$env`-Variablen nur zur Laufzeit (beim echten Ausfuehren) aufgeloest werden. Das ist
> normal — beim Ausfuehren wird die URL korrekt gesetzt.

## Ziel-Plattform konfigurieren (`SOCIAL_WEBHOOK_URL`)

Der Workflow sendet JSON mit den Feldern `content` und `text`, damit er ohne Anpassung zu
mehreren Plattformen passt:

| Plattform | `SOCIAL_WEBHOOK_URL` | Passendes Feld | Hinweis |
|-----------|----------------------|----------------|---------|
| Discord   | Webhook-URL des Channels (`https://discord.com/api/webhooks/...`) | `content` | Sofort einsatzbereit, kein Extra-Node noetig |
| Telegram  | `https://api.telegram.org/bot<TOKEN>/sendMessage?chat_id=<CHATID>` | `text` | Body-Feld `text` passt zu Telegram |
| X/Twitter, Instagram, LinkedIn | offizielle API bzw. n8n-Node | — | Benoetigen OAuth/Tokens; besser den dedizierten n8n-Node nutzen (siehe unten) |

Fuer X/Twitter, Instagram, Facebook oder LinkedIn empfiehlt sich statt des generischen
HTTP-Nodes der jeweilige **n8n-Node** mit hinterlegten OAuth-Credentials (in n8n unter
*Credentials* anlegen). Den HTTP-Node dann durch den Plattform-Node ersetzen.

## Workflow 2: Google-Maps-Posts automatisch weiterposten

Datei: `workflows/google-maps-to-social.json`

Dieser Workflow **holt die Beitraege Ihres Google-Business-Profils** (die auf Google Maps /
in der Google-Suche erscheinen) und **postet sie per API an eine Plattform weiter**.

Ablauf (fuenf Schritte):

1. **Zeitplan (stuendlich pruefen)** — Schedule-Trigger.
2. **Google-Posts holen (Maps)** — HTTP-GET auf `{{ $env.GOOGLE_POSTS_URL }}`
   (Google Business Profile API, Endpoint `localPosts`).
3. **Posts aufteilen** — zerlegt das `localPosts`-Array in einzelne Beitraege.
4. **Beitrag aufbereiten** — mappt die Google-Felder auf `content` / `text` / `media_url` /
   `source_url`.
5. **Per API an Plattform senden** — HTTP-POST an `{{ $env.SOCIAL_WEBHOOK_URL }}` bzw. an die
   Plattform-API.

### Google Business Profile API einrichten (Quelle)

Es gibt **keine** oeffentliche API, um beliebige fremde Maps-Beitraege auszulesen — nur die
**eigenen** Beitraege des eigenen Business-Profils. Dafuer:

1. In der [Google Cloud Console](https://console.cloud.google.com/) ein Projekt anlegen.
2. Die **Business Profile APIs** aktivieren (z. B. *My Business Business Information API* /
   *Business Profile Performance API*) und ggf. Zugriff/Quota bei Google beantragen.
3. OAuth-2.0-Client (Typ „Web") erstellen; als Redirect-URL die n8n-Callback-URL eintragen:
   `http://<PI-IP>:5678/rest/oauth2-credential/callback`.
4. In n8n unter **Credentials** ein *Google OAuth2 API*-Credential mit Client-ID/Secret und
   Scope `https://www.googleapis.com/auth/business.manage` anlegen.
5. Im Node „Google-Posts holen (Maps)" die Authentifizierung auf dieses OAuth2-Credential
   umstellen und `GOOGLE_POSTS_URL` auf den echten Endpoint setzen, z. B.
   `https://mybusiness.googleapis.com/v4/accounts/<ACC>/locations/<LOC>/localPosts`.

### Per API an die Plattformen senden (Ziel)

Fuer echtes Posten den letzten Node durch den passenden n8n-Node ersetzen oder die
HTTP-Node-URL/Authentifizierung auf die jeweilige API setzen (jeweils OAuth2-Credential in
n8n hinterlegen):

| Plattform | API-Endpoint (POST) | Benoetigt |
|-----------|---------------------|-----------|
| X / Twitter | `https://api.twitter.com/2/tweets` | X Developer App (OAuth2) |
| Facebook-Seite | `https://graph.facebook.com/<PAGE_ID>/feed` | Meta App + Page Access Token |
| Instagram | `https://graph.facebook.com/<IG_ID>/media` + `/media_publish` | Meta App (Instagram Graph API) |
| LinkedIn | `https://api.linkedin.com/v2/ugcPosts` | LinkedIn App (OAuth2) |

> Dedup-Tipp: Damit nicht bei jedem Lauf alte Beitraege erneut gepostet werden, vor dem
> Senden per **Filter/IF-Node** nach `createTime` filtern oder bereits gepostete IDs
> speichern (z. B. n8n *Data Store* / eine kleine DB).

## Workflow 3: Discord-Autoposting (sofort einsatzbereit)

Datei: `workflows/discord-autopost.json`

Dieser Workflow ist fuer **Discord** fertig verdrahtet und braucht **kein OAuth** — nur eine
Webhook-URL. Ablauf: **Zeitplan → Discord-Nachricht bauen → An Discord senden**.

Einrichten:

1. In Discord: **Server > Kanal bearbeiten > Integrationen > Webhooks > "Neuer Webhook"**,
   dann **Webhook-URL kopieren**.
2. Diese URL in der `.env` als `DISCORD_WEBHOOK_URL=...` eintragen und
   `docker compose up -d` erneut ausfuehren.
3. Workflow `discord-autopost.json` in n8n importieren, oeffnen und auf **Active** schalten.

Der Node sendet an `{{ $env.DISCORD_WEBHOOK_URL }}` den Body
`{ "username": "...", "content": "..." }`. Discord antwortet mit **HTTP 204 (No Content)** —
in n8n erscheint daher am letzten Node eine leere Ausgabe, was **Erfolg** bedeutet.

Getestet gegen einen Discord-getreuen Endpunkt (Antwort 204); empfangene Payload:
`{"username":"VG Desinfektionsanlage","content":"Automatischer Beitrag vom Raspberry Pi - ..."}`.

## Portainer: Container-Verwaltung per Web-Oberflaeche

Das Setup enthaelt **Portainer** (Service `portainer` in der `docker-compose.yml`) — eine
grafische Oberflaeche, um Docker/Container auf dem Pi ohne Kommandozeile zu verwalten
(Start/Stopp/Restart, Logs, Konsole, Updates).

- Erreichbar unter **`https://<PI-IP>:9443`** (self-signed HTTPS; Browser-Warnung bestaetigen)
  oder **`http://<PI-IP>:9000`**.
- Beim **ersten Aufruf** ein Admin-Konto anlegen (Passwort mind. 12 Zeichen). Muss innerhalb
  weniger Minuten nach dem Start passieren — sonst sperrt Portainer aus Sicherheitsgruenden
  und man muss den Container einmal neu starten (`docker restart portainer`).
- Danach die Umgebung **"local"** auswaehlen -> **Containers**: dort erscheinen `n8n`,
  `portainer` usw. Ueber die Container-Detailseite lassen sich Logs ansehen und der Container
  neu starten/aktualisieren.

Portainer greift ueber `/var/run/docker.sock` auf den Docker-Daemon zu (in der Compose-Datei
gemountet).

### Optional: Watchtower fuer automatische Updates

Wenn Container automatisch aktualisiert werden sollen, kann zusaetzlich
[Watchtower](https://containrrr.dev/watchtower/) genutzt werden. Standardmaessig ist das hier
**nicht** aktiviert, damit n8n nicht unerwartet neu startet. Bei Bedarf als weiteren Service
ergaenzen:

```yaml
  watchtower:
    image: containrrr/watchtower
    restart: unless-stopped
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
    command: --schedule "0 0 4 * * *"   # taeglich 04:00 nach Updates suchen
```

## Dateien bearbeiten: code-server (VS Code im Browser)

Optionaler Service `code-server` — ein vollwertiger VS-Code-Editor im Browser, um `.env`,
Workflows und andere Dateien direkt auf dem Pi zu bearbeiten (von jedem Geraet, ohne
SSH/`nano`).

Starten (nur bei Bedarf, ueber das Compose-Profil `editor`):

```bash
CODE_SERVER_PASSWORD=<dein-passwort> docker compose --profile editor up -d
```

- Erreichbar unter **`http://<PI-IP>:8443`**, Login mit `CODE_SERVER_PASSWORD`.
- Nach dem Login **File > Open Folder** -> `/home/coder/project` (das gemountete
  Projektverzeichnis).
- Stoppen: `docker compose --profile editor down` (oder gezielt `docker stop code-server`).

Alternativen zum Bearbeiten:
- **Portainer** (Service `portainer`) hat einen eingebauten Editor fuer Compose-Stacks im Browser.
- **VS Code / Cursor "Remote-SSH"** vom eigenen PC aus: verbindet sich per SSH mit dem Pi und
  bietet den vollen Editor lokal.

## Nuetzliche Befehle

```bash
docker compose logs -f n8n     # Logs ansehen
docker compose restart n8n     # neu starten
docker compose down            # stoppen (Daten bleiben im Volume erhalten)
docker compose pull && docker compose up -d   # auf neue n8n-Version aktualisieren
```

Die Daten (Workflows, Credentials, SQLite-DB) liegen im Docker-Volume `n8n_data` und
ueberleben Neustarts/Updates.
