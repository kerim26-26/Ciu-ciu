#!/usr/bin/env bash
# Adds a device to the VPN and prints its config + a QR code for the phone app.
# Usage: sudo ./add-client.sh <name>      e.g. sudo ./add-client.sh my-iphone
set -euo pipefail

WG_DIR="/etc/wireguard"
die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (sudo $0 <name>)"
[[ -f "$WG_DIR/vpn.env" ]] || die "server not installed; run install-server.sh first"
# shellcheck source=/dev/null
source "$WG_DIR/vpn.env"

NAME="${1:-}"
[[ "$NAME" =~ ^[A-Za-z0-9_-]{1,32}$ ]] || die "give a client name (letters, digits, - or _), e.g. my-phone"
CLIENT_CONF="$WG_DIR/clients/$NAME.conf"
[[ -e "$CLIENT_CONF" ]] && die "client '$NAME' already exists ($CLIENT_CONF)"

# Find the first free address in the subnet
SERVER_CONF="$WG_DIR/$WG_IFACE.conf"
IP=""
for i in $(seq 2 254); do
  if ! grep -q "AllowedIPs = $WG_SUBNET.$i/32" "$SERVER_CONF"; then IP="$WG_SUBNET.$i"; break; fi
done
[[ -n "$IP" ]] || die "no free addresses left in $WG_SUBNET.0/24"

umask 077
PRIV="$(wg genkey)"
PUB="$(echo "$PRIV" | wg pubkey)"
PSK="$(wg genpsk)"
SERVER_PUB="$(cat "$WG_DIR/server.pub")"

cat >> "$SERVER_CONF" <<EOF

[Peer]
# $NAME
PublicKey = $PUB
PresharedKey = $PSK
AllowedIPs = $IP/32
EOF

cat > "$CLIENT_CONF" <<EOF
[Interface]
PrivateKey = $PRIV
Address = $IP/32
DNS = $WG_DNS

[Peer]
PublicKey = $SERVER_PUB
PresharedKey = $PSK
Endpoint = $ENDPOINT:$WG_PORT
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
EOF

# Apply the new peer without dropping existing connections
wg syncconf "$WG_IFACE" <(wg-quick strip "$WG_IFACE")

echo "Client '$NAME' added with address $IP"
echo "Config file: $CLIENT_CONF"
echo
echo "Scan this with the WireGuard app (iOS/Android):"
qrencode -t ansiutf8 < "$CLIENT_CONF"
