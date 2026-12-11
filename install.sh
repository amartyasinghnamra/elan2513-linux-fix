#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KVER="$(uname -r)"
BUILD="/lib/modules/$KVER/build"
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

echo
echo "=============================================="
echo " ELAN2513 Persistent Touchscreen Fix"
echo "=============================================="
echo
echo "Kernel : $KVER"
echo "Source : $PROJECT_DIR"
echo

if [[ $EUID -ne 0 ]]; then
    echo "Please run: sudo ./install.sh"
    exit 1
fi

if [[ ! -d "$BUILD" ]]; then
    echo "ERROR: Matching kernel build directory not found: $BUILD"
    echo "Install the headers/development package for $KVER"
    exit 1
fi

for file in i2c-hid-acpi.c i2c-hid-core.c i2c-hid.h Makefile Kconfig; do
    [[ -f "$PROJECT_DIR/$file" ]] || { echo "ERROR: Missing source file: $file"; exit 1; }
done

grep -q 'ELAN2513:00' "$PROJECT_DIR/i2c-hid-acpi.c" || { echo "ERROR: ELAN2513 support missing"; exit 1; }
grep -q 'resume_prepare' "$PROJECT_DIR/i2c-hid.h" || { echo "ERROR: resume_prepare support missing"; exit 1; }
grep -q 'PTPL._OFF' "$PROJECT_DIR/i2c-hid-acpi.c" || { echo "ERROR: PTPL._OFF handling missing"; exit 1; }
grep -q 'msleep(10);' "$PROJECT_DIR/i2c-hid-acpi.c" || { echo "ERROR: 10 ms delay missing"; exit 1; }

echo "[1/7] Building modules..."
make -C "$BUILD" M="$PROJECT_DIR" clean
make -C "$BUILD" M="$PROJECT_DIR" modules

for module in i2c-hid.ko i2c-hid-acpi.ko; do
    [[ -f "$PROJECT_DIR/$module" ]] || { echo "ERROR: Build did not produce $module"; exit 1; }
done

VERMAGIC="$(modinfo -F vermagic "$PROJECT_DIR/i2c-hid-acpi.ko")"
[[ "$VERMAGIC" == "$KVER "* ]] || {
    echo "ERROR: Module vermagic does not match running kernel."
    echo "Kernel: $KVER"
    echo "Module: $VERMAGIC"
    exit 1
}

echo
echo "[2/7] Preparing destination..."
mkdir -p "$DEST"

echo
echo "[3/7] Installing patched modules..."
install -m 0644 "$PROJECT_DIR/i2c-hid.ko" "$DEST/i2c-hid.ko"
install -m 0644 "$PROJECT_DIR/i2c-hid-acpi.ko" "$DEST/i2c-hid-acpi.ko"

echo
echo "[4/7] Enabling modules at boot..."
cat > "$MODULES_LOAD" <<'EOF'
i2c_hid
i2c_hid_acpi
EOF
chmod 0644 "$MODULES_LOAD"

echo
echo "[5/7] Updating module database..."
depmod -a "$KVER"

echo
echo "[6/7] Rebuilding initramfs..."
rebuild_initramfs

echo
echo "[7/7] Verifying installation..."
RESOLVED="$(modinfo -n i2c_hid_acpi)"
echo "Resolved i2c_hid_acpi: $RESOLVED"
echo "Module vermagic: $VERMAGIC"

if [[ "$RESOLVED" != "$DEST/i2c-hid-acpi.ko" ]]; then
    echo "ERROR: The custom module is not the resolved module."
    exit 1
fi

echo
echo "Installation complete. Reboot to activate:"
echo "  sudo reboot"

if command -v mokutil >/dev/null 2>&1 &&
   mokutil --sb-state 2>/dev/null | grep -qi "SecureBoot enabled"; then
    echo
    echo "WARNING: Secure Boot is enabled; unsigned modules may be rejected."
    echo "Sign the modules or disable Secure Boot before rebooting."
fi
