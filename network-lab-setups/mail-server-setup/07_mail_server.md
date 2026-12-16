# Lab 7: Mail Server (Postfix + Dovecot)

Goal: install and configure a mail server so users on the lab network can send and receive email.

* **Postfix** is the SMTP server. It receives mail and delivers it to mailboxes (port 25).
* **Dovecot** lets users read their mailbox over POP3 (port 110) or IMAP (port 143).

Tested layout: Ubuntu / Lubuntu / Linux Mint (22.04 or 24.04 base).

---

## Lab Topology

| Role | Laptop | IP address |
|---|---|---|
| **Mail server** | Linux Mint (you) | `10.10.10.6` (`mail.lab.test`) |
| Client | Laptop 2 | `10.10.10.4` |
| Client | Laptop 3 | `10.10.10.7` |

Mail accounts are normal Linux users on the server, so `bob@lab.test` is the Linux user `bob`.

Requirements: the static IPs from the telnet lab are set, and the DNS lab (Lab 6) is working. Mail works without DNS if you use IPs, but the `MX` record in Lab 6 is what lets other machines find `lab.test` mail.

---

## Quick Setup (script)

On the **server laptop only**:

```bash
sudo bash 07_mail_setup.sh
```

Success looks like: `SUCCESS: SMTP (25), POP3 (110) and IMAP (143) are up.`
Then continue from **Step 3** (create users). The steps below explain what the script does.

---

## Step 1: Install the packages

```bash
sudo apt update
sudo apt install postfix mailutils dovecot-imapd dovecot-pop3d
```

A blue Postfix screen appears. Choose:
* General type of mail configuration: **Internet Site**
* System mail name: **mail.lab.test**

(If it appears and you chose wrongly, run `sudo dpkg-reconfigure postfix`.)

---

## Step 2: Configure Postfix and Dovecot

**Postfix.** These commands write straight into `/etc/postfix/main.cf`:

```bash
sudo postconf -e "myhostname = mail.lab.test"
sudo postconf -e "mydomain = lab.test"
sudo postconf -e 'myorigin = $mydomain'
sudo postconf -e 'mydestination = $myhostname, $mydomain, localhost'
sudo postconf -e "mynetworks = 127.0.0.0/8, 10.10.10.0/24"
sudo postconf -e "inet_interfaces = all"
sudo postconf -e "inet_protocols = ipv4"
sudo postconf -e "home_mailbox = Maildir/"
```

What the important ones mean:
* `mydestination`: domains this server delivers locally (mail to `@lab.test` ends up in a Linux user's mailbox)
* `mynetworks`: machines allowed to **relay** (send mail to other domains through this server). Keep it limited to the lab subnet, or the server becomes an open relay.
* `home_mailbox = Maildir/`: each user's mail is stored in `~/Maildir/`

**Dovecot.** Create a small override file:

```bash
sudo nano /etc/dovecot/conf.d/99-lab.conf
```

```
mail_location = maildir:~/Maildir
disable_plaintext_auth = no
auth_mechanisms = plain login
```

> `disable_plaintext_auth = no` allows unencrypted passwords. That is fine on an isolated lab switch, and never acceptable on a real network. A real server would use TLS.

**Check and start:**

```bash
sudo postfix check
sudo systemctl enable postfix dovecot
sudo systemctl restart postfix dovecot
sudo ufw allow 25/tcp      # only if ufw is active
sudo ufw allow 110/tcp
sudo ufw allow 143/tcp
sudo ss -tln | grep -E ':(25|110|143) '
```

You should see all three ports listening.

---

## Step 3: Create two mail users

```bash
sudo adduser alice
sudo adduser bob
```

Choose a simple password for each (you will type it into telnet in clear text later).

---

## Step 4: Send mail on the server itself

```bash
echo "Hello Bob, this is a test mail" | mail -s "Test 1" bob@lab.test
```

Check that it was delivered:

```bash
sudo ls /home/bob/Maildir/new
sudo cat /home/bob/Maildir/new/*
```

You should see one file, and its contents should show the headers and your message.

Look at the mail log if it did not arrive:

```bash
sudo journalctl -u postfix -n 30 --no-pager
```

Look for `status=sent (delivered to maildir)`.

---

## Step 5: Send mail from another laptop (SMTP by hand over telnet)

This shows how SMTP really works. From **Laptop 2 or 3**:

```bash
telnet 10.10.10.6 25
```

Type these lines one at a time (the server's replies start with a number):

```
EHLO pc7.lab.test
MAIL FROM:<alice@lab.test>
RCPT TO:<bob@lab.test>
DATA
Subject: Hello over telnet

Hi Bob, this was typed by hand.
.
QUIT
```

The `.` on a line by itself ends the message. You should get `250 2.0.0 Ok: queued` before you `QUIT`.

---

## Step 6: Read mail over POP3 (also by hand)

From any laptop:

```bash
telnet 10.10.10.6 110
```

```
USER bob
PASS <bob's password>
LIST
RETR 1
QUIT
```

* `LIST` shows how many messages there are and their sizes
* `RETR 1` prints message number 1

You can use IMAP the same way on port 143: `a1 LOGIN bob <password>`, then `a2 SELECT INBOX`, `a3 FETCH 1 BODY[]`, `a4 LOGOUT`.

**Optional: a graphical client.** In Thunderbird on any laptop, add an account with:
* Username: `bob` (not the full address)
* Incoming server: `10.10.10.6`, IMAP, port 143, no encryption, normal password
* Outgoing server: `10.10.10.6`, port 25, no encryption, no authentication

---

## Step 7: Reply and check both directions

From the server, log in as `alice` and send to `bob`, then the other way around:

```bash
su - alice
echo "Hi Bob" | mail -s "From Alice" bob@lab.test
exit
su - bob
mail                  # type 1 to read a message, q to quit
```

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Connection refused` on port 25/110/143 | Service not running or firewall | `sudo systemctl status postfix dovecot`, `sudo ufw allow 25/tcp` |
| `Connection timed out` | IP or cable problem | `ping 10.10.10.6`; recheck the telnet lab network steps |
| Postfix fails to start | Typo in `main.cf` | `sudo postfix check` names the problem |
| `User unknown in local recipient table` | The Linux user does not exist | `sudo adduser <name>`; check spelling |
| `Relay access denied` | Sending to a domain not in `mydestination`, from a machine not in `mynetworks` | Use `@lab.test`; check `mynetworks` |
| `Mailbox does not exist` or empty `Maildir` | Mail was delivered before `home_mailbox` was set | Send a new mail after `postconf -e "home_mailbox = Maildir/"` and `sudo systemctl restart postfix` |
| POP3: `-ERR [AUTH] Authentication failed` | Wrong password, or plaintext auth blocked | Check password; verify `disable_plaintext_auth = no` and restart Dovecot |
| Mail stuck in queue | Delivery failing | `mailq` shows the queue and reason; `sudo postqueue -f` retries |

Useful commands:

```bash
sudo postconf -n                          # show non-default Postfix settings
mailq                                     # show the queue
sudo journalctl -u postfix -u dovecot -n 50 --no-pager
sudo doveconf -n                          # show non-default Dovecot settings
```

---

## Cleanup

```bash
sudo systemctl disable --now postfix dovecot
sudo apt remove --purge postfix dovecot-imapd dovecot-pop3d mailutils
sudo deluser --remove-home alice
sudo deluser --remove-home bob
```
