#!/usr/bin/env bash
# =============================================================================
# 01-install-druid.sh
# Single-machine Apache Druid on Ubuntu, run by systemd as the 'druid' user.
# Usage: sudo ./01-install-druid.sh
# =============================================================================
set -Eeuo pipefail
trap 'echo "ERROR (exit $?) at line $LINENO: $BASH_COMMAND" >&2' ERR

DRUID_VERSION="37.0.0"     # https://druid.apache.org/downloads/
BASE_DIR="/opt/druid"

[[ $EUID -eq 0 ]] || { echo "Run as root: sudo $0"; exit 1; }

TGZ="apache-druid-${DRUID_VERSION}-bin.tar.gz"
[[ ! -e "$BASE_DIR/apache-druid-${DRUID_VERSION}" ]] || { echo "Druid $DRUID_VERSION is already in $BASE_DIR."; exit 1; }

echo "==> Installing Java 17, Python 3, Perl and tools"
apt-get update -qq
apt-get install -y -qq openjdk-17-jdk-headless python3 perl curl tar

echo "==> Creating the druid user and $BASE_DIR"
id druid >/dev/null 2>&1 || useradd -r -m -d "$BASE_DIR" -s /usr/sbin/nologin druid
mkdir -p "$BASE_DIR"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> Downloading $TGZ"
for base in "https://dlcdn.apache.org/druid" "https://archive.apache.org/dist/druid"; do
  if curl -fsSL -o "$WORK/$TGZ" "$base/$DRUID_VERSION/$TGZ"; then
    curl -fsSL -o "$WORK/$TGZ.sha512" "$base/$DRUID_VERSION/$TGZ.sha512"
    break
  fi
done
[[ -s "$WORK/$TGZ" ]] || { echo "Download failed. Check DRUID_VERSION."; exit 1; }

echo "==> Verifying SHA-512 checksum"
# Apache .sha512 files come as 'HASH  file' or 'file: HEX HEX ...' over several lines
EXPECTED="$(sed "s|$TGZ||; s|:||" "$WORK/$TGZ.sha512" | tr -d ' \n\r\t' | tr 'A-F' 'a-f')"
ACTUAL="$(sha512sum "$WORK/$TGZ" | awk '{print $1}')"
[[ "$EXPECTED" == "$ACTUAL" ]] || { echo "Checksum mismatch. Not installing."; exit 1; }

echo "==> Extracting to $BASE_DIR"
tar -xzf "$WORK/$TGZ" -C "$BASE_DIR"
ln -sfn "$BASE_DIR/apache-druid-${DRUID_VERSION}" "$BASE_DIR/current"
chown -R druid:druid "$BASE_DIR"

JAVA_HOME_DIR="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
echo "==> Java: $JAVA_HOME_DIR"
sudo -u druid env JAVA_HOME="$JAVA_HOME_DIR" "$BASE_DIR/current/bin/verify-java"

echo "==> Creating the systemd service"
cat > /etc/systemd/system/druid.service <<EOF
[Unit]
Description=Apache Druid (single machine)
After=network.target

[Service]
Type=exec
User=druid
Group=druid
WorkingDirectory=${BASE_DIR}/current
Environment="JAVA_HOME=${JAVA_HOME_DIR}"
Environment="PATH=${JAVA_HOME_DIR}/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
ExecStart=${BASE_DIR}/current/bin/start-druid
ExecStop=/bin/kill -s TERM \$MAINPID
Restart=on-failure
RestartSec=10
LimitNOFILE=65536
TimeoutStopSec=120

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now druid

echo "==> Waiting for the web console on port 8888 (can take a minute)"
for _ in $(seq 1 60); do
  if curl -fsS -o /dev/null http://localhost:8888/status/health; then
    echo
    echo "Druid $DRUID_VERSION is running: http://<your-server-ip>:8888"
    exit 0
  fi
  sleep 3
done
echo "Druid did not answer within 3 minutes. Check: sudo journalctl -u druid -n 100"
exit 1
