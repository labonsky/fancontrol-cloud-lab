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

## Connect

- Replace `USER@HOST` with your SSH login and hostname. Leave this tunnel open on your workstation.

```fish
ssh -N -L 11987:127.0.0.1:11987 USER@HOST
```

- Set the password at [localhost:11987](http://localhost:11987).
- On the lab host, start the terminal UI in Fish. The password stays local to this block.

```fish
begin
    read -slx -P "CoolerControl password: " CCTV_DAEMON_PASSWORD
    and cctv
end
```
