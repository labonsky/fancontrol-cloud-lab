#!/usr/bin/env bash
# Runs once before coolercontrold starts, from a root-only staging directory.
set -euo pipefail
umask 077
export LC_ALL=C

backup_dir=''
replacing=0
validated=0
rollback_attempted=0
signal_status=0

on_signal() {
    local sig=$1
    case $sig in
        HUP)  signal_status=129 ;;
        INT)  signal_status=130 ;;
        TERM) signal_status=143 ;;
        *)    signal_status=1 ;;
    esac
    exit "$signal_status"
}

cleanup() {
    local status=$?
    set +e
    trap - EXIT
    trap '' HUP INT TERM

    if [[ -n $backup_dir ]]; then
        rm -rf -- "$backup_dir"
        backup_dir=''
    fi

    if (( signal_status != 0 )); then
        status=$signal_status
    fi

    if (( validated )) && [[ -f restored && ! -L restored && ! -e attempted && ! -L attempted ]]; then
        exit 0
    fi

    if (( replacing == 0 || rollback_attempted != 0 )); then
        exit "$status"
    fi

    rollback_attempted=1
    replacing=0
    if (( status == 0 )); then
        status=1
    fi

    echo 'Restore interrupted or failed. Reverting to the pre-restore archive.' >&2
    if [[ ! -f before.tar.gz || -L before.tar.gz || ! -s before.tar.gz ]]; then
        echo "Pre-restore archive missing or invalid: $PWD/before.tar.gz" >&2
        echo "Manual recovery required. Inspect /etc/coolercontrol and preserve $PWD/attempted." >&2
        exit "$status"
    fi

    if ! coolercontrold restore --yes "$PWD/before.tar.gz"; then
        echo 'Rollback restore failed. Manual recovery required.' >&2
        echo "Inspect /etc/coolercontrol and recover manually using $PWD/before.tar.gz; $PWD/attempted preserved." >&2
        exit "$status"
    fi

    if ! coolercontrold check; then
        echo 'Rollback validation failed. Manual recovery required.' >&2
        echo "Inspect /etc/coolercontrol and recover manually using $PWD/before.tar.gz; $PWD/attempted preserved." >&2
        exit "$status"
    fi

    echo "Rollback succeeded and passed validation. Preserved $PWD/before.tar.gz and $PWD/attempted." >&2
    exit "$status"
}

trap 'on_signal HUP' HUP
trap 'on_signal INT' INT
trap 'on_signal TERM' TERM
trap 'cleanup' EXIT

refuse_existing_backup() {
    if [[ -e before.tar.gz || -L before.tar.gz ]]; then
        echo 'Pre-restore backup archive already exists. Keeping current settings.' >&2
        exit 1
    fi
}

check_baseline() {
    local current
    current=$(find /etc/coolercontrol -maxdepth 1 -type f \( -name '*.toml' -o -name '*.json' \) \
        -exec sha256sum {} + | sort)
    if [[ -z $baseline || $current != "$baseline" ]]; then
        echo 'CoolerControl settings changed. Keeping current settings.' >&2
        exit 1
    fi
}

# Consume the request even on failure. Never overwrite later manual changes.
if [[ -e attempted || -L attempted || -e restored || -L restored ]]; then
    echo 'Restore already attempted or completed. Keeping current settings.' >&2
    exit 1
fi
if [[ ! -f pending || -L pending ]]; then
    echo 'Pending restore marker missing. Keeping current settings.' >&2
    exit 1
fi
mv pending attempted

refuse_existing_backup

# Check the entire settings set, including files added since staging.
if [[ ! -f baseline.sha256 ]]; then
    echo 'Baseline checksum file missing. Keeping current settings.' >&2
    exit 1
fi
baseline=$(sort baseline.sha256)
check_baseline

grep -qs '^it8696' /sys/class/hwmon/hwmon*/name || {
    echo 'IT8696E missing. Keeping current settings.' >&2
    exit 1
}
# Drivers report temperatures in whole or fractional degrees.
number='[0-9]+([.][0-9]+)?'
pair="^${number}"$'\n'"${number}$"
for attempt in {1..15}; do
    if temps=$(timeout -k 1 3 nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits) &&
        [[ $temps =~ $pair ]]; then
        break
    fi
    if (( attempt == 15 )); then
        echo 'Expected two NVIDIA temperature readings. Keeping current settings.' >&2
        exit 1
    fi
    sleep 2
done

coolercontrold check

refuse_existing_backup
backup_dir=$(mktemp -d "$PWD/.before.XXXXXX")
tmp_backup="$backup_dir/before.tar.gz"
coolercontrold backup --output "$tmp_backup"
if [[ ! -f $tmp_backup || -L $tmp_backup || ! -s $tmp_backup ]]; then
    echo 'Pre-restore backup archive was not created. Keeping current settings.' >&2
    exit 1
fi
chmod 600 -- "$tmp_backup"
refuse_existing_backup
mv -n -T -- "$tmp_backup" before.tar.gz
if [[ -e $tmp_backup || -L $tmp_backup || ! -f before.tar.gz || -L before.tar.gz || ! -s before.tar.gz ]]; then
    echo 'Failed to finalize pre-restore backup archive. Keeping current settings.' >&2
    exit 1
fi
rmdir -- "$backup_dir"
backup_dir=''

# Recheck the whole baseline immediately before starting replacement.
check_baseline

replacing=1
coolercontrold restore --yes "$PWD/coolercontrol"
coolercontrold check
validated=1
mv attempted restored
replacing=0
