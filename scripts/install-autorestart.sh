#!/usr/bin/env bash
#
# Installiert Autorestart fuer Docker-Daemon + n8n-Stack.
# Auf dem Pi:
#   bash scripts/install-autorestart.sh
#
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WATCH="${PROJECT_DIR}/scripts/n8n-autorestart.sh"
DOCKER_WATCH="${PROJECT_DIR}/scripts/docker-autorestart.sh"
USER_NAME="$(id -un)"
UNIT_DIR="/etc/systemd/system"

chmod +x "$WATCH" "$DOCKER_WATCH" "${PROJECT_DIR}/scripts/install-autorestart.sh"

# --- Docker daemon: live-restore + Log-Rotation -------------------------------
# live-restore: Container laufen weiter, wenn dockerd neu startet.
DAEMON_JSON="/etc/docker/daemon.json"
if [[ -f "$DAEMON_JSON" ]]; then
  # Merge direkt als root in die Datei. Kein Umweg ueber mktemp: eine Temp-Datei
  # in /tmp gehoert dem aufrufenden User, und fs.protected_regular (Debian 12)
  # verweigert selbst root das Beschreiben fremder Dateien in /tmp.
  sudo python3 - "$DAEMON_JSON" <<'PY'
import json
import sys
from pathlib import Path

p = Path(sys.argv[1])
try:
    data = json.loads(p.read_text() or "{}")
except Exception:
    data = {}
data.setdefault("live-restore", True)
data.setdefault("log-driver", "json-file")
data.setdefault("log-opts", {"max-size": "10m", "max-file": "3"})
p.write_text(json.dumps(data, indent=2) + "\n")
print("merged daemon.json")
PY
else
  sudo tee "$DAEMON_JSON" >/dev/null <<'EOF'
{
  "live-restore": true,
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF
fi

# Docker systemd: Restart=always absichern (drop-in)
sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/respi-restart.conf >/dev/null <<'EOF'
[Service]
Restart=always
RestartSec=5
StartLimitIntervalSec=0
EOF

sudo systemctl daemon-reload
sudo systemctl enable docker.service docker.socket
# live-restore greift nach dockerd-Reload; kein harsches Kill wenn moeglich
if systemctl is-active --quiet docker; then
  sudo systemctl reload docker 2>/dev/null || sudo systemctl restart docker
else
  sudo systemctl start docker
fi

# kurz warten
for _ in $(seq 1 20); do
  docker info >/dev/null 2>&1 && break
  sleep 1
done

# Container-Policies
cd "$PROJECT_DIR"
docker compose up -d >/dev/null 2>&1 || true
for c in n8n portainer; do
  docker update --restart=unless-stopped "$c" >/dev/null 2>&1 || true
done

# --- systemd units -----------------------------------------------------------
sudo tee "${UNIT_DIR}/respi-n8n-watchdog.service" >/dev/null <<EOF
[Unit]
Description=ResPi Docker+n8n watchdog / autorestart sequence
After=docker.service network-online.target
Wants=network-online.target
Requires=docker.service

[Service]
Type=oneshot
User=${USER_NAME}
Group=${USER_NAME}
WorkingDirectory=${PROJECT_DIR}
ExecStartPre=/bin/mkdir -p ${PROJECT_DIR}/logs
ExecStartPre=/bin/chown ${USER_NAME}:${USER_NAME} ${PROJECT_DIR}/logs
ExecStart=${WATCH}
Nice=10

[Install]
WantedBy=multi-user.target
EOF

sudo tee "${UNIT_DIR}/respi-n8n-watchdog.timer" >/dev/null <<EOF
[Unit]
Description=Run ResPi Docker+n8n watchdog every 2 minutes

[Timer]
OnBootSec=2min
OnUnitActiveSec=2min
AccuracySec=30s
Persistent=true
Unit=respi-n8n-watchdog.service

[Install]
WantedBy=timers.target
EOF

sudo tee "${UNIT_DIR}/respi-n8n-compose.service" >/dev/null <<EOF
[Unit]
Description=ResPi n8n docker compose stack
After=docker.service network-online.target
Wants=network-online.target
Requires=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
User=${USER_NAME}
Group=${USER_NAME}
WorkingDirectory=${PROJECT_DIR}
ExecStart=/usr/bin/docker compose up -d
ExecStop=/usr/bin/docker compose stop
TimeoutStartSec=0

[Install]
WantedBy=multi-user.target
EOF

# Passwordless sudo nur fuer docker start/restart (Watchdog)
SUDOERS="/etc/sudoers.d/respi-docker-watchdog"
sudo tee "$SUDOERS" >/dev/null <<EOF
# ResPi watchdog: Docker-Dienst neu starten duerfen
${USER_NAME} ALL=(root) NOPASSWD: /bin/systemctl start docker, /bin/systemctl restart docker, /bin/systemctl start docker.service, /bin/systemctl restart docker.service, /usr/bin/systemctl start docker, /usr/bin/systemctl restart docker, /usr/bin/systemctl start docker.service, /usr/bin/systemctl restart docker.service
EOF
sudo chmod 440 "$SUDOERS"
sudo visudo -cf "$SUDOERS" >/dev/null

sudo systemctl daemon-reload
sudo systemctl enable --now respi-n8n-compose.service
sudo systemctl enable --now respi-n8n-watchdog.timer
sudo systemctl start respi-n8n-watchdog.service || true

echo
echo "Docker + n8n Autorestart installiert:"
echo "  - docker.service: enabled, Restart=always, live-restore=true"
echo "  - Container: --restart=unless-stopped (n8n, portainer)"
echo "  - compose nach Boot: respi-n8n-compose.service"
echo "  - watchdog 2min:     respi-n8n-watchdog.timer (inkl. docker-autorestart)"
echo "  - Logs: ${PROJECT_DIR}/logs/"
echo
systemctl is-enabled docker docker.socket respi-n8n-compose.service respi-n8n-watchdog.timer
systemctl list-timers 'respi-n8n-watchdog.timer' --no-pager || true
docker info 2>/dev/null | grep -i 'Live Restore' || true
