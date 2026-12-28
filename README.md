# ELAN2513 Linux Touchscreen Fix

A focused out-of-tree Linux kernel-driver workaround for the ELAN2513 I²C-HID touchscreen found on some HP Pavilion 15-eg3xxx laptops.

> **Hardware scope:** The ACPI/PTPL workaround is specific to the affected ELAN2513 platform. “Generic” in this branch refers to initramfs-tool detection in the installer; it does not mean every distribution, kernel, or laptop is supported.

## At a glance

| Item | Details |
|---|---|
| Touch controller | ELAN2513 |
| ACPI client | `ELAN2513:00` |
| HID ID | `04F3:2C3F` |
| Known platform | HP Pavilion Laptop 15-eg3xxx |
| Kernel driver | `i2c_hid_acpi` |
| Workaround | ELAN-specific ACPI PTPL power-resource sequence |
| Tested here | Ubuntu-derived environment (previous test record); Wild OS 0.1 Beta 2, kernel `7.3.4+deb13-amd64` (touchscreen confirmed working after reboot) |

## The problem and the fix

On the affected laptop, the ELAN2513 device can be present on the I²C bus but fail to bind to the ACPI I²C-HID driver. It consequently does not appear as a touchscreen input device.

The tested platform exposes this ACPI power resource:

```text
\\_SB.PC00.I2C0.PTPL
```

For the specifically identified `ELAN2513:00` client, the workaround evaluates the resource's `_OFF` method, waits 10 ms, and continues HID initialization. The same preparation callback is wired into the driver's resume path. This platform-specific handling is guarded by the ELAN device name and is not intended to alter unrelated I²C-HID devices.

## How it works

1. Identify the `ELAN2513:00` ACPI I²C-HID client.
2. Locate the PTPL ACPI power resource.
3. Evaluate `PTPL._OFF`.
4. Wait 10 ms.
5. Continue HID descriptor/core initialization.
6. Reuse the preparation callback during resume.

The ACPI path and timing are based on the tested HP platform and may not exist on other laptop models.

## Compatibility and test matrix

| Distribution / environment | Status | Evidence / limitation |
|---|---|---|
| Ubuntu-derived environment | Tested previously | Existing project test record; see the relevant release/commit for its kernel version. |
| Wild OS 0.1 Beta 2 | **Tested successfully on one machine** | HP Pavilion 15-eg3xxx, kernel `7.3.4+deb13-amd64`; dracut generated the initramfs and touchscreen worked after reboot. |
| Fedora 44 | Not verified | Initramfs tool detection is present, but kernel HID API build/runtime compatibility still needs testing. |
| Debian | Not tested independently | Wild OS result does not establish support for stock Debian. |
| Arch Linux | Not tested | Requires a successful build and runtime test. |
| Other distributions | Not tested | Kernel API, packaging, module signing, and initramfs configuration may differ. |

A distribution becomes verified only after successful build, module load/bind, touchscreen enumeration, reboot persistence, and a documented test record. A branch name or installer is not proof of support.

## Installation

Choose the instructions for your distribution. Install matching kernel headers/development files for the **currently running kernel** before running the installer.

### Ubuntu / Ubuntu-based systems

Dependencies:

```bash
sudo apt update
sudo apt install git build-essential linux-headers-$(uname -r)
```

Install:

```bash
git clone -b v0.3.0-initramfs-detection https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

The installer uses `update-initramfs` when available.

### Debian

Dependencies (package availability depends on the running kernel and enabled repositories):

```bash
sudo apt update
sudo apt install git build-essential linux-headers-$(uname -r)
```

Then clone and install using the same commands as the Ubuntu section. Debian systems using `initramfs-tools` use `update-initramfs`; systems configured with dracut use the dracut path below. **Debian is not yet a verified runtime target.**

### Fedora

Dependencies:

```bash
sudo dnf install git gcc make elfutils-libelf-devel kernel-devel-$(uname -r)
```

Install:

```bash
git clone -b v0.3.0-initramfs-detection https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

Fedora normally uses dracut. **This branch detects dracut, but Fedora kernel-source compatibility and touchscreen runtime behaviour are not yet verified.** If the matching `kernel-devel` package is unavailable, do not proceed until it is installed.

### Arch Linux

Dependencies:

```bash
sudo pacman -S --needed git base-devel linux-headers
```

If you use a non-default kernel (for example, `linux-lts`), install that kernel's matching headers instead of or in addition to the generic `linux-headers` package.

Install:

```bash
git clone -b v0.3.0-initramfs-detection https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

The installer uses `mkinitcpio -P` when `mkinitcpio` is detected. **Arch Linux is not yet a verified runtime target.**

### Wild OS / dracut-based systems

Wild OS 0.1 Beta 2 was tested on one HP Pavilion 15-eg3xxx with kernel `7.3.4+deb13-amd64`. The successful path was:

```bash
sudo apt update
sudo apt install git build-essential linux-headers-$(uname -r)
git clone -b v0.3.0-initramfs-detection https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

The important environment detail was that `update-initramfs` was absent and `dracut` was installed. The installer now detects dracut and rebuilds the image. If Wild OS uses different package names or kernel packaging on your installation, adjust the dependency command accordingly.

## Initramfs tool selection

The installer detects the first available tool in this order:

1. `update-initramfs` — runs `update-initramfs -u -k <running-kernel>`.
2. `dracut` — rebuilds the detected image path (`/boot/initrd.img-<kernel>` or `/boot/initramfs-<kernel>.img)); otherwise uses dracut's configured default.
3. `mkinitcpio` — runs `mkinitcpio -P`.

If none is available, installation stops with an error. The modules may already have been copied to disk at that point, but the initramfs has not been rebuilt; do not reboot until you rebuild it manually or roll back.

## Verify after reboot

```bash
uname -r
sudo modinfo -n i2c_hid
sudo modinfo -n i2c_hid_acpi
readlink -f /sys/bus/i2c/devices/i2c-ELAN2513:00/driver
find /sys/bus/hid/devices -maxdepth 1 -type l -name '0018:04F3:*' -print
sudo libinput list-devices
sudo dmesg | grep -iE 'ELAN2513|PTPL|04F3:2C3F|hid-multitouch|i2c_hid'
```

Expected checks:
- Both `modinfo -n` commands resolve to the custom modules under `updates/elan-touchscreen`.
- The I²C device's driver link resolves to `i2c_hid_acpi`.
- The touchscreen is enumerated and works with actual touch input.

A module path check alone does not prove the currently running kernel loaded the patched module; reboot before testing.

## Suspend and resume

The driver contains an ELAN-specific resume preparation callback, but suspend/resume must be validated on each target kernel and distribution.

```bash
systemctl suspend
```

Wake the laptop, test touch input physically, then inspect:

```bash
sudo libinput list-devices
sudo dmesg | grep -iE 'ELAN2513|PTPL|i2c_hid'
```

Do not infer resume reliability from a successful cold boot.

## Rollback

From the same checkout used for installation:

```bash
sudo ./uninstall.sh
sudo reboot
```

The rollback script removes the custom modules and module-load configuration, refreshes the module dependency database, and rebuilds the initramfs using the detected tool.

Keep a working keyboard or external input device available during testing. If a module fails to load, boot a known-good kernel or recovery environment and remove the custom installation.

## Secure Boot

Locally built modules are unsigned by default. With Secure Boot enabled, the kernel may refuse to load them.

```bash
mokutil --sb-state
```

A production-ready signed-module workflow is not currently provided. Signing/enrolling a key is not automated.

## Repository branches

- `main`: conservative baseline and existing project history.
- `fedora-44-support`: Fedora porting work; not a verified Fedora release.
- `project-overview`: expanded project homepage and documentation overview.
- `v0.3.0-initramfs-detection`: distribution-aware initramfs tool detection in the installer.

Branches are development history, not compatibility guarantees. Existing releases are kernel-specific snapshots; read each release's notes before installing.

## Roadmap

- [ ] Resolve Fedora kernel HID API compatibility and complete runtime testing.
- [ ] Validate Debian and Arch build/runtime behaviour.
- [ ] Validate cold boot and reboot persistence on each supported target.
- [ ] Test suspend/resume on supported targets.
- [ ] Add a repeatable build/test matrix across kernel versions.
- [ ] Investigate DKMS/akmods only after source compatibility is stable.
- [ ] Evaluate upstreaming the minimal platform quirk.

## Contributing test results

Please include laptop make/model (omit serial numbers and UUIDs), ACPI device name and HID ID, distribution/version, kernel and compiler versions, matching headers/devel package, build result and first complete compiler error, module load/bind result, libinput result, cold boot/reboot persistence, suspend/resume result, and Secure Boot state.

## Known limitations and safety

- The ACPI resource path is platform-specific.
- The workaround is currently known for the ELAN2513 on the tested HP Pavilion platform.
- Kernel APIs change; out-of-tree modules may need updates for newer kernels.
- Initramfs-tool detection does not guarantee kernel-source compatibility.
- No DKMS/akmods automatic rebuild lifecycle is claimed.
- Secure Boot signing is not automated.
- Debian and Arch remain unverified; Fedora is not yet verified.
- Installing faulty kernel modules can affect input availability or boot-time module loading. Read the scripts, keep a recovery path, and avoid unverified branches on machines you cannot recover.

The ELAN-specific ACPI sequence is restricted to `ELAN2513:00`; unrelated devices should retain the normal I²C-HID path. This guard is not a substitute for testing every hardware revision.

## License and attribution

The driver sources are derived from Linux kernel code. Individual files retain their upstream copyright and licensing notices. Consult those notices before redistributing modified files.
