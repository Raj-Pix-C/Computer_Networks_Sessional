#!/usr/bin/env bash
#
# NFS server install & setup
# Supports: Debian/Ubuntu (apt), RHEL/Fedora/Rocky/Alma (dnf/yum), Arch (pacman)
#
# Usage:
#   sudo ./nfs-setup.sh [EXPORT_DIR] [ALLOWED_SUBNET]
#
# Examples:
#   sudo ./nfs-setup.sh                              # /srv/nfs/share, subnet auto-detected
#   sudo ./nfs-setup.sh /data/shared 192.168.1.0/24  # custom dir + subnet
#
# Clients on the same switch/subnet can then mount:
#   sudo mount -t nfs4 <SERVER_IP>:/srv/nfs/share /mnt/nfs

set -euo pipefail

EXPORT_DIR="${1:-/srv/nfs/share}"
SUBNET="${2:-}"
EXPORT_OPTS="rw,sync,no_subtree_check,all_squash,anonuid=65534,anongid=65534"

log()  { echo -e "\e[1;32m[+]\e[0m $*"; }
warn() { echo -e "\e[1;33m[!]\e[0m $*"; }
die()  { echo -e "\e[1;31m[x]\e[0m $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run as root: sudo $0"

# ---------- Detect network ----------
IFACE="$(ip -4 route show default | awk '{print $5; exit}')"
[[ -n "$IFACE" ]] || die "No default network interface found. Is the machine connected to the switch?"

SERVER_IP="$(ip -4 -o addr show dev "$IFACE" | awk '{print $4}' | cut -d/ -f1 | head -n1)"

if [[ -z "$SUBNET" ]]; then
    SUBNET="$(ip -4 route show dev "$IFACE" scope link | awk '{print $1}' | grep '/' | head -n1)"
fi
[[ -n "$SUBNET" ]] || die "Could not detect subnet. Pass it as 2nd argument, e.g. 192.168.1.0/24"

log "Interface: $IFACE | Server IP: $SERVER_IP | Allowed subnet: $SUBNET"

# ---------- Install ----------
if command -v apt-get >/dev/null 2>&1; then
    log "Installing nfs-kernel-server (apt)..."
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y nfs-kernel-server
    SERVICE="nfs-kernel-server"
    NOBODY_GROUP="nogroup"
elif command -v dnf >/dev/null 2>&1 || command -v yum >/dev/null 2>&1; then
    PM="$(command -v dnf || command -v yum)"
    log "Installing nfs-utils ($(basename "$PM"))..."
    "$PM" install -y nfs-utils
    SERVICE="nfs-server"
    NOBODY_GROUP="nobody"
elif command -v pacman >/dev/null 2>&1; then
    log "Installing nfs-utils (pacman)..."
    pacman -Sy --noconfirm nfs-utils
    SERVICE="nfs-server"
    NOBODY_GROUP="nobody"
else
    die "Unsupported package manager."
fi

# ---------- Export directory ----------
log "Creating export directory: $EXPORT_DIR"
mkdir -p "$EXPORT_DIR"
chown nobody:"$NOBODY_GROUP" "$EXPORT_DIR"
chmod 755 "$EXPORT_DIR"

# ---------- /etc/exports (idempotent) ----------
log "Configuring /etc/exports"
touch /etc/exports
cp -n /etc/exports /etc/exports.bak 2>/dev/null || true

# Remove any previous entry for this directory, then add the new one
ESCAPED_DIR="$(printf '%s\n' "$EXPORT_DIR" | sed 's/[.[\*^$/]/\\&/g')"
sed -i "/^${ESCAPED_DIR}[[:space:]]/d" /etc/exports
echo "${EXPORT_DIR} ${SUBNET}(${EXPORT_OPTS})" >> /etc/exports

# ---------- Start services ----------
log "Enabling and starting $SERVICE"
systemctl enable --now "$SERVICE"
exportfs -ra
systemctl restart "$SERVICE"

# ---------- Firewall (NFSv4 needs only TCP 2049) ----------
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    log "Opening port 2049 for $SUBNET (ufw)"
    ufw allow from "$SUBNET" to any port 2049 proto tcp
elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    log "Opening NFS for $SUBNET (firewalld)"
    firewall-cmd --permanent --add-rich-rule="rule family=ipv4 source address=${SUBNET} service name=nfs accept"
    firewall-cmd --reload
else
    warn "No active firewall detected; skipping firewall config."
fi

# ---------- Summary ----------
echo
log "NFS server is ready."
echo "-----------------------------------------------------------"
echo " Active exports:"
exportfs -v
echo
echo " On each client (same switch / subnet):"
echo
echo "   # Debian/Ubuntu:  sudo apt install -y nfs-common"
echo "   # RHEL/Fedora:    sudo dnf install -y nfs-utils"
echo
echo "   sudo mkdir -p /mnt/nfs"
echo "   sudo mount -t nfs4 ${SERVER_IP}:${EXPORT_DIR} /mnt/nfs"
echo
echo " Persistent mount (add to client /etc/fstab):"
echo "   ${SERVER_IP}:${EXPORT_DIR}  /mnt/nfs  nfs4  defaults,_netdev,noatime  0  0"
echo
echo " Test from client:  showmount -e ${SERVER_IP}"
echo "-----------------------------------------------------------"
warn "Tip: give the server a static IP (or a DHCP reservation) so client mounts don't break."
