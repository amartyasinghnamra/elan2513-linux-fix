# ELAN2513 Linux Touchscreen Fix

A focused Linux kernel-driver workaround for the ELAN2513 I²C-HID touchscreen found on some HP Pavilion 15-eg3xxx laptops.

> **Status:** The maintainer has successfully tested the workaround on their own HP Pavilion 15-eg3xxx. That is a real device-level success for the recorded Ubuntu-derived kernel combination, not a claim of universal HP or distribution support. Fedora 44 porting is in progress and is **not yet verified**. Debian, Arch Linux, and other distributions are not tested.

## At a glance

| Item | Details |
|---|---|
| Touch controller | ELAN2513 |
| ACPI client | `ELAN2513:00` |
| HID ID | `04F3:2C3F` |
| Known platform | HP Pavilion Laptop 15-eg3xxx |
| Kernel driver | `i2c_hid_acpi` |
| Workaround | ELAN-specific ACPI PTPL power-resource sequence |
| Maintainer-verified environment | HP Pavilion 15-eg3xxx, Ubuntu-derived system, Linux `7.0.0-44-generic` |
| Fedora 44 | Porting and kernel API compatibility work in progress |

## Maintainer hardware validation

The maintainer reports that the latest locally tested version worked as expected on their own HP Pavilion Laptop 15-eg3xxx with the ELAN2513 touchscreen (`04F3:2C3F`). The recorded working environment is an Ubuntu-derived system running kernel `7.0.0-44-generic`.

This is a successful physical-device test, not merely a successful compile. The exact locally tested source revision has not yet been associated with a published release tag, so this record deliberately does not label it `v0.2.0` or claim that every release has the same result. It validates this laptop/kernel combination only; it does not establish support for every Pavilion model, kernel, or distribution.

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

| Distribution | Status | Evidence / limitation |
|---|---|---|
| Ubuntu-derived environment | **Tested successfully** | HP Pavilion 15-eg3xxx, kernel `7.0.0-44-generic`; touchscreen worked. |
| Fedora 44 | **In progress — not verified** | Fedora kernel HID API compatibility still needs resolution and successful build/runtime testing. |
| Debian | Not tested | No verified build or runtime report. |
| Arch Linux | Not tested | No verified build or runtime report. |
| Other distributions | Not tested | Kernel API and packaging differences may require adaptation. |

A distribution becomes verified only after successful build, module load/bind, touchscreen enumeration, reboot persistence, and a documented test record. A branch name or installer is not proof of support.

## Installation

Use only a release/branch whose test status matches your system. Do not install an unverified development branch on a machine you cannot recover.

### Ubuntu / Ubuntu-based systems

```bash
sudo apt update
sudo apt install git build-essential linux-headers-$(uname -r)
git clone https://github.com/amartyasinghnamra/elan2513-linux-fix.git
cd elan2513-linux-fix
sudo ./install.sh
sudo reboot
```

The installer builds `i2c-hid` and `i2c-hid-acpi` against the running kernel, installs them under `/lib/modules/<kernel>/updates/elan-touchscreen/`, configures module loading, runs `depmod`, and rebuilds the initramfs.

### Fedora 44

**Not yet a working copy-paste installation target.** The Fedora development branch has a `dracut`-aware install/rollback path, but the current source still has a kernel API compatibility blocker: Fedora 44's headers do not provide `hid_safe_input_report()`, which the current driver source calls. Replacing it blindly with `hid_input_report()` is not accepted because it may change report-length safety behaviour. Until that is resolved and built/tested on Fedora, running the installer is expected to fail at compilation.

The Fedora prerequisite command is:

```bash
sudo dnf install git gcc make elfutils-libelf-devel kernel-devel-$(uname -r) dracut
```

Once the API compatibility fix is validated, the intended Fedora flow will be a short clone-and-install sequence, with the installer using `dracut --force --kver "$(uname -r)"` and the rollback script rebuilding the same initramfs. **Do not run the Fedora installer yet as if it were supported.**

## Verify after installation

```bash
uname -r
modinfo -n i2c_hid_acpi
modinfo -n i2c_hid
readlink /sys/bus/i2c/devices/i2c-ELAN2513:00/driver
find /sys/bus/hid/devices -maxdepth 1 -type l -name '0018:04F3:*' -print
sudo libinput list-devices
sudo dmesg | grep -iE 'ELAN2513|PTPL|04F3:2C3F|hid-multitouch|i2c_hid'
```

The custom modules should resolve from `/lib/modules/<kernel>/updates/elan-touchscreen/`; the I²C device should bind to `i2c_hid_acpi`; and libinput should expose a touch-capable ELAN2513 device.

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

The rollback script removes custom module files and the automatic module-loading configuration, refreshes the module dependency database, and rebuilds the initramfs.

Keep a working keyboard or external input device available during testing. If a module fails to load, boot a known-good kernel or recovery environment and remove the custom installation.

## Secure Boot

Locally built modules are unsigned by default. With Secure Boot enabled, the kernel may refuse to load them.

```bash
mokutil --sb-state
```

A production-ready signed-module workflow is not currently provided. Signing/enrolling a key is not automated.

## Repository branches and development

- `main`: conservative baseline and existing Ubuntu-tested material.
- `fedora-44-support`: Fedora porting work; not a verified Fedora release.
- `project-overview`: expanded project homepage and documentation overview.

Branches are development history, not compatibility guarantees. Existing releases are kernel-specific snapshots; read each release's notes before installing.

## Existing releases

- [v0.1.0 — Linux kernel 7.0.0-34](https://github.com/amartyasinghnamra/elan2513-linux-fix/releases/tag/v0.1.0-kernel-7.0.0-34)
- [v0.2.0 — Linux kernel 7.0.0-34](https://github.com/amartyasinghnamra/elan2513-linux-fix/releases/tag/v0.2.0-kernel-7.0.0-34)

No Fedora release is published yet.

## Roadmap

- [ ] Resolve Fedora kernel HID API compatibility without changing HID report semantics.
- [ ] Publish a tested Fedora copy-paste install sequence after the compatibility fix passes a real Fedora build.
- [ ] Complete Fedora 44 build and runtime validation.
- [ ] Validate Fedora cold boot and reboot persistence.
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
- No DKMS/akmods automatic rebuild lifecycle is claimed.
- Secure Boot signing is not automated.
- Debian, Arch, and other distributions remain unverified.
- Installing faulty kernel modules can affect input availability or boot-time module loading. Read the scripts, keep a recovery path, and avoid unverified branches on machines you cannot recover.

The ELAN-specific ACPI sequence is restricted to `ELAN2513:00`; unrelated devices should retain the normal I²C-HID path. This guard is not a substitute for testing every hardware revision.

## License and attribution

The driver sources are derived from Linux kernel code. Individual files retain their upstream copyright and licensing notices. Consult those notices before redistributing modified files.
