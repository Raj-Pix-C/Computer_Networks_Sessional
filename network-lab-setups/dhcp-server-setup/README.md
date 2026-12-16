# Computer Networks Sessional: Server Labs 6, 7 and 8

Setup guides for a DNS server, a mail server and a DHCP server on Ubuntu, Lubuntu and Linux Mint.
Each lab has a step-by-step guide and a one-shot setup script.

| Lab | Topic | Guide | Script |
|---|---|---|---|
| 6 | DNS server (BIND9) | `06_dns_server.md` | `06_dns_setup.sh` |
| 7 | Mail server (Postfix + Dovecot) | `07_mail_server.md` | `07_mail_setup.sh` |
| 8 | DHCP server (isc-dhcp-server) | `08_dhcp_server.md` | `08_dhcp_setup.sh` |

## Network used in all labs

Three laptops connected to one switch with Ethernet cables, subnet `10.10.10.0/24`.

| Laptop | OS | IP address | Role in these labs |
|---|---|---|---|
| Laptop 1 (host) | Linux Mint | `10.10.10.6` | DNS, mail and DHCP server |
| Laptop 2 | Ubuntu or Lubuntu | `10.10.10.4` | Client |
| Laptop 3 | Ubuntu or Lubuntu | `10.10.10.7` | Client |

Domain name used everywhere: `lab.test`.

## Before you start

1. All three laptops are cabled to the switch and can `ping` each other.
2. Static IPs are set with `nmcli` as in the telnet lab (connection name `lab`).
3. The server laptop has internet (Wi-Fi) for `apt install`, and has no other DHCP/DNS server running.

Check:

```bash
ip -br a
ping -c 3 10.10.10.4
ping -c 3 10.10.10.7
```

## Recommended order

1. **Lab 6 (DNS)**: gives the network names
2. **Lab 7 (Mail)**: uses the `lab.test` domain and the MX record from Lab 6
3. **Lab 8 (DHCP)**: hands clients the DNS server and domain from Lab 6 automatically

Run a script on the **server laptop** only (copy it over on a USB stick or with `scp`):

```bash
sudo bash 06_dns_setup.sh
sudo bash 07_mail_setup.sh
sudo bash 08_dhcp_setup.sh
```

Then follow the client steps in each guide.

## Notes

* These labs are for an isolated lab network. Plaintext mail logins, no TLS and the open pool are not safe on a real network.
* Each guide ends with a troubleshooting table and a cleanup section. Clean up after class.
