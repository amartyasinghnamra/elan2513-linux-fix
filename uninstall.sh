#!/usr/bin/env bash
set -euo pipefail

KVER="$(uname -r)"
DEST="/lib/modules/$KVER/updates/elan-touchscreen"
MODULES_LOAD="/etc/modules-load.d/elan2513.conf"
STATE_DIR="/var/lib/elan2513-linux-fix"
BACKUP="$STATE_DIR/modules-load.conf.backup"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$PROJECT_DIR/initramfs.sh"

source "$LIB"
[[ $EUID -eq 0 ]] || die "Run with sudo: sudo ./uninstall.sh"
[[ -f "$LIB" ]] || die "Missing shared initramfs helper: $LIB"
BACKEND="${ELAN_INITRAMFS_BACKEND:-$(detect_initramfs_backend "$KVER")}"
case "$BACKEND" in initramfs-tools|dracut|mkinitcpio) ;; *) die "Invalid ELAN_INITRAMFS_BACKEND: $BACKEND" ;; esac

log "Rollback target kernel: $KVER"
log "Initramfs generator: $BACKEND"

log "Removing patched module files"
rm -f "$DEST/i2c-hid.ko" "$DEST/i2c-hid-acpi.ko"
rmdir "$DEST" 2>/dev/null || true

log "Restoring module-load configuration"
if [[ -f "$BACKUP" ]]; then
    install -d /etc/modules-load.d
    cp -a "$BACKUP" "$MODULES_LOAD"
    rm -f "$BACKUP"
    rmdir "$STATE_DIR" 2>/dev/null || true
else
    rm -f "$MODULES_LOAD"
fi

log "Refreshing module dependency database"
depmod -a "$KVER"

log "Rebuilding initramfs ($BACKEND)"
rebuild_initramfs "$BACKEND" "$KVER"

printf '\nRollback completed for kernel %s. Reboot to use the stock driver.\n' "$KVER"
