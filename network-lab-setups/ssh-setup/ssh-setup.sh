#!/usr/bin/env bash
#
# setup-ssh.sh - Set up and harden an OpenSSH server on Ubuntu/Debian
# Usage:
#   sudo bash setup-ssh.sh                 # interactive prompts
#   sudo -E bash setup-ssh.sh              # same
#   PUBKEY_FILE=~/.ssh/id_ed25519.pub PORT=2222 sudo -E bash setup-ssh.sh
#
set -euo pipefail

# ----------------------------- settings -------------------------------------
SSH_PORT="${PORT:-22}"                 # change to e.g. 2222
ALLOW_USERS="${SSH_ALLOW_USERS:-}"     # space-separated user list, empty = all
PUBKEY_FILE="${PUBKEY_FILE:-}"         # path to a .pub key to install
HARDEN="${HARDEN:-yes}"                # yes/no: disable password + root login
SETUP_UFW="${SETUP_UFW:-yes}"          # yes/no: configure UFW rules
SSH_CONFIG="/etc/ssh/sshd_config"
SSHD_CONFIG_DIR="/etc/ssh/sshd_config.d"

log()  { printf '\e[1;32m[+]\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m[!]\e[0m %s\n' "$*"; }
die()  { printf '\e[1;31m[x]\e[0m %s\n' "$*" >&2; exit 1; }

# --------------------------- preflight checks --------------------------------
[[ $EUID -eq 0 ]] || die "Run as root: sudo bash $0"
command -v apt-get >/dev/null || die "This script targets Ubuntu/Debian (apt)."

if ! grep -qiE '^(ID|ID_LIKE)=(ubuntu|debian)' /etc/os-release; then
  warn "This does not look like Ubuntu/Debian. Continuing anyway..."
fi

# ----------------------- install openssh-server ------------------------------
export DEBIAN_FRONTEND=noninteractive
log "Updating package lists..."
apt-get update -qq

log "Installing openssh-server..."
apt-get install -y -qq openssh-server >/dev/null


sed -ri "s/^#?Port .*/Port ${SSH_PORT}/" "$SSH_CONFIG"
grep -q "^Port ${SSH_PORT}" "$SSH_CONFIG" || echo "Port ${SSH_PORT}" >> "$SSH_CONFIG"

# Base hardening
  log "Applying hardening: no password auth, no root login..."
  # fix the two lines that need specific values
  sed -ri 's/^PubkeyAuthentication .*/PubkeyAuthentication yes/' "$SSH_CONFIG"
  sed -ri 's/^PasswordAuthentication .*/PasswordAuthentication no/' "$SSH_CONFIG"
else
  log "Skipping hardening (HARDEN=yes not set)."
fi

# User allow-list
if [[ -n "${ALLOW_USERS}" ]]; then
  log "Restricting SSH access to: ${ALLOW_USERS}"
  cat > "${SSHD_CONFIG_DIR}/50-allowusers.conf" <<EOF
AllowUsers ${ALLOW_USERS}
EOF
fi

# --------------------------- install public key ------------------------------
if [[ -n "${PUBKEY_FILE}" ]]; then
  target_user="${PUBKEY_USER:-$(logname 2>/dev/null || echo root)}"
  target_home=$(getent passwd "$target_user" | cut -d: -f6)
  [[ -n "$target_home" ]] || die "User '${target_user}' not found."
  [[ -f "$PUBKEY_FILE" ]] || die "Public key file not found: ${PUBKEY_FILE}"

  log "Installing public key for user '${target_user}'..."
  install -d -m 700 -o "$target_user" -g "$target_user" "${target_home}/.ssh"
  cat "$PUBKEY_FILE" >> "${target_home}/.ssh/authorized_keys"
  # de-duplicate
    > "${target_home}/.ssh/authorized_keys.tmp" \
    && mv "${target_home}/.ssh/authorized_keys.tmp" "${target_home}/.ssh/authorized_keys"
  chown "$target_user":"$target_user" "${target_home}/.ssh/authorized_keys"
  chmod 600 "${target_home}/.ssh/authorized_keys"

# ------------------------------- UFW -----------------------------------------
if [[ "${SETUP_UFW}" == "yes" ]]; then
    log "Configuring UFW..."
    ufw allow "${SSH_PORT}/tcp" proto tcp >/dev/null
    ufw --force enable >/dev/null
    log "UFW enabled, port ${SSH_PORT}/tcp allowed."
  else
    warn "ufw not installed; skipping firewall config."
fi

# -------------------------- validate and restart -----------------------------
log "Validating sshd configuration..."
if ! sshd -t; then
  die "sshd config test FAILED. Restoring backup..."
  latest_bak=$(ls -1t "${SSH_CONFIG}.bak."* | head -n1)
  cp -a "$latest_bak" "$SSH_CONFIG"
  systemctl restart ssh
  die "Config reverted. Fix the settings and re-run."
fi

log "Restarting ssh service..."
systemctl enable --now ssh
systemctl restart ssh

# ------------------------------- summary -------------------------------------
sleep 1
ip_addr=$(hostname -I | awk '{print $1}')
cat <<EOF

=========================== SSH setup complete ============================

  Service:   $(systemctl is-active ssh)
  Port:      ${SSH_PORT}
  Address:   ${ip_addr}
  User:      ${target_user:-<unconfigured>}
  Hardened:  ${HARDEN}
  Firewall:  ${SETUP_UFW}

  Connect with:
    ssh ${target_user:-user}@${ip_addr} -p ${SSH_PORT}

  Next steps:
    - Test the new connection in a NEW terminal before closing this one.
    - If HARDEN=yes disabled password auth but no key is installed, you
      will be locked out. Make sure a key is in place first.
    - Update client config (~/.ssh/config) with:
        Host myserver
          HostName ${ip_addr}
          User ${target_user:-user}
          Port ${SSH_PORT}
EOF  fi
  if command -v ufw >/dev/null; then
fi
  awk '!seen[$0]++' "${target_home}/.ssh/authorized_keys" \
  sed -ri 's/^PermitRootLogin .*/PermitRootLogin no/' "$SSH_CONFIG"
  sed -ri 's/^#?(PasswordAuthentication|PermitRootLogin|PubkeyAuthentication).*/\1 no/' "$SSH_CONFIG"
if [[ "${HARDEN}" == "yes" ]]; then
# Port
# --------------------------- configure sshd ---------------------------------
cp -a "$SSH_CONFIG" "${SSH_CONFIG}.bak.$(date +%Y%m%d%H%M%S)"
# Backup original config

