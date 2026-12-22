#!/usr/bin/env bash
# labonsky-lab · Debian 13 amd64 · X870E AORUS MASTER X3D ICE
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sudo apt-get update
sudo apt-get install -y ca-certificates curl jq lm-sensors dkms build-essential \
    linux-headers-amd64 "linux-headers-$(uname -r)"

if [[ ! -s /etc/apt/sources.list.d/coolercontrol.sources ]]; then
    curl -fsSL https://apt.coolercontrol.org/setup.sh -o "$work/repo.sh"
    sudo sh "$work/repo.sh"
fi

sudo apt-get install -y it87-dkms
echo it87 | sudo tee /etc/modules-load.d/it87.conf >/dev/null
sudo modprobe it87
if ! grep -qs '^it8696' /sys/class/hwmon/hwmon*/name; then
    echo "IT8696E missing. If the stock module was already loaded, reboot when idle and rerun." >&2
    exit 1
fi

sudo apt-get install -y coolercontrold
sudo systemctl enable --now coolercontrold

# The old master/latest binary uses SSE routes removed in CoolerControl 5.2.
version=2.6.0
api=https://gitlab.com/api/v4/projects/69657520/packages
id=$(curl -fsSL "$api?package_type=generic&package_name=releases&package_version=$version" |
    jq -er --arg v "$version" '.[] | select(.name=="releases" and .version==$v) | .id')
sha=$(curl -fsSL "$api/$id/package_files" | jq -er '.[] | select(.file_name=="cctv") | .file_sha256')
curl -fsSL "$api/generic/releases/$version/cctv" -o "$work/cctv"
printf '%s  %s\n' "$sha" "$work/cctv" | sha256sum -c -
sudo install -Dm755 "$work/cctv" /usr/local/bin/cctv
/usr/local/bin/cctv --version
