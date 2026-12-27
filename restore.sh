#!/usr/bin/env bash
# Runs once before coolercontrold starts, from a root-only staging directory.
set -euo pipefail

# Consume the request even on failure. Never overwrite later manual changes.
mv pending attempted
# Check the entire settings set, including files added since staging.
baseline=$(sort baseline.sha256)
current=$(find /etc/coolercontrol -maxdepth 1 -type f \( -name '*.toml' -o -name '*.json' \) \
    -exec sha256sum {} + | sort)
[[ -n $baseline && $current == "$baseline" ]] || {
    echo 'CoolerControl settings changed. Keeping current settings.' >&2
    exit 1
}
grep -qs '^it8696' /sys/class/hwmon/hwmon*/name || {
    echo 'IT8696E missing. Keeping current settings.' >&2
    exit 1
}
for attempt in {1..15}; do
    if temps=$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits) &&
        [[ $temps =~ ^[0-9]+$'\n'[0-9]+$ ]]; then
        break
    fi
    if (( attempt == 15 )); then
        echo 'Expected two NVIDIA temperature readings. Keeping current settings.' >&2
        exit 1
    fi
    sleep 2
done

coolercontrold check
coolercontrold backup --output "$PWD/before.tar.gz"
if coolercontrold restore --yes "$PWD/coolercontrol" && coolercontrold check; then
    mv attempted restored
else
    echo 'Restore failed. Reverting to the pre-restore archive.' >&2
    coolercontrold restore --yes "$PWD/before.tar.gz"
    coolercontrold check
    exit 1
fi
