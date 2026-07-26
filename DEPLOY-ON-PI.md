# Deploy auf den Raspberry Pi 4 — ResPi Autoposter

Arbeitsauftrag fuer Mensch + **lokalen** Cursor-Agenten (`Local` + `Agent`). Cloud-Agenten erreichen das LAN nicht.

Repo: `https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster` · Branch: `main`

**Scope:** nur Docker / n8n / Social-Autopost auf dem Pi. **Kein ESP**, keine Firmware, keine
PlatformIO — siehe [`README.md`](README.md).

---

## Zone-Denkdurchgang (Wenn → Dann → brauchst du)

Ziel: Pi per SSH erreichbar, darauf nur Docker/n8n — **kein Desktop noetig**.

### Zone 1 — SD brennen (nur du, Imager-GUI)

**Wenn** du **Raspberry Pi OS Lite (64-bit)** waehlst und **vor Write** Customisation setzt (SSH an, User/Passwort, **SSID + PSK**, Hostname)  
**dann** liegen SSH und WLAN auf der Karte; nach dem Boot lauscht `sshd`.  

**Wenn** Customisation fehlt oder nur Desktop ohne SSH  
**dann** kann der Pi am Wizard haengen — von aussen unerreichbar.  

**Wenn** ein Agent per CLI ein gecachtes Desktop-Image flashst  
**dann** fehlen oft genau diese Felder → vermeiden.

**In dieser Zone brauchst du:** echte ~64-GB-Karte, Imager-GUI, Lite, WLAN-Zugangsdaten **im Imager**, SSH-User.  
**Nicht:** Agent, Docker, Discord-Webhook, Kommentare in der Laptop-`~/.ssh/config`.

### Zone 2 — Karte in den Pi, Netz

**Wenn** LAN (Ethernet) steckt  
**dann** ist die eth-IP die **Arbeits-IP** (oft Gigabit; aktuelles Beispiel: `192.168.1.232`).  

**Wenn** WLAN aus Zone 1 zusaetzlich verbindet  
**dann** gibt es oft eine zweite IP — mDNS kann die WLAN-IP bevorzugen. SSH-Config trotzdem auf **LAN-IP**.  

**Wenn** nur der MicroSD-Adapter im Laptop steckt, `lsblk` aber eine Karte zeigt  
**dann** Adapter/Reader kann luegen — **keine** Schreibaktion, nachfragen.

**Brauchst du:** LAN-Kabel, IP notieren, `HostName` in SSH-Config = LAN-IP.  
**Nicht:** PSK nur in SSH-Config-Kommentaren (aendert am Pi nichts).

### Zone 3 — SSH-Beweis (Gate)

**Wenn** `ssh USER@LAN-IP 'hostname; hostname -I; whoami'` klappt  
**dann** Zone 4 freigegeben.  

**Wenn** Ping ok, Port 22 zu → zurueck Zone 1 / am Pi SSH aktivieren — **nicht** wild flashen.  
**Wenn** Ping tot → Strom/Kabel/IP zuerst.

**Brauchst du:** User/Pass oder Key, einmal Bestaetigung „richtiger Pi“.

### Zone 4 — Docker / n8n (Agent oder manuell)

**Wenn** Zone 3 gruen ist  
**dann:** Repo aktualisieren → `bash install-on-pi.sh` → Tokens in `.env` → Workflows import/aktivieren.

**URLs:** n8n `http://<PI-IP>:5678` · Portainer `https://<PI-IP>:9443`

**Brauchst du:** mindestens Discord-Webhook und/oder Telegram-Bot-Token; lokalen Agenten oder SSH.

---

## Agent-Verbote

- Kein ISO/`dd`/Imager-CLI durch den Agenten — Image brennt **der Mensch**.
- Kein „WLAN eingerichtet“, wenn SSID/PSK nicht **auf dem Pi** (Imager oder `nmcli`) landen.
- Bei Karten-/Adapter-Mismatch oder Widerspruch („Pi laeuft“ + „Karte im Laptop“) → **Stopp**, nachfragen.
- Keine Installation vor Zone-3-SSH-Beweis.
- Keine ESP-/Firmware-Schritte — falsches Repo.

---

## Prompt fuer den lokalen Agenten

> Ersetze `<PI-USER>`, `<PI-IP>`, Tokens. Primär **LAN-IP**.

```
Ziel: ResPi Autoposter (n8n Social) aus
https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster (Branch main)
auf dem Raspberry Pi installieren. Kein ESP/Firmware.

Lies zuerst DEPLOY-ON-PI.md (Zonen + Verbote). Kein ISO flashen.
Pi: <PI-USER>@<PI-IP>

1. Repo klonen/aktualisieren (main)
2. SSH: hostname + hostname -I zeigen, auf Bestaetigung warten
3. Auf dem Pi: cd ResPiDockerN8NautoPoster, bash install-on-pi.sh
4. .env setzen: DISCORD_WEBHOOK_URL, TELEGRAM_BOT_TOKEN, TELEGRAM_ALLOWED_CHAT_ID,
   optional Meta/Google/LinkedIn — dann docker compose up -d
5. Workflows:
   docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
   docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
   # In n8n: Telegram-Credential am Trigger zuweisen, Active schalten
   docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
   docker exec n8n n8n update:workflow --id discordautopost1 --active=true
6. Test: Telegram /help → Text → Buttons (Plattformen/Optionen) → Veröffentlichen → Jetzt posten
7. URLs: http://<PI-IP>:5678 und https://<PI-IP>:9443

Bei Fehlern: Meldung zeigen, fixen, dann weiter.
```

---

## Kurzfassung manuell (Zone 4)

```bash
git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
cd ResPiDockerN8NautoPoster
bash install-on-pi.sh

nano .env   # Discord, Telegram, optional Meta/Google/LinkedIn
docker compose up -d

docker exec n8n n8n import:workflow --input=/workflows/telegram-editor-publish.json
docker exec n8n n8n import:workflow --input=/workflows/discord-autopost.json
docker exec n8n n8n import:workflow --input=/workflows/auto-post-social.json
docker exec n8n n8n import:workflow --input=/workflows/google-maps-to-social.json

# Telegram-Credential in der UI am Trigger zuweisen, dann:
docker exec n8n n8n update:workflow --id telegrameditorpub1 --active=true
docker exec n8n n8n update:workflow --id discordautopost1 --active=true
```

Telegram-Nutzung: Text senden → optional `/media <url>` → `/publish` (Details: README).

---

## Autorestart (Zone 4+)

`install-on-pi.sh` richtet mit ein:

- Docker `Restart=always` + `live-restore`
- Container `unless-stopped`
- systemd: `respi-n8n-compose.service` (Boot), `respi-n8n-watchdog.timer` (alle 2 Min.)
- Scripts: `scripts/docker-autorestart.sh`, `scripts/n8n-autorestart.sh`

Nur Watchdog nachziehen:

```bash
cd ~/ResPiDockerN8NautoPoster
bash scripts/install-autorestart.sh
```

Log: `logs/watchdog.log` · Teststand: [`BUGREPORT-final.txt`](BUGREPORT-final.txt)
