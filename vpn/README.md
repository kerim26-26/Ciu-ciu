# Personal VPN (WireGuard)

Your own private VPN. All of your phone's or laptop's internet traffic goes through an encrypted tunnel to a server you control. It runs on [WireGuard](https://www.wireguard.com/), the fast, modern VPN protocol built into Linux.

## What you need

- A small Linux server with a public IP running **Ubuntu 22.04+ or Debian 11+**. Any cheap VPS works (Hetzner, DigitalOcean, Vultr, Linode, Oracle free tier, about $4–6/month). The server's location is where your traffic will appear to come from.
- Inbound **UDP port 51820** open in your provider's firewall or security group.

## 1. Install the server

Copy this folder to the server and run:

```bash
sudo ./install-server.sh            # auto-detects the public IP
# or: sudo ./install-server.sh vpn.example.com
```

This installs WireGuard, generates the server keys, turns on routing/NAT, and starts the VPN as a systemd service, so it comes back after a reboot.

## 2. Add your devices

```bash
sudo ./add-client.sh my-iphone
sudo ./add-client.sh laptop
```

Each command prints a **QR code** and saves a config file in `/etc/wireguard/clients/<name>.conf`.

- **iPhone / Android:** install the *WireGuard* app → **+** → *Create from QR code* → scan.
- **Mac / Windows / Linux:** install WireGuard from wireguard.com/install → *Import tunnel from file* → choose the `.conf` (copy it off the server with `scp`).

Turn the tunnel on. To check it's working, visit an IP-lookup site; it should show your server's IP.

## Manage

| Task | Command |
|---|---|
| Remove a device | `sudo ./remove-client.sh my-iphone` |
| See connected devices | `sudo wg show` |
| Stop / start the VPN | `sudo systemctl stop wg-quick@wg0` / `start` |

## Notes

- Each device gets its own key plus a preshared key. Removing one device never affects the others.
- Clients send **all** traffic, IPv4 and IPv6, through the tunnel. The server only routes IPv4 to the internet, so IPv6 is blocked while connected instead of leaking around the VPN.
- DNS goes to Cloudflare (`1.1.1.1`) through the tunnel. To change it, set `WG_DNS` before installing, e.g. `sudo WG_DNS=9.9.9.9 ./install-server.sh`. The port (`WG_PORT`) and subnet (`WG_SUBNET`) can be overridden the same way.
- Up to 253 devices.
- Keep the files in `/etc/wireguard/` private. Each client `.conf` is a full login for that device.
