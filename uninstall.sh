#!/usr/bin/env bash
# Undo install.sh: remove the /usr/local libfprint (validity MR) and the
# validity data files, restart fprintd from the distro package.
set -euo pipefail
die() { echo "ERROR: $*" >&2; exit 1; }
[[ ${EUID:-$(id -u)} -eq 0 ]] || die "Run as root: sudo $0"

echo "==> Removing /usr/local libfprint"
rm -f /usr/local/lib/x86_64-linux-gnu/libfprint-2.so* /usr/local/lib/libfprint-2.so*
rm -f /usr/local/include/libfprint2* -r 2>/dev/null || true
rm -f /usr/local/lib/x86_64-linux-gnu/pkgconfig/libfprint-2.pc \
      /usr/local/lib/pkgconfig/libfprint-2.pc 2>/dev/null || true
ldconfig

echo "==> Removing validity data files"
rm -rf /usr/share/libfprint/validity

echo "==> Un-holding distro libfprint (if held)"
apt-mark unhold libfprint-2-2 2>/dev/null || true

echo "==> Restarting fprintd"
systemctl restart fprintd.service || service fprintd restart || true

echo "==> Done. Distro libfprint is active again (no 06cb:00b7 support)."
echo "    Note: enrollments stored on the sensor remain there."
