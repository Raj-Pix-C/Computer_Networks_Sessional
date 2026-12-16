#!/usr/bin/env bash
# ==============================================================================
# Lab 7 - Mail Server Setup Script (Postfix + Dovecot) for Ubuntu / Lubuntu / Mint
# Usage:  sudo bash 07_mail_setup.sh
# Override defaults if needed:
#   sudo DOMAIN=lab.test SUBNET=10.10.10.0/24 bash 07_mail_setup.sh
# ==============================================================================

set -e

if [[ $EUID -ne 0 ]]; then
   echo "Error: Please run this script as root (use: sudo bash $0)"
   exit 1
fi

DOMAIN="${DOMAIN:-lab.test}"
SUBNET="${SUBNET:-10.10.10.0/24}"
HOSTNAME_FQDN="mail.$DOMAIN"

echo "=== [1/6] Pre-seeding Postfix answers (no pop-up dialogs) ==="
apt-get update -y
apt-get install -y debconf-utils
echo "postfix postfix/mailname string $HOSTNAME_FQDN" | debconf-set-selections
echo "postfix postfix/main_mailer_type string Internet Site" | debconf-set-selections

echo "=== [2/6] Installing Postfix, Dovecot and mail tools ==="
DEBIAN_FRONTEND=noninteractive apt-get install -y postfix mailutils dovecot-imapd dovecot-pop3d

echo "=== [3/6] Configuring Postfix ==="
postconf -e "myhostname = $HOSTNAME_FQDN"
postconf -e "mydomain = $DOMAIN"
postconf -e 'myorigin = $mydomain'
postconf -e 'mydestination = $myhostname, $mydomain, localhost'
postconf -e "mynetworks = 127.0.0.0/8, $SUBNET"
postconf -e "inet_interfaces = all"
postconf -e "inet_protocols = ipv4"
postconf -e "home_mailbox = Maildir/"

echo "=== [4/6] Configuring Dovecot (lab only: plaintext logins allowed) ==="
cat << 'EOF' > /etc/dovecot/conf.d/99-lab.conf
mail_location = maildir:~/Maildir
disable_plaintext_auth = no
auth_mechanisms = plain login
EOF

echo "=== [5/6] Enabling and restarting services ==="
postfix check
systemctl enable postfix dovecot
systemctl restart postfix
systemctl restart dovecot

if command -v ufw >/dev/null 2>&1; then
    ufw allow 25/tcp  || true
    ufw allow 110/tcp || true
    ufw allow 143/tcp || true
fi

echo "=== [6/6] Verification ==="
sleep 1
FAILED=0
for PORT in 25 110 143; do
    if ss -tln | grep -q ":$PORT "; then
        echo "OK: port $PORT is listening"
    else
        echo "WARNING: port $PORT is NOT listening"
        FAILED=1
    fi
done

if [[ $FAILED -eq 0 ]]; then
    echo "SUCCESS: SMTP (25), POP3 (110) and IMAP (143) are up."
    echo "Next: create users with 'sudo adduser alice' and 'sudo adduser bob', then send a test mail."
else
    echo "Check: systemctl status postfix dovecot  and  journalctl -u postfix -u dovecot -n 30"
    exit 1
fi
