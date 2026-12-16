#!/usr/bin/env bash
# ==============================================================================
# Lab 8 - DHCP Server Setup Script (isc-dhcp-server) for Ubuntu / Lubuntu / Mint
# Usage:  sudo bash 08_dhcp_setup.sh
# Override defaults if needed:
#   sudo SERVER_IP=10.10.10.6 POOL_START=10.10.10.100 POOL_END=10.10.10.150 bash 08_dhcp_setup.sh
# The server must already have its static IP set on the Ethernet interface.
# ==============================================================================

set -e

if [[ $EUID -ne 0 ]]; then
   echo "Error: Please run this script as root (use: sudo bash $0)"
   exit 1
fi

SERVER_IP="${SERVER_IP:-10.10.10.6}"
POOL_START="${POOL_START:-10.10.10.100}"
POOL_END="${POOL_END:-10.10.10.150}"
DOMAIN="${DOMAIN:-lab.test}"
DNS_IP="${DNS_IP:-$SERVER_IP}"

IFS=. read -r A B C D <<< "$SERVER_IP"
NETWORK="$A.$B.$C.0"
BROADCAST="$A.$B.$C.255"

echo "=== [1/6] Detecting the Ethernet interface that owns $SERVER_IP ==="
IFACE="$(ip -o -4 addr show | awk -v ip="$SERVER_IP" '$4 ~ "^"ip"/" {print $2}' | head -n1)"
if [[ -z "$IFACE" ]]; then
    echo "Error: no interface has the address $SERVER_IP."
    echo "Set the static IP first (nmcli con up lab), then re-run. Check with: ip -br a"
    exit 1
fi
echo "Found interface: $IFACE"

echo "=== [2/6] Installing isc-dhcp-server ==="
apt-get update -y
# The package tries to start before it is configured and may report an error. That is expected.
apt-get install -y isc-dhcp-server || echo "(Service failed to start during install - expected before configuration.)"
if ! command -v dhcpd >/dev/null 2>&1; then
    echo "Error: isc-dhcp-server did not install. Check your internet connection and that the 'universe' repository is enabled."
    exit 1
fi

echo "=== [3/6] Selecting the interface in /etc/default/isc-dhcp-server ==="
cp -n /etc/default/isc-dhcp-server /etc/default/isc-dhcp-server.bak || true
sed -i "s|^INTERFACESv4=.*|INTERFACESv4=\"$IFACE\"|" /etc/default/isc-dhcp-server
grep '^INTERFACESv4' /etc/default/isc-dhcp-server

echo "=== [4/6] Writing /etc/dhcp/dhcpd.conf ==="
cp -n /etc/dhcp/dhcpd.conf /etc/dhcp/dhcpd.conf.bak || true
# Note: no 'option routers' on purpose. The lab switch has no gateway, and handing out a
# default route would break the clients' Wi-Fi internet.
cat << EOF > /etc/dhcp/dhcpd.conf
authoritative;

default-lease-time 600;
max-lease-time 7200;

subnet $NETWORK netmask 255.255.255.0 {
    range $POOL_START $POOL_END;
    option broadcast-address $BROADCAST;
    option domain-name-servers $DNS_IP;
    option domain-name "$DOMAIN";
}

# Optional: fixed address for one laptop (replace the MAC, then remove the leading '#')
# host pc7 {
#     hardware ethernet AA:BB:CC:DD:EE:FF;
#     fixed-address $A.$B.$C.7;
# }
EOF

echo "=== [5/6] Testing config and restarting service ==="
dhcpd -t -cf /etc/dhcp/dhcpd.conf
systemctl enable isc-dhcp-server
systemctl restart isc-dhcp-server

if command -v ufw >/dev/null 2>&1; then
    ufw allow 67/udp || true
fi

echo "=== [6/6] Verification ==="
sleep 1
if systemctl is-active --quiet isc-dhcp-server && ss -ulpn | grep -q ":67 "; then
    echo "SUCCESS: DHCP server is running on $IFACE and listening on UDP port 67."
    echo "Pool: $POOL_START - $POOL_END"
    echo "Next: on a client, run:  sudo nmcli con up labdhcp  (see 08_dhcp_server.md, Step 4)"
else
    echo "WARNING: DHCP server is not running. Check:"
    echo "  sudo systemctl status isc-dhcp-server"
    echo "  sudo journalctl -u isc-dhcp-server -n 30 --no-pager"
    exit 1
fi
