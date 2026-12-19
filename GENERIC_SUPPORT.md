# Generic Linux initramfs support

This branch adds distribution-aware initramfs rebuilding to the ELAN2513 installer.

## What changed

The installer now detects the available initramfs tool and uses the first supported option:

1. `update-initramfs` (Debian/Ubuntu family)
2. `dracut` (Fedora and dracut-based systems)
3. `mkinitcpio` (Arch family)

For dracut, it preserves the common image naming used by the detected system when possible:

- `/boot/initrd.img-<kernel>`
- `/boot/initramfs-<kernel>.img`

If neither exists, it asks dracut to use its configured default output. The installer still builds against the currently running kernel, installs the two modules, runs `depmod`, and checks module resolution.

## Important scope

“Generic” here means generic initramfs-tool detection, not universal distribution or kernel compatibility. The source still depends on kernel APIs and the ELAN2513-specific ACPI/PTPL behaviour of the tested HP platform. A successful build does not prove that the touchscreen works on every distribution or laptop.

Matching kernel headers/development files must already be installed. Secure Boot may reject locally built unsigned modules.

## Install

Follow the main repository instructions for your distribution's build dependencies, then:

```bash
git clone -b generic-initramfs-support https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

## Verify

After reboot:

```bash
uname -r
modinfo -n i2c_hid
modinfo -n i2c_hid_acpi
readlink -f /sys/bus/i2c/devices/i2c-ELAN2513:00/driver
sudo dmesg | grep -iE 'ELAN2513|PTPL|04F3:2C3F|i2c_hid'
```

The expected I²C driver binding is `i2c_hid_acpi`. Confirm actual touch input and test suspend/resume separately.

## Recovery

Keep a known-good kernel and a working keyboard/external input device available. If the module causes problems, boot the known-good kernel and run the repository's uninstall script from a compatible checkout.
