#!/usr/bin/env bash
# Revokes a device's VPN access.
# Usage: sudo ./remove-client.sh <name>
set -euo pipefail

WG_DIR="/etc/wireguard"
die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (sudo $0 <name>)"
[[ -f "$WG_DIR/vpn.env" ]] || die "server not installed"
# shellcheck source=/dev/null
source "$WG_DIR/vpn.env"

NAME="${1:-}"
[[ "$NAME" =~ ^[A-Za-z0-9_-]{1,32}$ ]] || die "give a client name"
CLIENT_CONF="$WG_DIR/clients/$NAME.conf"
[[ -f "$CLIENT_CONF" ]] || die "no client named '$NAME'"

SERVER_CONF="$WG_DIR/$WG_IFACE.conf"
# Drop the [Peer] block whose comment line is "# <name>" (blank line before it included)
awk -v name="# $NAME" '
  /^\[Peer\]$/ { if (block != "" && !skip) printf "%s", block; block=$0 "\n"; inpeer=1; skip=0; next }
  inpeer && $0 == name { skip=1 }
  inpeer { block = block $0 "\n"; next }
  { print }
  END { if (block != "" && !skip) printf "%s", block }
' "$SERVER_CONF" | cat -s > "$SERVER_CONF.tmp"
chmod 600 "$SERVER_CONF.tmp"
mv "$SERVER_CONF.tmp" "$SERVER_CONF"
rm -f "$CLIENT_CONF"

wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE")
echo "Client '$NAME' removed."
