# fancontrol-cloud-lab

Install headless CoolerControl and its terminal client on Debian 13 amd64 with the Gigabyte X870E AORUS MASTER X3D ICE. The installer targets this board and stops on a different model. Use it after [labonsky-bootstrap](https://github.com/labonsky/labonsky-bootstrap) or from any regular account with sudo and Git.

## Bootstrap contract

This repository maintains the fan component installer for [labonsky-bootstrap](https://github.com/labonsky/labonsky-bootstrap). Bootstrap can download just `setup.sh` at a reviewed commit, verify its SHA-256 and execute `bash setup.sh --bootstrap` as the login user. No checkout or working directory convention is required.

- The installer owns board detection, package installation, module loading, boot persistence, daemon startup and verification.
- In bootstrap mode an unknown or different board returns success without changes. A failure on the target board stops the caller with a nonzero exit. Standalone installation rejects other boards.
- No credential prompt beyond sudo. First login is a separate manual step. Header mapping, fan curves, NVIDIA drivers and networking stay outside the installer.
- Maintain changes here. After testing, update the pinned commit and script checksum in bootstrap and refresh its README checksum. Run `git rev-parse HEAD` and `sha256sum setup.sh` on a clean checkout for the pin values.

## Standalone install from Fish or Bash

Run on the server while it is idle, with firmware cooling working. Review the script before granting sudo access.

```fish
git clone https://github.com/labonsky/fancontrol-cloud-lab.git
cd fancontrol-cloud-lab
less setup.sh
./setup.sh
```

The executable uses Bash internally. Do not source it into Fish. To inspect an existing installation without changing it, run `./setup.sh --check`. A nonzero exit means a check failed. A working system still on cctv 2.3.4 will fail the version check until upgraded.

The installer does the following.

1. Installs the running kernel's headers, DKMS, build tools, lm-sensors and diagnostics. If headers are unavailable, boot a kernel with matching headers before retrying.
2. Downloads cctv 2.6.0 and compares its SHA-256 with the package metadata from the same GitLab project. This checks file integrity and relies on GitLab for authenticity. It runs the version check as your user.
3. Runs [CoolerControl's repository setup script](https://apt.coolercontrol.org/setup.sh) as root if its APT source or key is missing. This trusts the upstream script and repository.
4. Installs it87-dkms, checks module selection, configures boot loading if needed and checks for both ITE controllers. If the stock module is still active, schedule a reboot and rerun. No automatic reboot, module unload or ACPI override.
5. Installs and enables coolercontrold, then installs the TUI in /usr/local/bin. It backs up 2.3.4 as cctv-2.3.4, skips the installed target version and refuses other replacements. Existing daemon and it87 packages are left at their installed versions. Fresh installs use the repository candidates.

The setup leaves SSH, Tailscale, passwords, fan profiles and GPU drivers alone. Existing daemon settings may take effect when the service starts. Package installation is incremental. Resolve any error and rerun the script.

## First login

From your workstation with Tailscale SSH already working, substitute your account and MagicDNS hostname or Tailscale IP. Keep this terminal open.

```fish
ssh -N -L 127.0.0.1:11987:127.0.0.1:11987 labonsky@labonsky-lab
```

Open [CoolerControl](http://127.0.0.1:11987/) on the workstation. Set the CCAdmin password through Access → Change Password on first use. Skip this if already configured. The daemon defaults to loopback. The tunnel can close after setup.

In Fish on the server, launch the TUI with a password scoped to this block. Press **q** to quit.

```fish
begin
    read -slx -P "CoolerControl password: " CCTV_DAEMON_PASSWORD
    and cctv
end
```

Check Devices for both chips and watch the CPU graph advance. If streams fail, inspect the latest client log under ~/.local/state/coolercontrol or the corresponding XDG state directory. Avoid the old master/latest artifact. It supplied 2.3.4 in this lab, which requests three [SSE routes removed in CoolerControl 5.2](https://docs.coolercontrol.org/development/rest).

## Verify after boot

```fish
./setup.sh --check
sudo modinfo -n it87
dkms status
sudo journalctl -k -b --no-pager | grep -i it87
sudo journalctl -u coolercontrold -b --no-pager -n 25
```

The reference host ran kernel 6.12.122, it87 DKMS 0.20261217 and coolercontrold 5.2.1 with Secure Boot disabled. If module loading reports a key rejection, check `mokutil --sb-state` and Debian's DKMS signing and key enrollment instructions. The script never changes Secure Boot.

Expect IT8696E and IT87952E with five channels each. Ten channels do not imply ten connected fans. This machine has three connected PWM headers. One reports RPM at idle and two are intended to stop below 60 °C GPU temperature. Neither the wiring map nor the source enforcing that rule has been verified. This installer does not implement that rule. Confirm cooling under supervision before sustained GPU work. Leave calibration and PWM writes alone until you identify the headers.

## Maintenance

To restore a backed-up client, run `sudo install -m755 /usr/local/bin/cctv-2.3.4 /usr/local/bin/cctv`. Its live updates will still fail on daemon 5.2.1. To retire a fresh setup, first restore firmware control in the UI and verify cooling, then run `sudo systemctl disable --now coolercontrold`. Remove only the module-load file created by this project, /etc/modules-load.d/fancontrol-cloud-lab.conf, if present. Review other uses before removing shared packages or the APT repository.

Run `bash tests/smoke.sh` with jq installed for offline client tests. They use simulated downloads and a temporary installation directory. They do not exercise APT, systemd, DKMS or real hardware.
