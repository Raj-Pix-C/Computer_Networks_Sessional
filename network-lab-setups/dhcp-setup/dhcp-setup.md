# DHCP Setup Guide

Set up one DHCP server so devices plugged into the same switch get their IP addresses automatically.

Network used in this guide:

| Item | Value |
|------|-------|
| Network | `10.10.10.0/24` (mask `255.255.255.0`) |
| DHCP server IP (static) | `10.10.10.4` |
| Lease range | `10.10.10.100` to `10.10.10.200` |
| Server software | `isc-dhcp-server` (Debian/Ubuntu) |

```
        +----------------+
        |     Switch     |
        +--+----------+--+---------+
           |          |            |
   DHCP server     Client 1     Client 2 ...
   10.10.10.4      gets .100    gets .101
   (static IP)
```

## How it works

1. A client joins the network and broadcasts a request asking for an address.
2. The DHCP server replies with an IP, subnet mask, gateway and DNS servers.
3. The client uses that address for the length of the lease, then renews it.

Only **one** machine runs the DHCP server. Every other device is a client.

> **Only one DHCP server per network.** If a router on the same switch also has DHCP enabled, the two will conflict. Disable DHCP on the router, or put your server on an isolated switch.

## Files

| File | Run on | Purpose |
|------|--------|---------|
| `dhcp-server-setup.sh` | the one server PC | installs and configures the DHCP server |
| `dhcp-client-setup.sh` | each Linux client | switches the interface to DHCP and shows the lease |

## 1. Server

### 1a. Give the server a static IP

The server cannot get its own address from DHCP. On Ubuntu with netplan, edit `/etc/netplan/01-static.yaml` (replace `enp3s0` with your interface name from `ip -br addr`):

```yaml
network:
  version: 2
  ethernets:
    enp3s0:
      dhcp4: false
      addresses: [10.10.10.4/24]
```

Apply it:

```bash
sudo chmod 600 /etc/netplan/01-static.yaml
sudo netplan apply
ip -br addr
```

### 1b. Run the script

```bash
chmod +x dhcp-server-setup.sh
sudo ./dhcp-server-setup.sh
```

Defaults: subnet `10.10.10.0/24`, range `.100` to `.200`, DNS `8.8.8.8, 1.1.1.1`, no gateway. The interface is detected automatically.

Common options:

```bash
# Choose interface and range
sudo ./dhcp-server-setup.sh -i enp3s0 -s 10.10.10.0/24 -r 10.10.10.100-10.10.10.150

# Give clients a gateway (only if a real router exists at that address)
sudo ./dhcp-server-setup.sh -g 10.10.10.1

# Always give one device the same IP (reservation, repeat -m for more)
sudo ./dhcp-server-setup.sh -m aa:bb:cc:dd:ee:ff=10.10.10.50
```

### 1c. Manual setup (what the script does)

```bash
# Install
sudo apt update && sudo apt install -y isc-dhcp-server

# Tell it which interface to use
sudo nano /etc/default/isc-dhcp-server
#   INTERFACESv4="enp3s0"

# Configure
sudo nano /etc/dhcp/dhcpd.conf
```

```
authoritative;
default-lease-time 600;
max-lease-time 7200;

subnet 10.10.10.0 netmask 255.255.255.0 {
    range 10.10.10.100 10.10.10.200;
    option subnet-mask 255.255.255.0;
    option broadcast-address 10.10.10.255;
    option domain-name-servers 8.8.8.8, 1.1.1.1;
    # option routers 10.10.10.1;      # only if a gateway exists
}

# Optional: fixed IP for one device
host printer {
    hardware ethernet aa:bb:cc:dd:ee:ff;
    fixed-address 10.10.10.50;
}
```

```bash
# Check for errors, then start
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf
sudo systemctl enable --now isc-dhcp-server

# Firewall (if ufw is active)
sudo ufw allow in on enp3s0 to any port 67 proto udp
```

## 2. Clients

### Linux

```bash
chmod +x dhcp-client-setup.sh
sudo ./dhcp-client-setup.sh            # auto-detect wired interface
sudo ./dhcp-client-setup.sh -i enp3s0  # or choose one
sudo ./dhcp-client-setup.sh -r         # just renew the lease
```

The script uses NetworkManager or netplan if present, and falls back to `dhclient` (not persistent after reboot).

Manual one-off request:

```bash
sudo dhclient -r enp3s0     # release
sudo dhclient -v enp3s0     # request a new lease
```

### Windows

1. Open **Settings > Network & Internet > Ethernet > (your adapter) > IP assignment > Edit**.
2. Choose **Automatic (DHCP)** and save.
3. To renew from a terminal: `ipconfig /release` then `ipconfig /renew`.

### macOS

1. **System Settings > Network > Ethernet > Details > TCP/IP**.
2. Set **Configure IPv4** to **Using DHCP**.

### Phones and other devices

Set the network's IP setting to **DHCP / Automatic** (this is the default).

## 3. Verify

**On the server:**

```bash
sudo systemctl status isc-dhcp-server
sudo journalctl -u isc-dhcp-server -f     # watch DISCOVER / OFFER / REQUEST / ACK live
cat /var/lib/dhcp/dhcpd.leases            # raw lease list
dhcp-lease-list                           # readable table
```

**On a client:**

```bash
ip -4 addr show dev enp3s0                # should show 10.10.10.x
ip route
ping 10.10.10.4                           # reach the server
```

## 4. Troubleshooting

| Problem | Check |
|---------|-------|
| Client gets no address | Server running? `systemctl status isc-dhcp-server`. Cable in the same switch? |
| Service fails to start | `sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf` for syntax errors. `journalctl -u isc-dhcp-server -e` for the reason. |
| "No subnet declaration for enp3s0" | The server's interface has no static IP inside the declared subnet. Fix step 1a. |
| Client gets an address from a different range | Another DHCP server (often a router) is answering. Disable it. |
| Firewall blocking | Allow UDP port 67 on the server interface. |
| Duplicate IP warnings | Server's static IP is inside the lease range, or another device uses a static IP in it. Keep static IPs outside `.100` to `.200`. |
| Managed switch with VLANs or DHCP snooping | Make sure the server and clients are on the same VLAN and the server port is a trusted port. |

## 5. Quick command reference

```bash
# Server
sudo systemctl restart isc-dhcp-server
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf
sudo journalctl -u isc-dhcp-server -f

# Client (Linux)
sudo dhclient -r enp3s0 && sudo dhclient -v enp3s0
ip -4 addr show dev enp3s0
```

## Notes

- ISC DHCP is no longer actively developed (its successor is Kea), but `isc-dhcp-server` still works and is the standard choice for learning and small networks.
- `dnsmasq` is a lighter alternative if you also want a simple DNS server on the same machine.
- Leases here last 10 minutes by default (`default-lease-time 600`), which is handy for testing. Increase it for a stable network, for example `86400` for one day.
