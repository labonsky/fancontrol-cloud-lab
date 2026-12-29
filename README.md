# fancontrol-cloud-lab

## TL;DR

- Sets up sensors on the lab host (Debian 13 amd64, Gigabyte X870E AORUS MASTER X3D ICE).
- Adds the CoolerControl APT source, loads `it87` at boot and starts `coolercontrold`.
- [Calibration data](coolercontrol/calibrations.json) from 24 December 2026 records speed changes across PWM settings for IT8696E fan1, fan2 and fan5. Live RPM, PWM and curve checks passed on 29 December. These checks do not establish cooling performance under sustained load.
- The standalone installer leaves fan curves, NVIDIA drivers and passwords unchanged.

## Install

- [bootstrap-cloud-lab](https://github.com/labonsky/bootstrap-cloud-lab) runs [fancontrol-cloud-lab-setup.sh](fancontrol-cloud-lab-setup.sh) for you.
- To run it alone from this checkout, use your regular account.

```fish
bash fancontrol-cloud-lab-setup.sh
```

### CoolerControl repository script

- Setup runs the upstream `setup.sh` as root only if it matches the reviewed SHA-256 in `repo_sha256`. A changed or partial download stops setup before it runs.
- On a mismatch, rerun once in case the download was damaged. If it still fails, download a copy and review it without running it.

```fish
set review (mktemp -d)
and curl -fsSL https://apt.coolercontrol.org/setup.sh -o $review/setup.sh
and sha256sum $review/setup.sh
and less $review/setup.sh
```

- Check the APT source URL, the signing key and every command it runs. If anything is unexpected, stop and keep the old digest.
- If the script is acceptable, set `repo_sha256` to the digest of that reviewed copy and commit the change.
- Then update any commit or checksum pin for this installer in [bootstrap-cloud-lab](https://github.com/labonsky/bootstrap-cloud-lab). Until then, bootstrap may use the old version.
- The digest covers only `setup.sh`. Files it downloads and the packages APT installs have separate checks.

## Verify

- Run `systemctl is-active coolercontrold` and expect `active`.
- Run `sensors` and check for IT8696E and IT87952E.
- If the stock module was already loaded and IT8696E is missing, reboot when idle and rerun setup.

## FW13 browser access

- Full bootstrap enables [Tailscale Serve](https://tailscale.com/kb/1242/tailscale-serve) after fan setup. The TCP forward persists across reboots.
- For a standalone install, run this once on `labonsky-lab` with Tailscale connected.

```fish
sudo tailscale serve --bg --tcp=11987 tcp://127.0.0.1:11987
```

- On `labonsky-lab`, verify the forward to `127.0.0.1:11987` and print the browser URL.

```fish
sudo tailscale serve status
printf 'http://%s:11987/\n' (tailscale ip -4)
```

- On FW13, connect to Tailscale and open the printed URL in your browser.
- Set a strong CoolerControl password on first login. Other clients allowed by tailnet policy can also reach the port.

### Disable browser access

- On `labonsky-lab`, remove only this forward. Full bootstrap enables it again.

```fish
sudo tailscale serve --tcp=11987 off
```

## CoolerControl config backup

- [coolercontrol/](coolercontrol/) contains selected settings from `/etc/coolercontrol` from CoolerControl 5.2.1, taken 2026-12-25.
- It holds the fan profiles, channel names, calibrations and UI settings. Full bootstrap stages it only on a fresh install.
- The password file and TLS key are deliberately left out. This repository is public.

### First boot after CUDA installation

- Full bootstrap stages the snapshot only if CoolerControl had no configuration before setup. Leave settings unchanged until reboot.
- [restore.sh](restore.sh) runs once before the daemon starts. It moves `pending` to `attempted`, checks for unchanged settings, IT8696E and two NVIDIA temperatures (whole or fractional), then saves a private `before.tar.gz` without overwriting an existing file or link.
- It rechecks the full settings baseline immediately before replacement. Once replacement starts, a failure or `INT`, `TERM` or `HUP` triggers one rollback and validation. A failed attempt keeps `attempted` and the archive for inspection. Never rearm it.
- After an interrupted install, follow [bootstrap recovery](https://github.com/labonsky/bootstrap-cloud-lab#interrupted-cooling-setup). After a boot failure, inspect `sudo journalctl -u lab-cooling.service` and `sudo ls -la /var/lib/cloud-lab-cooling`. A successful restore leaves `restored`.
- Power loss or `SIGKILL` can interrupt replacement or rollback. Check `sudo coolercontrold check`, `systemctl is-active coolercontrold` and the live curves, RPM and temperatures. Treat an unverified replacement as incomplete.
- If recovery is needed and the pre-restore archive is intact, set `rollback` to `/var/lib/cloud-lab-cooling/before.tar.gz` and use the rollback block below. If the archive is missing or invalid, preserve any `.before.*` directory and follow the manual procedure with a known good snapshot. Verify the result before acknowledging `attempted`.
- To undo a successful boot restore, set `rollback` to `/var/lib/cloud-lab-cooling/before.tar.gz` and run the rollback block below.

### Manual restore on labonsky-lab

- Run from a clean checkout with the host idle and both GPUs detected.
- Keep the daemon running during [restore](https://docs.coolercontrol.org/daemon/config-files). Confirm the source directory when prompted.
- The isolated restore test leaves live fan settings unchanged. If rejected, stop and inspect the error. Never use `--force`.

```fish
set rollback ~/coolercontrol-before-(date +%Y%m%d-%H%M%S).tar.gz
echo "Rollback archive: $rollback"
sudo coolercontrold check
and sudo coolercontrold backup --output "$rollback"
and sudo coolercontrold restore "$PWD/coolercontrol"
and sudo coolercontrold check
and sudo systemctl restart coolercontrold
and systemctl is-active coolercontrold
```

- In CoolerControl, verify IT8696E fan1 (AIO), fan2 (intake) and fan5 (exhaust) show RPM and use Mix. Check CPU and both GPU temperatures.
- If bootstrap marked recovery as `manual` or the boot job left `attempted`, [acknowledge it](https://github.com/labonsky/bootstrap-cloud-lab#interrupted-cooling-setup) only after verifying the live curves and temperatures.
- If validation or verification fails after replacement, restore the saved archive in the same Fish session. In a new session, set `rollback` to the printed path first.

```fish
sudo coolercontrold restore "$rollback"
and sudo coolercontrold check
and sudo systemctl restart coolercontrold
and systemctl is-active coolercontrold
```
