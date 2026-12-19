#!/usr/bin/env bash
#
# DHCP client setup - Linux
# Run on each device that should GET its IP address from the DHCP server.
# (Windows/macOS/phones: just set the network to "Obtain IP automatically".)
#
# Usage:
#   sudo ./dhcp-client-setup.sh [options]
#
# Options:
#   -i IFACE   network interface connected to the switch (auto-detected if omitted)
#   -r         only release/renew the lease, don't change any configuration
#   -h         show this help
#
# Examples:
#   sudo ./dhcp-client-setup.sh
#   sudo ./dhcp-client-setup.sh -i enp3s0
#   sudo ./dhcp-client-setup.sh -r
#
# WARNING: switching an interface to DHCP can change its IP address. If you are
# connected over SSH on that interface, you may lose the session.

set -euo pipefail

IFACE=""
RENEW_ONLY=0

log()  { echo -e "\e[1;32m[+]\e[0m $*"; }
warn() { echo -e "\e[1;33m[!]\e[0m $*"; }
die()  { echo -e "\e[1;31m[x]\e[0m $*" >&2; exit 1; }

usage() { sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; }

while getopts ":i:rh" opt; do
    case $opt in
        i) IFACE="$OPTARG" ;;
        r) RENEW_ONLY=1 ;;
        h) usage; exit 0 ;;
        *) usage; exit 1 ;;
    esac
done

[[ $EUID -eq 0 ]] || die "Run as root: sudo $0"

# ---------- Pick interface ----------
if [[ -z "$IFACE" ]]; then
    for d in /sys/class/net/*; do
        n="$(basename "$d")"
        [[ "$n" == "lo" ]] && continue
        [[ -e "$d/device" ]] || continue      # skip virtual interfaces (docker, veth, ...)
        [[ -d "$d/wireless" ]] && continue    # skip Wi-Fi
        IFACE="$n"
        break
    done
fi
[[ -n "$IFACE" ]] || die "No wired interface found. Pass one with -i."
[[ -d "/sys/class/net/$IFACE" ]] || die "Interface '$IFACE' does not exist."
log "Using interface: $IFACE"

# ---------- Detect network manager ----------
METHOD="dhclient"
if command -v nmcli >/dev/null 2>&1 && systemctl is-active --quiet NetworkManager; then
    METHOD="networkmanager"
elif command -v netplan >/dev/null 2>&1 && [[ -d /etc/netplan ]]; then
    METHOD="netplan"
fi
log "Method: $METHOD"

# ---------- Renew only ----------
renew() {
    case "$METHOD" in
        networkmanager) nmcli device reapply "$IFACE" || nmcli device connect "$IFACE" ;;
        netplan)
            if command -v networkctl >/dev/null 2>&1; then
                networkctl renew "$IFACE"
            else
                netplan apply
            fi ;;
        dhclient) run_dhclient ;;
    esac
}

run_dhclient() {
    if command -v dhclient >/dev/null 2>&1; then
        dhclient -r "$IFACE" 2>/dev/null || true
        dhclient -v "$IFACE"
    elif command -v dhcpcd >/dev/null 2>&1; then
        dhcpcd -n "$IFACE" || dhcpcd "$IFACE"
    else
        die "No DHCP client found. Install one: sudo apt install -y isc-dhcp-client"
    fi
}

# ---------- Configure ----------
if (( RENEW_ONLY )); then
    log "Renewing lease"
    renew
else
    case "$METHOD" in
        networkmanager)
            CON="$(nmcli -g GENERAL.CONNECTION device show "$IFACE" 2>/dev/null || true)"
            if [[ -z "$CON" || "$CON" == "--" ]]; then
                CON="dhcp-$IFACE"
                log "Creating NetworkManager connection '$CON'"
                nmcli connection add type ethernet ifname "$IFACE" con-name "$CON" ipv4.method auto
            else
                log "Setting connection '$CON' to DHCP"
                nmcli connection modify "$CON" ipv4.method auto \
                    ipv4.addresses "" ipv4.gateway "" ipv4.dns ""
            fi
            nmcli connection up "$CON"
            ;;
        netplan)
            FILE="/etc/netplan/60-dhcp-$IFACE.yaml"
            if grep -ls "$IFACE" /etc/netplan/*.yaml 2>/dev/null | grep -qv "$FILE"; then
                warn "Other netplan files already mention $IFACE (maybe a static IP). They are merged with the new file:"
                grep -ls "$IFACE" /etc/netplan/*.yaml | grep -v "$FILE" || true
                warn "Edit or remove the static 'addresses:' there if the old IP stays on the interface."
            fi
            log "Writing $FILE"
            cat > "$FILE" <<EOF
network:
  version: 2
  ethernets:
    $IFACE:
      dhcp4: true
EOF
            chmod 600 "$FILE"
            netplan apply
            ;;
        dhclient)
            warn "No NetworkManager/netplan found - requesting a lease now (not persistent across reboot)."
            run_dhclient
            ;;
    esac
fi

# ---------- Wait for address ----------
ADDR=""
for _ in $(seq 1 20); do
    ADDR="$(ip -4 -o addr show dev "$IFACE" scope global | awk '{print $4}' | head -n1)"
    [[ -n "$ADDR" ]] && break
    sleep 1
done

echo
if [[ -n "$ADDR" ]]; then
    log "Got an address from DHCP."
    echo "-----------------------------------------------------------"
    echo " Interface: $IFACE"
    echo " Address:   $ADDR"
    echo " Routes:"
    ip -4 route show dev "$IFACE" | sed 's/^/   /'
    echo
    echo " Check again anytime:  ip -4 addr show dev $IFACE"
    echo " Renew lease:          sudo $0 -r -i $IFACE"
    echo "-----------------------------------------------------------"
else
    warn "No IPv4 address received after 20 seconds."
    echo "  - Is the DHCP server running?  (sudo systemctl status isc-dhcp-server)"
    echo "  - Is the cable plugged into the same switch?"
    echo "  - On the server, watch:  sudo journalctl -u isc-dhcp-server -f"
    exit 1
fi
