#!/usr/bin/env bash
# Quick diagnostics for the HP ZBook 15 G6 fingerprint reader on Linux.
set -uo pipefail

fail=0
ok()   { printf '  \033[1;32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[1;33m✖\033[0m %s\n' "$*"; fail=1; }

echo "1) Sensor on the USB bus (requires BIOS option 'Fingerprint Device' ON):"
if lsusb | grep -qi "06cb:00b7"; then
  ok "06cb:00b7 Synaptics Fingerprint reader present"
else
  warn "sensor NOT visible — enable it in BIOS: F10 -> Built-In Device Options -> Fingerprint Device"
fi

echo "2) libfprint in use:"
LD=ldconfig; command -v ldconfig >/dev/null || LD=/sbin/ldconfig
LP=$($LD -p 2>/dev/null | grep -m1 "libfprint-2.so.2" | awk '{print $NF}')
if [[ -n "$LP" ]]; then ok "$LP"; else warn "libfprint not found"; fi
if [[ -e /usr/local/lib/x86_64-linux-gnu/libfprint-2.so.2 || -e /usr/local/lib/libfprint-2.so.2 ]]; then
  ok "custom /usr/local build (MR !626) installed"
  [[ "$LP" == /usr/local/* ]] && ok "and active via ldconfig" || warn "present but NOT preferred by ldconfig"
elif [[ -n "$LP" ]]; then
  warn "distro libfprint active — no 06cb:00b7 support; run install.sh"
fi

echo "3) Firmware extension:"
if [[ -f /usr/share/libfprint/validity/6_07f_hp_cmit_mis_qm.xpfwext ]]; then
  ok "found in /usr/share/libfprint/validity/"
else
  warn "missing — run install.sh step 4"
fi

echo "4) Calibration data:"
if ls /usr/share/libfprint/validity/06cb_00b7 >/dev/null 2>&1; then
  ok "06cb_00b7 blob set present"
else
  warn "missing — run install.sh step 3"
fi

echo "5) fprintd (D-Bus activated, may sleep when idle):"
fprintd-list "$USER" 2>&1 | tail -1

echo "6) PAM:"
grep -q pam_fprintd /etc/pam.d/common-auth 2>/dev/null \
  && ok "pam_fprintd enabled in common-auth" \
  || warn "pam_fprintd not enabled: sudo pam-auth-update --enable fprintd"

exit $fail
