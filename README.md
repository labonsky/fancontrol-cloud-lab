# fancontrol-cloud-lab

## TL;DR

- Sets up sensors on the lab host (Debian 13 amd64, Gigabyte X870E AORUS MASTER X3D ICE).
- Adds the CoolerControl APT source, loads `it87` at boot and starts `coolercontrold`.
- **Sensor readings work. Fan speed control still needs on-site testing.**
- Leaves fan curves, NVIDIA drivers and passwords unchanged.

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

- [coolercontrol/](coolercontrol/) is a copy of `/etc/coolercontrol` from CoolerControl 5.2.1, taken 2026-12-25.
- It holds the fan profiles, channel names, calibrations and UI settings. Setup does not install it.
- The password file and TLS key are deliberately left out. This repository is public.
- To restore, run this from the checkout. It overwrites the current CoolerControl settings.

```fish
sudo systemctl stop coolercontrold
sudo install -m 644 coolercontrol/* /etc/coolercontrol/
sudo systemctl start coolercontrold
```
