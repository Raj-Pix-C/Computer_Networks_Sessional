#!/usr/bin/env bash
#
# Apache web server install & setup
# Supports: Debian/Ubuntu (apt), RHEL/Fedora/Rocky/Alma (dnf/yum), Arch (pacman)
#
# Usage:
#   sudo ./apache-setup.sh [ALLOWED_SUBNET]
#
# Examples:
#   sudo ./apache-setup.sh                 # open to everyone who can reach the PC
#   sudo ./apache-setup.sh 10.10.10.0/24   # firewall allows only this subnet

set -euo pipefail

SUBNET="${1:-}"

log()  { echo -e "\e[1;32m[+]\e[0m $*"; }
warn() { echo -e "\e[1;33m[!]\e[0m $*"; }
die()  { echo -e "\e[1;31m[x]\e[0m $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run as root: sudo $0"

# ---------- Detect IP ----------
IFACE="$(ip -4 route show default | awk '{print $5; exit}')"
SERVER_IP=""
if [[ -n "$IFACE" ]]; then
    SERVER_IP="$(ip -4 -o addr show dev "$IFACE" | awk '{print $4}' | cut -d/ -f1 | head -n1)"
fi

# ---------- Install ----------
if command -v apt-get >/dev/null 2>&1; then
    log "Installing apache2 (apt)..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y apache2
    SERVICE="apache2"
elif command -v dnf >/dev/null 2>&1 || command -v yum >/dev/null 2>&1; then
    PM="$(command -v dnf || command -v yum)"
    log "Installing httpd ($(basename "$PM"))..."
    "$PM" install -y httpd
    SERVICE="httpd"
elif command -v pacman >/dev/null 2>&1; then
    log "Installing apache (pacman)..."
    pacman -Sy --noconfirm apache
    SERVICE="httpd"
else
    die "Unsupported package manager."
fi

WEB_ROOT="/var/www/html"
mkdir -p "$WEB_ROOT"

# ---------- Sample page (only if none exists) ----------
if [[ ! -f "$WEB_ROOT/index.html" ]] || grep -q "Apache2 Ubuntu Default Page\|Test Page" "$WEB_ROOT/index.html" 2>/dev/null; then
    log "Creating sample index.html"
    cat > "$WEB_ROOT/index.html" <<EOF
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>My Apache Server</title></head>
<body>
  <h1>It works!</h1>
  <p>Apache is running on $(hostname).</p>
</body>
</html>
EOF
fi

# ---------- Start service ----------
log "Enabling and starting $SERVICE"
systemctl enable --now "$SERVICE"

# Validate config
if command -v apachectl >/dev/null 2>&1; then
    apachectl configtest || warn "Config test reported issues."
fi

# ---------- Firewall ----------
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    if [[ -n "$SUBNET" ]]; then
        log "Opening port 80 for $SUBNET (ufw)"
        ufw allow from "$SUBNET" to any port 80 proto tcp
    else
        log "Opening port 80 (ufw)"
        ufw allow 80/tcp
    fi
elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    if [[ -n "$SUBNET" ]]; then
        log "Opening HTTP for $SUBNET (firewalld)"
        firewall-cmd --permanent --add-rich-rule="rule family=ipv4 source address=${SUBNET} service name=http accept"
    else
        log "Opening HTTP (firewalld)"
        firewall-cmd --permanent --add-service=http
    fi
    firewall-cmd --reload
else
    warn "No active firewall detected; skipping firewall config."
fi

# ---------- SELinux (RHEL family) ----------
if command -v getenforce >/dev/null 2>&1 && [[ "$(getenforce)" == "Enforcing" ]]; then
    restorecon -Rv "$WEB_ROOT" >/dev/null || true
fi

# ---------- Summary ----------
echo
log "Apache is running."
echo "-----------------------------------------------------------"
echo " Web root:   $WEB_ROOT   (put your files here)"
echo " On this PC: http://localhost"
[[ -n "$SERVER_IP" ]] && echo " From other devices: http://${SERVER_IP}"
echo
echo " Useful commands:"
echo "   sudo systemctl status $SERVICE"
echo "   sudo systemctl restart $SERVICE"
echo "   sudo journalctl -u $SERVICE -e        # logs"
echo "-----------------------------------------------------------"
