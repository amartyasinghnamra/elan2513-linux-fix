#!/usr/bin/env bash
set -euo pipefail

KVER="$(uname -r)"
DEST="/lib/modules/$KVER/updates/elan-touchscreen"
MODULES_LOAD="/etc/modules-load.d/elan2513.conf"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run with sudo: sudo ./uninstall.sh"

log "Removing automatic module loading"
rm -f "$MODULES_LOAD"

log "Removing patched modules"
rm -f "$DEST/i2c-hid.ko" "$DEST/i2c-hid-acpi.ko"
rmdir "$DEST" 2>/dev/null || true

log "Refreshing module dependency database"
depmod -a "$KVER"

log "Rebuilding initramfs"
if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -u -k "$KVER"
elif command -v dracut >/dev/null 2>&1; then
    if [[ -e "/boot/initrd.img-$KVER" ]]; then
        dracut --force "/boot/initrd.img-$KVER" "$KVER"
    elif [[ -e "/boot/initramfs-$KVER.img" ]]; then
        dracut --force "/boot/initramfs-$KVER.img" "$KVER"
    else
        dracut --force --kver "$KVER"
    fi
elif command -v mkinitcpio >/dev/null 2>&1; then
    mkinitcpio -P
else
    die "No supported initramfs tool found. Patched module files were removed, but initramfs was not rebuilt."
fi

printf '\nRollback complete. Reboot to use the stock driver:\n  sudo reboot\n'
