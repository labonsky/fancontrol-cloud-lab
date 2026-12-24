# fancontrol-cloud-lab

## TL;DR

- Sets up sensors on the lab host (Debian 13 amd64, Gigabyte X870E AORUS MASTER X3D ICE).
- Adds the CoolerControl APT source, loads `it87` at boot and starts `coolercontrold`.
- Installs `cctv` 2.6.0 for terminal access.
- **Sensor readings work. Fan speed control still needs on-site testing.**
- Leaves fan curves, NVIDIA drivers and passwords unchanged.

## Install

- [bootstrap-cloud-lab](https://github.com/labonsky/bootstrap-cloud-lab) runs [fancontrol-cloud-lab-setup.sh](fancontrol-cloud-lab-setup.sh) for you.
- To run it alone from this checkout, without `sudo`:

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

## Local terminal access

- On the lab host, start the terminal UI in Fish. The password stays local to this block.

```fish
begin
    read -slx -P "CoolerControl password: " CCTV_DAEMON_PASSWORD
    and cctv
end
```
