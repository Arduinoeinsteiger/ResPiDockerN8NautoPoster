# Deploy auf den NUC — FeTroc Autoposter hinter Cloudflare Tunnel

Der NUC ersetzt den alten Server. Erreichbar ist der Stack **ausschliesslich ueber einen
Cloudflare Tunnel** — am Router wird **kein Port** weitergeleitet.

Repo: `https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster` · Branch: `main`

Fuer den Raspberry Pi im LAN gilt weiterhin [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md).
Cloud-Agenten erreichen weder LAN noch NUC — die Befehle laufen **auf dem NUC**.

---

## Warum Tunnel statt Portfreigabe

`cloudflared` baut vom NUC eine **ausgehende** Verbindung zu Cloudflare auf. Anfragen
kommen durch diese Verbindung zurueck. Am Router bleibt alles zu, und der NUC hat
keine offene Adresse im Internet.

Entsprechend veroeffentlicht Compose die Ports nur noch lokal: mit `BIND_ADDR=127.0.0.1`
hoeren n8n (5678) und Portainer (9000/9443) entgegen der Pi-Variante **nicht** im LAN.
Der Watchdog erreicht n8n weiterhin ueber `127.0.0.1:5678`.

---

## Zone 1 — Tunnel in Cloudflare anlegen

1. **Zero Trust** → **Networks** → **Tunnels** → **Create a tunnel** → Typ *Cloudflared*.
2. Namen vergeben (z. B. `nuc-fetroc`), speichern.
3. Im angezeigten Connector-Befehl nur den **Token** (`eyJ...`) kopieren —
   den Befehl selbst **nicht** ausfuehren, das uebernimmt Compose.
4. Unter **Public Hostname** eintragen:

| Hostname | Service | Wofuer |
|----------|---------|--------|
| `n8n.vgnc.org` | `http://n8n:5678` | n8n-Oberflaeche + Webhooks |
| `portainer.vgnc.org` | `http://portainer:9000` | optional, Docker-Uebersicht |

`n8n` und `portainer` sind die Container-Namen im Compose-Netz — `cloudflared` laeuft
im selben Netz und loest sie direkt auf. **Nicht** `localhost` eintragen: das waere der
Tunnel-Container selbst.

---

## Zone 2 — Installation auf dem NUC

```bash
git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
cd ResPiDockerN8NautoPoster
bash install-on-nuc.sh
```

Das Skript fragt Token und Hostname ab, schreibt die `.env`, startet n8n + Portainer +
`cloudflared` und richtet den Autorestart ein (systemd nach Boot, Watchdog alle 2 Min.).

Nicht-interaktiv, z. B. fuer einen lokalen Agenten:

```bash
CLOUDFLARE_TUNNEL_TOKEN=eyJ... N8N_PUBLIC_HOST=n8n.vgnc.org bash install-on-nuc.sh
```

Danach Tokens in `.env` ergaenzen (`TELEGRAM_BOT_TOKEN`, `DISCORD_WEBHOOK_URL`, …) und
`docker compose up -d`.

---

## Zone 3 — Umzug vom alten Server

Der Knackpunkt ist `N8N_ENCRYPTION_KEY`: Ohne den **alten** Schluessel sind migrierte
Credentials unlesbar. Erst Schluessel und Daten holen, dann installieren.

Auf dem **alten** Server:

```bash
grep '^N8N_ENCRYPTION_KEY=' .env
docker compose stop n8n
docker run --rm -v <alt>_n8n_data:/data -v "$PWD":/backup alpine \
  tar czf /backup/n8n-data.tar.gz -C /data .
```

Volume-Name per `docker volume ls | grep n8n` pruefen — er traegt den Projektordner als
Praefix (z. B. `respidockern8nautoposter_n8n_data`).

Auf dem **NUC**, nach `install-on-nuc.sh`:

```bash
docker compose stop n8n
docker run --rm -v respidockern8nautoposter_n8n_data:/data -v "$PWD":/backup alpine \
  sh -c 'rm -rf /data/* && tar xzf /backup/n8n-data.tar.gz -C /data'
docker compose up -d n8n
```

Den alten Schluessel dabei mitgeben:

```bash
N8N_ENCRYPTION_KEY=<alter-key> CLOUDFLARE_TUNNEL_TOKEN=eyJ... \
  N8N_PUBLIC_HOST=n8n.vgnc.org bash install-on-nuc.sh
```

Zum Schluss die DNS-Eintraege der alten Dienste auf den Tunnel umstellen und die
**Port-Weiterleitungen am Router entfernen** (beim alten Server waren 5678, 9000, 8081,
3000, 19999, 25565 und 19132 offen).

---

## Zone 4 — Zugriff absichern

n8n ab Version 1 kennt **kein** Basic Auth mehr; `N8N_BASIC_AUTH_*` in der
`docker-compose.yml` bleibt wirkungslos. Stattdessen legt n8n beim ersten Aufruf ein
Owner-Konto an — wer die URL zuerst oeffnet, bekommt es.

Deshalb vor dem ersten Aufruf in Zero Trust eine **Access-Policy** auf
`n8n.vgnc.org` legen (z. B. E-Mail-OTP auf deine Adresse). Danach das Owner-Konto anlegen.

Ausnahme: Webhook-Pfade duerfen nicht hinter Access liegen, sonst erreichen Telegram und
Discord den Bot nicht. Entweder `/webhook/*` per Bypass-Policy ausnehmen oder Access nur
auf die UI-Pfade anwenden.

---

## Prompt fuer den lokalen Agenten

> `<NUC-USER>`, `<NUC-IP>` und den Hostnamen ersetzen. Den Tunnel-Token **nicht**
> in den Prompt schreiben — der Agent fragt ihn ab und setzt ihn per Umgebungsvariable.

```
Ziel: FeTroc Autoposter (n8n Social) aus
https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster (Branch main)
auf dem NUC installieren. Der NUC ersetzt den alten Server.
Zugriff ausschliesslich ueber Cloudflare Tunnel — KEINE Portfreigabe am Router.

Lies zuerst DEPLOY-ON-NUC.md (Zonen + Verbote). Kein ISO flashen,
keine Router-Konfiguration, keine Secrets committen.
NUC: <NUC-USER>@<NUC-IP>

1. SSH-Beweis: hostname, hostname -I, whoami, cat /etc/os-release | head -2
   → ausgeben und auf meine Bestaetigung warten, erst dann weiter.
2. Pruefen, ob auf dem NUC schon etwas auf 5678/9000 laeuft:
   docker ps und ss -tlnp | grep -E '5678|9000'
   Falls ja: melden und auf Entscheidung warten (alter Stack?).
3. Frag mich nach dem Cloudflare-Tunnel-Token und dem oeffentlichen Hostnamen.
   Token NUR als Umgebungsvariable weitergeben, nie in eine Datei im Git.
4. Installieren:
   git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
   cd ResPiDockerN8NautoPoster
   CLOUDFLARE_TUNNEL_TOKEN=<token> N8N_PUBLIC_HOST=<hostname> bash install-on-nuc.sh
5. Verifizieren und Ausgabe zeigen:
   docker compose ps                  # n8n healthy, portainer up, cloudflared up
   docker logs --tail 20 cloudflared  # "Registered tunnel connection"
   curl -sS http://127.0.0.1:5678/healthz
   ss -tlnp | grep -E '5678|9000'     # MUSS 127.0.0.1 sein, nicht 0.0.0.0
   systemctl is-enabled docker respi-n8n-compose.service respi-n8n-watchdog.timer
   Wenn eine Bindung auf 0.0.0.0 steht: stoppen und melden, nicht weitermachen.
6. Erst nachdem ich bestaetigt habe, dass die Access-Policy steht:
   https://<hostname> aufrufen lassen und mich das n8n-Owner-Konto anlegen lassen.
7. Tokens in .env ergaenzen (ich liefere sie), dann docker compose up -d
8. Workflows importieren und aktivieren:
   docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
   docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
   docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json
   docker exec n8n n8n import:workflow --input=/workflows/google-maps-to-social.json
   docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
   docker exec n8n n8n update:workflow --id discordautopost1 --active=true
9. Test: Telegram /help → Text → Buttons → Veroeffentlichen → Jetzt posten

Bei Fehlern: Meldung zeigen, fixen, dann weiter.
```

Soll der alte Server abgeloest werden, vor Schritt 4 einschieben: alten
`N8N_ENCRYPTION_KEY` und das `n8n_data`-Volume sichern (siehe Zone 3) und den
Schluessel in Schritt 4 als zusaetzliche Umgebungsvariable mitgeben.

---

## Pruefen

```bash
docker compose ps                     # n8n healthy, portainer up, cloudflared up
docker logs --tail 20 cloudflared     # "Registered tunnel connection"
curl -sS http://127.0.0.1:5678/healthz
curl -sSI https://n8n.vgnc.org/ | head -1
ss -tlnp | grep -E '5678|9000'        # nur 127.0.0.1, nicht 0.0.0.0
```

---

## Dateien

| Datei | Rolle |
|-------|-------|
| `install-on-nuc.sh` | Setup auf dem NUC inkl. Tunnel + Autorestart |
| `install-on-pi.sh` | LAN-Setup auf dem Pi (ohne Tunnel) |
| `docker-compose.yml` | n8n, Portainer, `cloudflared` (Profile `tunnel` / `tunnel-config`) |
| `.env.example` | Platzhalter inkl. Tunnel-Abschnitt |
| `cloudflared/` | nur bei Profil `tunnel-config`: `config.yml` + Credentials (nicht im Git) |

### Bestehenden Tunnel weiterverwenden

Statt eines neuen Tokens den alten Tunnel uebernehmen: `config.yml` und das
Credentials-JSON nach `./cloudflared/` legen, in der `config.yml` den Pfad auf
`/etc/cloudflared/<tunnel-id>.json` setzen und die Services auf `http://n8n:5678`
bzw. `http://portainer:9000` zeigen lassen. `install-on-nuc.sh` erkennt den Ordner und
schaltet auf `COMPOSE_PROFILES=tunnel-config`.
