#!/usr/bin/env bash
#
# Docker-Daemon + Compose-Stack Autorestart.
# Wird vom n8n-Watchdog zuerst aufgerufen und kann solo per Timer laufen.
#
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="${PROJECT_DIR}/logs"
mkdir -p "$LOG_DIR" 2>/dev/null || true
if ! touch "${LOG_DIR}/.write-test" 2>/dev/null; then
  LOG_DIR="/tmp/respi-n8n-watchdog"
  mkdir -p "$LOG_DIR"
fi
rm -f "${LOG_DIR}/.write-test" 2>/dev/null || true
LOG="${LOG_DIR}/docker-watchdog.log"

log() { printf '%s %s\n' "$(date -Iseconds)" "$*" | tee -a "$LOG" >/dev/null; }

docker_ok() {
  timeout 10 docker info >/dev/null 2>&1
}

# 1) dockerd
if ! systemctl is-active --quiet docker 2>/dev/null; then
  log "FAIL: docker.service inactive → start"
  if command -v sudo >/dev/null 2>&1; then
    sudo -n systemctl start docker 2>/dev/null \
      || sudo systemctl start docker 2>/dev/null \
      || true
  else
    systemctl start docker 2>/dev/null || true
  fi
  sleep 3
fi

if ! docker_ok; then
  log "FAIL: docker info tot → restart docker.service"
  if command -v sudo >/dev/null 2>&1; then
    sudo -n systemctl restart docker 2>/dev/null \
      || sudo systemctl restart docker 2>/dev/null \
      || true
  else
    systemctl restart docker 2>/dev/null || true
  fi
  # warten bis API steht
  for _ in $(seq 1 30); do
    docker_ok && break
    sleep 2
  done
fi

if ! docker_ok; then
  log "ERROR: Docker nach Restart weiter tot"
  exit 1
fi

# 2) Compose-Container sicherstellen (n8n + portainer)
cd "$PROJECT_DIR"
need_up=0
for c in n8n portainer; do
  if ! docker inspect -f '{{.State.Running}}' "$c" 2>/dev/null | grep -q true; then
    need_up=1
    log "WARN: Container $c nicht running"
  fi
done

if [[ "$need_up" -eq 1 ]]; then
  log "STEP: docker compose up -d"
  timeout 180 docker compose up -d >/dev/null 2>&1 || true
fi

# 3) Restart-Policy erzwingen (falls jemand manuell gestartet hat)
for c in n8n portainer; do
  pol="$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$c" 2>/dev/null || echo none)"
  if [[ "$pol" != "unless-stopped" && "$pol" != "always" ]]; then
    log "STEP: update --restart=unless-stopped $c (war $pol)"
    docker update --restart=unless-stopped "$c" >/dev/null 2>&1 || true
  fi
done

if (( RANDOM % 40 == 0 )); then
  log "OK: docker + container policies"
fi
exit 0
