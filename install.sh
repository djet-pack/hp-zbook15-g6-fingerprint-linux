#!/usr/bin/env bash
# Install Synaptics/Validity (06cb:00b7) fingerprint support for HP ZBook 15 G6
# and other HP G6-series laptops under Linux (Debian/Ubuntu).
#
# 1) build libfprint with the validity driver (libfprint MR !626) -> /usr/local
# 2) install validity calibration data package
# 3) download HP SoftPaq sp135736 (MD5-verified), extract .xpfwext firmware
# 4) restart fprintd, enable PAM
#
# Run as: sudo ./install.sh
set -euo pipefail

SOFTPAQ_URL="https://ftp.hp.com/pub/softpaq/sp135501-136000/sp135736.exe"
SOFTPAQ_MD5="fa9924cab24f458b6bd96f4445333183"
FWEXT_NAME="6_07f_hp_cmit_mis_qm.xpfwext"

LIBFPRINT_REPO="https://gitlab.freedesktop.org/libfprint/libfprint.git"
LIBFPRINT_REF="mr-626"
DATA_REPO="https://gitlab.freedesktop.org/ggiesen/libfprint-validity-data.git"

WORK="${WORKDIR:-$PWD/.fp-build}"
msg()  { printf '\n\033[1;32m==>\033[0m %s\n' "$*"; }
die()  { printf '\n\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -eq 0 ]] || die "Run as root: sudo $0"

msg "1/6 Installing build dependencies and fprintd"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y \
  build-essential git curl p7zip-full md5deep \
  meson ninja-build pkg-config \
  libglib2.0-dev libgusb-dev libnss3-dev libpixman-1-dev \
  libcairo2-dev libgudev-1.0-dev libssl-dev \
  fprintd libfprint-2-2 libpam-fprintd
pam-auth-update --enable fprintd || true

mkdir -p "$WORK"

msg "2/6 Building libfprint (MR !626, validity/VCSFW driver)"
if [[ ! -d "$WORK/libfprint" ]]; then
  git clone --depth 1 "$LIBFPRINT_REPO" "$WORK/libfprint"
fi
( cd "$WORK/libfprint"
  git fetch origin "merge-requests/626/head:${LIBFPRINT_REF}" || true
  git checkout -q "$LIBFPRINT_REF"
  rm -rf build
  meson setup build -Dprefix=/usr/local -Dintrospection=false \
        -Dudev_rules=disabled -Dudev_hwdb=disabled -Ddoc=false
  ninja -C build -j"$(nproc)"
)
ninja -C "$WORK/libfprint/build" install
ldconfig

msg "3/6 Installing validity calibration data"
if [[ ! -d "$WORK/validity-data" ]]; then
  git clone --depth 1 "$DATA_REPO" "$WORK/validity-data"
fi
( cd "$WORK/validity-data"
  make generate
  make install
)

msg "4/6 Downloading HP SoftPaq sp135736 (MD5-verified) and extracting firmware"
mkdir -p "$WORK/spq"
curl -sL -A "Mozilla/5.0" -o "$WORK/spq/sp135736.exe" "$SOFTPAQ_URL"
echo "$SOFTPAQ_MD5  $WORK/spq/sp135736.exe" | md5sum -c - \
  || die "SoftPaq MD5 mismatch — do not trust this file, check $SOFTPAQ_URL"
( cd "$WORK/spq" && 7z x -y sp135736.exe >/dev/null )
FW=$(find "$WORK/spq" -type f -name "$FWEXT_NAME" | head -1)
[[ -n "$FW" ]] || die "Firmware file $FWEXT_NAME not found inside the SoftPaq"
install -m 0644 "$FW" "/usr/share/libfprint/validity/$FWEXT_NAME"
ldconfig -p | grep -q libfprint || die "libfprint not registered with ldconfig"

msg "5/6 Restarting fprintd"
systemctl restart fprintd.service || service fprintd restart

msg "6/6 Done. Enroll next:"
cat <<'EOF'

  fprintd-list $USER     # check the sensor is visible
  fprintd-enroll         # swipe your finger repeatedly
  fprintd-verify         # test

The FIRST open after install may print "Device rebooting after pairing" /
"after firmware upload" while the sensor pairs and flashes its firmware
extension. If that happens, just run fprintd-enroll again (or reboot).

GUI (GNOME): Settings -> Users -> Fingerprint Login
EOF
