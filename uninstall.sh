#!/usr/bin/env bash
set -euo pipefail
KVER="$(uname -r)"
DEST="/lib/modules/$KVER/updates/elan-touchscreen"
MODULES_LOAD="/etc/modules-load.d/elan2513.conf"

rebuild_initramfs() {
    if command -v update-initramfs >/dev/null 2>&1; then
        update-initramfs -u -k "$KVER"
    elif command -v dracut >/dev/null 2>&1; then
        dracut --force --kver "$KVER"
    else
        echo "ERROR: Neither update-initramfs nor dracut is available."
        return 1
    fi
}

if [[ $EUID -ne 0 ]]; then
    echo "Please run: sudo ./uninstall.sh"
    exit 1
fi

echo "ELAN2513 Touchscreen Fix rollback"
echo "Kernel: $KVER"

echo "[1/4] Removing automatic module loading..."
rm -f "$MODULES_LOAD"

echo "[2/4] Removing patched modules..."
rm -f "$DEST/i2c-hid.ko" "$DEST/i2c-hid-acpi.ko"
rm -f "$DEST"/*.ko.* 2>/dev/null || true
rmdir "$DEST" 2>/dev/null || true

echo "[3/4] Updating module database..."
depmod -a "$KVER"

echo "[4/4] Rebuilding initramfs..."
rebuild_initramfs

echo "Rollback complete. Reboot to use the stock kernel modules:"
echo "  sudo reboot"
