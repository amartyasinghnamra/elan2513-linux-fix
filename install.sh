#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KVER="$(uname -r)"
BUILD="/lib/modules/$KVER/build"
DEST="/lib/modules/$KVER/updates/elan-touchscreen"
MODULES_LOAD="/etc/modules-load.d/elan2513.conf"

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run with sudo: sudo ./install.sh"
[[ -d "$BUILD" ]] || die "Matching kernel build directory not found: $BUILD. Install headers/devel files for kernel $KVER."
for file in i2c-hid-acpi.c i2c-hid-core.c i2c-hid.h Makefile Kconfig; do
    [[ -f "$PROJECT_DIR/$file" ]] || die "Required source file missing: $file"
done

grep -q 'ELAN2513:00' "$PROJECT_DIR/i2c-hid-acpi.c" || die "ELAN2513 support not found in source."
grep -q 'resume_prepare' "$PROJECT_DIR/i2c-hid.h" || die "resume_prepare support not found in source."
grep -q 'PTPL._OFF' "$PROJECT_DIR/i2c-hid-acpi.c" || die "PTPL._OFF handling not found in source."
grep -q 'msleep(10);' "$PROJECT_DIR/i2c-hid-acpi.c" || die "Expected 10 ms delay not found in source."

log "Building modules for kernel $KVER"
make -C "$BUILD" M="$PROJECT_DIR" clean
make -C "$BUILD" M="$PROJECT_DIR" modules

log "Installing modules"
install -d "$DEST"
install -m 0644 "$PROJECT_DIR/i2c-hid.ko" "$DEST/i2c-hid.ko"
install -m 0644 "$PROJECT_DIR/i2c-hid-acpi.ko" "$DEST/i2c-hid-acpi.ko"

log "Configuring boot-time module loading"
install -d /etc/modules-load.d
cat > "$MODULES_LOAD" <<'EOF'
i2c_hid
i2c_hid_acpi
EOF
chmod 0644 "$MODULES_LOAD"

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
    die "No supported initramfs tool found (update-initramfs, dracut, or mkinitcpio). Modules are installed, but initramfs was not rebuilt. Rebuild it manually before rebooting."
fi

log "Verifying module resolution"
modinfo -n i2c_hid
modinfo -n i2c_hid_acpi
modinfo -F vermagic i2c_hid_acpi

if command -v mokutil >/dev/null 2>&1 && mokutil --sb-state 2>/dev/null | grep -qi 'SecureBoot enabled'; then
    printf '\nWARNING: Secure Boot is enabled. Locally built unsigned modules may be rejected.\n'
fi

printf '\nInstallation completed. Reboot to activate the patched driver:\n  sudo reboot\n'
