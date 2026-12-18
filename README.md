# Fingerprint reader on HP ZBook 15 G6 (and HP "G6-series") under Linux

Working setup for the **Synaptics/Validity VFS7552 VCSFW fingerprint sensor
(USB `06cb:00b7`)** on Linux. Verified end-to-end on **HP ZBook 15 G6 +
Debian 13 (trixie)**: BIOS enable → sensor enumeration → firmware upload →
enrollment → GNOME/PAM login by fingerprint.

> **Important:** upstream libfprint does **not** support this sensor yet.
> Support lives in the (still unmerged) MR
> [libfprint!626](https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/626)
> (`validity` / VCSFW driver). This repo is a reproducible recipe + scripts to
> build and install that driver with all required data.

## How it works

The sensor is a TLS-paired, **match-on-chip** device: enrollment, matching and
template storage happen on the sensor itself. The Linux stack is userspace-only:

```
kernel (usbhid/xHCI, no driver needed)
  └── fprintd  (D-Bus fingerprint service, PAM integration)
        └── libfprint  ← this is the "driver" we replace
              └── validity driver (MR !626) + runtime data files
```

Three pieces are needed beyond the stock distro packages:

| Piece | What it is | Where it comes from |
|---|---|---|
| `libfprint` with `validity` driver | patched build from MR !626 | built from source (script below) |
| calibration/init data (`06cb_00b7/`) | init blobs, TLS keys, pubkey data | [ggiesen/libfprint-validity-data](https://gitlab.freedesktop.org/ggiesen/libfprint-validity-data) |
| `6_07f_hp_cmit_mis_qm.xpfwext` | signed firmware extension, uploaded to the sensor | extracted from official **HP SoftPaq sp135736** (MD5-verified download, not redistributed here) |

## Steps

### 1. Enable the sensor in BIOS

The sensor is invisible on the USB bus until enabled in firmware (ACPI `_STA`
gates it). Reboot → **F10** → *Built-In Device Options* → tick
**"Fingerprint Device"** → save & exit.

Verify:

```sh
lsusb | grep 06cb
# Bus 001 Device 00X: ID 06cb:00b7 Synaptics, Inc. Fingerprint reader [HP G6]
```

### 2. Install

```sh
git clone https://github.com/djet-pack/hp-zbook15-g6-fingerprint-linux.git
cd hp-zbook15-g6-fingerprint-linux
sudo ./install.sh
```

The script:

1. installs build dependencies and `fprintd`/`libpam-fprintd`,
2. clones libfprint, checks out `mr-626`, builds and installs it to
   `/usr/local` (takes precedence over the distro lib via ldconfig),
3. clones the data-package repo, generates and installs the validity blobs,
4. downloads HP SoftPaq `sp135736.exe`, verifies its **MD5**, extracts the
   firmware extension and installs it to `/usr/share/libfprint/validity/`,
5. restarts `fprintd` and enables PAM (`pam-auth-update`).

On the **first** open the sensor pairs with the host, uploads the firmware
extension and reboots itself — you may see a transient
`Device rebooting after pairing / after firmware upload` error. That happens
once; restart `fprintd` (or reboot) and it settles. `install.sh` handles this
for you.

### 3. Enroll

Either the GUI (**GNOME Settings → Users → Fingerprint Login**) or:

```sh
fprintd-enroll        # swipe the same finger several times
fprintd-verify        # check
```

Check enrollments:

```sh
fprintd-list $USER
```

Login/sudo/lock-screen all work through `pam_fprintd.so` (enabled in step 2).
GNOME may show a "login keyring not unlocked" notice after a fingerprint login
— this is normal for any fingerprint login, your keyring stays on password.

## Troubleshooting

- **`No devices available` from fprintd** — your libfprint build lacks the
  validity driver (make sure the `/usr/local` copy is actually linked:
  `ldconfig -p | grep libfprint`), or the sensor is still disabled in BIOS.
- **`Device data files not found for 06cb:00b7`** — the calibration blobs are
  missing: redo step 3 of the installer (`make generate && make install`).
- **`Firmware file ... not found ... Extract it from HP SoftPaq sp135736`** —
  the `.xpfwext` is missing: the installer fetches it, or place the extracted
  file in `/usr/share/libfprint/validity/`.
- **`This device has been removed from the system`** — the sensor is
  re-enumerating after pairing/firmware upload; restart fprintd and retry.
- **Logs**: `journalctl -u fprintd -f` while enrolling is very informative.

### Keeping the distro from overwriting the custom lib

```sh
sudo apt-mark hold libfprint-2-2
```

`apt upgrade` will not silently revert you to the stock libfprint.

### Uninstall

```sh
sudo ./uninstall.sh
```

removes the `/usr/local` libfprint and the validity data files and restores
fprintd from the distro packages.

## Caveats

- The sensor stores **host pairing data on-chip**. Pairing with Linux can
  invalidate a Windows Hello pairing — on dual-boot expect to re-enroll on one
  side.
- The upstream MR is still unmerged; behavior may change. The MR has been
  hardware-validated by its author and several testers on the same silicon
  family (57K0 / 0xd51, 06cb:00b7 among EliteBook 840 G6 / x360 1040 G6 /
  745 G6).
- This setup was verified with fprintd 1.94.5 + the MR libfprint (git,
  `mr-626` head) on Debian 13.

## Credits

- libfprint MR !626 — @ggiesen, continuing @lewohart's !579
- python-validity by @uunicorn (protocol reference; blob provenance)
- [jedbillyb/linux-fingerprint-drivers](https://github.com/jedbillyb/linux-fingerprint-drivers) —
  the community hub this recipe aligns with
- HP SoftPaq sp135736 — official Synaptics VFS7552 WBF driver (Windows),
  source of the `.xpfwext` firmware extension

## License

The scripts and docs in this repo: MIT (see [LICENSE](LICENSE)).
Upstream code (libfprint, data generator) keeps its own licenses. HP's
firmware/driver are proprietary and are **not** redistributed here — they are
downloaded from HP's official servers and integrity-checked by MD5.
