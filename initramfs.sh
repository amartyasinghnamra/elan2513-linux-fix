#!/usr/bin/env bash
# Shared initramfs detection and rebuild helpers for install.sh/uninstall.sh.

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

detect_initramfs_backend() {
    local kver="$1" override="${ELAN_INITRAMFS_BACKEND:-}"
    local -a installed=() configured=() matches=()
    local tool evidence

    if [[ -n "$override" ]]; then
        case "$override" in
            initramfs-tools) command -v update-initramfs >/dev/null 2>&1 || die "ELAN_INITRAMFS_BACKEND=initramfs-tools but update-initramfs is missing." ;;
            dracut) command -v dracut >/dev/null 2>&1 || die "ELAN_INITRAMFS_BACKEND=dracut but dracut is missing." ;;
            mkinitcpio) command -v mkinitcpio >/dev/null 2>&1 || die "ELAN_INITRAMFS_BACKEND=mkinitcpio but mkinitcpio is missing." ;;
            *) die "Invalid ELAN_INITRAMFS_BACKEND='$override' (use initramfs-tools, dracut, or mkinitcpio)." ;;
        esac
        printf '%s\n' "$override"
        return 0
    fi

    command -v update-initramfs >/dev/null 2>&1 && installed+=(initramfs-tools)
    command -v dracut >/dev/null 2>&1 && installed+=(dracut)
    command -v mkinitcpio >/dev/null 2>&1 && installed+=(mkinitcpio)
    (("${#installed[@]}" > 0)) || die "No supported initramfs generator found."

    [[ -d /etc/initramfs-tools ]] && configured+=(initramfs-tools)
    { [[ -f /etc/dracut.conf ]] || [[ -d /etc/dracut.conf.d ]] || [[ -d /usr/lib/dracut/modules.d ]]; } &&
        command -v dracut >/dev/null 2>&1 && configured+=(dracut)
    { [[ -f /etc/mkinitcpio.conf ]] || [[ -d /etc/mkinitcpio.d ]]; } &&
        command -v mkinitcpio >/dev/null 2>&1 && configured+=(mkinitcpio)

    # A conventional image is useful corroborating evidence, but not enough
    # to override an explicit active configuration.
    for tool in "${installed[@]}"; do
        evidence=0
        for item in "${configured[@]}"; do [[ "$item" == "$tool" ]] && evidence=1; done
        if (( evidence )); then matches+=("$tool"); fi
    done
    if (("${#matches[@]}" == 1)); then
        printf '%s\n' "${matches[0]}"
        return 0
    elif (("${#matches[@]}" > 1)); then
        die "Multiple initramfs configurations detected (${matches[*]}). Set ELAN_INITRAMFS_BACKEND explicitly."
    fi

    if (("${#installed[@]}" == 1)); then
        printf '%s\n' "${installed[0]}"
        return 0
    fi

    # If more than one generator is installed, use an existing per-kernel
    # image only when it uniquely identifies one of the available backends.
    matches=()
    [[ -e "/boot/initrd.img-$kver" ]] && command -v update-initramfs >/dev/null 2>&1 && matches+=(initramfs-tools)
    [[ -e "/boot/initramfs-$kver.img" || -e "/boot/initramfs-$kver" ]] &&
        command -v dracut >/dev/null 2>&1 && matches+=(dracut)
    if compgen -G '/etc/mkinitcpio.d/*.preset' >/dev/null && command -v mkinitcpio >/dev/null 2>&1; then
        matches+=(mkinitcpio)
    fi
    if (("${#matches[@]}" == 1)); then
        printf '%s\n' "${matches[0]}"
        return 0
    fi
    die "Cannot safely identify the active initramfs generator (installed: ${installed[*]}). Set ELAN_INITRAMFS_BACKEND=initramfs-tools, dracut, or mkinitcpio."
}

rebuild_initramfs() {
    local backend="$1" kver="$2" image="" preset path found=0
    case "$backend" in
        initramfs-tools)
            command -v update-initramfs >/dev/null 2>&1 || die "update-initramfs is unavailable."
            update-initramfs -u -k "$kver"
            image="/boot/initrd.img-$kver"
            ;;
        dracut)
            command -v dracut >/dev/null 2>&1 || die "dracut is unavailable."
            for image in "/boot/initrd.img-$kver" "/boot/initramfs-$kver.img" "/boot/initramfs-$kver"; do
                [[ -e "$image" ]] && break
                image=""
            done
            if [[ -n "$image" ]]; then
                dracut --force "$image" "$kver"
            else
                dracut --force --kver "$kver"
                for image in "/boot/initrd.img-$kver" "/boot/initramfs-$kver.img" "/boot/initramfs-$kver"; do
                    [[ -s "$image" ]] && break
                    image=""
                done
            fi
            ;;
        mkinitcpio)
            command -v mkinitcpio >/dev/null 2>&1 || die "mkinitcpio is unavailable."
            mkinitcpio -P
            shopt -s nullglob
            for preset in /etc/mkinitcpio.d/*.preset; do
                while IFS= read -r path; do
                    [[ -n "$path" && -s "$path" ]] && found=1
                done < <(sed -nE 's/^[[:space:]]*(default_image|fallback_image|image)="([^"]+)".*/\2/p' "$preset")
            done
            shopt -u nullglob
            (( found )) || die "mkinitcpio completed but no non-empty image referenced by a preset could be verified."
            return 0
            ;;
        *) die "Unsupported initramfs backend: $backend." ;;
    esac
    [[ -n "$image" && -s "$image" ]] || die "$backend did not leave a non-empty expected initramfs image for kernel $kver."
    log "Verified initramfs image: $image"
}
