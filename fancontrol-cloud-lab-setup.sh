#!/usr/bin/env bash
# labonsky-lab · Debian 13 amd64 · X870E AORUS MASTER X3D ICE
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sudo apt-get update
sudo apt-get install -y ca-certificates curl lm-sensors dkms build-essential \
    linux-headers-amd64 "linux-headers-$(uname -r)"

# Reviewed copy. See README before changing this digest.
repo_sha256=be13af39548bf9f2b53323b9e33d5c38add1d93d5bd0d46441bb1c569602d196
curl -fsSL https://apt.coolercontrol.org/setup.sh -o "$work/repo.sh"
if ! echo "$repo_sha256  $work/repo.sh" | sha256sum --check --quiet -; then
    echo "CoolerControl setup.sh does not match the reviewed digest. It was not run. See README." >&2
    exit 1
fi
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
