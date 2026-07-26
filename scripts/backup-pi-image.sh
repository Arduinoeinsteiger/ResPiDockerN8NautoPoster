#!/usr/bin/env bash
#
# Backup: Raspberry-Pi-SD als komprimiertes Image auf den Laptop.
# Vom Laptop ausfuehren (nicht auf dem Pi):
#
#   bash scripts/backup-pi-image.sh
#   PI_HOST=v@192.168.1.232 PI_PASS=1 bash scripts/backup-pi-image.sh
#
# Erzeugt: ~/Dokumente/ResPi-Pi-Images/respi-YYYYMMDD-HHMM.img.gz + .sha256
# Hinweis: Live-Backup (Pi laeuft). Fuer bitgleiche Forensik SD offline clonen.
#
set -euo pipefail

PI_HOST="${PI_HOST:-v@192.168.1.232}"
PI_PASS="${PI_PASS:-1}"
OUT_DIR="${OUT_DIR:-$HOME/Dokumente/ResPi-Pi-Images}"
STAMP="$(date +%Y%m%d-%H%M)"
OUT_IMG="${OUT_DIR}/respi-${STAMP}.img.gz"
OUT_SUM="${OUT_IMG}.sha256"
OUT_META="${OUT_DIR}/respi-${STAMP}.txt"

SSH_BASE=(ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=15)
if command -v sshpass >/dev/null 2>&1 && [[ -n "${PI_PASS}" ]]; then
  SSH=(sshpass -p "$PI_PASS" "${SSH_BASE[@]}" -o PreferredAuthentications=password -o PubkeyAuthentication=no)
else
  SSH=("${SSH_BASE[@]}")
fi

mkdir -p "$OUT_DIR"

echo "==> Ziel-Pi: $PI_HOST"
META="$("${SSH[@]}" "$PI_HOST" 'hostname; hostname -I; lsblk -o NAME,SIZE,TYPE,MOUNTPOINT /dev/mmcblk0; df -h / /boot/firmware 2>/dev/null; date -Iseconds')"
echo "$META"
echo "$META" >"$OUT_META"
echo "Pi: $PI_HOST" >>"$OUT_META"
echo "Image: $OUT_IMG" >>"$OUT_META"

# Freier Platz grob: Image ~ Groesse mmcblk0, komprimiert oft 4–12 GiB bei ~10 GiB used
FREE_KB="$(df -Pk "$OUT_DIR" | awk 'NR==2{print $4}')"
if [[ "${FREE_KB:-0}" -lt 15000000 ]]; then
  echo "!! Wenig freier Speicher unter $OUT_DIR (${FREE_KB} KB). Abbruch."
  exit 1
fi

echo "==> Starte Image (kann 20–60+ Min dauern)…"
# bs=4M, gzip -1 fuer Tempo; status=progress auf Pi-Seite nach stderr
set +e
"${SSH[@]}" "$PI_HOST" "echo '${PI_PASS}' | sudo -S dd if=/dev/mmcblk0 bs=4M status=progress 2>/tmp/dd-backup.err | gzip -1" >"$OUT_IMG"
rc=$?
set -e
if [[ "$rc" -ne 0 ]]; then
  echo "!! dd/ssh fehlgeschlagen (exit $rc)"
  exit "$rc"
fi

echo "==> SHA256…"
sha256sum "$OUT_IMG" | tee "$OUT_SUM"

SIZE="$(du -h "$OUT_IMG" | awk '{print $1}')"
echo "==> Fertig: $OUT_IMG ($SIZE)"
echo "Wiederherstellen (als root, Zielgeraet PRUEFEN):"
echo "  gunzip -c \"$OUT_IMG\" | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync"
echo "Oder Raspberry Pi Imager: Custom-Image waehlen (nach gunzip zu .img)."
