# README für Cursor-Agent (ResPi Autoposter)

**Zielgruppe:** lokaler Cursor-Agent (`Local` + `Agent`).  
**Mensch-Doku:** [`README.md`](README.md) · **Deploy-Zonen:** [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md) (Pi, LAN) · [`DEPLOY-ON-NUC.md`](DEPLOY-ON-NUC.md) (NUC, Tunnel)

Cloud-Agenten haben **kein LAN** → hier nicht deployen.

**Zwei Zielsysteme, zwei Installer.** Der Pi laeuft im LAN mit offenen Ports
(`install-on-pi.sh`). Der NUC ersetzt den alten Server und ist ausschliesslich ueber
den Cloudflare Tunnel erreichbar (`install-on-nuc.sh`, Ports nur auf `127.0.0.1`).
Beim NUC gilt zusaetzlich: **keine** Portfreigabe am Router anlegen, und `0.0.0.0` in
`ss -tlnp` ist ein Fehler, kein Nebenbefund. Fertiger Prompt: Abschnitt
„Prompt fuer den lokalen Agenten“ in [`DEPLOY-ON-NUC.md`](DEPLOY-ON-NUC.md).

---

## Ist-Zustand (Referenz 2026-07-26)

| Feld | Wert |
|------|------|
| Repo | `https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster` · Branch `main` |
| Arbeitskopie Laptop | `/home/v/Dokumente/ResPiDockerN8NautoPoster` (**nicht** nur Stub unter `Downloads/`) |
| Pi SSH | `v@192.168.1.232` (PW oft `1`; alternativ Key `~/.ssh/id_rsa`) |
| Hostname | kann `raspberrypi` / früher `horscht` sein — **IP + MAC prüfen**, nicht nur Name |
| MAC eth (historisch) | `e4:5f:01:38:6e:56` (alter Pi) / aktuell kann abweichen — immer `hostname -I` + `ip link` |
| n8n | `http://192.168.1.232:5678/` |
| Portainer | `https://192.168.1.232:9443` · `http://192.168.1.232:9000` |
| Projekt auf Pi | `~/ResPiDockerN8NautoPoster` |
| Haupt-Workflow | `workflows/telegram-editor-publish.json` · ID `telegrameditorpub1` |
| Bot | `@n8nautoposterbot` · erlaubte Chat-ID in `.env` |

IP kann sich ändern (DHCP). Bei Zweifel: Router / `getent hosts …local` / MAC-Scan — **nicht** blind `.8` oder `.6` annehmen.

---

## Was du tun sollst / nicht tun sollst

### Tun
1. Zuerst `DEPLOY-ON-PI.md` lesen (Zonen 1–4 + Verbote).
2. Zone 3: SSH-Beweis (`hostname`, `hostname -I`, `whoami`) zeigen.
3. Code/Docs lokal unter **Dokumente**-Pfad pflegen, dann auf Pi `rsync` (`.env` **nie** überschreiben).
4. Workflow: import/`publish:workflow` + aktiv; Telegram `deleteWebhook` für Polling.
5. Autorestart: `bash scripts/install-autorestart.sh` (idempotent).
6. Tests mehrfach; Bugreport knapp halten.

### Nicht tun
- Kein ISO/`dd`/Imager durch den Agenten auf die Produktionskarte (außer **explizites Backup-Image lesen**).
- Kein Flashen „neu“, wenn der User nur Fix/Sync will.
- Keine Secrets in Git (`.env`, Tokens, Webhooks).
- Kein ESP/Firmware/vg-Repo verwechseln.
- Keine Restart-Schleifen: Watchdog hat Grace + Streak — nicht aggressiver machen ohne Grund.

---

## Wichtige Dateien

| Pfad | Zweck |
|------|--------|
| `docker-compose.yml` | n8n + Portainer; `NODE_FUNCTION_ALLOW_BUILTIN=crypto`; Healthcheck UI+healthz |
| `.env` (nur Pi) | Tokens; `N8N_HOST`/`WEBHOOK_URL` = aktuelle LAN-IP |
| `workflows/telegram-editor-publish.json` | Telegram-Editor + Multi-Platform + Authenticator/TOTP |
| `scripts/n8n-autorestart.sh` | Watchdog UI/Workflow/Telegram |
| `scripts/docker-autorestart.sh` | dockerd + Container-Policies |
| `scripts/install-autorestart.sh` | systemd Timer/Services + daemon.json live-restore |
| `scripts/backup-pi-image.sh` | SD-Image-Backup vom laufenden Pi → Laptop |
| `install-on-nuc.sh` | NUC-Setup hinter Cloudflare Tunnel (`BIND_ADDR=127.0.0.1`) |
| `BUGREPORT-final.txt` | Letzter Teststand |

---

## Standard-Befehle (Pi)

```bash
# Sync vom Laptop (Beispiel)
rsync -avz --exclude '.env' --exclude '.git' --exclude 'logs' \
  /home/v/Dokumente/ResPiDockerN8NautoPoster/ \
  v@192.168.1.232:~/ResPiDockerN8NautoPoster/

ssh v@192.168.1.232
cd ~/ResPiDockerN8NautoPoster
docker compose up -d
docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
docker exec n8n n8n publish:workflow --id=telegrameditorpub1
# n8n laufend: danach restart, damit Publish greift
docker compose restart n8n

# Telegram Polling
TOKEN=$(grep ^TELEGRAM_BOT_TOKEN= .env | cut -d= -f2-)
curl -sS "https://api.telegram.org/bot${TOKEN}/deleteWebhook"
```

Authentifizierung SSH: `sshpass -p '…'` oder Key; `gh` für GitHub-Push (`gh auth setup-git`).

---

## Bekannte Stolpersteine

| Symptom | Ursache / Fix |
|---------|----------------|
| `Cannot GET /` | n8n noch nicht fertig → 30–60 s warten, Hard-Refresh |
| Bot still | Workflow inaktiv, Webhook gesetzt, crypto blocked, falsche Chat-ID |
| crypto disallowed | `NODE_FUNCTION_ALLOW_BUILTIN=crypto` in Compose + recreate |
| Falscher Pi | mehrere Geräte im LAN — Hostname/IP/MAC verifizieren |
| Watchdog-Loop | Grace 90 s + 3er-Streak; bei `health=healthy` nicht restaren |
| Git push fail | `gh auth login --hostname github.com --web` dann `gh auth setup-git` |

---

## Backup-Image

```bash
# Auf dem Laptop, Repo-Root:
bash scripts/backup-pi-image.sh
# schreibt komprimiertes Image nach ~/Dokumente/ResPi-Pi-Images/
```

Wiederherstellen: Image auf SD schreiben (**Mensch** mit Imager/`dd`) — Agent schreibt nicht blind auf Karten.

---

## Definition of Done (kurz)

- [ ] Richtiger Pi (SSH-Beweis)
- [ ] n8n UI 200 + Workflow `telegrameditorpub1` aktiv
- [ ] Bot antwortet auf `/start`
- [ ] Autorestart timer enabled
- [ ] Docs/`README.md` aktuell; dieser Agent-README bei Prozessänderungen mitziehen
- [ ] Keine Secrets committed; `main` gepusht wenn User will
