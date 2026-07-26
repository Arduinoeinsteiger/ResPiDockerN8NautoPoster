# ResPi Autoposter 🍓

**Social Media posten — vom Handy aus.**  
Ein Telegram-Bot nimmt deinen Text entgegen.  
Ein **Raspberry Pi** im Heimnetz erledigt den Rest und postet auf Discord, Facebook, Instagram, Google Business und LinkedIn.

Du brauchst **keinen Desktop** auf dem Pi.  
Alles läuft im Hintergrund in **Docker** (wie kleine Programme in Boxen).

> 🔧 Technische Details (SSH-Zonen, Agent-Prompts): [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md)

---

## 1. Was ist das?

Kurz gesagt:

1. Du schreibst in **Telegram** an deinen Bot.
2. Du tippst auf Buttons mit Emojis (📢 Plattformen, ⚙️ Optionen, …).
3. Der **Raspberry Pi** schickt den Beitrag an die gewählten Netzwerke.

```
Handy (Telegram)  →  Raspberry Pi (n8n)  →  Discord / FB / IG / Google / LinkedIn
```

![Aufbau: Laptop, Pi und Telegram](docs/images/architecture.svg)

| Gerät | Rolle |
|--------|--------|
| 📱 Handy | Tippen, Buttons, Vorschau |
| 🍓 Raspberry Pi | Arbeitet rund um die Uhr im WLAN/LAN |
| 💻 Laptop | Nur zum **Einrichten** (SSH, Browser) |

---

## 2. Was du brauchst

- **Raspberry Pi** (z. B. Pi 4) mit Strom und **Netzwerkkabel** (empfohlen) oder WLAN  
- **MicroSD-Karte** (~32–64 GB)  
- **Heimnetz** (gleicher Router wie dein Laptop)  
- **Telegram**-Account  
- Accounts für die Plattformen, die du nutzen willst (mindestens Discord ist am einfachsten)  
- Laptop mit Browser (zum ersten Setup)

---

## 3. Big Picture

```mermaid
flowchart LR
  A[📱 Du in Telegram] -->|Text + Buttons| B[🍓 Raspberry Pi]
  B --> C[💬 Discord]
  B --> D[📘 Facebook]
  B --> E[📸 Instagram]
  B --> F[🗺️ Google]
  B --> G[💼 LinkedIn]
  H[💻 Laptop] -.->|einmal einrichten| B
```

Oder als Bild:

![Bot-Ablauf in 4 Schritten](docs/images/bot-flow.svg)

---

## 4. Schritt für Schritt

### Schritt A — System auf die Karte brennen

1. Lade den **Raspberry Pi Imager** auf deinen Laptop.  
2. Wähle **Raspberry Pi OS Lite (64-bit)** — *ohne* Desktop reicht.  
3. **Vor dem Schreiben** die Einstellungen öffnen:
   - Hostname (z. B. `respi`)
   - Benutzer + Passwort
   - **SSH einschalten**
   - optional WLAN (SSID + Passwort)
4. Karte schreiben, in den Pi stecken, Strom an, Netzwerkkabel stecken.

> Ausführlicher: Zone 1–3 in [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md).

### Schritt B — Verbindung vom Laptop (SSH)

1. Finde die **IP-Adresse** des Pi (Router-Liste oder `hostname -I` am Pi).  
   Beispiel: `192.168.1.232` — **nicht** eine andere Zahl von einem zweiten Pi (z. B. `.6`).
2. Am Laptop im Terminal:

```bash
ssh DEIN-USER@192.168.1.232
```

3. Wenn Hostname und IP stimmen: weiter. Sonst falschen Pi erwischt → IP prüfen.

### Schritt C — Installieren

Auf dem Pi:

```bash
git clone https://github.com/Arduinoeinsteiger/ResPiDockerN8NautoPoster.git
cd ResPiDockerN8NautoPoster
bash install-on-pi.sh
```

Das Skript installiert Docker (falls nötig) und startet **n8n** + **Portainer**.

Danach in der Datei `.env` mindestens eintragen (jemand IT-Affines kann helfen):

- Telegram-Bot-Token  
- deine Telegram-Chat-ID  
- optional Discord-Webhook und andere Tokens  

Dann Container neu starten:

```bash
docker compose up -d
```

### Schritt D — Im Browser öffnen

Ersetze `DEINE-PI-IP` durch die echte Adresse:

| Dienst | Adresse | Wofür |
|--------|---------|--------|
| **n8n** | `http://DEINE-PI-IP:5678` | Automatisierung / Anmeldung bei Facebook & Co. |
| **Portainer** | `https://DEINE-PI-IP:9443` | Container anschauen (Docker-Übersicht) |

Beim ersten Portainer-Besuch ein Admin-Passwort setzen.  
Beim Zertifikat-Hinweis im Browser: **Erweitert → trotzdem öffnen** (normal im Heimnetz).

### Schritt E — Telegram-Bot starten

1. Bot bei [@BotFather](https://t.me/BotFather) anlegen → Token notieren.  
2. Token in `.env` als `TELEGRAM_BOT_TOKEN`.  
3. Deine Chat-ID ermitteln (z. B. [@userinfobot](https://t.me/userinfobot)) → `TELEGRAM_ALLOWED_CHAT_ID`.  
4. Workflow in n8n importieren und **aktivieren** (siehe Installer-Ausgabe oder `DEPLOY-ON-PI.md`).  
5. Im Chat mit dem Bot: **`/start`** oder **`/help`**.

### Buttons mit Emojis

| Button | Bedeutung |
|--------|-----------|
| 📢 **Veröffentlichen** | Bereit zum Posten → dann 🚀 **Jetzt posten** |
| 👀 **Vorschau** | Zeigt Text, Titel, Bild, Plattformen |
| ❌ **Abbrechen** | Entwurf wegwerfen |
| ⚙️ **Optionen** | Titel, Bild-Link, Sofort oder Uhrzeit |
| 📡 **Plattformen** | Discord / FB / IG / Google / LinkedIn an/aus |
| 🔗 **Verbinden** | Plattformen **einmal** einrichten |
| ❓ **Hilfe** | Kurzanleitung |

---

## 5. Plattformen einmal verbinden

Das machst du **einmal**. Danach nur noch posten.

### 💬 Discord — Link einfügen (einfach)

1. Im Discord-Server: Kanal → Integrationen → **Webhook** → URL kopieren.  
2. Im Bot: 🔗 **Verbinden** → 💬 **Discord Webhook**.  
3. Die Webhook-URL als nächste Nachricht **einfügen und senden**.  
4. Fertig. (Dauerhaft auch in `.env` als `DISCORD_WEBHOOK_URL` möglich.)

### 📘📸🗺️💼 Facebook, Instagram, Google, LinkedIn — Tokens im Bot einfügen

Kein n8n-Link nötig. Im Bot: 🔗 **Verbinden** → Plattform wählen → Secrets **Schritt für Schritt** in den Chat senden.

| Plattform | Was du einfügst |
|-----------|-----------------|
| Discord | Webhook-URL |
| Facebook / Instagram | `META_PAGE_ID`, Token, optional Instagram-ID |
| Google Business | Post-URL + `GOOGLE_ACCESS_TOKEN` |
| LinkedIn | Access-Token + Author-URN |

### 🔐 Google Authenticator (Publish-Freigabe)

Nach Google-Verbinden zeigt der Bot einen **manuellen Schlüssel** für die App „Google Authenticator“ (kein n8n-Link).  
Dieser 6-stellige Code bestätigt nur **🚀 Jetzt posten** — er ist kein Google-Login.

Optional dauerhaft auch in `.env` (siehe `.env.example`) und `docker compose up -d`.

> 📸 **Instagram:** braucht eine **öffentliche Bild-Adresse** (URL). Reiner Text reicht dort nicht.

---

## 6. So machst du einen Beitrag

1. **Text** an den Bot senden → Entwurf ist da.  
2. 📡 **Plattformen** → gewünschte Netze antippen.  
3. Optional ⚙️ **Optionen** (Titel, 🖼️ Bild-URL, Uhrzeit).  
4. 👀 **Vorschau** prüfen.  
5. 📢 **Veröffentlichen** → 🚀 **Jetzt posten**.  
6. Bei eingerichtetem Authenticator: **6-stelligen Code** aus der App senden.  
7. Der Bot meldet kurz, was geklappt hat.

```
✍️ Text  →  📡 Plattformen  →  ⚙️ Optionen  →  📢 / 🚀 Posten
```

![Bot-Ablauf](docs/images/bot-flow.svg)

---

## 7. Wenn etwas nicht klappt

### Portainer lädt ewig / Timeout

- Richtige **IP**? Gleicher WLAN/LAN wie der Laptop?  
- Adresse mit **https** und Port **9443**: `https://DEINE-PI-IP:9443`  
- Zertifikat-Warnung bestätigen.  
- Am Pi prüfen: `docker compose ps` — läuft Portainer?

### Falsche IP (z. B. endet auf `.6`)

Im Heimnetz gibt es oft **mehrere** Pis oder Geräte.  
`.6` kann ein **anderer** Pi sein.  
Immer prüfen:

```bash
ssh DEIN-USER@VERMUTETE-IP 'hostname; hostname -I'
```

Stimmt der Name? Dann ist es der richtige.

### Bot antwortet nicht

- Workflow in n8n **aktiv**?  
- `TELEGRAM_BOT_TOKEN` und `TELEGRAM_ALLOWED_CHAT_ID` in `.env` richtig?  
- Nach Änderung an `.env`: `docker compose up -d`  
- Du schreibst dem **richtigen** Bot? (`/start`)  
- Chat-ID muss freigeschaltet sein — sonst kommt „Zugriff verweigert“.

### n8n öffnet nicht

- `http://DEINE-PI-IP:5678` (http, nicht https)  
- Am Pi: `docker compose logs -f n8n`

---

## 8. Mehr Technik

| Datei | Für wen |
|-------|---------|
| [`DEPLOY-ON-PI.md`](DEPLOY-ON-PI.md) | IT / Agent: Zonen, SSH-Beweis, Import-Befehle |
| `install-on-pi.sh` | Ein-Klick-Setup auf dem Pi |
| `docker-compose.yml` | n8n + Portainer |
| `.env.example` | Alle Platzhalter für Tokens |
| `workflows/` | Fertige n8n-Abläufe (Telegram, Zeitplan, Discord, …) |

**URLs nach dem Start**

- n8n → `http://<PI-IP>:5678`  
- Portainer → `https://<PI-IP>:9443`

Viel Erfolg — und viel Spaß beim Posten vom Sofa aus. 🚀
