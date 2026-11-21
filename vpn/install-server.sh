#!/usr/bin/env bash
# Turns a fresh Debian/Ubuntu server into a WireGuard VPN server.
# Usage: sudo ./install-server.sh [public-endpoint]
#   public-endpoint: the server's public IP or DNS name (auto-detected if omitted)
#
# Optional environment overrides:
#   WG_PORT=51820  WG_IFACE=wg0  WG_SUBNET=10.8.0  WG_DNS="1.1.1.1, 1.0.0.1"
set -euo pipefail

WG_PORT="${WG_PORT:-51820}"
WG_IFACE="${WG_IFACE:-wg0}"
WG_SUBNET="${WG_SUBNET:-10.8.0}"          # server gets .1, clients .2 - .254
WG_DNS="${WG_DNS:-1.1.1.1, 1.0.0.1}"
WG_DIR="/etc/wireguard"

die() { echo "error: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (sudo $0)"
command -v apt-get >/dev/null || die "this script supports Debian/Ubuntu (apt) only"
[[ -f "$WG_DIR/$WG_IFACE.conf" ]] && die "$WG_DIR/$WG_IFACE.conf already exists; server is already installed"

echo "==> Installing packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq wireguard wireguard-tools qrencode iptables curl >/dev/null

echo "==> Detecting network"
WAN_IFACE="$(ip -4 route show default | awk '{print $5; exit}')"
[[ -n "$WAN_IFACE" ]] || die "could not detect the default network interface"

ENDPOINT="${1:-}"
if [[ -z "$ENDPOINT" ]]; then
  ENDPOINT="$(curl -4 -fsS --max-time 5 https://api.ipify.org || true)"
  [[ -n "$ENDPOINT" ]] || die "could not detect public IP; pass it as the first argument"
fi
echo "    WAN interface: $WAN_IFACE   public endpoint: $ENDPOINT:$WG_PORT"

echo "==> Generating server keys"
umask 077
mkdir -p "$WG_DIR/clients"
wg genkey | tee "$WG_DIR/server.key" | wg pubkey > "$WG_DIR/server.pub"
SERVER_PRIV="$(cat "$WG_DIR/server.key")"

# Settings used by add-client.sh
cat > "$WG_DIR/vpn.env" <<EOF
WG_IFACE=$WG_IFACE
WG_PORT=$WG_PORT
WG_SUBNET=$WG_SUBNET
WG_DNS="$WG_DNS"
ENDPOINT=$ENDPOINT
EOF

echo "==> Writing $WG_DIR/$WG_IFACE.conf"
cat > "$WG_DIR/$WG_IFACE.conf" <<EOF
[Interface]
Address = $WG_SUBNET.1/24
ListenPort = $WG_PORT
PrivateKey = $SERVER_PRIV
SaveConfig = false
# Route client traffic out to the internet (NAT) and allow it through the firewall
PostUp   = iptables -t nat -A POSTROUTING -s $WG_SUBNET.0/24 -o $WAN_IFACE -j MASQUERADE; iptables -A FORWARD -i %i -j ACCEPT; iptables -A FORWARD -o %i -m state --state RELATED,ESTABLISHED -j ACCEPT
PostDown = iptables -t nat -D POSTROUTING -s $WG_SUBNET.0/24 -o $WAN_IFACE -j MASQUERADE; iptables -D FORWARD -i %i -j ACCEPT; iptables -D FORWARD -o %i -m state --state RELATED,ESTABLISHED -j ACCEPT

# --- clients are appended below by add-client.sh ---
EOF

echo "==> Enabling IP forwarding"
echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-wireguard-vpn.conf
sysctl -q -p /etc/sysctl.d/99-wireguard-vpn.conf

if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
  echo "==> Opening UDP $WG_PORT in ufw"
  ufw allow "$WG_PORT/udp" >/dev/null
fi

echo "==> Starting VPN"
systemctl enable --now "wg-quick@$WG_IFACE" >/dev/null

echo
echo "VPN server is running on $ENDPOINT:$WG_PORT/udp"
echo "Add a device with:  sudo ./add-client.sh <name>"
echo "If your cloud provider has its own firewall, allow inbound UDP $WG_PORT there too."
