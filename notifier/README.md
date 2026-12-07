# sealed-notifier

A small program that sends a daily e-mail with the family containers that are expired or expire soon.
It runs on a computer at home that is always on, such as a Debian container on Proxmox.

Every morning at 8:00 it:

1. downloads the family group from the Firebase database and decrypts it at home, with the key in the invitation;
2. works out the expiry dates with the same code as the app (catalogue, storage place, vacuum, your changes);
3. sends one e-mail from Gmail with what is expired or expires within `DAYS_BEFORE` days. When nothing is
   expiring it sends nothing.

It only reads: it changes nothing and does not appear among the family members. It sees only the containers
shared with the family (**Profile → Family** in the app), not those kept on a phone outside the group.

## Install on Proxmox

**1. Create the container** in the Proxmox web interface:

- Download the template: your node → **local** → **CT Templates** → **Templates** → `debian-12-standard`.
- **Create CT**: name `sealed-notifier`, Debian 12 template, 4 GB disk, 1 core, 512 MB of memory, network
  with DHCP. No port needs to be opened: the program only makes outgoing connections.
- Start it and open its **Console**.

**2. Install the program** in the container's console:

```bash
apt update && apt install -y git tzdata ca-certificates
timedatectl set-timezone Europe/Rome
git clone https://github.com/Mickylus/Sealed-App.git /opt/sealed
/opt/sealed/notifier/install.sh
```

`install.sh` installs the Dart SDK the first time, builds `/usr/local/bin/sealed-notifier`, and creates the
configuration file and the 8:00 timer.

**3. Fill in the configuration** with `nano /etc/sealed-notifier.env`:

| Setting | Value |
| --- | --- |
| `SEALED_INVITE` | the whole invitation text, starting with `sealed-family2:`. In the app: **Profile → Family → Share invitation**, then send it to yourself |
| `GMAIL_USER` | the Gmail address that sends the e-mail |
| `GMAIL_APP_PASSWORD` | an [app password](https://myaccount.google.com/apppasswords), not your normal password. It needs 2-Step Verification |
| `MAIL_TO` | who receives it, separated by commas. Empty: `GMAIL_USER` |
| `LANGUAGE` | `it` or `en` |
| `DAYS_BEFORE` | include what expires within this many days (default 2) |

The file is readable only by root: the invitation gives access to the family data.

**4. Try it and turn it on:**

```bash
sealed-notifier --dry-run    # prints the e-mail without sending it
sealed-notifier --test       # sends it now, even when nothing is expiring
systemctl enable --now sealed-notifier.timer
systemctl list-timers sealed-notifier.timer   # the next run should be at 8:00
```

## Day to day

- **Logs:** `journalctl -u sealed-notifier`.
- **Update:** `cd /opt/sealed && git pull && notifier/install.sh`. Your configuration is kept.
- **Container off at 8:00:** the e-mail is sent as soon as it starts again.
- **No network or Gmail error:** it tries again every 10 minutes, up to 4 times.
- **New family code:** if someone renews the invitation in the app, the log says the group is closed: put the new
  invitation in `SEALED_INVITE`.
- **Change the time:** run `systemctl edit sealed-notifier.timer` and add these lines, for example for 7:30:

  ```ini
  [Timer]
  OnCalendar=
  OnCalendar=*-*-* 07:30:00
  ```

## Development

The program reuses the app's code in `../lib` (encryption, data format, expiry dates), so it needs the whole
repository. Those files must not import Flutter.

```bash
cd notifier
dart pub get
dart test
dart run bin/sealed_notifier.dart --dry-run --config my.env   # add SEALED_CATALOG=../assets/food.seed.json
```
