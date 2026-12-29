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
- [restore.sh](restore.sh) runs once before the daemon starts. It requires unchanged settings, IT8696E and two NVIDIA temperatures in whole or fractional degrees.
- A failed restore or validation triggers rollback. A failed attempt is not retried on later boots.
- Check `sudo journalctl -b -u lab-cooling.service` and verify the channels below. For an interrupted install, [resume bootstrap](https://github.com/labonsky/bootstrap-cloud-lab#interrupted-cooling-setup) first. If bootstrap reports a manual recovery or the boot job failed, use the manual procedure below.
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
