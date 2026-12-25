#!/usr/bin/env bash
# labonsky-lab · Debian 13 amd64 · X870E AORUS MASTER X3D ICE
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sudo apt-get update
sudo apt-get install -y ca-certificates curl lm-sensors dkms build-essential \
    linux-headers-amd64 "linux-headers-$(uname -r)"

curl -fsSL https://apt.coolercontrol.org/setup.sh -o "$work/repo.sh"
sudo sh "$work/repo.sh"

sudo apt-get install -y it87-dkms
echo it87 | sudo tee /etc/modules-load.d/it87.conf >/dev/null
sudo modprobe it87
if ! grep -qs '^it8696' /sys/class/hwmon/hwmon*/name; then
    echo "IT8696E missing. If the stock module was already loaded, reboot when idle and rerun." >&2
    exit 1
fi

sudo apt-get install -y coolercontrold
sudo systemctl enable --now coolercontrold
