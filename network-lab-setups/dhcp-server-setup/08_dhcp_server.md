# Lab 8: DHCP Server (isc-dhcp-server)

Goal: set up a DHCP server so lab laptops get their IP address, DNS server and domain name automatically instead of typing static addresses.

Tested layout: Ubuntu / Lubuntu / Linux Mint (22.04 or 24.04 base).

---

## Lab Topology

| Role | Laptop | Address |
|---|---|---|
| **DHCP server** | Linux Mint (you) | `10.10.10.6` (static) |
| Client | Laptop 2 | gets an address from the pool |
| Client | Laptop 3 | gets an address from the pool |

* **Address pool:** `10.10.10.100` to `10.10.10.150`. It is outside the static addresses (`.4`, `.6`, `.7`), so nothing collides.
* **Options handed to clients:** DNS server `10.10.10.6` (from Lab 6) and domain `lab.test`.

Rules for this lab:
* The server's Ethernet port needs a **static** IP in the same subnet (the `lab` connection from the telnet lab).
* **Only one DHCP server** may be on the switch. If a classmate also runs one, clients may get answers from the wrong server. Agree on who runs it.

---

## Quick Setup (script)

On the **server laptop only**:

```bash
sudo bash 08_dhcp_setup.sh
```

Success looks like: `SUCCESS: DHCP server is running on eno1 and listening on UDP port 67.`
Then go to **Step 4** (client test). The steps below explain what the script does.

---

## Step 1: Install the server

```bash
sudo apt update
sudo apt install isc-dhcp-server
```

At the end you may see an error such as `Job for isc-dhcp-server.service failed`. That is normal: it tried to start before being configured.

---

## Step 2: Choose the interface

Find the wired interface name (the one that has `10.10.10.6`):

```bash
ip -br a
```

Edit:

```bash
sudo nano /etc/default/isc-dhcp-server
```

Set the IPv4 line (use your own interface name):

```
INTERFACESv4="eno1"
```

Leave `INTERFACESv6` empty.

---

## Step 3: Configure the pool

```bash
sudo cp /etc/dhcp/dhcpd.conf /etc/dhcp/dhcpd.conf.bak
sudo nano /etc/dhcp/dhcpd.conf
```

Replace the contents with:

```
authoritative;

default-lease-time 600;
max-lease-time 7200;

subnet 10.10.10.0 netmask 255.255.255.0 {
    range 10.10.10.100 10.10.10.150;
    option broadcast-address 10.10.10.255;
    option domain-name-servers 10.10.10.6;
    option domain-name "lab.test";
}
```

What these mean:
* `default-lease-time 600`: a client keeps its address for 10 minutes before renewing. It is short on purpose so you can watch leases change during the lab.
* `range`: the pool of addresses the server may hand out
* `domain-name-servers` / `domain-name`: DNS settings clients receive automatically
* There is **no `option routers` line on purpose**. The lab switch has no gateway, and giving clients a default route through the lab would stop their Wi-Fi internet from working.

**Optional: fixed address for one laptop (reservation).** Get its MAC address with `ip link show <interface>` (the `link/ether` value), then add inside `dhcpd.conf`:

```
host pc7 {
    hardware ethernet AA:BB:CC:DD:EE:FF;
    fixed-address 10.10.10.7;
}
```

**Test the config, then start:**

```bash
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf
sudo systemctl enable isc-dhcp-server
sudo systemctl restart isc-dhcp-server
sudo systemctl status isc-dhcp-server
sudo ufw allow 67/udp        # only if ufw is active
sudo ss -ulpn | grep :67
```

`dhcpd -t` prints nothing if the config is fine. The service should show `active (running)`.

---

## Step 4: Get an address on a client

On **Laptop 2 and Laptop 3**, create a second connection that uses DHCP (use your own interface name):

```bash
sudo nmcli con add type ethernet ifname eno1 con-name labdhcp ipv4.method auto
sudo nmcli con up labdhcp
```

Bringing up `labdhcp` automatically switches the interface away from the static `lab` connection.

Check what you received:

```bash
ip -br a
nmcli dev show eno1 | grep -E 'IP4.ADDRESS|IP4.DNS|IP4.DOMAIN'
```

You should see an address between `10.10.10.100` and `10.10.10.150`, DNS `10.10.10.6`, and domain `lab.test`.

If Lab 6 (DNS) is running, this proves everything fits together:

```bash
ping -c 3 pc6.lab.test
dig pc4.lab.test
```

Note that no DNS was typed on the client: DHCP delivered it.

---

## Step 5: Watch it on the server

```bash
sudo journalctl -u isc-dhcp-server -n 20 --no-pager
cat /var/lib/dhcp/dhcpd.leases
dhcp-lease-list
```

The log shows the four-step exchange for each client: **DISCOVER, OFFER, REQUEST, ACK** (DORA).

To watch it live, run this on the server and bring `labdhcp` down and up on a client:

```bash
sudo tcpdump -i eno1 -n port 67 or port 68
```

Client commands to force a new request:

```bash
sudo nmcli con down labdhcp
sudo nmcli con up labdhcp
```

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Service fails: `No subnet declaration for eno1` | The server's interface has no IP in the subnet | `sudo nmcli con up lab`, then restart the service |
| Service fails: `Not configured to listen on any interfaces` | `INTERFACESv4` empty or wrong | Fix `/etc/default/isc-dhcp-server` |
| `dhcpd -t` reports an error | Missing `;` or `}` | Read the line number it prints |
| Client stays on `169.254.x.x` or has no IP | No DHCP reply: cable, firewall, service down | Check cable lights, `sudo ufw allow 67/udp`, `systemctl status isc-dhcp-server` |
| Client gets an address from the wrong network | Another DHCP server is on the switch | Make sure only one laptop runs DHCP |
| Client lost its Wi-Fi internet | A default route was handed out | Do not add `option routers`; reconnect Wi-Fi |
| Address changes at every reconnect | Normal, random pool address | Add a `host` reservation by MAC |
| Same address given to two laptops | A static IP is inside the pool | Keep static IPs outside `.100`-`.150` |

Useful commands:

```bash
sudo systemctl status isc-dhcp-server
sudo journalctl -u isc-dhcp-server -f      # live log
sudo dhcpd -t -cf /etc/dhcp/dhcpd.conf     # validate config
sudo ss -ulpn | grep :67                   # confirm it listens
```

---

## Cleanup

On the clients:

```bash
sudo nmcli con delete labdhcp
sudo nmcli con up lab
```

On the server:

```bash
sudo systemctl disable --now isc-dhcp-server
sudo apt remove --purge isc-dhcp-server
```
