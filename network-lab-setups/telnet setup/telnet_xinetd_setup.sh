#!/usr/bin/env bash
# ==============================================================================
# Complete Telnet + xinetd Setup Script (Ubuntu / Lubuntu / Linux Mint)
# Usage: sudo bash telnet_xinetd_setup.sh
# ==============================================================================

set -e

if [[ $EUID -ne 0 ]]; then
   echo "Error: Please run this script as root (use: sudo bash $0)"
   exit 1
fi

echo "=== [1/6] Removing conflicting inetd packages ==="
apt-get remove --purge -y openbsd-inetd inetutils-inetd 2>/dev/null || true

echo "=== [2/6] Updating package lists and installing telnet, telnetd, and xinetd ==="
apt-get update -y
apt-get install -y telnet telnetd xinetd

echo "=== [3/6] Detecting telnetd binary path ==="
if [[ -x "/usr/sbin/telnetd" ]]; then
    TELNET_BIN="/usr/sbin/telnetd"
elif [[ -x "/usr/sbin/in.telnetd" ]]; then
    TELNET_BIN="/usr/sbin/in.telnetd"
else
    echo "Error: Could not find telnetd binary in /usr/sbin/"
    exit 1
fi
echo "Found Telnet daemon at: $TELNET_BIN"

echo "=== [4/6] Writing /etc/xinetd.d/telnet configuration ==="
cat << EOF > /etc/xinetd.d/telnet
service telnet
{
    disable         = no
    flags           = REUSE
    socket_type     = stream
    wait            = no
    user            = root
    server          = $TELNET_BIN
    log_on_failure  += USERID
}
EOF

echo "=== [5/6] Enabling and restarting xinetd service ==="
systemctl daemon-reload
systemctl enable xinetd
systemctl restart xinetd

echo "=== [6/6] Allowing TCP port 23 through UFW firewall (if active) ==="
if command -v ufw >/dev/null 2>&1; then
    ufw allow 23/tcp || true
fi

echo "=== Verification ==="
if ss -tulpn | grep -q ":23 "; then
    echo "SUCCESS: xinetd is actively listening on port 23!"
    ss -tulpn | grep ":23 "
else
    echo "WARNING: Port 23 does not appear to be listening. Check: systemctl status xinetd"
    exit 1
fi
