# fancontrol-cloud-lab

> [!WARNING]
> **Fan speed control is currently not working.** CoolerControl detects both controllers and displays sensor readings. Troubleshooting will resume with physical access to the machine.

Fan setup for **labonsky-lab** running Debian 13 amd64 on the Gigabyte X870E AORUS MASTER X3D ICE.

[labonsky-bootstrap](https://github.com/labonsky/labonsky-bootstrap) calls the same script you can run directly as your regular sudo user.

```fish
bash setup.sh
```

The script adds the CoolerControl APT repository, installs the it87 DKMS driver, loads it at boot, starts coolercontrold and installs cctv 2.6.0. It leaves fan curves, NVIDIA drivers and passwords alone.

If the stock it87 module was already loaded, reboot when idle and rerun. Use `sensors` to check for IT8696E and IT87952E.

To use the Web UI, run this on your workstation and open [localhost:11987](http://localhost:11987).

```fish
ssh -N -L 11987:127.0.0.1:11987 labonsky@labonsky-lab
```

After setting the CoolerControl password, launch the TUI in Fish on the server.

```fish
begin
    read -slx -P "CoolerControl password: " CCTV_DAEMON_PASSWORD
    and cctv
end
```
