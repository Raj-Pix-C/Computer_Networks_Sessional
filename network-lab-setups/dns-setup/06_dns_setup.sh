#!/usr/bin/env bash
# ==============================================================================
# Lab 6 - DNS Server Setup Script (BIND9) for Ubuntu / Lubuntu / Linux Mint
# Usage:  sudo bash 06_dns_setup.sh
# Override defaults if needed:
#   sudo SERVER_IP=10.10.10.6 DOMAIN=lab.test bash 06_dns_setup.sh
# ==============================================================================

set -e

if [[ $EUID -ne 0 ]]; then
   echo "Error: Please run this script as root (use: sudo bash $0)"
   exit 1
fi

SERVER_IP="${SERVER_IP:-10.10.10.6}"
DOMAIN="${DOMAIN:-lab.test}"

# Work out the network prefix and reverse zone name from SERVER_IP (assumes /24)
IFS=. read -r A B C D <<< "$SERVER_IP"
NET="$A.$B.$C"
REV_ZONE="$C.$B.$A.in-addr.arpa"
FWD_FILE="/etc/bind/db.$DOMAIN"
REV_FILE="/etc/bind/db.$NET"
SERIAL="$(date +%Y%m%d)01"

echo "Server IP : $SERVER_IP"
echo "Domain    : $DOMAIN"
echo "Reverse   : $REV_ZONE"

echo "=== [1/6] Installing BIND9 and DNS tools ==="
apt-get update -y
apt-get install -y bind9 bind9utils dnsutils

echo "=== [2/6] Writing /etc/bind/named.conf.options ==="
cp -n /etc/bind/named.conf.options /etc/bind/named.conf.options.bak || true
cat << EOF > /etc/bind/named.conf.options
options {
    directory "/var/cache/bind";

    listen-on { $SERVER_IP; 127.0.0.1; };
    listen-on-v6 { none; };

    allow-query { $NET.0/24; localhost; };
    recursion yes;
    allow-recursion { $NET.0/24; localhost; };

    // Used only when the lab has internet access
    forwarders { 8.8.8.8; 1.1.1.1; };

    dnssec-validation auto;
};
EOF

echo "=== [3/6] Declaring zones in /etc/bind/named.conf.local ==="
if ! grep -q "zone \"$DOMAIN\"" /etc/bind/named.conf.local; then
cat << EOF >> /etc/bind/named.conf.local

zone "$DOMAIN" {
    type master;
    file "$FWD_FILE";
};

zone "$REV_ZONE" {
    type master;
    file "$REV_FILE";
};
EOF
else
    echo "Zones already declared, skipping."
fi

echo "=== [4/6] Writing zone files ==="
cat << EOF > "$FWD_FILE"
\$TTL    604800
@       IN      SOA     ns1.$DOMAIN. admin.$DOMAIN. (
                        $SERIAL ; Serial
                        604800  ; Refresh
                        86400   ; Retry
                        2419200 ; Expire
                        604800 ); Negative Cache TTL
;
@       IN      NS      ns1.$DOMAIN.
@       IN      MX  10  mail.$DOMAIN.

ns1     IN      A       $SERVER_IP
mail    IN      A       $SERVER_IP
pc4     IN      A       $NET.4
pc6     IN      A       $NET.6
pc7     IN      A       $NET.7
www     IN      CNAME   pc6
EOF

cat << EOF > "$REV_FILE"
\$TTL    604800
@       IN      SOA     ns1.$DOMAIN. admin.$DOMAIN. (
                        $SERIAL ; Serial
                        604800  ; Refresh
                        86400   ; Retry
                        2419200 ; Expire
                        604800 ); Negative Cache TTL
;
@       IN      NS      ns1.$DOMAIN.

4       IN      PTR     pc4.$DOMAIN.
6       IN      PTR     pc6.$DOMAIN.
7       IN      PTR     pc7.$DOMAIN.
EOF

echo "=== [5/6] Checking configuration and restarting BIND9 ==="
named-checkconf
named-checkzone "$DOMAIN" "$FWD_FILE"
named-checkzone "$REV_ZONE" "$REV_FILE"
systemctl enable named
systemctl restart named

if command -v ufw >/dev/null 2>&1; then
    ufw allow 53 || true
fi

echo "=== [6/6] Verification ==="
sleep 1
if ss -tulpn | grep -q ":53 "; then
    echo "OK: BIND9 is listening on port 53"
else
    echo "WARNING: nothing listening on port 53. Check: systemctl status named"
    exit 1
fi

RESULT="$(dig +short @"$SERVER_IP" "pc7.$DOMAIN")"
if [[ "$RESULT" == "$NET.7" ]]; then
    echo "SUCCESS: pc7.$DOMAIN resolves to $RESULT"
else
    echo "WARNING: pc7.$DOMAIN returned '$RESULT' (expected $NET.7)"
    echo "Check: journalctl -u named -n 30"
    exit 1
fi
