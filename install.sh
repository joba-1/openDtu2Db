#!/bin/bash
# Installer for openDtu2Db (OpenDTU MQTT -> InfluxDB).
#
# Installs into $PREFIX (default /usr/local/lib/openDtu2Db) with its own venv
# and the template unit openDtu2Db@.service, which runs from there, never from
# the checkout (wiki:ScheduledJobs). Configuration: /etc/OpenDtu2Db.ini (mode
# 600, see OpenDtu2Db_sample.ini); use the service aliases "mqtt" and "influx"
# as hosts. The script uses the paho-mqtt 1.x API, hence the pin.
# Usage: ./install.sh [instance ...]   e.g. ./install.sh OpenDTU1  (uses sudo)
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${OPENDTU2DB_PREFIX:-/usr/local/lib/openDtu2Db}"
SERVICE_USER="${SUDO_USER:-$USER}"

sudo install -d -m 0755 "$PREFIX"
[ -x "$PREFIX/.venv/bin/python" ] || sudo python3 -m venv "$PREFIX/.venv"
sudo "$PREFIX/.venv/bin/pip" install --quiet --upgrade pip
sudo "$PREFIX/.venv/bin/pip" install --quiet "paho-mqtt<2" requests
sudo install -m 0755 "$SCRIPT_DIR/openDtu2Db.py" "$PREFIX/openDtu2Db.py"
[ -f /etc/OpenDtu2Db.ini ] || echo "WARNING: /etc/OpenDtu2Db.ini missing (see OpenDtu2Db_sample.ini)" >&2

TMP_UNIT="$(mktemp)"
sed -e "s|@PREFIX@|$PREFIX|g" -e "s|@USER@|$SERVICE_USER|g" \
    "$SCRIPT_DIR/openDtu2Db@.service.in" > "$TMP_UNIT"
sudo install -m 0644 "$TMP_UNIT" /etc/systemd/system/openDtu2Db@.service
rm -f "$TMP_UNIT"
sudo systemctl daemon-reload
for i in "$@"; do
    sudo systemctl enable "openDtu2Db@$i.service"
    sudo systemctl restart "openDtu2Db@$i.service"
done
