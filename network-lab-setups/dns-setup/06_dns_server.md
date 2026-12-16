# Lab 6: DNS Server (BIND9)

Goal: install and configure a DNS server so the lab laptops can resolve names like `pc7.lab.test` to IP addresses (and back).

Tested layout: Ubuntu / Lubuntu / Linux Mint (22.04 or 24.04 base).

---

## Lab Topology

| Role | Laptop | IP address | DNS name |
|---|---|---|---|
| **DNS server** | Linux Mint (you) | `10.10.10.6` | `pc6.lab.test`, `ns1.lab.test` |
| Client | Laptop 2 | `10.10.10.4` | `pc4.lab.test` |
| Client | Laptop 3 | `10.10.10.7` | `pc7.lab.test` |

The static IPs from the telnet lab must already be set (`nmcli` connection named `lab`), and `ping` between all three laptops must work.

> **Why `lab.test` and not `lab.local`?**
> Ubuntu and Mint treat `.local` as a multicast-DNS domain (Avahi). Lookups for `*.local` with `ping` or a browser never reach your DNS server, so the lab looks broken even when BIND is fine. `.test` is reserved for exactly this kind of testing.

---

## Quick Setup (script)

On the **server laptop only**:

```bash
sudo bash 06_dns_setup.sh
```

Success looks like: `SUCCESS: pc7.lab.test resolves to 10.10.10.7`.
Then jump to **Step 5** (client setup). The steps below explain what the script does.

---

## Step 1: Install BIND9

```bash
sudo apt update
sudo apt install bind9 bind9utils dnsutils
```

* `bind9`: the DNS server (daemon name is `named`)
* `bind9utils`: config checking tools (`named-checkconf`, `named-checkzone`)
* `dnsutils`: client tools (`dig`, `nslookup`)

---

## Step 2: Server options

Back up, then edit the options file:

```bash
sudo cp /etc/bind/named.conf.options /etc/bind/named.conf.options.bak
sudo nano /etc/bind/named.conf.options
```

Replace the contents with:

```
options {
    directory "/var/cache/bind";

    listen-on { 10.10.10.6; 127.0.0.1; };
    listen-on-v6 { none; };

    allow-query { 10.10.10.0/24; localhost; };
    recursion yes;
    allow-recursion { 10.10.10.0/24; localhost; };

    forwarders { 8.8.8.8; 1.1.1.1; };

    dnssec-validation auto;
};
```

* `listen-on`: answer only on the lab interface and localhost
* `allow-query` / `allow-recursion`: only lab machines may use the server
* `forwarders`: names outside the lab (like `google.com`) are passed to a public DNS. This only works if the server has internet (Wi-Fi) while you test.

---

## Step 3: Declare the zones

```bash
sudo nano /etc/bind/named.conf.local
```

Add at the bottom:

```
zone "lab.test" {
    type master;
    file "/etc/bind/db.lab.test";
};

zone "10.10.10.in-addr.arpa" {
    type master;
    file "/etc/bind/db.10.10.10";
};
```

The first is the **forward zone** (name → IP). The second is the **reverse zone** (IP → name). Reverse zone names are the network written backwards: `10.10.10.x` becomes `10.10.10.in-addr.arpa`.

---

## Step 4: Create the zone files

**Forward zone:**

```bash
sudo nano /etc/bind/db.lab.test
```

```
$TTL    604800
@       IN      SOA     ns1.lab.test. admin.lab.test. (
                        2026121701 ; Serial
                        604800     ; Refresh
                        86400      ; Retry
                        2419200    ; Expire
                        604800 )   ; Negative Cache TTL
;
@       IN      NS      ns1.lab.test.
@       IN      MX  10  mail.lab.test.

ns1     IN      A       10.10.10.6
mail    IN      A       10.10.10.6
pc4     IN      A       10.10.10.4
pc6     IN      A       10.10.10.6
pc7     IN      A       10.10.10.7
www     IN      CNAME   pc6
```

**Reverse zone:**

```bash
sudo nano /etc/bind/db.10.10.10
```

```
$TTL    604800
@       IN      SOA     ns1.lab.test. admin.lab.test. (
                        2026121701 ; Serial
                        604800     ; Refresh
                        86400      ; Retry
                        2419200    ; Expire
                        604800 )   ; Negative Cache TTL
;
@       IN      NS      ns1.lab.test.

4       IN      PTR     pc4.lab.test.
6       IN      PTR     pc6.lab.test.
7       IN      PTR     pc7.lab.test.
```

Rules that cause most errors:
* Names that end with a dot (`ns1.lab.test.`) are complete. Names without a dot get the zone name appended.
* **Every time you edit a zone, increase the Serial number**, or changes may not be picked up.

**Check, then start:**

```bash
sudo named-checkconf
sudo named-checkzone lab.test /etc/bind/db.lab.test
sudo named-checkzone 10.10.10.in-addr.arpa /etc/bind/db.10.10.10
sudo systemctl enable named
sudo systemctl restart named
sudo ufw allow 53        # only if ufw is active
```

Each `named-checkzone` should print `OK`.

---

## Step 5: Point the clients at the DNS server

On **each laptop** (including the server itself), tell the `lab` connection to use your DNS server:

```bash
sudo nmcli con mod lab ipv4.dns 10.10.10.6 ipv4.dns-search lab.test
sudo nmcli con up lab
```

Check that it was applied:

```bash
resolvectl status
```

You should see `10.10.10.6` listed as a DNS server for the Ethernet link.

---

## Step 6: Test

From any laptop:

```bash
dig pc7.lab.test                    # forward lookup
dig -x 10.10.10.4                   # reverse lookup
dig @10.10.10.6 www.lab.test        # CNAME, asking the server directly
dig MX lab.test                     # mail record
nslookup pc4.lab.test
ping -c 3 pc7                       # short name works thanks to the search domain
```

In the `dig` output, look for `status: NOERROR` and an `ANSWER SECTION` with the right IP. The line `flags: qr aa rd ra` containing `aa` means the answer came from your own authoritative server.

Optional, with internet: `dig google.com` tests forwarding.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `named` fails to start | Syntax error in config | `sudo named-checkconf` shows the file and line |
| `zone ... not loaded due to errors` | Bad zone file (missing dot, bad serial) | `sudo named-checkzone <zone> <file>` |
| `connection timed out; no servers could be reached` | Wrong DNS IP, firewall, or server not running | `ping 10.10.10.6`, `sudo ss -tulpn \| grep :53`, `sudo ufw allow 53` |
| `status: REFUSED` | Client IP not in `allow-query` | Check the `allow-query` subnet |
| `status: NXDOMAIN` | Name missing from the zone, or serial not bumped | Add the record, bump Serial, `sudo systemctl reload named` |
| `dig` works but `ping name` fails | Using a `.local` domain, or the client still uses another resolver | Use `.test`; check `resolvectl status` |
| Outside names fail but lab names work | No internet or forwarders blocked | Expected without internet; connect Wi-Fi on the server |
| Client lost the DNS setting | `nmcli` connection not re-activated | `sudo nmcli con up lab` |

Useful commands:

```bash
sudo systemctl status named
sudo journalctl -u named -n 50 --no-pager
sudo ss -tulpn | grep :53
sudo rndc reload                     # reload zones without a restart
```

---

## Cleanup

On the clients:

```bash
sudo nmcli con mod lab ipv4.dns "" ipv4.dns-search ""
```

On the server:

```bash
sudo systemctl disable --now named
sudo apt remove --purge bind9 bind9utils
```
