#!/bin/bash
# Allow only AirDrop's receiver port on the AWDL interface, never disable the
# firewall wholesale. Run as root (or via sudo) after Owly is installed.
# Usage: sudo tools/finnshare-firewall-awdl.sh [install|remove]
set -euo pipefail

ACTION=${1:-install}
IFACE=awdl0
PORT=8771
RULE_COMMENT="finnshare-airdrop"

if [ "$(id -u)" -ne 0 ]; then
  echo "run as root (sudo $0 $ACTION)" >&2
  exit 1
fi

if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
  # firewalld: bind the rich rule to the interface so normal LAN zones stay closed.
  if [ "$ACTION" = install ]; then
    firewall-cmd --permanent --zone=trusted --add-interface="$IFACE" 2>/dev/null || true
    firewall-cmd --permanent --zone=trusted --add-rich-rule \
      "rule family=ipv6 source address=fe80::/10 port port=$PORT protocol=tcp accept"
    firewall-cmd --reload
  else
    firewall-cmd --permanent --zone=trusted --remove-rich-rule \
      "rule family=ipv6 source address=fe80::/10 port port=$PORT protocol=tcp accept" 2>/dev/null || true
    firewall-cmd --reload
  fi
  echo "firewalld: AirDrop rule $ACTION on $IFACE/tcp $PORT"
  exit 0
fi

if command -v ufw >/dev/null 2>&1 && ufw status >/dev/null 2>&1; then
  if [ "$ACTION" = install ]; then
    ufw allow in on "$IFACE" to any port "$PORT" proto tcp comment "$RULE_COMMENT"
  else
    ufw delete allow in on "$IFACE" to any port "$PORT" proto tcp
  fi
  echo "ufw: AirDrop rule $ACTION on $IFACE/tcp $PORT"
  exit 0
fi

echo "Neither firewalld nor ufw is active. If you use nftables directly, allow tcp $PORT on $IFACE (and IPv6 link-local fe80::/10) only." >&2
exit 2
