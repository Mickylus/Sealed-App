#!/usr/bin/env bash
# Installs or updates sealed-notifier on Debian (for example a Proxmox LXC container).
# Run as root from a clone of the repository: notifier/install.sh
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run this script as root." >&2
  exit 1
fi

if ! command -v dart >/dev/null; then
  echo "Installing the Dart SDK…"
  apt-get update
  apt-get install -y apt-transport-https ca-certificates gpg tzdata wget
  wget -qO- https://dl-ssl.google.com/linux/linux_signing_key.pub | gpg --dearmor --yes -o /usr/share/keyrings/dart.gpg
  echo "deb [signed-by=/usr/share/keyrings/dart.gpg arch=$(dpkg --print-architecture)] https://storage.googleapis.com/download.dartlang.org/linux/debian stable main" \
    > /etc/apt/sources.list.d/dart_stable.list
  apt-get update
  apt-get install -y dart
fi

echo "Building…"
dart pub get
dart compile exe bin/sealed_notifier.dart -o /usr/local/bin/sealed-notifier
install -D -m 644 ../assets/food.seed.json /usr/local/share/sealed-notifier/food.seed.json

if [ ! -f /etc/sealed-notifier.env ]; then
  install -m 600 sealed-notifier.env.example /etc/sealed-notifier.env
  echo "Created /etc/sealed-notifier.env: fill it in before the first run."
fi

install -m 644 systemd/sealed-notifier.service systemd/sealed-notifier.timer /etc/systemd/system/
systemctl daemon-reload
echo "Done. Test it with: sealed-notifier --test"
echo "Then turn on the daily e-mail with: systemctl enable --now sealed-notifier.timer"
