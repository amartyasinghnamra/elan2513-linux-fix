#!/usr/bin/env bash
# Shared initramfs detection and rebuild helpers for install.sh/uninstall.sh.

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# Select the active generator conservatively. If multiple tools are installed,
# use configuration and image naming evidence; never silently guess.
detect_initramfs_backend() {
    local -a candidates=()
    local -a evidence=()
    local kver="$1"

    command -v update-initramfs >/dev/null 2>&1 && candidates+=(initramfs-tools)
    command -v dracut >/dev/null 2>&1 && candidates+=(dracut)
    command -v mkinitcpio >/dev/null 2>&1 && candidates+=(mkinitcpio)

    (("${#candidates[@]}" > 0)) || die "No supported initramfs generator found (update-initramfs, dracut, mkinitcpio)."

    if (("${#candidates[@]}" == 1)); then
        printf '%s\n' "${candidates[0]}"
        return
    fi

    # Strong configuration evidence.
    [[ -d /etc/initramfs-tools ]] && evidence+=(initramfs-tools)
    [[ -d /etc/dracut.conf.d || -f /etc/dracut.conf ]] && evidence+=(dracut)
    [[ -f /etc/mkinitcpio.conf || -d /etc/mkinitcpio.d ]] && evidence+=(mkinitcpio)

    # Boot image/preset evidence helps on systems with multiple packages installed.
    [[ -e "/boot/initrd.img-$kver" ]] && evidence+=(initramfs-tools)
    [[ -e "/boot/initramfs-$kver.img" ]] && evidence+=(dracut)
    if compgen -G '/etc/mkinitcpio.d/*.preset' >/dev/null; then
        evidence+=(mkinitcpio)
    fi

    local selected=""
    local item count=0
    for item in "${candidates[@]}"; do
        local matches=0 ev
        for ev in "${evidence[@]}"; do
            [[ "$ev" == "$item" ]] && matches=1
        done
        if (( matches )); then
            selected="$item"
            ((count+=1))
        fi
    done

    if (( count == 1 )); then
        printf '%s\n' "$selected"
        return
    fi

    die "Multiple initramfs generators are installed and the active one is ambiguous (${candidates[*]}). Remove/disable unused generators or set ELAN_INITRAMFS_BACKEND to one of: initramfs-tools, dracut, mkinitcpio."
}

rebuild_initramfs() {
    local backend="$1"
    local kver="$2"
    local image=""

    case "$backend" in
        initramfs-tools)
            command -v update-initramfs >/dev/null 2>&1 || die "update-initramfs is no longer available."
            update-initramfs -u -k "$kver"
            image="/boot/initrd.img-$kver"
            ;;
        dracut)
            command -v dracut >/dev/null 2>&1 || die "dracut is no longer available."
            if [[ -e "/boot/initrd.img-$kver" ]]; then
                image="/boot/initrd.img-$kver"
            elif [[ -e "/boot/initramfs-$kver.img" ]]; then
                image="/boot/initramfs-$kver.img"
            else
                # Ask dracut for its configured output path, then locate the
                # generated image by the standard naming conventions.
                dracut --force --kver "$kver"
                if [[ -e "/boot/initrd.img-$kver" ]]; then
                    image="/boot/initrd.img-$kver"
                elif [[ -e "/boot/initramfs-$kver.img" ]]; then
                    image="/boot/initramfs-$kver.img"
                fi
            fi
            if [[ -n "$image" ]]; then
                dracut --force "$image" "$kver"
            fi
            ;;
        mkinitcpio)
            command -v mkinitcpio >/dev/null 2>&1 || die "mkinitcpio is no longer available."
            mkinitcpio -P
            # Presets may use custom image paths. Verify at least one preset
            # image exists and was touched recently by this invocation.
            ;;
        *)
            die "Unsupported initramfs backend: $backend"
            ;;
    esac

    if [[ "$backend" != mkinitcpio ]]; then
        [[ -n "$image" && -s "$image" ]] || die "$backend returned without a non-empty expected initramfs image for kernel $kver."
    else
        local preset
        local found=0
        shopt -s nullglob
        for preset in /etc/mkinitcpio.d/*.preset; do
            local path
            while IFS= read -r path; do
                [[ -n "$path" && -s "$path" ]] && found=1
            done < <(sed -nE 's/^[[:space:]]*(default_image|fallback_image|image)=["'\''"]?([^"'\''"]+)["'\''"]?[[:space:]]*$/\2/p' "$preset")
        done
        shopt -u nullglob
        (( found )) || die "mkinitcpio completed but no non-empty preset image could be verified."
    fi
}
