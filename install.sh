#!/bin/bash
# Installer for openDtu2Db (OpenDTU MQTT -> InfluxDB).
#
# Installs into $PREFIX (default /usr/local/lib/openDtu2Db) with its own venv (uv-managed Python)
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
# Python comes from uv, not from the distribution: Tumbleweed bumps python3 and
# later drops the old version, which would break the venv. The interpreter is
# shared in /usr/local/lib/python; change PYTHON_VERSION deliberately.
PYTHON_VERSION="${PYTHON_VERSION:-3.13}"
UVPY=/usr/local/lib/python
sudo env UV_PYTHON_INSTALL_DIR="$UVPY" uv python install --quiet --no-bin "$PYTHON_VERSION"
if ! grep -qs "^home = $UVPY/cpython-$PYTHON_VERSION-" "$PREFIX/.venv/pyvenv.cfg"; then
    echo "Creating venv $PREFIX/.venv (Python $PYTHON_VERSION) ..."
    sudo env UV_PYTHON_INSTALL_DIR="$UVPY" uv venv --quiet --clear --managed-python --python "$PYTHON_VERSION" "$PREFIX/.venv"
fi
sudo uv pip install --quiet --python "$PREFIX/.venv/bin/python" "paho-mqtt<2" requests
# SELinux: executables under /usr/local/lib are lib_t, so systemd would keep
# the service in init_t; label the interpreter and venv bin dirs bin_t
# (semanage wants the /usr/lib form, /usr/local is an equivalence of /usr).
if command -v semanage >/dev/null; then
    for spec in '/usr/lib/python/[^/]+/bin(/.*)?' "/usr/lib/$(basename "$PREFIX")/\\.venv/bin(/.*)?"; do
        sudo semanage fcontext -a -t bin_t "$spec" 2>/dev/null || sudo semanage fcontext -m -t bin_t "$spec"
    done
    sudo restorecon -R "$UVPY" "$PREFIX"
fi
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
