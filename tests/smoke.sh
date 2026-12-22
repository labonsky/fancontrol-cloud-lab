#!/usr/bin/env bash
# Offline tests. The sudo stub only allows file operations inside the sandbox.
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n setup.sh
bash setup.sh --help
if bash setup.sh --invalid 2>/dev/null; then exit 1; fi
source ./setup.sh
supports_board 'X870E AORUS MASTER X3D ICE'
if supports_board '' || supports_board 'OTHER'; then exit 1; fi
# Exercise both board policies without touching the actual system.
(
    supports_board() { return 1; }
    main --bootstrap
    if (main install) 2>/dev/null; then exit 1; fi
)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
target=$sandbox/bin/cctv
mkdir "$sandbox/work"
printf '#!/bin/sh\necho "cctv 2.6.0"\n' > "$sandbox/release"
hash=$(sha256sum "$sandbox/release" | cut -d' ' -f1)
sudo() {
    [[ $1 == install || $1 == cp ]] && [[ ${!#} == "$sandbox/"* ]] || exit 99
    "$@"
}
curl() {
    case $4 in
        "$project/packages?"*) echo '[{"name":"releases","version":"2.6.0","id":123}]' ;;
        "$project/packages/123/package_files") printf '[{"file_name":"cctv","file_sha256":"%s"}]\n' "$hash" ;;
        "$project/packages/generic/releases/2.6.0/cctv") cp "$sandbox/release" "$6" ;;
        *) exit 98 ;;
    esac
}
download_client "$sandbox/work"
install_client "$sandbox/work/cctv"
install_client "$sandbox/work/cctv"
[[ ! -e $target-2.3.4 ]]
sed -i s/2.6.0/2.3.4/ "$target"
install_client "$sandbox/work/cctv"
[[ $("$target-2.3.4" --version) == 'cctv 2.3.4' ]]
cmp "$sandbox/release" "$target"
sed -i s/2.6.0/3.0.0/ "$target"
if (install_client "$sandbox/work/cctv") 2>/dev/null; then exit 1; fi
[[ $("$target" --version) == 'cctv 3.0.0' ]]
# Run the error path in a fresh shell context with errexit enabled.
echo '# corrupt' >> "$sandbox/release"
set +e
(set -e; download_client "$sandbox/work") > "$sandbox/output" 2>&1
rc=$?
set -e
[[ $rc != 0 ]]
grep -q FAILED "$sandbox/output"
echo "Offline tests passed"
