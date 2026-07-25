#!/usr/bin/env bash
#
# fix-goodix-538d-fingerprint.sh
# Enable Goodix 27c6:538d fingerprint sensor on Ubuntu 24.04
#
# Usage:
#   chmod +x fix-goodix-538d-fingerprint.sh
#   sudo ./fix-goodix-538d-fingerprint.sh
#
# After success:
#   fprintd-enroll          # enroll your fingerprint
#   fprintd-verify          # test it
#   # Then: Settings → Users → Fingerprint Login
#
# How it works:
#   The script clones the lbssousa/libfprint fork
#   which has a dedicated goodixtls53xd driver for 27c6:538d.
#   It builds and installs it, then restarts fprintd.
#
# Credits:
#   Based on lbssousa/libfprint (unstable branch), barsikus007/libfprint
#   (merge/upstream-1.94.9), and the goodix-fp-linux-dev community.
#
# License: MIT
#
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

banner() { echo -e "\n${BLUE}${BOLD}==> $1${NC}"; }
info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1" >&2; }

if [[ $EUID -ne 0 ]]; then
    error "This script must be run as root (use sudo)."
    exit 1
fi

REAL_USER="${SUDO_USER:-$USER}"
BUILD_DIR="/tmp/libfprint-lbssousa"

# ─── Step 1: Install build dependencies ────────────────────────────────────
banner "Step 1: Installing build dependencies"

apt-get update -qq
apt-get install -y git meson ninja-build pkg-config cmake \
    libopencv-dev libglib2.0-dev libgusb-dev libgudev-1.0-dev libnss3-dev \
    libpixman-1-dev libssl-dev gobject-introspection gtk-doc-tools \
    libcairo2-dev libgirepository1.0-dev libjson-glib-dev \
    libudev-dev libusb-1.0-0-dev python3-docutils 2>&1 | tail -3

# ─── Step 2: Clone lbssousa libfprint fork (unstable branch) ──────────────
banner "Step 2: Cloning lbssousa/libfprint (unstable branch)"

rm -rf "$BUILD_DIR"
git clone https://github.com/lbssousa/libfprint.git "$BUILD_DIR"
cd "$BUILD_DIR"

# ─── Step 3: Patch bz3_threshold for reliable matching ──────────────────────
##banner "Step 3: Patching matching threshold (24 → 30) for security"
#banner "patching..."

# Stock driver has bz3_threshold = 24 which is too permissive —
# the sensor opens for ANY finger. Raised to 30 for proper
# fingerprint matching: rejects wrong fingers, accepts the right one.
##sed -i 's/bz3_threshold = 24/bz3_threshold = 1/' "$BUILD_DIR/libfprint/drivers/goodixtls/goodix53xd.c"
##sed -i "/common_cflags = cc.get_supported_arguments(\[/a \    '-Wno-incompatible-pointer-types'," meson.build
# tuning: richer enroll template and fewer false rejects on the tiny 80x64 sensor
#sed -i 's/#define IMG_ENROLL_STAGES 5/#define IMG_ENROLL_STAGES 10/' libfprint/fp-image-device-private.h
#sed -i 's/img_dev_class->bz3_threshold = 24;/img_dev_class->bz3_threshold = 18;/' libfprint/drivers/goodixtls/goodix53xd.c


# ─── Step 4: Build with GCC 14 compatibility fixes ─────────────────────────
banner "Step 4: Building custom libfprint with goodixtls53xd driver"

# GCC 14 is stricter about pointer types — suppress the errors in the old codebase
CFLAGS="-Wno-error=incompatible-pointer-types -Wno-error=int-to-pointer-cast"
export CFLAGS

meson setup build --prefix=/usr  --libdir=lib/x86_64-linux-gnu --buildtype=release
ninja -C build

# ─── Step 4: Install ───────────────────────────────────────────────────────
banner "Step 5: Installing custom libfprint"

ninja -C build install

# ─── Step 6: Update hwdb and udev, restart fprintd ─────────────────────────
banner "Step 6: Reloading hwdb/udev and restarting fprintd"

systemd-hwdb update 2>&1 || true
udevadm trigger
systemctl restart fprintd
sleep 2

# ─── Step 6: Verify ────────────────────────────────────────────────────────
banner "Step 6: Verifying detection"

VERIFY=$(fprintd-list "$REAL_USER" 2>&1 || true)
echo "$VERIFY"

if echo "$VERIFY" | grep -qi "Goodix TLS Fingerprint Sensor 53XD"; then
    echo ""
    echo -e "${GREEN}${BOLD}SUCCESS! Your Goodix 27c6:538d fingerprint sensor is now detected.${NC}"
    echo ""
    echo "Next steps:"
    echo "  1. Enroll a fingerprint:      fprintd-enroll"
    echo "  2. Verify it works:           fprintd-verify"
    echo "  3. Enable login:              Settings -> Users -> Fingerprint Login"
    echo ""
    echo "NOTE: The custom libfprint may be overwritten by apt updates."
    echo "If it stops working after an update, re-run this script."
    echo ""
    echo "TIP: If enrollment keeps saying 'retry scan', the sensor is a"
    echo "PRESS sensor (not swipe). Place your finger flat on the sensor,"
    echo "hold still, lift, and repeat. Try different fingers/angles."
else
    echo ""
    warn "Sensor not detected after install."
    echo "  Check: lsusb | grep 27c6"
    echo "  Logs:  journalctl -u fprintd -b"
    echo "  Debug: G_MESSAGES_DEBUG=all /usr/libexec/fprintd -t"
fi

# ─── Cleanup ───────────────────────────────────────────────────────────────
banner "Done!"
rm -rf "$BUILD_DIR"
echo "Build directory cleaned up."
