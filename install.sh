#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KVER="$(uname -r)"
BUILD="/lib/modules/$KVER/build"
DEST="/lib/modules/$KVER/updates/elan-touchscreen"
MODULES_LOAD="/etc/modules-load.d/elan2513.conf"
STATE_DIR="/var/lib/elan2513-linux-fix"
BACKUP="$STATE_DIR/modules-load.conf.backup"
LIB="$PROJECT_DIR/initramfs.sh"

source "$LIB"

[[ $EUID -eq 0 ]] || die "Run with sudo: sudo ./install.sh"
[[ -d "$BUILD" ]] || die "Matching kernel build directory not found: $BUILD. Install headers/devel files for kernel $KVER."
[[ -f "$LIB" ]] || die "Missing shared initramfs helper: $LIB"
for file in i2c-hid-acpi.c i2c-hid-core.c i2c-hid.h Makefile Kconfig; do
    [[ -f "$PROJECT_DIR/$file" ]] || die "Required source file missing: $file"
done

grep -q 'ELAN2513:00' "$PROJECT_DIR/i2c-hid-acpi.c" || die "ELAN2513 support not found in source."
grep -q 'resume_prepare' "$PROJECT_DIR/i2c-hid.h" || die "resume_prepare support not found in source."
grep -q 'PTPL._OFF' "$PROJECT_DIR/i2c-hid-acpi.c" || die "PTPL._OFF handling not found in source."
grep -q 'msleep(10);' "$PROJECT_DIR/i2c-hid-acpi.c" || die "Expected 10 ms delay not found in source."

BACKEND="${ELAN_INITRAMFS_BACKEND:-$(detect_initramfs_backend "$KVER")}"
case "$BACKEND" in initramfs-tools|dracut|mkinitcpio) ;; *) die "Invalid ELAN_INITRAMFS_BACKEND: $BACKEND" ;; esac

log "Target kernel: $KVER"
log "Initramfs generator: $BACKEND"

log "Building kernel modules"
make -C "$BUILD" M="$PROJECT_DIR" clean
make -C "$BUILD" M="$PROJECT_DIR" modules
[[ -s "$PROJECT_DIR/i2c-hid.ko" && -s "$PROJECT_DIR/i2c-hid-acpi.ko" ]] || die "Build did not produce both expected modules."

log "Installing patched modules"
install -d "$DEST"
install -m 0644 "$PROJECT_DIR/i2c-hid.ko" "$DEST/i2c-hid.ko"
install -m 0644 "$PROJECT_DIR/i2c-hid-acpi.ko" "$DEST/i2c-hid-acpi.ko"

log "Preserving any existing module-load configuration"
install -d "$STATE_DIR" /etc/modules-load.d
if [[ -e "$MODULES_LOAD" && ! -e "$BACKUP" ]]; then
    cp -a "$MODULES_LOAD" "$BACKUP"
fi
cat > "$MODULES_LOAD" <<'EOF'
i2c_hid
i2c_hid_acpi
EOF
chmod 0644 "$MODULES_LOAD"

log "Refreshing module dependency database"
depmod -a "$KVER"

log "Rebuilding initramfs ($BACKEND)"
rebuild_initramfs "$BACKEND" "$KVER"

log "Verifying module resolution"
for module in i2c_hid i2c_hid_acpi; do
    resolved="$(modinfo -k "$KVER" -n "$module")" || die "modinfo cannot resolve $module for $KVER."
    case "$resolved" in "$DEST"/*) ;; *) die "$module resolved to unexpected path: $resolved" ;; esac
    printf '%s -> %s\n' "$module" "$resolved"
    vermagic="$(modinfo -k "$KVER" -F vermagic "$module")"
    [[ "$vermagic" == "$KVER "* ]] || die "$module vermagic does not match target kernel $KVER: $vermagic"
done

if command -v mokutil >/dev/null 2>&1 && mokutil --sb-state 2>/dev/null | grep -qi 'SecureBoot enabled'; then
    printf '\nWARNING: Secure Boot is enabled. Locally built unsigned modules may be rejected.\n'
fi

printf '\nInstallation completed for kernel %s using %s.\n' "$KVER" "$BACKEND"
printf 'Reboot to activate the patched driver: sudo reboot\n'
printf 'Rollback: sudo ./uninstall.sh\n'
