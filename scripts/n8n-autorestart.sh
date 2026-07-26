#!/usr/bin/env bash
#
# Watchdog / Autorestart-Sequenz fuer n8n auf dem Pi.
# Prueft UI + healthz; bei anhaltendem Fehler: Restart → Warten → Workflow/Telegram heilen.
#
# systemd-Timer: alle 2 Minuten. Idempotent.
# Wichtig: Keine Restart-Schleife waehrend start_period / "Cannot GET /"-Fenster.
#
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

LOG_DIR="${PROJECT_DIR}/logs"
mkdir -p "$LOG_DIR" 2>/dev/null || true
if ! touch "${LOG_DIR}/.write-test" 2>/dev/null; then
  LOG_DIR="/tmp/respi-n8n-watchdog"
  mkdir -p "$LOG_DIR"
fi
rm -f "${LOG_DIR}/.write-test" 2>/dev/null || true
LOG="${LOG_DIR}/watchdog.log"
LOCK="${LOG_DIR}/watchdog.lock"
STATE="${LOG_DIR}/fail-streak"

log() { printf '%s %s\n' "$(date -Iseconds)" "$*" | tee -a "$LOG" >/dev/null; }

exec 9>"$LOCK"
if ! flock -n 9; then
  exit 0
fi

ui_ok() {
  local body code i
  for i in 1 2 3; do
    code="$(curl -sS -m 5 -o /tmp/n8n-watch-ui.html -w '%{http_code}' http://127.0.0.1:5678/ 2>/dev/null || echo 000)"
    body="$(head -c 64 /tmp/n8n-watch-ui.html 2>/dev/null || true)"
    if [[ "$code" == "200" && "$body" == *"DOCTYPE"* ]]; then
      return 0
    fi
    sleep 1
  done
  return 1
}

health_ok() {
  local i
  for i in 1 2 3; do
    if curl -sf -m 5 http://127.0.0.1:5678/healthz 2>/dev/null | grep -q '"status":"ok"'; then
      return 0
    fi
    sleep 1
  done
  return 1
}

container_up() {
  docker inspect -f '{{.State.Running}}' n8n 2>/dev/null | grep -q true
}

container_age_sec() {
  local started now
  started="$(docker inspect -f '{{.State.StartedAt}}' n8n 2>/dev/null || true)"
  [[ -n "$started" ]] || { echo 999999; return; }
  now="$(date +%s)"
  # BusyBox/GNU date
  local ts
  ts="$(date -d "$started" +%s 2>/dev/null || date -D '%Y-%m-%dT%H:%M:%S' -d "${started%%.*}" +%s 2>/dev/null || echo 0)"
  echo $(( now - ts ))
}

docker_health() {
  docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' n8n 2>/dev/null || echo none
}

heal_telegram_and_workflow() {
  if [[ -f .env ]]; then
    TOKEN="$(grep -E '^TELEGRAM_BOT_TOKEN=' .env | cut -d= -f2- | tr -d '"'\''\r' || true)"
    if [[ -n "${TOKEN:-}" ]]; then
      curl -sS -m 10 "https://api.telegram.org/bot${TOKEN}/deleteWebhook?drop_pending_updates=false" >/dev/null 2>&1 || true
    fi
  fi
  timeout 60 docker exec n8n n8n publish:workflow --id=telegrameditorpub1 >/dev/null 2>&1 || true
  timeout 60 docker exec n8n n8n update:workflow --id=telegrameditorpub1 --active=true >/dev/null 2>&1 || true
}

wait_for_ui() {
  local i
  for i in $(seq 1 40); do
    if health_ok && ui_ok; then
      return 0
    fi
    sleep 3
  done
  return 1
}

read_streak() { cat "$STATE" 2>/dev/null || echo 0; }
write_streak() { echo "$1" >"$STATE"; }

# --- Sequenz ---------------------------------------------------------------

# Zuerst Docker-Daemon + Compose-Policies
if [[ -x "${PROJECT_DIR}/scripts/docker-autorestart.sh" ]]; then
  bash "${PROJECT_DIR}/scripts/docker-autorestart.sh" || log "WARN: docker-autorestart exit $?"
fi

if ! command -v docker >/dev/null 2>&1; then
  log "SKIP: docker fehlt"
  exit 0
fi

if ! timeout 10 docker info >/dev/null 2>&1; then
  log "ERROR: docker API unerreichbar — Abbruch n8n-Sequenz"
  exit 1
fi

# Portainer nur anschieben wenn wirklich down
if ! docker inspect -f '{{.State.Running}}' portainer 2>/dev/null | grep -q true; then
  log "WARN: portainer down → up -d"
  timeout 120 docker compose up -d portainer >/dev/null 2>&1 || true
fi

age="$(container_age_sec)"
dh="$(docker_health)"

# Grace: nach Start/Recreate mind. 90s nicht anfassen (404-Fenster)
if container_up && [[ "$age" -lt 90 ]]; then
  log "SKIP: n8n erst ${age}s alt (grace) health=${dh}"
  exit 0
fi
if [[ "$dh" == "starting" ]]; then
  log "SKIP: docker health=starting"
  exit 0
fi

# Docker-Health "healthy" reicht als Gruen (kein Restart-Loop bei kurzen Curl-Gliches)
if container_up && [[ "$dh" == "healthy" ]]; then
  if health_ok && ui_ok; then
    write_streak 0
    if (( RANDOM % 40 == 0 )); then
      log "OK: n8n healthy"
    fi
    exit 0
  fi
  # healthy laut Docker, Curl wackelig → nur warnen, nicht restarten
  log "WARN: docker healthy aber curl wackelig — kein Restart"
  write_streak 0
  exit 0
fi

if container_up && health_ok && ui_ok; then
  write_streak 0
  if (( RANDOM % 40 == 0 )); then
    log "OK: n8n healthy"
  fi
  exit 0
fi

# Braucht 3 aufeinanderfolgende Fehl-Laeufe (~6 Min), bevor Restart
streak="$(read_streak)"
streak=$((streak + 1))
write_streak "$streak"
log "WARN: ungesund streak=${streak}/3 age=${age}s health=${dh}"

if [[ "$streak" -lt 3 ]]; then
  exit 0
fi

log "FAIL: Autorestart-Sequenz startet"

# Container sicherstellen
timeout 120 docker compose up -d n8n >/dev/null 2>&1 || true
sleep 2

if container_up; then
  log "STEP: restart n8n"
  timeout 90 docker compose restart n8n >/dev/null 2>&1 || timeout 90 docker restart n8n >/dev/null 2>&1 || true
else
  log "STEP: up -d n8n"
  timeout 120 docker compose up -d n8n >/dev/null 2>&1 || true
fi

if wait_for_ui; then
  log "STEP: UI wieder da"
else
  # Nur wenn noch tot: recreate (nicht sofort nach restart)
  age2="$(container_age_sec)"
  if [[ "$age2" -ge 90 ]] && ! ui_ok; then
    log "STEP: force-recreate n8n"
    timeout 180 docker compose up -d --force-recreate n8n >/dev/null 2>&1 || true
    wait_for_ui || log "ERROR: UI nach recreate weiter tot"
  else
    log "STEP: warte weiter (noch in grace nach restart)"
  fi
fi

heal_telegram_and_workflow
log "STEP: workflow/telegram heal done"

if container_up && health_ok && ui_ok; then
  write_streak 0
  log "OK: Sequenz erfolgreich"
  exit 0
fi

log "ERROR: Sequenz fehlgeschlagen (naechster Lauf versucht erneut)"
exit 1
