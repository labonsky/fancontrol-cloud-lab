#!/usr/bin/env bash
# Run as the login user, including from Fish via ./setup.sh.
set -euo pipefail
export PATH="/usr/sbin:/usr/bin:/sbin:/bin"
version=2.6.0
project=https://gitlab.com/api/v4/projects/69657520
target=/usr/local/bin/cctv
module_conf=/etc/modules-load.d/fancontrol-cloud-lab.conf
kernel=$(uname -r)

die() { echo "ERROR: $*" >&2; exit 1; }

inventory() {
    local d f
    for d in /sys/class/hwmon/hwmon*; do
        [[ -r $d/name ]] || continue
        echo "[$(<"$d/name")]"
        for f in "$d"/fan*_input; do
            [[ -r $f ]] || continue
            printf '  %s: %s RPM\n' "${f##*/}" "$(cat "$f" || echo unavailable)"
        done
    done
}

check_setup() {
    local failed=0
    inventory
    for chip in it8696 it87952; do
        grep -qs "^$chip" /sys/class/hwmon/hwmon*/name || {
            echo "Missing $chip" >&2
            failed=1
        }
    done
    systemctl is-enabled coolercontrold || failed=1
    systemctl is-active coolercontrold || failed=1
    curl -fsS --noproxy '*' --max-time 5 http://127.0.0.1:11987/ -o /dev/null || failed=1
    [[ $("$target" --version) == "cctv $version" ]] && echo "cctv $version" || { echo "Expected cctv $version" >&2; failed=1; }
    return "$failed"
}

# GitLab's old master/latest artifact still served 2.3.4 on this host.
download_client() {
    local work=$1 id digest
    id=$(curl -fsSL --retry 3 "$project/packages?package_type=generic&package_name=releases&package_version=$version&per_page=100" |
        jq -er --arg v "$version" '[.[] | select(.name=="releases" and .version==$v)] | if length==1 then .[0].id else empty end') ||
        die "Cannot identify a unique GitLab package for $version"
    [[ $id =~ ^[0-9]+$ ]] || die "Unexpected package ID"
    digest=$(curl -fsSL --retry 3 "$project/packages/$id/package_files" |
        jq -er '[.[] | select(.file_name=="cctv")] | if length==1 then .[0].file_sha256 else empty end') ||
        die "Missing or ambiguous GitLab checksum"
    [[ $digest =~ ^[0-9a-f]{64}$ ]] || die "Invalid checksum"
    curl -fsSL --retry 3 "$project/packages/generic/releases/$version/cctv" -o "$work/cctv"
    printf '%s  %s\n' "$digest" "$work/cctv" | sha256sum --check -
    chmod 755 "$work/cctv"
    [[ $("$work/cctv" --version) == "cctv $version" ]] || die "Unexpected cctv build"
}

install_client() {
    local src=$1
    if [[ -e $target ]]; then
        cmp -s "$src" "$target" && return 0
        [[ -f $target && ! -L $target ]] || die "Unexpected client path"
        [[ $("$target" --version) == 'cctv 2.3.4' ]] ||
            die "Existing cctv differs from the lab versions. Review it before replacing."
        sudo cp -n "$target" "$target-2.3.4"
    fi
    sudo install -Dm755 "$src" "$target"
}

configure_driver() {
    local module
    module=$(modinfo -n it87)
    [[ $module == */updates/dkms/it87.ko* ]] || die "DKMS driver not selected for $kernel"
    if ! grep -qsE '^[[:space:]]*it87([[:space:]]|$)' /etc/modules-load.d/*.conf /usr/lib/modules-load.d/*.conf; then
        printf 'it87\n' | sudo tee "$module_conf" >/dev/null
    fi
    # Never unload a live driver or force a device ID.
    sudo modprobe it87
    if ! grep -qs '^it8696' /sys/class/hwmon/hwmon*/name ||
       ! grep -qs '^it87952' /sys/class/hwmon/hwmon*/name; then
        inventory
        die "Expected both ITE devices. Check kernel logs. If stock it87 was loaded, reboot when idle and rerun."
    fi
}

# Shared entry point for the standalone installer and labonsky-bootstrap.
supports_board() {
    [[ $1 == 'X870E AORUS MASTER X3D ICE' ]]
}

main() {
    local board=''
    (( $# <= 1 )) || die "Use ./setup.sh --help"
    case ${1:-install} in
        --check) check_setup; return ;;
        --help|-h) echo "Usage: ./setup.sh [install|--bootstrap|--check]"; return ;;
        install|--bootstrap) ;;
        *) die "Use ./setup.sh --help" ;;
    esac
    if [[ -r /sys/class/dmi/id/board_name ]]; then
        board=$(cat /sys/class/dmi/id/board_name)
    fi
    if ! supports_board "$board"; then
        if [[ ${1:-install} == --bootstrap ]]; then
            echo "Skipping fan control on ${board:-unidentified motherboard}."
            return 0
        fi
        die "This installer targets X870E AORUS MASTER X3D ICE"
    fi
    (( EUID != 0 )) || die "Run as your regular user"
    source /etc/os-release
    [[ $ID == debian && $VERSION_ID == 13 && $(dpkg --print-architecture) == amd64 ]] ||
        die "Requires Debian 13 amd64"
    command -v sudo >/dev/null || die "Install sudo and grant your login user access"
    sudo -v
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    sudo apt-get update
    sudo apt-get install -y --no-remove ca-certificates curl jq lm-sensors pciutils mokutil kmod \
        dkms build-essential linux-headers-amd64 "linux-headers-$kernel"
    # A repeat bootstrap should not depend on GitLab for an installed client.
    if [[ ! -x $target || $("$target" --version) != "cctv $version" ]]; then
        download_client "$work"
    fi
    if [[ ! -s /etc/apt/sources.list.d/coolercontrol.sources || ! -s /usr/share/keyrings/coolercontrol-archive-keyring.gpg ]]; then
        curl -fsSL --retry 3 https://apt.coolercontrol.org/setup.sh -o "$work/repository.sh"
        sudo sh "$work/repository.sh"
        sudo apt-get update
    fi
    sudo apt-get install -y --no-remove --no-upgrade it87-dkms
    configure_driver
    sudo apt-get install -y --no-remove --no-upgrade coolercontrold
    sudo systemctl enable --now coolercontrold
    if [[ -f $work/cctv ]]; then
        install_client "$work/cctv"
    fi
    check_setup
    echo "Fan components installed. See https://github.com/labonsky/fancontrol-cloud-lab for first login."
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
